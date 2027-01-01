// KgBankImporter.swift
// 拟入仓路径: kaogong-ios/ios/App/App/KgBankImporter.swift
// 原生 v144 全量灌库(个人自用):首次启动后台把全量计分池(基线 48,251 题)
// 分模块分批灌入 KgNativeStore(GRDB),logic 先行,其余模块随后;断点续灌、幂等、
// 失败降级不崩、不挡首屏。进度口径:已灌 scored 题数 / 48,251(见 meta 与回调)。
//
// 数据源全部复用现有 App 机制,本文件不新增明文落仓、不复制任何密钥:
// - 主库分片:legacy Store.fetchData(file) 在线拉取+本机缓存
//   (kDataBase https://theking-quiet.github.io/kaogong-100/data/,分片表取 kModules,
//    logic-01..06 + graphic-01 归 logic,其余 verbal/math/data/common;
//    politics 无主库分片,只来自题包)。manifest.json / subcategories.json 同路拉取。
// - 题包:legacy Store.loadIsoBundleIfNeeded() 现有随包解密(密钥派生在 NativeApp.swift
//   内部,本文件不引用、不复制),解密后读 legacy.isoPack,只灌 pool=true 全量。
// - 隔离名单:isIsolatedQ(id)(含 kGatedQ / kBadQ83 / kBadQ129 / kDisputedGraphic /
//   QualityGate 动态名单);仲裁修正 kFixQ。只灌 scored=1,不计分题不入表。
// - id 命名空间 main:<id> / iso:<qid>;answer 定版 0 起下标字符串;source/license 保留。
// - 题包中文 module 映射:判断/图形/图形推理/判断推理->logic,言语->verbal,
//   数量->math,资料->data,常识->common,政治->politics(切片六模块 key 双端统一:
//   politics/common/verbal/math/logic/data;所有题全混主题库按模块刷,无单独入口)。
// - 不碰同步码/共行;明文只落设备本地 SQLite(与现行本机题包同级)。
// 未编译、未真机验证(见 REPORT.md)。

import Foundation
import GRDB

// MARK: - FTS 策略(可切换)

/// 全量 FTS(stem+analysis trigram)模拟机实测库体积 287MB、rebuild 约 33s(本机模拟),
/// 默认只建 stem 并延迟到全部灌完再 rebuild 一次;需要解析全文搜时切 .fullDeferred。
/// .off 不建 FTS 表:searchFTS 会抛错,调用方须 LIKE 回退(安卓已内建回退,iOS 切片未用搜索)。
enum KgFtsMode: String {
    case stemOnlyDeferred = "stem_only_deferred"
    case fullDeferred = "full_deferred"
    case off = "off"
}

/// 灌库进度:imported 为库内 scored=1 实数,expected 为基线 48,251。
/// 数据在线更新后 imported 可能与 expected 不等,以 meta 的 mismatch 标记为准,不硬失败。
struct KgBankImportProgress {
    var imported: Int
    var expected: Int
    var modulesDone: [String]
    var state: String        // running / complete / complete_with_warnings / failed_retry_next_launch
    var packVersion: Int?
    var text: String { "已灌 \(imported)/\(expected)" }
}

// MARK: - 导入器

final class KgBankImporter {
    /// 计分池基线:主库计分 35,774 + 题包 pool=true 12,477 = 48,251(IMPORT-SPEC 计数闭合)。
    static let expectedScoredCount = 48_251
    /// 灌库顺序:logic 先行(题量最大、先打通),其余依次补齐六模块。
    static let moduleOrder = ["logic", "verbal", "math", "data", "common", "politics"]
    static let licenseText = "personal-use-only; 不外传不商用，题面版权归原平台与命题机构，保留 source 署名"
    static let mainSourceFallback =
        "ERRRC/kaogong-shuati + GongkaoNaoku(ERRRC/xingcezhenti 加工版)，见 manifest.source"

    private let native: KgNativeStore
    private let legacy: Store
    private let ftsMode: KgFtsMode
    private let batchSize = 1_000

    // 锁保护的运行标志:不用 static var(Swift 6 严格并发下 static 可变状态是错误)。
    private final class RunningFlag: @unchecked Sendable {
        let lock = NSLock()
        var value = false
    }
    private static let runningFlag = RunningFlag()

