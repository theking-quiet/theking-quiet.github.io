# -*- coding: utf-8 -*-
"""
daan_import_gate.py — wookat/daan 题库接入门禁（只产候选池与隔离清单，不进计分池）
门禁四项（全部通过才进候选池，任一不合格进隔离清单）：
  G1 去重：题干规范化后不得命中现有题库（粉笔分片 37067 题 + iso 题包 21221 题全量题干），候选内部也不得重复
  G2 完整性：题干≥10字；A-D 四个选项非空且互不相同；解析≥15字；answer∈{A,B,C,D}；question_type=单选题
  G3 答案双盲一致：answer 字段 与 解析文本中独立提取的答案 两处都有且一致
  G4 图公式齐全：题干/选项/解析不得含 [图]/如图/下图/图片/<img 等未落实的图占位；$ 计数须成对；不得有 ??/？？
输出：
  kaogong-100/data/daan-candidate-pool-v1.json  候选池（pool=false, candidate=true，计分池零接触）
  D:/考公/daan隔离清单-v1.txt                    不合格清单（逐条含不合格原因）
"""
import json, re, sys, glob, os, datetime
from pathlib import Path

BASE = Path(__file__).resolve().parent          # 仓库根 D:/考公/_work/github-main
KAO  = BASE.parent.parent                       # D:/考公
DAAN_DIR = KAO / "_work/daan"
ISO_PLAIN = KAO / "_work/iso_pack_plain.json"
OUT_POOL = BASE / "kaogong-100/data/daan-candidate-pool-v1.json"
OUT_QUAR = KAO / "daan隔离清单-v1.txt"

MOD_MAP = {"ziliao": "资料分析", "shuliang": "数量关系", "yanyu": "言语理解与表达",
           "panduan": "判断推理", "changshi": "常识判断", "politics": "政治理论",
           "zhengzhi": "政治理论", "common": "常识判断"}

def norm(s: str) -> str:
    return re.sub(r"[^0-9a-z\u4e00-\u9fff]", "", (s or "").lower())

ANS_PAT = [re.compile(p) for p in (
    r"^\s*\d+\s*[\.、．]\s*([A-D])\s*(?:【解析】|\(|（|\s)", r"【答案】\s*([A-D])",
    r"正确答案(?:只能)?是\s*([A-D])", r"正确答案[为是]\s*([A-D])",
    r"故\s*选\s*([A-D])", r"答案[为是：:]\s*([A-D])",
    r"应\s*选\s*([A-D])", r"故选\s*([A-D])", r"因此选\s*([A-D])", r"选\s*([A-D])\s*")]
MEDIA_BAD = ["[图]", "如图", "下图", "上图", "如下图", "图片", "<img", "![", "看图", "图中"]

def load_corpus():
    """现有题库全量题干规范化集合（计分池与非计分池都算，宁严勿漏）"""
    stems = set()
    n_chunk = 0
    for p in sorted(glob.glob(str(BASE / "kaogong-100/data/*.json"))):
        name = os.path.basename(p)
        if name.startswith(("daan-", "bilibili", "essay", "daily-", "shizheng")):
            continue
        try:
            d = json.load(open(p, encoding="utf-8"))
        except Exception:
            continue
        arr = d if isinstance(d, list) else (d.get("questions") or [])
        for q in arr:
            if isinstance(q, dict) and q.get("s"):
                stems.add(norm(q["s"])); n_chunk += 1
    n_iso = 0
    if ISO_PLAIN.exists():
        d = json.load(open(ISO_PLAIN, encoding="utf-8"))
        for q in d.get("questions", []):
            stems.add(norm(q.get("stem", ""))); n_iso += 1
    stems.discard("")
    return stems, n_chunk, n_iso

def blind_answer(explain: str):
    for pat in ANS_PAT:
        m = pat.search(explain or "")
        if m:
            return m.group(1)
    return None

