# -*- coding: utf-8 -*-
"""v167 选项位置/长度偏差校验（只读题库，不改题、不改答案、不改计分池、不写 data 目录）
用法:
  python check_v167_option_bias.py            # 打印摘要 + 写 option_bias_v167.json，永远 exit 0（仅当读取失败 exit 2）
  python check_v167_option_bias.py --strict   # 出现偏差告警时 exit 1
  python check_v167_option_bias.py --baseline option_bias_v167.json  # 与旧快照对比漂移
口径:
  计分池 = 主库分片题号不在隔离名单(GATED_SET|BADQ83|BADQ129|DISPUTED_GRAPHIC)内的题；
  排除锁定项题(选项含 以上/以下都、都不对、都正确 等，答案位置被语义锁死，不参与位置偏差)；
  纯图选项长度记 0，不参与长度偏差。
"""
import json, glob, os, re, sys, math, collections, tempfile

_here = os.path.dirname(os.path.abspath(__file__))
ROOT = _here if os.path.isdir(os.path.join(_here, 'kaogong-100')) else r'D:/考公/_work/github-main'
DATA = os.path.join(ROOT, 'kaogong-100', 'data')
KT = os.path.join(ROOT, 'kaogong-ios', 'android', 'app', 'src', 'main', 'java', 'com', 'kaogong', 'app', 'ai', 'NativeActivity.kt')
OUT = os.environ.get('KAOGONG_BIAS_OUT') or os.path.join(tempfile.gettempdir(), 'kaogong_option_bias_v167.json')  # 输出放临时目录，不污染仓库与题库

TAG_RE = re.compile(r'<[^>]+>')
WS_RE = re.compile(r'\s+')
IMG_RE = re.compile(r'<img[^>]*>', re.I)
LOCK_WORDS = ('以上都', '以下都', '上述都', '以上皆', '以下皆', '都不对', '都正确', '以上皆非', '均正确', '均不对')

# 单边阈值（告警线，不直接判题库有错，只提示出题/清洗偏差）
POS_SPREAD_MIN, POS_SPREAD_MAX = 0.20, 0.30   # 任意位置占比落在 [20%,30%] 外告警
CHI2_P_MIN = 0.001                            # 整体位置卡方 p < 0.001 告警
LONGEST_MAX = 0.40                            # 正确项恰为唯一最长的比例 > 40% 告警（随机约 25%）
SHORTEST_MAX = 0.40                           # 正确项恰为唯一最短的比例 > 40% 告警（随机约 25%）
MOD_MIN_N = 500                               # 单模块至少 500 题才做模块内偏差告警


def plain(s):
    return WS_RE.sub(' ', TAG_RE.sub(' ', s)).strip() if isinstance(s, str) else ''


def opt_len(o):
    if not isinstance(o, str) or IMG_RE.search(o):
        return None  # 图片/异常选项不参与长度比较
    return len(WS_RE.sub('', TAG_RE.sub('', o)))


def chi2_p_value(x, df):
    """卡方分布右尾 p 值（本脚本只用 df=3：Q(3/2, x/2) 闭式）"""
    if x <= 0:
        return 1.0
    if df == 3:
        z = x / 2.0
        return min(1.0, max(0.0, math.erfc(math.sqrt(z)) + math.sqrt(2.0 * x / math.pi) * math.exp(-z)))
    if df == 1:
        return min(1.0, max(0.0, math.erfc(math.sqrt(x / 2.0))))
    if df == 2:
        return math.exp(-x / 2.0)
    # 一般偶数 dfs 近似（不用于本脚本）
    z = x / 2.0; k = df // 2; s = 1.0; term = 1.0
    for i in range(1, k):
        term *= z / i; s += term
    return min(1.0, math.exp(-z) * s)


def get_set(src, name):
    m = re.search(r'val ' + name + r'(?::[^=]+)?\s*=\s*setOf\(([^)]*)\)', src)
    return set(int(x) for x in re.findall(r'\d+', m.group(1))) if m else set()


def load_pool():
    src = open(KT, encoding='utf-8').read()
    iso = (get_set(src, 'GATED_SET') | get_set(src, 'BADQ83') |
           get_set(src, 'BADQ129') | get_set(src, 'DISPUTED_GRAPHIC'))
    files = sorted(f for f in glob.glob(os.path.join(DATA, '*.json'))
                   if os.path.basename(f).startswith(('common-', 'data-', 'graphic-', 'logic-', 'math-', 'verbal-')))
    out = []
    for f in files:
        base = os.path.basename(f)
        for q in json.load(open(f, encoding='utf-8')):
            q['_file'] = base
            q['_mod'] = base.split('-')[0]
            if q.get('id') in iso:
                continue
            out.append(q)
    return out, iso, len(files)


