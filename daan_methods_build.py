# -*- coding: utf-8 -*-
"""
daan_methods_build.py — 把 wookat/daan (MIT) 的 knowledge/references 教学参考
转成 App 可拉取的离线方法库 JSON（只读内容，不改题库/计分池）。
输出：kaogong-100/data/daan-methods-v1.json
"""
import json, re, sys
from pathlib import Path

BASE = Path(__file__).resolve().parent
KAO = BASE.parent.parent
REF = KAO / "_work/daan/references"
OUT = BASE / "kaogong-100/data/daan-methods-v1.json"

MOD = [("yanyu", "言语理解与表达"), ("changshi", "常识判断"), ("panduan", "判断推理"), ("shuliang", "数量关系"),
       ("ziliao", "资料分析"), ("shenlun", "申论"), ("changshi", "常识判断"),
       ("shizheng", "时政热点"), ("zhenti", "真题示范"), ("beikao", "备考计划"),
       ("cuoti", "错题方法"), ("strategy", "备考策略"), ("kaogong-skill", "综合方法")]

def module_of(name: str) -> str:
    for key, mod in MOD:
        if name.startswith(key) or key in name:
            return mod
    return "综合方法"

def title_of(text: str, fallback: str) -> str:
    m = re.search(r"^#\s+(.+)$", text, re.M)
    if m: return m.group(1).strip()
    m = re.search(r"^(.{4,30})$", text.strip().splitlines()[0] if text.strip() else "")
    return m.group(1).strip() if m else fallback

def main():
    files = sorted(REF.glob("*.md"))
    docs = []
    for p in files:
        raw = p.read_text(encoding="utf-8-sig")
        body = raw.replace("\r\n", "\n").strip()
        docs.append({"id": "daanm-" + p.stem.lower(), "module": module_of(p.stem),
                     "title": title_of(body, p.stem), "file": p.name,
                     "chars": len(body), "body": body})
    out = {"kind": "daan-methods", "version": 1,
           "source": {"repo": "wookat/daan", "license": "MIT", "dir": "knowledge/references"},
           "attribution": "教学方法参考来自 wookat/daan (MIT)；离线只读，不影响题库与计分池",
           "counts": {"docs": len(docs), "chars": sum(d["chars"] for d in docs)},
           "docs": docs}
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8")
    print("docs:", len(docs), "chars:", out["counts"]["chars"], "->", OUT)
    for d in docs:
        print(f"  {d['id']}  {d['module']}  {d['title'][:24]}  ({d['chars']})")
    return 0

if __name__ == "__main__":
    sys.exit(main())
