# -*- coding: utf-8 -*-
"""v169 检查：① 题包图占位 1196 隔离清单（只出清单不删题）② B站时长字段 / 对应课 / 看后5题。
只读脚本：不改题库、不改源码、不联网；断言基于两端源码文本 + 本地只读数据（lessons / fenbi 索引 / v167 复核明细）。
用法: python check_v169_all.py --round N
"""
import re, sys, os, json, hashlib, subprocess, collections

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = HERE if os.path.isdir(os.path.join(HERE, 'kaogong-100')) else r'D:/考公/_work/github-main'
KT = os.path.join(ROOT, 'kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/NativeActivity.kt')
SW = os.path.join(ROOT, 'kaogong-ios/ios/App/App/NativeApp.swift')
LD = os.path.join(ROOT, 'kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/LessonsData.kt')
FENBI = os.path.join(ROOT, 'kaogong-100/data/fenbi-categories.json')
AUDIT = r'D:/考公/题库复核-v167-iso题包-明细.json'
BASE_REF = 'origin/main'

# 基准（由 v167 题包只读复核 fig_placeholder & pool=true 生成，顺序=模块内 qid 升序）
EXP_N = 1196
EXP_ORDER_SHA = 'aa8f8c6c5c6b5e922bf1a6265a22993c91d858cab8c4c4b8bdb2b78a7070b9b9'
EXP_SORTED_SHA = 'bc72c77363320ea41f2ec3304863ba3c1e3d76be88709614ba69604927654869'
EXP_MODULE = {'判断': 541, '资料': 366, '数量': 266, '言语': 15, '常识': 5, '政治': 3}
EXP_FIRST, EXP_LAST = 'pool144-判断-0005', 'v137-政治-0765'

results = []


def ok(name, cond, detail=''):
    results.append((name, bool(cond), detail))
    print(('[PASS] ' if cond else '[FAIL] ') + name + ' · ' + detail)


def git(*args):
    return subprocess.run(['git', '-C', ROOT, '-c', 'core.quotepath=false'] + list(args),
                          capture_output=True, text=True, encoding='utf-8').stdout


# ---------- 括号配平（剥注释/字符串/多行串插值） ----------
def balance_kt(src):
    i = 0; n = len(src); stack = []; line = 1
    pairs = {')': '(', ']': '[', '}': '{'}
    in_str = in_raw = in_chr = in_line = False
    block = 0
    while i < n:
        c = src[i]; nxt = src[i + 1] if i + 1 < n else ''
        if c == '\n':
            line += 1
        if in_line:
            if c == '\n':
                in_line = False
            i += 1; continue
        if block:
            if c == '/' and nxt == '*':
                block += 1; i += 2; continue
            if c == '*' and nxt == '/':
                block -= 1; i += 2; continue
            i += 1; continue
        if in_str:
            if c == '\\':
                i += 2; continue
            if c == '"':
                in_str = False
            i += 1; continue
        if in_raw:
            if c == '"':
                j = i
                while j < n and src[j] == '"':
                    j += 1
                if j - i >= 3:
                    in_raw = False; i = j; continue
            i += 1; continue
        if in_chr:
            if c == '\\':
                i += 2; continue
            if c == "'":
                in_chr = False
            i += 1; continue
        if c == '/' and nxt == '/':
            in_line = True; i += 2; continue
        if c == '/' and nxt == '*':
            block += 1; i += 2; continue
        if c == '"':
            if src[i:i + 3] == '"""':
                in_raw = True; i += 3; continue
            in_str = True; i += 1; continue
        if c == "'":
            in_chr = True; i += 1; continue
        if c in '([{':
            stack.append((c, line))
        elif c in ')]}':
            if not stack or stack[-1][0] != pairs[c]:
                return f'MISMATCH {c} line {line}'
            stack.pop()
        i += 1
    if stack:
        return f'UNCLOSED {stack[-3:]}'
    return 'OK'


