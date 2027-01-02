# -*- coding: utf-8 -*-
"""daan_merge.py — daan 题源清洗 + 四门禁复验 + 并入计分池独立分片

门禁（硬约束，一条不过即隔离）：
  G1 去重    norm 题干 vs 计分池全量+题包+种子+已并分片+本批互查
  G2 完整性  题干>=10字 / 四选项非空唯一 / 解析>=15字 / 答案∈ABCD / 仅单选
  G3 双盲    answer 字段 vs 解析 7 正则独立提取，均有且相等
  G4 图公式  禁图占位词 / $成对 / 无 ??

合并：
  id = 89,000,000+seq（与候选池 88 段隔离，断言不撞现有 id）
  分片 = kaogong-100/data/daan-{mod}-v1.json（独立分片，可两步回滚）
  manifest.json 登记 chunks + count 同步

用法：
  python daan_merge.py --seed      # Phase 0: 14 题种子并池
  python daan_merge.py --papers    # Phase 1: SGHCN 整卷真题并池
  python daan_merge.py --backfill ../xg_data   # 补解析源（缺解析题按题干 norm 匹配补齐）
  python daan_merge.py --both      # 全部
"""
import io, json, os, re, sys, glob, argparse

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
BASE = os.path.dirname(os.path.abspath(__file__))          # v172-tree 根
DATA = os.path.join(BASE, "kaogong-100", "data")
KAO = os.path.dirname(os.path.dirname(BASE)) if os.path.basename(BASE) == "v172-tree" else os.path.dirname(BASE)
sys.path.insert(0, BASE)
import daan_import_gate as G

ID_BASE = 89_000_000
MOD_MAP = {
    "常识判断": "common", "常识": "common", "政治常识": "common", "法律常识": "common", "政治理论": "common",
    "言语理解与表达": "verbal", "言语理解": "verbal", "言语": "verbal",
    "片段阅读": "verbal", "逻辑填空": "verbal", "语句表达": "verbal", "病句": "verbal",
    "判断推理": "logic", "类比推理": "logic", "定义判断": "logic", "逻辑判断": "logic", "演绎推理": "logic", "事件排序": "logic",
    "数量关系": "math", "数学运算": "math", "数字推理": "math",
    "资料分析": "data",
    "图形推理": "graphic",
}
RESERVED_IDS = set(range(88_000_000, 88_100_000))  # 候选池 iOS 映射段

def norm_txt(s):
    return re.sub(r"[^0-9a-z\u4e00-\u9fff]", "", (s or "").lower())

def blind(s):
    return G.blind_answer(s or "")

def g4_bad(*fields):
    for f in fields:
        f = f or ""
        if any(mk in f for mk in G.MEDIA_BAD): return True
        if f.count("$") % 2 == 1: return True
        if "??" in f: return True
    return False

def g2_bad(stem, options, expl, ans, qtype="单选题"):
    if qtype and "单选" not in qtype: return True
    if len((stem or "").strip()) < 10: return True
    if len(options) != 4: return True
    if any(not (o or "").strip() for o in options): return True
    if len(set(options)) < 4: return True
    if len((expl or "").strip()) < 15: return True
    if ans not in ("A", "B", "C", "D"): return True
    return False