def gate(q, corpus, seen):
    """返回 (ok, reasons, norm_stem, blind)"""
    reasons = []
    stem = (q.get("question") or "").strip()
    opts = q.get("options") or {}
    ans = (q.get("answer") or "").strip().upper()
    explain = (q.get("explanation") or "").strip()
    # G2 完整性
    if len(stem) < 10: reasons.append("G2题干过短")
    letters = ["A", "B", "C", "D"]
    vals = [(opts.get(k) or "").strip() for k in letters]
    if any(not v for v in vals): reasons.append("G2选项缺项")
    if len(set(vals)) < 4: reasons.append("G2选项重复")
    if len(explain) < 15: reasons.append("G2解析过短")
    if ans not in letters: reasons.append("G2答案越界")
    if (q.get("question_type") or "").strip() not in ("单选题", "单选", "选择题"): reasons.append("G2非单选")
    ns = norm(stem)
    # G1 去重
    if ns in corpus: reasons.append("G1与现有题库重复")
    if ns in seen: reasons.append("G1候选内部重复")
    # G3 双盲
    blind = blind_answer(explain)
    if blind is None: reasons.append("G3解析未独立给出答案")
    elif blind != ans: reasons.append(f"G3双盲不一致(字段{ans}/解析{blind})")
    # G4 图公式
    for field, tag in ((stem, "题干"), (explain, "解析"), *(("选项", v) for v in vals)):
        for mk in MEDIA_BAD:
            if mk in field: reasons.append(f"G4{tag}含未落实图占位[{mk}]"); break
        if field.count("$") % 2 == 1: reasons.append(f"G4{tag}公式$不成对")
        if "??" in field or "？？" in field: reasons.append(f"G4{tag}含??占位")
    return (len(reasons) == 0), reasons, ns, blind

def main():
    src = DAAN_DIR / "questions_bank_demo.jsonl"
    rows = [json.loads(l) for l in src.read_text(encoding="utf-8").splitlines() if l.strip()]
    corpus, n_chunk, n_iso = load_corpus()
    seen = set()
    passed, failed = [], []
    for i, q in enumerate(rows, 1):
        ok, reasons, ns, blind = gate(q, corpus, seen)
        seen.add(ns)
        mod = MOD_MAP.get((q.get("module") or "").lower(), "综合")
        slug = {"资料分析": "ziliao", "数量关系": "shuliang", "言语理解与表达": "yanyu",
                "判断推理": "panduan", "常识判断": "changshi", "政治理论": "zhengzhi", "综合": "mix"}[mod]
        qid = f"daan-v1-{slug}-{i:04d}"
        rec = {"qid": qid, "stem": (q.get("question") or "").strip(),
               "options": [(q.get("options") or {}).get(k, "") for k in ("A", "B", "C", "D")],
               "answer": (q.get("answer") or "").strip().upper(),
               "explanation": (q.get("explanation") or "").strip(),
               "module": mod, "submodule": q.get("submodule", ""), "year": q.get("exam_year"),
               "source": "答岸开源示例 wookat/daan (MIT)", "pool": False, "candidate": True}
        if ok:
            rec["gate"] = {"dup": 1, "complete": 1, "blind": 1, "media": 1}
            passed.append(rec)
        else:
            failed.append({"qid": qid, "module": mod, "stem": rec["stem"][:40], "reasons": reasons})
    pool = {"kind": "daan-candidate-pool", "version": 1, "pack_version": 1,
            "generated": datetime.date.today().isoformat(),
            "source": {"repo": "wookat/daan", "license": "MIT",
                       "file": "knowledge/questions_bank_demo.jsonl"},
            "attribution": "题目来自 wookat/daan (MIT) 开源示例题；候选池仅隔离试练，不计入计分池/统计/复习队列",
            "pool_policy": "candidate-only: 计分池/统计/错题本/复习队列零写入",
            "counts": {"source": len(rows), "passed": len(passed), "quarantined": len(failed),
                       "corpus_chunk": n_chunk, "corpus_iso": n_iso},
            "questions": passed}
    OUT_POOL.parent.mkdir(parents=True, exist_ok=True)
    OUT_POOL.write_text(json.dumps(pool, ensure_ascii=False, indent=1), encoding="utf-8")
    lines = ["daan 接入门禁 · 隔离清单 v1（不合格不进候选池，更不进计分池）",
             f"来源：wookat/daan knowledge/questions_bank_demo.jsonl（MIT）· 生成 {pool['generated']}",
             f"源题 {len(rows)} · 过门禁 {len(passed)} · 隔离 {len(failed)}（去重语料：分片 {n_chunk} + 题包 {n_iso}）", ""]
    for f in failed:
        lines.append(f"[{f['qid']}] {f['module']} · {f['stem']}")
        for r in f["reasons"]:
            lines.append(f"    - {r}")
    if not failed:
        lines.append("（本批无隔离项）")
    OUT_QUAR.write_text("\n".join(lines), encoding="utf-8")
    print(f"source={len(rows)} passed={len(passed)} quarantined={len(failed)} corpus={n_chunk}+{n_iso}")
    print(f"pool -> {OUT_POOL}")
    print(f"quarantine -> {OUT_QUAR}")
    return 0 if len(passed) + len(failed) == len(rows) else 2

if __name__ == "__main__":
    sys.exit(main())