def balance_swift(src):
    i = 0; n = len(src); stack = []; line = 1
    pairs = {')': '(', ']': '[', '}': '{'}
    in_str = in_multi = in_line = False
    block = 0
    while i < n:
        c = src[i]; nxt = src[i + 1] if i + 1 < n else ''
        if c == '\n':
            line += 1
        if in_line:
            if c == '\n':
                in_line = False
            i += 1; continue
        if block:
            if c == '/' and nxt == '*':
                block += 1; i += 2; continue
            if c == '*' and nxt == '/':
                block -= 1; i += 2; continue
            i += 1; continue
        if in_multi:
            if c == '\\' and nxt == '(':
                d = 0; j = i + 1
                while j < n:
                    if src[j] == '(':
                        d += 1
                    elif src[j] == ')':
                        d -= 1
                        if d == 0:
                            break
                    j += 1
                i = j + 1; continue
            if src[i:i + 3] == '"""':
                in_multi = False; i += 3; continue
            i += 1; continue
        if in_str:
            if c == '\\' and nxt == '(':
                d = 0; j = i + 1
                while j < n:
                    if src[j] == '(':
                        d += 1
                    elif src[j] == ')':
                        d -= 1
                        if d == 0:
                            break
                    j += 1
                i = j + 1; continue
            if c == '\\':
                i += 2; continue
            if c == '"':
                in_str = False
            i += 1; continue
        if c == '/' and nxt == '/':
            in_line = True; i += 2; continue
        if c == '/' and nxt == '*':
            block += 1; i += 2; continue
        if src[i:i + 3] == '"""':
            in_multi = True; i += 3; continue
        if c == '"':
            in_str = True; i += 1; continue
        if c in '([{':
            stack.append((c, line))
        elif c in ')]}':
            if not stack or stack[-1][0] != pairs[c]:
                return f'MISMATCH {c} line {line}'
            stack.pop()
        i += 1
    if stack:
        return f'UNCLOSED {stack[-3:]}'
    return 'OK'


# ---------- 数据读取 ----------
def parse_kt_raw_list(src, name):
    m = re.search(re.escape(name) + r'\s*=\s*"([^"]*)"', src)
    return m.group(1).split(',') if m else None


def parse_swift_raw_list(src, name):
    m = re.search(r'let\s+' + re.escape(name) + r'\s*=\s*"([^"]*)"', src)
    return m.group(1).split(',') if m else None


def parse_bili_kt(src):
    out = {}
    for ln in src.split('\n'):
        m = re.match(r'^        BiliVideo\((\d+), "BV.*", mins = (\d+), lessonId = "([^"]*)", subKey = "([^"]*)"\),\r?$', ln)
        if m:
            out[int(m.group(1))] = (int(m.group(2)), m.group(3), m.group(4))
    return out


def parse_bili_sw(src):
    out = {}
    for ln in src.split('\n'):
        m = re.match(r'^        \.init\(n: (\d+), bv: "BV.*summary: ".*", mins: (\d+), lessonId: "([^"]*)", subKey: "([^"]*)"\),\r?$', ln)
        if m:
            out[int(m.group(1))] = (int(m.group(2)), m.group(3), m.group(4))
    return out


def load_lessons():
    s = open(LD, encoding='utf-8').read()
    parts = re.findall(r'"""([\s\S]*?)"""', s)
    return json.loads(''.join(parts))


def load_fenbi_keys():
    d = json.load(open(FENBI, encoding='utf-8'))
    return set(d['index'].keys())


# ---------- 与源码同口径的 Python 复刻 ----------
def bili_filter(mins_by_n, limit):
    """复刻两端: timeLimit == 0 || (mins in 1..timeLimit)"""
    return sorted(n for n, m in mins_by_n.items() if limit == 0 or (1 <= m <= limit))


