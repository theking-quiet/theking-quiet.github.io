# -*- coding: utf-8 -*-
"""check_daan_all.py — daan 接入只读机检（--data-only 校验数据产物；--full 追加双端代码断言）"""
import sys, json, re, hashlib, subprocess, os
from pathlib import Path

BASE = Path(__file__).resolve().parent
KAO = BASE.parent.parent
sys.path.insert(0, str(BASE))
import daan_import_gate as G

RES = []
def ok(name, cond, detail=""):
    RES.append((name, bool(cond), detail))

def git(*args):
    return subprocess.run(["git", "-c", "core.quotepath=false", *args], capture_output=True,
                          text=True, encoding="utf-8", errors="replace", cwd=BASE).stdout

def main(round_no, data_only=True):
    RES.clear()
    pool_path = BASE / "kaogong-100/data/daan-candidate-pool-v1.json"
    quar_path = KAO / "daan隔离清单-v1.txt"
    meth_path = BASE / "kaogong-100/data/daan-methods-v1.json"

    # 1 产物存在与元信息
    ok("daan_pool_exists", pool_path.exists(), str(pool_path))
    if pool_path.exists():
        pool = json.loads(pool_path.read_text(encoding="utf-8"))
        qs = pool["questions"]; c = pool["counts"]
        ok("daan_pool_kind", pool.get("kind") == "daan-candidate-pool" and pool.get("version") == 1,
           pool.get("kind", ""))
        ok("daan_counts_consistent", c["source"] == c["passed"] + c["quarantined"], str(c))
        ok("daan_candidate_only", all(q.get("pool") is False and q.get("candidate") is True for q in qs)
           and "candidate-only" in pool.get("pool_policy", ""), f"{len(qs)} 题")
        # 2 qid
        qids = [q["qid"] for q in qs]
        ok("daan_qid_shape", all(q.startswith("daan-v1-") for q in qids) and len(set(qids)) == len(qids),
           f"uniq {len(set(qids))}/{len(qids)}")
        iso_qids = {q["qid"] for q in json.load(open(KAO / "_work/iso_pack_plain.json", encoding="utf-8"))["questions"]}
        ok("daan_qid_no_collision", not (set(qids) & iso_qids), f"iso qids {len(iso_qids)}")
        # 3 完整性/双盲/去重/图公式（逐题独立复验）
        corpus, n_chunk, n_iso = G.load_corpus()
        seen = set(); bad = {"complete": [], "blind": [], "dup": [], "media": []}
        for q in qs:
            if len(q["stem"]) < 10 or len(q["options"]) != 4 or any(not o or not o.strip() for o in q["options"]) \
               or len(set(q["options"])) < 4 or q["answer"] not in ("A", "B", "C", "D") or len(q["explanation"]) < 15:
                bad["complete"].append(q["qid"])
            if G.blind_answer(q["explanation"]) != q["answer"]:
                bad["blind"].append(q["qid"])
            ns = G.norm(q["stem"])
            if ns in corpus or ns in seen:
                bad["dup"].append(q["qid"])
            seen.add(ns)
            for field in [q["stem"], q["explanation"], *q["options"]]:
                if any(mk in field for mk in G.MEDIA_BAD) or field.count("$") % 2 == 1 or "??" in field:
                    bad["media"].append(q["qid"]); break
        ok("daan_gate_complete", not bad["complete"], str(bad["complete"][:4]))
        ok("daan_gate_blind", not bad["blind"], str(bad["blind"][:4]))
        ok("daan_gate_dedup", not bad["dup"], f"corpus {n_chunk}+{n_iso}；撞 {bad['dup'][:4]}")
        ok("daan_gate_media", not bad["media"], str(bad["media"][:4]))
        # 4 隔离清单
        ok("daan_quarantine_file", quar_path.exists() and
           quar_path.read_text(encoding="utf-8").count("[daan-v1-") == c["quarantined"],
           f"quarantined={c['quarantined']}")
        # 5 门禁确定性：重跑后 pool 文件字节一致
        h1 = hashlib.sha256(pool_path.read_bytes()).hexdigest()
        G.main()
        h2 = hashlib.sha256(pool_path.read_bytes()).hexdigest()
        ok("daan_gate_deterministic", h1 == h2, h1[:12] + " vs " + h2[:12])
        ok("daan_attribution_mit", "wookat/daan" in pool.get("attribution", "")
           and "MIT" in json.dumps(pool.get("source", {})), pool.get("source", {}).get("license", ""))
    # 6 方法库
    ok("daan_methods_exists", meth_path.exists(), str(meth_path))
    if meth_path.exists():
        m = json.loads(meth_path.read_text(encoding="utf-8"))
        docs = m["docs"]
        allowed = {"言语理解与表达", "判断推理", "数量关系", "资料分析", "申论", "常识判断",
                   "政治理论", "时政热点", "真题示范", "备考计划", "错题方法", "备考策略", "综合方法"}
        ok("daan_methods_meta", m.get("kind") == "daan-methods" and m.get("version") == 1
           and m["counts"]["docs"] == len(docs), f"{len(docs)} docs")
        ok("daan_methods_modules", all(d["module"] in allowed for d in docs)
           and all(d["module"] == "常识判断" for d in docs if d["id"] == "daanm-changshi-panduan"),
           "changshi-panduan 归常识判断")
        ok("daan_methods_bodies", len({d["id"] for d in docs}) == len(docs)
           and all(d["chars"] >= 1500 and d["title"].strip() and d["body"].strip() for d in docs),
           f"min_chars {min(d['chars'] for d in docs)}")
    # 7 计分池变更白名单（本次合并：manifest.json + daan-*.json 分片允许变更，其余已跟踪数据零改动）
    st = git("status", "--porcelain", "--", "kaogong-100/data")
    allow = lambda l: l.endswith("manifest.json") or "/daan-" in l or l.split()[-1].startswith("daan-")
    mod_tracked = [l for l in st.splitlines() if l.startswith((" M", "M ", "MM")) and not allow(l)]
    ok("daan_scoring_untouched", not mod_tracked, "; ".join(mod_tracked[:4]) or "only manifest+daan shards changed")
    # 8 红线词（脚本与候选池 JSON；方法正文为教学原文不扫）
    blob = (pool_path.read_text(encoding="utf-8") if pool_path.exists() else "") \
           + Path(G.__file__).read_text(encoding="utf-8")
    hits = [w for w in ("倒计时", "Timer(", "startTiming") if w in blob]
    ok("daan_red_words", not hits, str(hits))
    # 9 full 模式：双端代码断言（接入后启用）
    if not data_only:
        kt_path = BASE / "kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/NativeActivity.kt"
        sw_path = BASE / "kaogong-ios/ios/App/App/NativeApp.swift"
        kg_path = BASE / "kaogong-ios/ios/App/App/KgBookshelfLayout.swift"
        kt = kt_path.read_text(encoding="utf-8")
        sw = sw_path.read_text(encoding="utf-8")
        kg = kg_path.read_text(encoding="utf-8")
        # 9.1 精确括号配平（忽略字符串/字符字面量/注释/三引号，Swift 与 Kotlin 通用）
        def balance(text):
            i, n, depth = 0, len(text), 0
            in_str = in_chr = in_lc = in_bc = False
            while i < n:
                c = text[i]
                if c == "\n":
                    in_lc = False; in_chr = False; i += 1; continue
                if in_lc:
                    i += 1; continue
                if in_bc:
                    if text.startswith("*/", i): in_bc = False; i += 2
                    else: i += 1
                    continue
                if in_str:
                    if c == "\\": i += 2; continue
                    if c == '"': in_str = False
                    i += 1; continue
                if in_chr:
                    if c == "\\": i += 2; continue
                    if c == "'": in_chr = False
                    i += 1; continue
                if text.startswith('"""', i):  # 多行字符串
                    j = i + 3
                    while j < n and not text.startswith('"""', j):
                        j += 1
                    i = j + 3; continue
                if text.startswith("//", i): in_lc = True; i += 2; continue
                if text.startswith("/*", i): in_bc = True; i += 2; continue
                if c == '"': in_str = True; i += 1; continue
                if c == "'": in_chr = True; i += 1; continue
                if c == "{": depth += 1; i += 1; continue
                if c == "}": depth -= 1; i += 1; continue
                i += 1
            return depth
        d_sw = balance(sw); d_kt = balance(kt); d_kg = balance(kg)
        ok("code_balance_swift", d_sw == 0, f"NativeApp.swift depth={d_sw}")
        ok("code_balance_kotlin", d_kt == 0, f"NativeActivity.kt depth={d_kt}")
        ok("code_balance_island", d_kg == 0, f"KgBookshelfLayout.swift depth={d_kg}")
        # 9.2 候选池隔离与计分守卫
        ok("code_candidate_nostats", "noStats" in kt and "noStats" in sw, "")
        ok("code_nostats_guard", "if (!noStats)" in kt and "if !noStats" in sw, "")
        ok("code_candidate_entry", '"__candidate__"' in kt and '"__candidate__"' in sw, "")
        ok("code_pool_file_ref", "daan-candidate-pool-v1.json" in kt and "daan-candidate-pool-v1.json" in sw, "")
        ok("code_qid_map", 'getString("qid")' in kt and "88000000" in sw, "kt 用 qid 字符串 / iOS Int 映射")
        # 9.3 方法库读取
        ok("code_methods_reader", "daan-methods-v1.json" in kt and "daan-methods-v1.json" in sw, "")
        ok("code_methods_ui", "daanMethodsDocs()" in kt and "daanMethodsDocs()" in sw
           and "MineMethodsDetailView" in sw and "MineMethodsView" in kt, "")
        ok("code_candidate_ui", "daanCandidateQuestions()" in kt and "daanCandidateQuestions()" in sw
           and "MineCandidateDetailView" in sw and "MineCandidateView" in kt, "")
        # 9.4 我的页二级页化
        ok("code_mine_subpage_kt", "Screen.MinePage" in kt and "MineSectionView(" in kt
           and kt.count("openMinePage = { push(Screen.MinePage") >= 1, "")
        ok("code_mine_subpage_sw", "MineSettingsDetailView" in sw and "MineAboutDetailView" in sw
           and "MethodDocView" in sw, "")
        # 9.5 浮岛底栏新规格（选中绿渐变白字变宽、未选灰竖排、52 高）
        ok("code_island_green", ("Brush.horizontalGradient" in kt or "horizontalGradient" in kt)
           and ("0xFF3ECF7E" in kt or "3ECF7E" in kt), "Android 绿渐变")
        ok("code_island_green_ios", "kTabBarGreenTop" in kg and "LinearGradient" in kg
           and "0.296" in kg and "0.176" in kg and "height: 52" in kg, "iOS 浮岛胶囊")
        # 9.6 归属声明
        ok("code_attribution", "wookat/daan" in kt and "wookat/daan" in sw, "MIT 归属可见")
        # 9.7 合并分片断言（并入计分池的 daan-* 分片）
        import glob as _glob
        shard_files = sorted(_glob.glob(str(BASE / "kaogong-100/data/daan-{common,verbal,logic,math,data,graphic}-v1.json")))
        if not shard_files:  # glob 不支持 brace 时回退
            shard_files = [f for f in sorted(_glob.glob(str(BASE / "kaogong-100/data/daan-*-v1.json")))
                           if __import__("re").match(r"daan-(common|verbal|logic|math|data|graphic)-v1\.json$", Path(f).name)]
        merged = {}
        all_ids = []
        shard_ok = True
        for sf in shard_files:
            try:
                d = json.loads(Path(sf).read_text(encoding="utf-8"))
                assert isinstance(d, list) and d
                for q in d:
                    assert set(q.keys()) >= {"id", "s", "o", "a", "w"}
                    assert 89_000_000 <= q["id"] < 90_000_000, f"id 段错误 {q['id']}"
                    assert isinstance(q["a"], int) and 0 <= q["a"] <= 3
                    all_ids.append(q["id"])
                merged[Path(sf).name] = len(d)
            except Exception as e:
                shard_ok = False
                merged[Path(sf).name] = f"ERR {str(e)[:60]}"
        ok("merge_shards_parse", shard_ok and len(merged) >= 5, json.dumps(merged, ensure_ascii=False))
        ok("merge_id_unique", len(all_ids) == len(set(all_ids)), f"{len(all_ids)} ids, uniq {len(set(all_ids))}")
        # id 与现有计分池/题包 id 无撞：重扫全部现有分片
        existing_ids = set()
        for f in _glob.glob(str(BASE / "kaogong-100/data/*.json")):
            if "daan-" in f: continue
            try:
                d = json.loads(Path(f).read_text(encoding="utf-8"))
                if isinstance(d, list):
                    existing_ids |= {q["id"] for q in d if isinstance(q, dict) and isinstance(q.get("id"), int)}
            except Exception:
                pass
        ok("merge_id_no_existing_collision", not (set(all_ids) & existing_ids),
           f"existing {len(existing_ids)} ids, overlap {len(set(all_ids) & existing_ids)}")
        # manifest 一致
        man = json.loads((BASE / "kaogong-100/data/manifest.json").read_text(encoding="utf-8"))
        man_ok = True; man_detail = []
        for fname, n in merged.items():
            mod = fname.replace("daan-", "").replace("-v1.json", "")
            entry = man["modules"].get(mod, {})
            chunk = [c for c in entry.get("chunks", []) if c["file"] == fname]
            if not chunk or chunk[0]["count"] != n:
                man_ok = False; man_detail.append(f"{fname} manifest={chunk} actual={n}")
        ok("merge_manifest_sync", man_ok and "daan-" in json.dumps(man), "; ".join(man_detail[:3]) or "synced")
        # 总数对账：manifest 各模块 count = chunks 之和
        cnt_ok = all(m["count"] == sum(c["count"] for c in m["chunks"]) for m in man["modules"].values())
        ok("merge_manifest_counts", cnt_ok, "")
        # 逐题四门禁复验（合并分片题目）
        corpus2, _, _ = G.load_corpus()
        seen2 = set(); re_bad = {"G1": [], "G2": [], "G3": [], "G4": []}
        for sf in shard_files:
            d = json.loads(Path(sf).read_text(encoding="utf-8"))
            for q in d:
                ns = G.norm(q["s"])
                if ns in corpus2 or ns in seen2: re_bad["G1"].append(q["id"])
                seen2.add(ns)
                if len(q["s"]) < 10 or len(q["o"]) != 4 or any(not o.strip() for o in q["o"]) \
                   or len(set(q["o"])) < 4 or len(q["w"]) < 15: re_bad["G2"].append(q["id"])
                ba = G.blind_answer(q["w"])
                if not ba or "ABCD"[q["a"]] != ba: re_bad["G3"].append(q["id"])
                for fld in [q["s"], q["w"], *q["o"]]:
                    if any(mk in fld for mk in G.MEDIA_BAD) or fld.count("$") % 2 == 1 or "??" in fld:
                        re_bad["G4"].append(q["id"]); break
        ok("merge_regate_all", not any(re_bad.values()), json.dumps({k: v[:3] for k, v in re_bad.items()}, ensure_ascii=False))
        # 隔离清单存在
        q2 = KAO / "daan合并隔离清单-v2.txt"
        ok("merge_quarantine_file", q2.exists(), str(q2))
    n_pass = sum(1 for _, c, _ in RES if c)
    for name, c, detail in RES:
        if not c:
            print(f"[FAIL] {name} · {detail}")
    print(f"----- 第 {round_no} 轮结果: {n_pass}/{len(RES)} PASS -----")
    return 0 if n_pass == len(RES) else 1

if __name__ == "__main__":
    data_only = "--full" not in sys.argv
    rnd = "1"
    for i, a in enumerate(sys.argv):
        if a == "--round":
            rnd = sys.argv[i + 1]
    sys.exit(main(rnd, data_only))