class Merger:
    def __init__(self):
        self.corpus = set()
        self.used_ids = set(RESERVED_IDS)
        self.id_seq = 0
        self.shards = {}     # mod -> list of dict
        self.quarantine = [] # (reason, title)
        self.stats = {}
        self.bf = None          # 补解析源映射 norm->{'expl','ans','n'}
        self.bf_used = 0        # 实际补上解析的题数
        self.bf_conflict = 0    # 补源答案与源答案冲突（不补）
        self.bf_nostem = 0      # 补源无此题
        self._load_corpus()

    def _load_corpus(self):
        # 计分池全部现有分片 + 题包（复用 gate 的语料）+ daan 种子
        for f in glob.glob(os.path.join(DATA, "*.json")):
            b = os.path.basename(f)
            if b.startswith("daan-") or b == "manifest.json": continue
            try:
                d = json.loads(io.open(f, encoding="utf-8").read())
            except Exception:
                continue
            if isinstance(d, list):
                for q in d:
                    if isinstance(q, dict) and q.get("s"):
                        self.corpus.add(norm_txt(q["s"]))
                        if isinstance(q.get("id"), int): self.used_ids.add(q["id"])
        chunk_corpus, n_chunk, n_iso = G.load_corpus()
        self.corpus |= set(chunk_corpus)
        print(f"[corpus] 现有题干 {len(self.corpus)} 条, id 池 {len(self.used_ids)} 个")

    def gate_and_merge(self, items, source_tag):
        """items: list of dict(stem, options(list), ansLetter, expl, module, submodule, year, title)"""
        s = self.stats.setdefault(source_tag, {"total": 0, "pass": 0,
            "G1": 0, "G2": 0, "G3": 0, "G4": 0})
        for it in items:
            s["total"] += 1
            ns = norm_txt(it["stem"])
            if not ns or ns in self.corpus:
                s["G1"] += 1; self.quarantine.append(("G1去重", it["title"])); continue
            if g2_bad(it["stem"], it["options"], it["expl"], it["ans"], it.get("qtype", "单选题")):
                s["G2"] += 1; self.quarantine.append(("G2完整", it["title"])); continue
            ba = blind(it["expl"])
            if not ba or ba != it["ans"]:
                s["G3"] += 1; self.quarantine.append((f"G3双盲(解析判{ba or '?'} vs 答案{it['ans']})", it["title"])); continue
            if g4_bad(it["stem"], it["expl"], *it["options"]):
                s["G4"] += 1; self.quarantine.append(("G4图公式", it["title"])); continue
            mod = MOD_MAP.get(it["module"], "")
            if not mod:
                s["G2"] += 1; self.quarantine.append(("模块未映射:" + it["module"], it["title"])); continue
            # 合格 → 分配 id
            while True:
                cand = ID_BASE + self.id_seq; self.id_seq += 1
                if cand not in self.used_ids: break
            self.used_ids.add(cand)
            self.corpus.add(ns)
            self.shards.setdefault(mod, []).append({
                "id": cand, "s": it["stem"].strip(), "o": [o.strip() for o in it["options"]],
                "a": "ABCD".index(it["ans"]), "w": (it["expl"] or "").strip(),
                "sub": it.get("submodule", ""), "year": it.get("year", ""), "src": source_tag,
            })
            s["pass"] += 1

    def load_seed(self):
        pool = json.loads(io.open(os.path.join(DATA, "daan-candidate-pool-v1.json"), encoding="utf-8").read())
        items = []
        for q in pool["questions"]:
            items.append({"stem": q["stem"], "options": q["options"], "ans": q["answer"],
                          "expl": q["explanation"], "module": q["module"],
                          "submodule": q.get("submodule", ""), "year": q.get("year", ""),
                          "qtype": "单选题", "title": q["qid"] + " " + q["stem"][:24]})
        return items

    def load_backfill(self, xg_dir):
        """载入补解析源（公开题库 JSON，兼容中文/英文两套字段名）：
        仅收解析>=15字且单选的题，norm 题干 -> {expl, ans}。同题干多条时答案取多数一致值，冲突记录。"""
        self.bf = {}
        n_files = 0
        for fp in sorted(glob.glob(os.path.join(xg_dir, "**", "*.json"), recursive=True)):
            try:
                d = json.loads(io.open(fp, encoding="utf-8").read())
            except Exception:
                continue
            qs = d if isinstance(d, list) else (d.get("questions") or d.get("data") or [])
            if isinstance(qs, dict):
                qs = list(qs.values())
            n_files += 1
            for q in qs:
                if not isinstance(q, dict):
                    continue
                expl = str(q.get("解析") or q.get("explanation") or q.get("analysis") or q.get("e") or "").strip()
                if len(expl) < 15:
                    continue
                stem = str(q.get("题目") or q.get("stem") or q.get("s") or "")
                ns = norm_txt(stem)
                if len(ns) < 10:
                    continue
                ans = str(q.get("答案") or q.get("answer") or q.get("a") or "").strip().upper()
                if ans not in ("A", "B", "C", "D"):   # 仅收单选
                    continue
                rec = self.bf.get(ns)
                if rec is None:
                    self.bf[ns] = {"expl": expl, "ans": ans, "n": 1, "bad": 0}
                else:
                    rec["n"] += 1
                    if ans and rec["ans"] and ans != rec["ans"]:
                        rec["bad"] += 1   # 补源内部同题干答案冲突，标记不可信
                    elif ans and not rec["ans"]:
                        rec["ans"] = ans
        print(f"[backfill] 补源 {n_files} 文件, 可用带解析单选题干 {len(self.bf)} 条", flush=True)

    def maybe_backfill(self, stem, expl, ans):
        """缺解析 或 解析盲提取失败（G3 将不过）时查补源；补源答案与源答案严格一致才替换。
        返回 (expl, backfilled)"""
        need = len((expl or "").strip()) < 15 or blind(expl) != ans
        if not need or self.bf is None:
            return expl, False
        rec = self.bf.get(norm_txt(stem))
        if rec is None:
            self.bf_nostem += 1
            return expl, False
        if rec.get("bad") or rec["ans"] != ans:   # 补源冲突或答案不一致 → 不补
            self.bf_conflict += 1
            return expl, False
        self.bf_used += 1
        return rec["expl"], True

    def load_papers(self):
        items = []
        for key, src in (("gk", "SGHCN国考"), ("sk", "SGHCN省考")):
            d = os.path.join(KAO, "_work", "sgh_papers", key)
            files = sorted(glob.glob(os.path.join(d, "*.json")))
            for fp in files:
                fname = os.path.basename(fp)
                m = re.search(r"(20\d{2})", fname)
                year = m.group(1) if m else ""
                try:
                    paper = json.loads(io.open(fp, encoding="utf-8").read())
                except Exception as e:
                    self.quarantine.append(("解析失败:" + fname, str(e)[:60])); continue
                for q in (paper if isinstance(paper, list) else paper.get("questions", [])):
                    opts = q.get("选项") or {}
                    if isinstance(opts, dict):
                        options = [str(opts.get(k, "")) for k in "ABCD"]
                    elif isinstance(opts, list):
                        options = [str(x) for x in opts][:4]
                    else:
                        options = []
                    part = (q.get("部分") or q.get("模块") or "").strip()
                    stem = str(q.get("题目") or "")
                    ans = str(q.get("答案") or "").strip().upper()[:1]
                    expl = str(q.get("解析") or "")
                    expl, _bf = self.maybe_backfill(stem, expl, ans)
                    items.append({
                        "stem": stem,
                        "options": options,
                        "ans": ans,
                        "expl": expl,
                        "module": part,
                        "submodule": (q.get("题型") or "").strip(),
                        "year": year,
                        "qtype": (q.get("题型") or "单选题").strip(),
                        "title": f"[{src}·{year}] {fname[:16]} 题{q.get('题号','?')} {stem[:24]}{' (补解析)' if _bf else ''}",
                    })
        return items

    def write_shards_and_manifest(self):
        written = {}
        for mod, qs in sorted(self.shards.items()):
            if not qs: continue
            shard = os.path.join(DATA, f"daan-{mod}-v1.json")
            io.open(shard, "w", encoding="utf-8").write(json.dumps(qs, ensure_ascii=False))
            written[f"daan-{mod}-v1.json"] = len(qs)
        # manifest 更新
        mp = os.path.join(DATA, "manifest.json")
        man = json.loads(io.open(mp, encoding="utf-8").read())
        for mod, qs in self.shards.items():
            if not qs: continue
            entry = man["modules"].setdefault(mod, {"count": 0, "chunks": []})
            fname = f"daan-{mod}-v1.json"
            entry["chunks"] = [c for c in entry["chunks"] if c["file"] != fname]
            entry["chunks"].append({"file": fname, "count": len(qs)})
            entry["count"] = sum(c["count"] for c in entry["chunks"])
        io.open(mp, "w", encoding="utf-8").write(json.dumps(man, ensure_ascii=False))
        return written

    def report(self):
        rep = {"stats": self.stats, "shards": {k: len(v) for k, v in self.shards.items()},
               "quarantine_count": len(self.quarantine),
               "backfill": {"used": self.bf_used, "conflict": self.bf_conflict,
                            "nostem": self.bf_nostem,
                            "source_entries": len(self.bf) if self.bf else 0}}
        # 隔离清单
        qpath = os.path.join(KAO, "daan合并隔离清单-v3.txt")
        with io.open(qpath, "w", encoding="utf-8") as f:
            f.write(f"daan 合并隔离清单 v3  共 {len(self.quarantine)} 条\n")
            f.write("=" * 60 + "\n")
            for reason, title in self.quarantine:
                f.write(f"[{reason}] {title}\n")
        io.open(os.path.join(KAO, "_work", "merge_ledger.json"), "w", encoding="utf-8").write(
            json.dumps(rep, ensure_ascii=False, indent=1))
        return rep

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", action="store_true")
    ap.add_argument("--papers", action="store_true")
    ap.add_argument("--backfill", metavar="DIR", help="补解析源目录（公开题库模块 JSON）")
    args = ap.parse_args()
    if not (args.seed or args.papers):
        args.seed = args.papers = True
    m = Merger()
    if args.backfill:
        m.load_backfill(args.backfill)
    if args.seed:
        m.gate_and_merge(m.load_seed(), "daan种子")
    if args.papers:
        m.gate_and_merge(m.load_papers(), "SGHCN真题")
    written = m.write_shards_and_manifest()
    rep = m.report()
    print(json.dumps(rep, ensure_ascii=False, indent=1))
    print("分片写入:", written)
    return 0

if __name__ == "__main__":
    sys.exit(main())