def analyze(questions):
    pos = collections.Counter()
    mod_pos = collections.defaultdict(collections.Counter)
    total = 0
    locked = 0
    longest_n = longest_hit = shortest_n = shortest_hit = 0
    len_correct = 0
    len_distract = 0
    n_distract = 0
    rank_dist = collections.Counter()  # 0=最短 ... 3=最长（按长度名次）
    skipped_img = 0
    bad_idx = 0
    len_n = 0
    worst_files = collections.defaultdict(lambda: {'n': 0, 'longest_hit': 0, 'pos': collections.Counter()})

    for q in questions:
        opts = q.get('o'); a = q.get('a')
        if not isinstance(opts, list) or len(opts) < 2 or not isinstance(a, int):
            continue
        if a < 0 or a >= len(opts):
            bad_idx += 1
            continue
        if any(isinstance(o, str) and any(w in o for w in LOCK_WORDS) for o in opts):
            locked += 1
            continue
        if a > 3:
            continue  # 位置偏差只看 A-D 四选一
        total += 1
        pos['ABCD'[a]] += 1
        mod_pos[q['_mod']]['ABCD'[a]] += 1
        wf = worst_files[q['_file']]
        wf['n'] += 1
        wf['pos']['ABCD'[a]] += 1
        lens = [opt_len(o) for o in opts]
        if any(x is None for x in lens):
            skipped_img += 1
            continue  # 含图题保留在位置统计里，只退出长度统计
        len_n += 1
        mx = max(lens); mn = min(lens)
        if lens.count(mx) == 1:
            longest_n += 1
            if lens[a] == mx:
                longest_hit += 1
                wf['longest_hit'] += 1
        if lens.count(mn) == 1:
            shortest_n += 1
            if lens[a] == mn:
                shortest_hit += 1
        len_correct += lens[a]
        for i, L in enumerate(lens):
            if i != a:
                len_distract += L
                n_distract += 1
        # 名次（同长取平均名次，0=最短）
        rank = sum(1 for x in lens if x < lens[a]) + 0.5 * (sum(1 for x in lens if x == lens[a]) - 1)
        rank_dist[round(rank, 1)] += 1

    exp = total / 4.0 if total else 0
    chi2 = sum((pos[c] - exp) ** 2 / exp for c in 'ABCD') if exp else 0.0
    p = chi2_p_value(chi2, 3) if total else 1.0
    res = {
        'total_scored_bias_eligible': total,
        'excluded_locked': locked,
        'excluded_img_len': skipped_img,
        'length_sample_n': len_n,
        'skipped_bad_index': bad_idx,
        'position_counts': {c: pos[c] for c in 'ABCD'},
        'position_share': {c: round(pos[c] / total, 4) if total else 0 for c in 'ABCD'},
        'chi2': round(chi2, 2),
        'chi2_df': 3,
        'p_value': float(f'{p:.3e}'),
        'unique_longest_n': longest_n,
        'unique_longest_correct': longest_hit,
        'unique_longest_correct_rate': round(longest_hit / len_n, 4) if len_n else 0,
        'unique_shortest_n': shortest_n,
        'unique_shortest_correct': shortest_hit,
        'unique_shortest_correct_rate': round(shortest_hit / len_n, 4) if len_n else 0,
        'correct_len_mean': round(len_correct / len_n, 2) if len_n else 0,
        'distractor_len_mean': round(len_distract / n_distract, 2) if n_distract else 0,
        'correct_minus_distractor_len': round(len_correct / len_n - len_distract / n_distract, 2) if len_n and n_distract else 0,
        'rank_dist': {str(k): v for k, v in sorted(rank_dist.items())},
        'modules': {},
        'files': {},
    }
    for mod, c in sorted(mod_pos.items()):
        n = sum(c.values())
        mp = {k: c[k] / n for k in 'ABCD'}
        e = n / 4.0
        mc2 = sum((c[k] - e) ** 2 / e for k in 'ABCD')
        res['modules'][mod] = {
            'n': n,
            'position_share': {k: round(mp[k], 4) for k in 'ABCD'},
            'chi2': round(mc2, 2),
            'p_value': float(f'{chi2_p_value(mc2, 3):.3e}'),
        }
    for f, wf in sorted(worst_files.items()):
        if wf['n'] < 100:
            continue
        shares = {k: round(wf['pos'][k] / wf['n'], 4) for k in 'ABCD'}
        res['files'][f] = {
            'n': wf['n'],
            'position_share': shares,
            'longest_correct_rate': round(wf['longest_hit'] / wf['n'], 4),
        }
    warnings = []
    if total:
        for c, sh in res['position_share'].items():
            if sh < POS_SPREAD_MIN or sh > POS_SPREAD_MAX:
                warnings.append(f'选项{c}占比 {sh:.1%} 超出 [{POS_SPREAD_MIN:.0%},{POS_SPREAD_MAX:.0%}]')
        if p < CHI2_P_MIN:
            warnings.append(f'整体位置卡方 chi2={chi2:.1f} p={p:.1e} < {CHI2_P_MIN}（正确项位置不均匀）')
        if res['unique_longest_correct_rate'] > LONGEST_MAX:
            warnings.append(f'正确项恰为唯一最长 {res["unique_longest_correct_rate"]:.1%} > {LONGEST_MAX:.0%}')
        if res['unique_shortest_correct_rate'] > SHORTEST_MAX:
            warnings.append(f'正确项恰为唯一最短 {res["unique_shortest_correct_rate"]:.1%} > {SHORTEST_MAX:.0%}')
        for mod, m in res['modules'].items():
            if m['n'] < MOD_MIN_N:
                continue
            for c, sh in m['position_share'].items():
                if sh < 0.18 or sh > 0.32:
                    warnings.append(f'模块 {mod} 选项{c}占比 {sh:.1%} 超出 [18%,32%]（n={m["n"]}）')
    res['warnings'] = warnings
    return res