    init(nativeStore: KgNativeStore, legacyStore: Store,
         ftsMode: KgFtsMode = .stemOnlyDeferred) {
        self.native = nativeStore
        self.legacy = legacyStore
        self.ftsMode = ftsMode
    }

    /// 首屏出现后调用:延后 2 秒、后台 utility 队列执行,不挡首屏。
    /// 重复调用靠静态 running 锁去重;失败只置 meta 状态,下次启动自动续灌。
    func startInBackground(onProgress: ((KgBankImportProgress) -> Void)? = nil) {
        Self.runningFlag.lock.lock()
        if Self.runningFlag.value { Self.runningFlag.lock.unlock(); return }
        Self.runningFlag.value = true
        Self.runningFlag.lock.unlock()
        // 强捕获 self 直到灌完:调用方常用临时实例 KgBankImporter(...).startInBackground(),
        // weak 捕获会在 2 秒延后到期前被释放,导入永远不启动。灌完闭包释放即回收,无环。
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2.0) { [self] in
            Task {
                _ = await self.importAll(onProgress: onProgress)
                Self.runningFlag.lock.lock()
                Self.runningFlag.value = false
                Self.runningFlag.lock.unlock()
            }
        }
    }

    /// 全量导入(永不抛错):逐模块灌,单模块失败不拖垮其余模块,下次启动只补未完成模块。
    @discardableResult
    func importAll(onProgress: ((KgBankImportProgress) -> Void)? = nil) async -> KgBankImportProgress {
        let now = Int64(Date().timeIntervalSince1970)
        setMeta([
            "bank_import_state": "running",
            "bank_expected_count": String(Self.expectedScoredCount),
            "bank_answer_format": "zero_based_index_string",
            "bank_fts_mode": ftsMode.rawValue,
            "bank_import_started_at": String(now),
        ])

        // 隔离名单先刷新(24h 节流在现有函数内;失败保持内嵌名单兜底)。
        await legacy.refreshQualityIndex()
        // 题包随包解密走现有函数;已加载则其内部直接返回。
        // 注意:isoPack 为 @Published,后台赋值可能触发 SwiftUI 线程警告(见 REPORT 风险)。
        if legacy.isoPack == nil { legacy.loadIsoBundleIfNeeded() }
        let pack = legacy.isoPack
        let isoByModule = groupIsoQuestions(pack)

        let manifest = await fetchManifest()
        let subIndex = await fetchSubIndex()

        // 已全部灌完且版本一致:只确保 FTS 收尾完成,直接报进度(幂等跳过)。
        if isComplete(packVersion: pack?.version, manifestStamp: manifest?.stamp) {
            finalizeFtsIfNeeded()
            let p = progress(state: "complete", packVersion: pack?.version)
            onProgress?(p)
            return p
        }

        prepareFtsForBulkImport()
        var warnings = false
        if pack == nil { warnings = true }   // 题包没解出来:主库先灌,题包下次启动补
        if isoByModule.unknownCount > 0 {
            warnings = true
            setMeta(["bank_iso_unknown_module_count": String(isoByModule.unknownCount)])
        }

        for module in Self.moduleOrder {
            if moduleIsDone(module, packVersion: pack?.version,
                            manifestStamp: manifest?.stamp) {
                onProgress?(progress(state: "running", packVersion: pack?.version))
                continue
            }
            do {
                let rows = try await buildModuleRows(
                    module: module,
                    isoQuestions: isoByModule.byModule[module] ?? [],
                    packVersion: pack?.version,
                    manifestSource: manifest?.source,
                    subIndex: subIndex,
                    now: now)
                // 题包未就绪时不把含题包的模块标 done,避免主库灌完就误报全量完成。
                let canMarkDone = pack != nil
                try writeModule(module: module, rows: rows,
                                markDone: canMarkDone, now: now,
                                onProgress: onProgress, packVersion: pack?.version)
                if !canMarkDone { warnings = true }
            } catch {
                warnings = true
                setMeta(["bank_module_\(module)_state": "failed",
                         "bank_module_\(module)_error": String(describing: error)])
            }
            onProgress?(progress(state: "running", packVersion: pack?.version))
        }

        finalizeFts()
        let done = Self.moduleOrder.filter {
            metaValue("bank_module_\($0)_state") == "done"
        }
        let imported = scoredCount()
        let state: String
        if done.count == Self.moduleOrder.count {
            state = warnings ? "complete_with_warnings" : "complete"
        } else {
            state = "failed_retry_next_launch"
        }
        setMeta([
            "bank_import_state": state,
            "bank_imported_count": String(imported),
            "bank_modules_imported": done.joined(separator: ","),
            "bank_count_mismatch": imported == Self.expectedScoredCount ? "0" : "1",
            "bank_imported_at": String(Int64(Date().timeIntervalSince1970)),
        ])
        if let pack { setMeta(["bank_pack_version": String(pack.version)]) }
        if let manifest { setMeta(["bank_main_manifest_stamp": manifest.stamp]) }
        let p = progress(state: state, packVersion: pack?.version)
        onProgress?(p)
        return p
    }

    // MARK: 模块行构建(映射 + 断言;任一题断言失败整模块不落,下次重试)

    private struct MainQuestion: Decodable {
        let id: Int
        let s: String
        let o: [String]
        let a: Int
        let w: String?
        let d: String?       // 材料/文段,不是难度
        let paper: String?
        let source: String?
    }

    private enum ImportError: Error, CustomStringConvertible {
        case invalidQuestion(String)
        case duplicateId(String)
        var description: String {
            switch self {
            case .invalidQuestion(let id): return "invalid question \(id)"
            case .duplicateId(let id): return "duplicate id \(id)"
            }
        }
    }

    /// 切片模块 -> 主库分片所属模块(graphic 主库分片归 logic,小类记图形推理)。
    private func mainShardModules(for module: String) -> [String] {
        switch module {
        case "logic": return ["logic", "graphic"]
        case "politics": return []
        default: return [module]
        }
    }

    /// 分片文件名:优先现有 kModules 表,取不到时用已知文件名兜底。
    private func chunkFiles(forShardModule shardModule: String) -> [String] {
        if let info = kModules.first(where: { $0.id == shardModule }), !info.chunks.isEmpty {
            return info.chunks
        }
        switch shardModule {
        case "logic": return (1...6).map { String(format: "logic-%02d.json", $0) }
        case "verbal": return (1...5).map { String(format: "verbal-%02d.json", $0) }
        case "math": return ["math-01.json", "math-02.json"]
        case "data": return ["data-01.json", "data-02.json", "data-03.json"]
        case "common": return ["common-01.json", "common-02.json"]
        case "graphic": return ["graphic-01.json"]
        default: return []
        }
    }

    private func buildModuleRows(module: String,
                                 isoQuestions: [IsoQuestion],
                                 packVersion: Int?,
                                 manifestSource: String?,
                                 subIndex: [Int: String],
                                 now: Int64) async throws -> [KgQuestion] {
        var rows: [KgQuestion] = []
        var seen = Set<String>()

        for shardModule in mainShardModules(for: module) {
            for file in chunkFiles(forShardModule: shardModule) {
                let data = try await legacy.fetchData(file)
                let questions = try JSONDecoder().decode([MainQuestion].self, from: data)
                for q in questions {
                    if isIsolatedQ(q.id) { continue }  // 隔离名单:不计分,不入表
                    let fix = kFixQ[q.id]
                    let answer = fix?.0 ?? q.a
                    let analysis = fix?.1 ?? q.w ?? ""
                    var stem = q.s
                    if let material = q.d, !material.isEmpty {
                        stem = material + "\n【材料结束】\n" + stem
                    }
                    let row = try makeRow(
                        id: "main:\(q.id)", module: module,
                        sub: subIndex[q.id] ?? (shardModule == "graphic" ? "图形推理" : nil),
                        stem: stem, options: q.o, answer: answer,
                        analysis: analysis,
                        source: q.paper ?? q.source ?? manifestSource
                            ?? Self.mainSourceFallback,
                        now: now)
                    guard seen.insert(row.id).inserted else {
                        throw ImportError.duplicateId(row.id)
                    }
                    rows.append(row)
                }
            }
        }

        for q in isoQuestions {   // 已过滤 pool=true 且模块已映射
            let row = try makeRow(
                id: "iso:\(q.qid)", module: module, sub: nil,
                stem: q.stem, options: q.options, answer: q.answer,
                analysis: q.explanation ?? "",
                source: mirrorString(q, "source") ?? mirrorString(q, "paper")
                    ?? "题包 v\(packVersion ?? 0)（个人自用，保留原署名）",
                now: now)
            guard seen.insert(row.id).inserted else {
                throw ImportError.duplicateId(row.id)
            }
            rows.append(row)
        }
        return rows
    }

    /// 字段断言(IMPORT-SPEC §5):题干非空、选项 >=2、答案下标在范围内、解析非空、来源非空。
    private func makeRow(id: String, module: String, sub: String?,
                         stem: String, options: [String], answer: Int,
                         analysis: String, source: String,
                         now: Int64) throws -> KgQuestion {
        guard !stem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              options.count >= 2,
              answer >= 0, answer < options.count,
              !analysis.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let optionsData = try? JSONEncoder().encode(options),
              let optionsJson = String(data: optionsData, encoding: .utf8)
        else { throw ImportError.invalidQuestion(id) }
        return KgQuestion(
            id: id, module: module, sub: sub, stem: stem,
            optionsJson: optionsJson, answer: String(answer),
            analysis: analysis, source: source, license: Self.licenseText,
            scored: true, difficulty: nil, updatedAt: now)
    }

    // MARK: 题包分组

    private func groupIsoQuestions(_ pack: IsoPack?)
        -> (byModule: [String: [IsoQuestion]], unknownCount: Int) {
        guard let pack else { return ([:], 0) }
        var byModule: [String: [IsoQuestion]] = [:]
        var unknown = 0
        for q in pack.questions where q.pool == true {
            if let module = Self.isoModuleKey(q.module ?? "") {
                byModule[module, default: []].append(q)
            } else {
                unknown += 1
            }
        }
        return (byModule, unknown)
    }

    /// 题包中文 module(可带 "/小类") -> 切片六模块 key;认不出返回 nil 并计数告警。
    static func isoModuleKey(_ raw: String) -> String? {
        let head = raw.split(separator: "/").first.map(String.init) ?? raw
        switch head.trimmingCharacters(in: .whitespaces) {
        case "判断", "图形", "图形推理", "判断推理", "logic", "graphic": return "logic"
        case "言语", "言语理解", "言语理解与表达", "verbal": return "verbal"
        case "数量", "数量关系", "math": return "math"
        case "资料", "资料分析", "data": return "data"
        case "常识", "常识判断", "common": return "common"
        case "政治", "政治理论", "politics": return "politics"
        default: return nil
        }
    }

    /// 现有 IsoQuestion 未必有 source/paper 字段(旧副本无):有则保留原署名,无则回退串。
    private func mirrorString(_ q: IsoQuestion, _ label: String) -> String? {
        for child in Mirror(reflecting: q).children where child.label == label {
            // Optional<String> 的动态转换会自动解包;nil/空串落到回退串。
            if let s = child.value as? String,
               !s.trimmingCharacters(in: .whitespaces).isEmpty { return s }
        }
        return nil
    }

    // MARK: manifest / 小类索引(拉不到不阻断:分片表与小类有兜底)

    private struct ManifestInfo { var stamp: String; var source: String? }

    private func fetchManifest() async -> ManifestInfo? {
        guard let data = try? await legacy.fetchData("manifest.json"),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        var h: Int32 = 5381
        for b in data { h = (h << 5) &+ h &+ Int32(b) }
        let total = (obj["total"] as? NSNumber)?.intValue ?? 0
        return ManifestInfo(
            stamp: "\(total)题·v" + String(UInt32(bitPattern: h), radix: 36),
            source: obj["source"] as? String)
    }

    /// subcategories.json:{"index":{"logic/定义判断":{"logic-01.json":[id...]}}}
    private func fetchSubIndex() async -> [Int: String] {
        guard let data = try? await legacy.fetchData("subcategories.json"),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let index = obj["index"] as? [String: Any]
        else { return [:] }
        var out: [Int: String] = [:]
        for (key, files) in index {
            guard let slash = key.firstIndex(of: "/") else { continue }
            let sub = String(key[key.index(after: slash)...])
            guard let files = files as? [String: Any] else { continue }
            for ids in files.values {
                for id in (ids as? [Any] ?? []) {
                    if let n = (id as? NSNumber)?.intValue { out[n] = sub }
                }
            }
        }
        return out
    }

    // MARK: 落库(分批 1000 一事务;模块收尾清陈旧行 + 记 meta)

    private func writeModule(module: String, rows: [KgQuestion],
                             markDone: Bool, now: Int64,
                             onProgress: ((KgBankImportProgress) -> Void)?,
                             packVersion: Int?) throws {
        var offset = 0
        while offset < rows.count {
            let batch = Array(rows[offset..<min(offset + batchSize, rows.count)])
            try native.pool.write { db in
                for row in batch { try row.save(db) }
            }
            offset += batch.count
            setMeta(["bank_imported_count": String(scoredCount())])
            onProgress?(progress(state: "running", packVersion: packVersion))
        }
        // 陈旧行清理:本模块库内 id 不在本次集合内的删掉(题包/主库更新后不留旧题)。
        let keep = Set(rows.map { $0.id })
        try native.pool.write { db in
            try db.execute(sql: "CREATE TEMP TABLE IF NOT EXISTS kg_import_keep (id TEXT PRIMARY KEY)")
            try db.execute(sql: "DELETE FROM kg_import_keep")
            for id in keep {
                try db.execute(sql: "INSERT OR IGNORE INTO kg_import_keep (id) VALUES (?)",
                               arguments: [id])
            }
            try db.execute(sql: """
                DELETE FROM questions
                WHERE module = ? AND id NOT IN (SELECT id FROM kg_import_keep)
                """, arguments: [module])
            try db.execute(sql: "DROP TABLE IF EXISTS kg_import_keep")
        }
        let count = moduleCount(module)
        guard count == rows.count else {
            throw ImportError.invalidQuestion("module \(module) count \(count) != \(rows.count)")
        }
        setMeta([
            "bank_module_\(module)_state": markDone ? "done" : "partial_no_pack",
            "bank_module_\(module)_count": String(count),
            "bank_imported_count": String(scoredCount()),
        ])
    }

    // MARK: 完成判定 / meta / 计数

    private func isComplete(packVersion: Int?, manifestStamp: String?) -> Bool {
        Self.moduleOrder.allSatisfy {
            moduleIsDone($0, packVersion: packVersion, manifestStamp: manifestStamp)
        } && scoredCount() > 0
    }

    /// 模块已灌完:meta 标 done、库内实数与 meta 一致、题包/主库版本未变(未知版本不推翻已灌结果)。
    private func moduleIsDone(_ module: String, packVersion: Int?,
                              manifestStamp: String?) -> Bool {
        guard metaValue("bank_module_\(module)_state") == "done",
              let recorded = metaValue("bank_module_\(module)_count").flatMap(Int.init),
              recorded == moduleCount(module), recorded > 0
        else { return false }
        if let packVersion, let recordedPack = metaValue("bank_pack_version").flatMap(Int.init),
           packVersion != recordedPack { return false }
        if let manifestStamp, let recordedStamp = metaValue("bank_main_manifest_stamp"),
           manifestStamp != recordedStamp { return false }
        return true
    }

    private func progress(state: String, packVersion: Int?) -> KgBankImportProgress {
        KgBankImportProgress(
            imported: scoredCount(), expected: Self.expectedScoredCount,
            modulesDone: Self.moduleOrder.filter {
                metaValue("bank_module_\($0)_state") == "done"
            },
            state: state, packVersion: packVersion)
    }

    private func scoredCount() -> Int {
        (try? native.pool.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM questions WHERE scored = 1") ?? 0
        }) ?? 0
    }

    private func moduleCount(_ module: String) -> Int {
        (try? native.pool.read { db in
            try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM questions WHERE module = ? AND scored = 1
                """, arguments: [module]) ?? 0
        }) ?? 0
    }

    private func metaValue(_ key: String) -> String? {
        (try? native.pool.read { db in try KgMeta.fetchOne(db, key: key)?.value }) ?? nil
    }

    private func setMeta(_ pairs: [String: String]) {
        try? native.pool.write { db in
            for (key, value) in pairs {
                try KgMeta(key: key, value: value).save(db)
            }
        }
    }

    // MARK: FTS 批量导入处理(停触发器 -> 灌完 rebuild -> 恢复触发器)

    private var ftsColumns: [String] {
        switch ftsMode {
        case .stemOnlyDeferred: return ["stem"]
        case .fullDeferred: return ["stem", "analysis"]
        case .off: return []
        }
    }

    /// 灌前:按策略重建 FTS 表(列不一致才重建)并停掉同步触发器,避免逐行维护索引。
    /// 崩溃/杀进程后 meta bank_fts_state=importing,下次启动续灌并在收尾恢复(自愈)。
    private func prepareFtsForBulkImport() {
        try? native.pool.write { db in
            for trigger in ["questions_fts_ai", "questions_fts_ad", "questions_fts_au",
                            "trg_questions_fts_insert", "trg_questions_fts_delete",
                            "trg_questions_fts_update"] {
                try db.execute(sql: "DROP TRIGGER IF EXISTS \(trigger)")
            }
            let existing = try String.fetchOne(db, sql: """
                SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'questions_fts'
                """) ?? ""
            let wantAnalysis = ftsMode == .fullDeferred
            let hasAnalysis = existing.contains("analysis")
            if ftsMode == .off {
                try db.execute(sql: "DROP TABLE IF EXISTS questions_fts")
            } else if existing.isEmpty || hasAnalysis != wantAnalysis {
                try db.execute(sql: "DROP TABLE IF EXISTS questions_fts")
                try db.execute(sql: """
                    CREATE VIRTUAL TABLE questions_fts USING fts5(
                        \(ftsColumns.joined(separator: ", ")),
                        content='questions', content_rowid='rowid', tokenize='trigram')
                    """)
            }
            try KgMeta(key: "bank_fts_state", value: "importing").save(db)
        }
    }

    private func finalizeFtsIfNeeded() {
        if metaValue("bank_fts_state") != "ready" { finalizeFts() }
    }

    /// 灌后:rebuild 一次 + 恢复同步触发器;FTS 不可用(设备未编入 trigram)只降级搜索不崩。
    private func finalizeFts() {
        do {
            try native.pool.write { db in
                if ftsMode != .off {
                    let cols = ftsColumns.joined(separator: ", ")
                    let newCols = ftsColumns.map { "new.\($0)" }.joined(separator: ", ")
                    let oldCols = ftsColumns.map { "old.\($0)" }.joined(separator: ", ")
                    for trigger in ["questions_fts_ai", "questions_fts_ad", "questions_fts_au",
                                    "trg_questions_fts_insert", "trg_questions_fts_delete",
                                    "trg_questions_fts_update"] {
                        try db.execute(sql: "DROP TRIGGER IF EXISTS \(trigger)")
                    }
                    try db.execute(sql: "INSERT INTO questions_fts(questions_fts) VALUES('rebuild')")
                    try db.execute(sql: """
                        CREATE TRIGGER IF NOT EXISTS questions_fts_ai
                        AFTER INSERT ON questions BEGIN
                            INSERT INTO questions_fts(rowid, \(cols)) VALUES (new.rowid, \(newCols));
                        END
                        """)
                    try db.execute(sql: """
                        CREATE TRIGGER IF NOT EXISTS questions_fts_ad
                        AFTER DELETE ON questions BEGIN
                            INSERT INTO questions_fts(questions_fts, rowid, \(cols))
                            VALUES ('delete', old.rowid, \(oldCols));
                        END
                        """)
                    try db.execute(sql: """
                        CREATE TRIGGER IF NOT EXISTS questions_fts_au
                        AFTER UPDATE ON questions BEGIN
                            INSERT INTO questions_fts(questions_fts, rowid, \(cols))
                            VALUES ('delete', old.rowid, \(oldCols));
                            INSERT INTO questions_fts(rowid, \(cols)) VALUES (new.rowid, \(newCols));
                        END
                        """)
                }
                try KgMeta(key: "bank_fts_state", value: "ready").save(db)
                try KgMeta(key: "bank_fts_mode", value: ftsMode.rawValue).save(db)
            }
        } catch {
            setMeta(["bank_fts_state": "unavailable",
                     "bank_fts_error": String(describing: error)])
        }
    }
}