def main():
    rnd = 'x'
    for i, a in enumerate(sys.argv):
        if a == '--round' and i + 1 < len(sys.argv):
            rnd = sys.argv[i + 1]
    kt = open(KT, encoding='utf-8').read()
    sw = open(SW, encoding='utf-8').read()
    diff = git('diff', BASE_REF, '--name-only')
    changed = [x.strip() for x in diff.splitlines() if x.strip()]
    added = git('diff', BASE_REF, '--', 'kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/NativeActivity.kt',
                'kaogong-ios/ios/App/App/NativeApp.swift')
    added_lines = [l[1:] for l in added.splitlines() if l.startswith('+') and not l.startswith('+++')]
    added_src = '\n'.join(added_lines)

    # ---------- 0. 红线 ----------
    allowed = {
        'kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/NativeActivity.kt',
        'kaogong-ios/ios/App/App/NativeApp.swift',
        'check_v169_all.py',
    }
    illegal = [c for c in changed if c not in allowed and not c.startswith('检查账/v169-')]
    ok('diff_scope', not illegal, f'改动 {len(changed)} 个文件；越界 {illegal if illegal else "无"}')
    ok('red_no_data', not any(c.startswith('kaogong-100/') or c.startswith('kaogong-ios/android/app/src/main/assets') or 'assets/iso' in c for c in changed),
       '未触碰题库/题包数据/网页数据（kaogong-100 零改动）')
    cd_hits = [w for w in ('倒计时', 'countdown', 'Countdown', 'deadline') if w in added_src]
    ok('red_no_countdown', not cd_hits and not any(re.search(r'\bTimer\b|timer\(', l) for l in added_lines),
       f'新增行无倒计时/定时器关键词 命中={cd_hits}')
    sync_hits = [l.strip()[:80] for l in added_lines if re.search(r'syncNow|syncCode|syncEnabled|saveGov\(|syncPush|syncPull|cloudBase', l)]
    ok('red_no_sync_touch', not sync_hits, f'新增行无同步逻辑调用 命中={sync_hits}')
    ok('red_version_kept', 'const val APP_VERSION = "v168"' in kt and 'let kAppVersion = "v168"' in sw,
       '双端版本号仍 v168（本分支未改版本号）')
    ok('kt_balance', balance_kt(kt) == 'OK', balance_kt(kt))
    ok('swift_balance', balance_swift(sw) == 'OK', balance_swift(sw))

    # ---------- 1. 图占位隔离清单（只出清单不删） ----------
    kt_ids = parse_kt_raw_list(kt, 'ISO_FIG_GATED_RAW')
    sw_ids = parse_swift_raw_list(sw, 'kIsoFigGatedRaw')
    ok('iso_gate_kt_size', kt_ids is not None and len(kt_ids) == EXP_N and len(set(kt_ids)) == EXP_N,
       f'安卓 ISO_FIG_GATED_RAW {0 if kt_ids is None else len(kt_ids)} 条 / 去重 {0 if kt_ids is None else len(set(kt_ids))}')
    ok('iso_gate_sw_size', sw_ids is not None and len(sw_ids) == EXP_N and len(set(sw_ids)) == EXP_N,
       f'iOS kIsoFigGatedRaw {0 if sw_ids is None else len(sw_ids)} 条 / 去重 {0 if sw_ids is None else len(set(sw_ids))}')
    kt_sha = hashlib.sha256(','.join(kt_ids or []).encode()).hexdigest()
    sw_sha = hashlib.sha256(','.join(sw_ids or []).encode()).hexdigest()
    ok('iso_gate_order_hash', kt_sha == EXP_ORDER_SHA, f'安卓清单顺序哈希 {kt_sha[:16]}… 期望 {EXP_ORDER_SHA[:16]}…')
    ok('iso_gate_parity', sw_sha == kt_sha and (kt_ids or []) == (sw_ids or []),
       '双端隔离清单逐项同序（1196 条完全一致）')
    sorted_sha = hashlib.sha256(','.join(sorted(kt_ids or [])).encode()).hexdigest()
    ok('iso_gate_matches_audit_hash', sorted_sha == EXP_SORTED_SHA,
       f'清单内容 = v167 复核 fig_placeholder&pool=true（集合哈希 {sorted_sha[:16]}…）')
    fmt_bad = [q for q in (kt_ids or []) if not re.match(r'^(v129|v130|v137|pool144|pool144b)-(判断|资料|数量|言语|常识|政治)-\d+$', q)]
    ok('iso_gate_qid_format', not fmt_bad, f'1196 条 qid 格式均为 前缀-模块-序号 异常 {fmt_bad[:3]}')
    mod_cnt = collections.Counter(q.split('-')[1] for q in (kt_ids or []))
    ok('iso_gate_module_counts', dict(mod_cnt) == EXP_MODULE,
       f'分模块：{dict(mod_cnt)} 期望 {EXP_MODULE}')
    ok('iso_gate_ends', (kt_ids or ['', ''])[0] == EXP_FIRST and (kt_ids or ['', ''])[-1] == EXP_LAST,
       f'首 {EXP_FIRST} 尾 {EXP_LAST}')
    audit_exact = None
    if os.path.exists(AUDIT):
        d = json.load(open(AUDIT, encoding='utf-8'))
        exp = {x['qid'] for x in d['flags']['fig_placeholder'] if x.get('pool')}
        audit_exact = (exp == set(kt_ids or []))
        ok('iso_gate_matches_audit_file', audit_exact, f'与明细 JSON 的 fig_placeholder&pool 集合完全相等：{len(exp)} 条')
    else:
        ok('iso_gate_matches_audit_file', sorted_sha == EXP_SORTED_SHA, '明细 JSON 不在本机，按基准哈希校验')
    # 隔离点措辞核对（Kotlin 两处 + Swift 一处）
    ok('kt_iso_gate_points',
       'it.qid !in ISO_FIG_GATED && (mod == null || it.module == mod)' in kt and
       kt.count('it.pool && it.qid !in ISO_FIG_GATED') >= 2,
       '安卓：抽题池 + 分类计数 + sidecar 计数均按清单过滤')
    ok('sw_iso_gate_points', '$0.pool == true && !kIsoFigGated.contains($0.qid) &&' in sw,
       'iOS：isoPoolQuestions 按清单过滤（抽题与模考混入共用）')
    del_lines = [l for l in added_lines if ('filterNot' in l or 'removeAll' in l or '.delete' in l
                                            or ('remove(' in l and 'expanded' not in l))]
    ok('iso_gate_is_list_only', not del_lines and
       'fun isIsoFigGated(qid: String): Boolean = qid in ISO_FIG_GATED' in kt and
       'func isIsoFigGated(_ qid: String) -> Bool { kIsoFigGated.contains(qid) }' in sw and
       'isoQuestionByQid(qid: String): Question? =' in kt,
       f'只加“清单+判定”，不删题：无 filterNot/delete/removeAll；isoQuestionByQid 仍可回查旧错题；可疑行={del_lines[:2]}')
    ok('iso_gate_comment_rule', '只出清单做隔离' in kt and '一道不删' in kt and '只出清单做隔离' in sw and '一道不删' in sw,
       '两端注释写明：只出清单隔离、题包一道不删、补图后移出清单即恢复')
    ok('iso_gate_no_web_edit', not any(c.startswith('kaogong-100/') for c in changed),
       '网页端与 data/bilibili-path.json 未动（数据源不变量）')

    # ---------- 2. B站：时长 / 对应课 / 看后5题 ----------
    ok('bili_dc_kt_fields', 'val mins: Int = 0, val lessonId: String = "", val subKey: String = ""' in kt,
       '安卓 BiliVideo 新增 mins / lessonId / subKey')
    ok('bili_dc_sw_fields', 'let mins: Int; let lessonId: String; let subKey: String;' in sw,
       'iOS BiliVideo 新增 mins / lessonId / subKey')
    bk = parse_bili_kt(kt)
    bs = parse_bili_sw(sw)
    ok('bili_24_both', len(bk) == 24 and len(bs) == 24 and sorted(bk) == list(range(1, 25)) and sorted(bs) == list(range(1, 25)),
       f'两端各 24 条：安卓 {len(bk)} iOS {len(bs)}')
    ok('bili_data_parity', bk == bs, '双端 24 条 (mins, lessonId, subKey) 逐条一致')
    mins_map = {n: bk[n][0] for n in bk}
    ok('bili_mins_values',
       mins_map.get(2) == 90 and mins_map.get(5) == 56 and mins_map.get(6) == 34 and mins_map.get(8) == 54 and
       mins_map.get(11) == 7 and mins_map.get(12) == 2 and mins_map.get(15) == 120 and mins_map.get(16) == 50 and mins_map.get(21) == 3,
       f'摘要/标题里写明的时长逐条落值：2→90 5→56 6→34 8→54 11→7 12→2 15→120 16→50 21→3')
    pos = [n for n, m in mins_map.items() if m > 0]
    zero = [n for n, m in mins_map.items() if m == 0]
    ok('bili_mins_unknown_honest', len(pos) == 11 and len(zero) == 13 and all(m >= 0 for m in mins_map.values()),
       f'标了时长 {len(pos)} 条、未标 {len(zero)} 条（不编时长，未标显示“时长未标”）')
    lesson_ids = {l['id'] for l in load_lessons()}
    ok('bili_lessons_valid', all(bk[n][1] in lesson_ids for n in bk) and all(len(bk[n][1]) > 0 for n in bk),
       f'24 条 lessonId 全部命中 66 课：{sorted({bk[n][1] for n in bk})}')
    fk = load_fenbi_keys()
    subs = {n: bk[n][2] for n in bk if bk[n][2]}
    ok('bili_subkeys_valid', all(s in fk for s in subs.values()) and all('/' in s for s in subs.values()),
       f'小类键 {len(subs)} 条全部命中 fenbi-categories 索引；示例 {list(subs.items())[:3]}')
    ok('bili_quiz_available', len(subs) == 21 and all(bk[n][2] == '' for n in (22, 23, 24)),
       '可看后练 21 条；申论 3 条（22/23/24）不设客观题小类')
    ok('bili_filter_sim',
       bili_filter(mins_map, 0) == list(range(1, 25)) and bili_filter(mins_map, 15) == [11, 12, 21] and
       bili_filter(mins_map, 30) == [11, 12, 21] and bili_filter(mins_map, 60) == [5, 6, 8, 11, 12, 16, 21],
       '时长筛选模拟：全部 24；15/30 分钟内→11,12,21；60 分钟内→5,6,8,11,12,16,21')
    ok('bili_ui_mins_both',
       '"约 ${v.mins} 分钟"' in kt and '"时长未标"' in kt and '"约 \\(v.mins) 分钟"' in sw and '"时长未标"' in sw,
       '列表显示：约 X 分钟 / 时长未标')
    ok('bili_ui_filter_both',
       'listOf(0 to "全部", 15 to "15分钟内", 30 to "30分钟内", 60 to "60分钟内")' in kt and
       'ForEach([0, 15, 30, 60], id: \\.self)' in sw and '分钟内"' in sw and 'timeLimit' in kt and 'timeLimit' in sw,
       '两端时长筛选：全部/15/30/60 分钟内')
    ok('bili_ui_lesson_both',
       '"对应课 ${lesson.id} · ${lesson.title}"' in kt and 'openLesson: (Lesson) -> Unit' in kt and '"去带练 ${lesson.id}"' in kt and
       'Text("对应课 \\(l.id) · \\(l.title)"' in sw and 'CoachView(lesson: l)' in sw and 'Text("去带练 \\(l.id)")' in sw,
       '两端：卡片显示“对应课 Lx · 课名”+“去带练 Lx”直达带练')
    ok('bili_ui_quiz_both',
       '"看后练5题"' in kt and '看后练5题 · ${v.subKey.substringAfter("/")}", 5, v.bv)' in kt and
       'Text("看后练5题")' in sw and 'count: 5' in sw and 'biliMode: true' in sw and 'biliMode: Boolean = false' in kt and 'var biliMode: Bool = false' in sw,
       '两端：“看后练5题”按钮，题量 5、传 B站 模式')
    ok('bili_pass_rule_both',
       'if (score >= 3) biliWatched = biliWatched + bv' in kt and 'if sc >= 3 { var w = watched; w.insert(bv)' in sw and
       'score >= 3 ? "看后练5题：对 \\(score)/\\(questions.count) · 看懂了 ✓ 已自动标「已看」"' in sw and
       'if (score >= 3) "看后练5题：对 $score/${questions.size} · 看懂了 ✓ 已自动标「已看」"' in kt and
       '5 题对 3 题才算看懂' in kt and '5 题对 3 题才算看懂' in sw,
       '5 题对 3 题才算看懂：≥3 自动标已看，<3 提示回看再练（两端同文案）')
    ok('bili_wiring_kt',
       'val biliBv: String = ""' in kt and 'store.recordBiliQuiz(current.biliBv, sc)' in kt and
       'biliMode = current.biliBv.isNotEmpty()' in kt and 'push(Screen.Quiz(k, t, n, "", bv))' in kt and
       'push(Screen.Coach(l))' in kt and 'sc.biliBv' in kt and 'a.getOrElse(5) { "" }' in kt,
       '安卓：Screen.Quiz 带 biliBv（编码/解码/完成回调/进带练路由全接通）')
    ok('bili_wiring_sw',
       '@AppStorage("native.biliQuiz")' in sw and 'onFinish: { s, _ in recordQuiz(v.bv, s) }' in sw and
       'biliMode: true' in sw and 'bili-quiz' in kt and '@AppStorage("native.biliWatched")' in sw,
       'iOS：看后5题成绩只存本机（native.biliQuiz），onFinish 写成绩并在对≥3 时标已看')
    ok('bili_manual_toggle_kept', 'store.biliWatched = watched' in kt and 'Button(isSeen ? "✓ 已看" : "标已看")' in sw,
       '手动“标已看”保留（自动标记只在练对≥3 时追加，不删既有入口）')
    ok('bili_no_timer', not re.search(r'\bTimer\b|timer\(', kt[kt.find('fun BiliPathView('):kt.find('// 申论规范词短卡')]) and
       not re.search(r'\bTimer\b|timer\(', sw[sw.find('struct BiliPathView'):sw.find('// 申论规范词短卡')]),
       'B站页新增代码无计时器/倒计时')
    ok('bili_base_kept', kt.count('BiliStage("第') == 6 and sw.count('.init(name: "模块') == 6 and
       '去B站看 ↗' in kt and '去B站看 ↗' in sw and 'cardSurface()' in kt and '.v124Card()' in sw,
       '原有 6 组结构、去B站看、防误触卡片样式保留')

    # ---------- 3. 不回归 v167 ----------
    ok('regress_v167_kept',
       all(x in kt for x in ('fun t130NextDays(', 'fun explainPickedNote(', 'fun PickedExplainNote(')) and
       all(x in sw for x in ('func t130NextDays(', 'func explainPickedNote(')),
       'v167 间隔重复/逐项讲错项函数仍在')

    passed = sum(1 for _, c, _ in results if c)
    total = len(results)
    print(f'----- 第 {rnd} 轮结果: {passed}/{total} PASS -----')
    return 0 if passed == total else 1


if __name__ == '__main__':
    sys.exit(main())