def drifts(old, new):
    out = []
    for k in ('position_share',):
        for c in 'ABCD':
            a = old.get(k, {}).get(c, 0); b = new.get(k, {}).get(c, 0)
            if abs(a - b) > 0.02:
                out.append(f'{k}.{c} 漂移 {a:.3f} -> {b:.3f}')
    for k in ('unique_longest_correct_rate', 'unique_shortest_correct_rate'):
        a = old.get(k, 0); b = new.get(k, 0)
        if abs(a - b) > 0.03:
            out.append(f'{k} 漂移 {a:.3f} -> {b:.3f}')
    if old.get('total_scored_bias_eligible') != new.get('total_scored_bias_eligible'):
        out.append(f'样本量变化 {old.get("total_scored_bias_eligible")} -> {new.get("total_scored_bias_eligible")}')
    return out


def main():
    strict = '--strict' in sys.argv
    base_path = None
    if '--baseline' in sys.argv:
        i = sys.argv.index('--baseline')
        if i + 1 < len(sys.argv):
            base_path = sys.argv[i + 1]
    try:
        qs, iso, nfiles = load_pool()
    except Exception as e:
        print('FAIL 读取题库失败:', repr(e))
        return 2
    res = analyze(qs)
    res['_meta'] = {'shards': nfiles, 'isolated_ids': len(iso), 'read_only': True}
    old = None
    if base_path and os.path.exists(base_path):
        try:
            old = json.load(open(base_path, encoding='utf-8'))
        except Exception:
            old = None
    if old is not None and old.get('total_scored_bias_eligible'):
        res['_drift'] = drifts(old, res)
    json.dump(res, open(OUT, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    print('== v167 选项位置/长度偏差校验（只读计分池）==')
    print(f'样本: {res["total_scored_bias_eligible"]} 道（排除锁定项 {res["excluded_locked"]} / 含图选项 {res["excluded_img_len"]} / 越界 {res["skipped_bad_index"]}）')
    print('位置分布:', '  '.join(f'{c}={res["position_share"][c]:.1%}({res["position_counts"][c]})' for c in 'ABCD'))
    print(f'卡方: chi2={res["chi2"]} df={res["chi2_df"]} p={res["p_value"]:.3g}')
    print(f'正确项唯一最长: {res["unique_longest_correct_rate"]:.1%}（{res["unique_longest_correct"]}/{res["length_sample_n"]}；唯一最长题中占 {res["unique_longest_correct"]}/{res["unique_longest_n"]}，随机基线≈25%）')
    print(f'正确项唯一最短: {res["unique_shortest_correct_rate"]:.1%}（{res["unique_shortest_correct"]}/{res["length_sample_n"]}；唯一最短题中占 {res["unique_shortest_correct"]}/{res["unique_shortest_n"]}，随机基线≈25%）')
    print(f'平均字数: 正确项 {res["correct_len_mean"]} vs 干扰项 {res["distractor_len_mean"]}（差 {res["correct_minus_distractor_len"]:+}）')
    for m, v in res['modules'].items():
        print(f'  [{m}] n={v["n"]}  ' + ' '.join(f'{c}={v["position_share"][c]:.1%}' for c in 'ABCD') + f'  chi2={v["chi2"]} p={v["p_value"]:.3g}')
    if res.get('_drift'):
        print('与旧快照漂移:')
        for d in res['_drift']:
            print('  !', d)
    if res['warnings']:
        print(f'告警 {len(res["warnings"])} 条:')
        for w in res['warnings']:
            print('  -', w)
    else:
        print('告警: 无')
    print('明细已写:', OUT)
    if strict and (res['warnings'] or res.get('_drift')):
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
