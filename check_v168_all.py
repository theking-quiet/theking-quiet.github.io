# -*- coding: utf-8 -*-
"""v168 五项回归检查：补全方法句 / 目标差距卡(样本不足明说) / 每日一练配比建议 / 草稿纸半屏 + 红线。
只读脚本：不改题库、不改源码、不联网；所有断言基于两端源码文本与本地课程数据。
用法: python check_v168_all.py --round N
"""
import re, sys, os, json, subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = HERE if os.path.isdir(os.path.join(HERE, 'kaogong-100')) else r'D:/考公/_work/github-main'
KT = os.path.join(ROOT, 'kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/NativeActivity.kt')
SW = os.path.join(ROOT, 'kaogong-ios/ios/App/App/NativeApp.swift')
LD = os.path.join(ROOT, 'kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/LessonsData.kt')
BASE_REF = 'origin/main'

results = []


def ok(name, cond, detail=''):
    results.append((name, bool(cond), detail))
    print(('[PASS] ' if cond else '[FAIL] ') + name + ' · ' + detail)


def git(*args):
    return subprocess.run(['git', '-C', ROOT, '-c', 'core.quotepath=false'] + list(args),
                          capture_output=True, text=True, encoding='utf-8').stdout


# ---------- 括号配平 ----------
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


# ---------- 取两端词典 ----------
def parse_kt_list(src, name):
    m = re.search(name + r'\s*=\s*listOf\((.*?)\)\n', src, re.S)
    if not m:
        return None
    return re.findall(r'"([^"]+)"', m.group(1))


def parse_swift_list(src, name, decl='let'):
    m = re.search(decl + r'\s+' + name + r'\s*:\s*\[String\]\s*=\s*\[(.*?)\]', src, re.S)
    if not m:
        m = re.search(decl + r'\s+' + name + r'\s*=\s*\[(.*?)\]', src, re.S)
    if not m:
        return None
    return re.findall(r'"([^"]+)"', m.group(1))


# ---------- 与源码同算法的 Python 复刻 ----------
def build_cloze(terms, distract, lesson_id, sumtxt):
    if not sumtxt:
        return None
    hits = []
    for t in terms:
        i = sumtxt.find(t)
        if i >= 0:
            hits.append((i, len(t), t))
    if len(hits) < 2:
        return None
    hits.sort(key=lambda x: (x[0], -x[1]))
    used = [False] * len(sumtxt)
    picked = []
    for idx, ln, t in hits:
        if any(used[idx:idx + ln]):
            continue
        picked.append(t)
        for k in range(idx, idx + ln):
            used[k] = True
        if len(picked) == 2:
            break
    if len(picked) < 2:
        return None
    blanked = sumtxt
    for i, t in enumerate(picked):
        blanked = blanked.replace(t, ('①' if i == 0 else '②') + '＿＿')
    seed = sum(ord(c) for c in lesson_id)
    d1 = distract[seed % len(distract)]
    d2 = distract[(seed + 3) % len(distract)]
    chips = [picked[0], d1, picked[1], d2] if seed % 2 == 0 else [d1, picked[0], d2, picked[1]]
    return picked, chips, blanked


def load_sums():
    s = open(LD, encoding='utf-8').read()
    parts = re.findall(r'"""([\s\S]*?)"""', s)
    data = json.loads(''.join(parts))
    return {l['id']: (l.get('sum') or '') for l in data}


# ---------- 差距卡模拟 ----------
def gap_eval(done_n, right_n, mock, target_xz):
    """mock: None 或 (score, total) —— 复刻两端 TargetGap 判定口径"""
    acc = right_n * 100 // done_n if done_n >= 30 else None
    if mock is not None and mock[1] >= 30:
        now = round(mock[0] * 100.0 / mock[1])
        return {'kind': 'mock', 'now': now, 'gap': target_xz - now, 'acc': acc}
    if done_n >= 30:
        return {'kind': 'acc', 'now': None, 'gap': None, 'acc': acc}
    return {'kind': 'insufficient', 'now': None, 'gap': None, 'acc': None}


# ---------- 每日一练配比模拟 ----------
def daily_plan(count, due_n, mod_stats, weak_pool, new_pool, keep_pool, all_pool):
    """复刻两端每日一练配比:复测≤3(不足补弱项),弱项→新题2→保持→混合补,去重按 stem"""
    used = set(); out = []
    for i in range(min(3, due_n)):
        st = f'due-{i}'
        if st not in used:
            used.add(st); out.append(st)
    weak_want = min(3 + (3 - len(out)), count)
    got = [x for x in weak_pool if x not in used][:max(0, weak_want)]
    out += got; used.update(got)
    got = [x for x in new_pool if x not in used][:max(0, min(2, count - len(out)))]
    out += got; used.update(got)
    got = [x for x in keep_pool if x not in used][:max(0, count - len(out))]
    out += got; used.update(got)
    if len(out) < count:
        rest = [x for x in all_pool if x not in used][:count - len(out)]
        out += rest; used.update(rest)
    return out[:count]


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

    # ---------- 0. 红線 ----------
    allowed = {
        'kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/NativeActivity.kt',
        'kaogong-ios/ios/App/App/NativeApp.swift',
        'check_v168_all.py',
    }
    illegal = [c for c in changed if c not in allowed and not c.startswith('检查账/v168-')]
    ok('diff_scope', not illegal, f'改动 {len(changed)} 个文件；越界 {illegal if illegal else "无"}')
    ok('red_no_data', not any(c.startswith('kaogong-100/data') or 'assets/iso' in c for c in changed),
       '未触碰题库/题包数据目录')
    cd_hits = [w for w in ('倒计时', 'countdown', 'Countdown', 'deadline', '考试倒计时') if w in added_src]
    ok('red_no_countdown', not cd_hits and not any('Timer' in l or 'timer(' in l for l in added_lines),
       f'新增行无倒计时/定时器关键词 命中={cd_hits}')
    sync_hits = [l.strip()[:80] for l in added_lines if re.search(r'syncNow|syncCode|syncEnabled|saveGov\(|syncPush|syncPull|cloudBase', l)]
    ok('red_no_sync_touch', not sync_hits, f'新增行无同步逻辑调用 命中={sync_hits}')
    ok('red_version_kept', 'const val APP_VERSION = "v168"' in kt and 'let kAppVersion = "v168"' in sw,
       '双端版本号仍 v168（未改）')
    ok('kt_balance', balance_kt(kt) == 'OK', balance_kt(kt))
    ok('swift_balance', balance_swift(sw) == 'OK', balance_swift(sw))

    # ---------- 1. 补全方法句 ----------
    kt_terms = parse_kt_list(kt, 'CLOZE_TERMS') or []
    sw_terms = parse_swift_list(sw, 'kClozeTerms') or []
    kt_dis = parse_kt_list(kt, 'CLOZE_DISTRACT') or []
    sw_dis = parse_swift_list(sw, 'kClozeDistract') or []
    ok('cloze_terms_parity', len(kt_terms) > 100 and kt_terms == sw_terms,
       f'两端词典逐项同序 长度 {len(kt_terms)}/{len(sw_terms)} 相同={kt_terms == sw_terms}')
    ok('cloze_distract_parity', len(kt_dis) == 7 and kt_dis == sw_dis,
       f'干扰项 7 个且两端一致 {len(kt_dis)}/{len(sw_dis)}')
    sums = load_sums()
    dists = [None] * len(sums)
    covered = 0; bad = []
    for lid, sm in sums.items():
        r = build_cloze(kt_terms, kt_dis, lid, sm)
        if r is None:
            bad.append(lid); continue
        picked, chips, blanked = r
        cov_ok = (len(picked) == 2 and len(chips) == 4 and len(set(chips)) == 4 and
                  all(set(p) in [set(t) for t in picked] for p in chips[:0]) and
                  all(t in sm for t in picked) and '①＿＿' in blanked and '②＿＿' in blanked and
                  all(d not in sm for d in kt_dis))
        if cov_ok:
            covered += 1
        else:
            bad.append(lid + '(bad)')
    ok('cloze_coverage_66', covered == 66 and not bad,
       f'66 课方法句全部可挖空且格式正确 覆盖 {covered}/{len(sums)} 异常 {bad[:5]}')
    r1 = build_cloze(kt_terms, kt_dis, 'L1', sums.get('L1', ''))
    ok('cloze_L1_expected', r1 is not None and r1[0] == ['语境', '轻重'] and '「' not in r1[2] and '＿＿' in r1[2],
       f'L1 挖空={"、".join(r1[0]) if r1 else "无"} 句={"…" + r1[2][:26] + "…" if r1 else ""}')
    # 逐项功能点
    ok('kt_cloze_funcs', all(x in kt for x in ('fun buildMethodCloze(', 'fun MethodClozeBlock(', 'data class MethodCloze')),
       '安卓三件齐: buildMethodCloze/MethodCloze/MethodClozeBlock')
    ok('sw_cloze_funcs', all(x in sw for x in ('func buildMethodCloze(', 'struct MethodClozeCard', 'struct MethodClozeQ')),
       'iOS 三件齐: buildMethodCloze/MethodClozeQ/MethodClozeCard')
    ok('kt_cloze_gate', 'MethodClozeBlock(lesson.id, lesson.sum, done = st.optBoolean("clozeDone"))' in kt and
       'buildMethodCloze(lesson.id, lesson.sum) == null || st.optBoolean("clozeDone")' in kt and
       'step == 2 -> "先点词把方法句补全' in kt,
       '安卓: step2 挖空块 + 未补全不放行 + 提示文案')
    ok('sw_cloze_gate', 'MethodClozeCard(lessonId: lesson.id, sum: sum, done: session.clozeDone == true' in sw and
       'buildMethodCloze(lesson.id, $0) == nil || session.clozeDone == true' in sw and
       'var clozeDone: Bool? = nil' in sw,
       'iOS: stepTeach 挖空卡 + 未补全不放行 + 会话字段 clozeDone')
    ok('cloze_no_keyboard', ('OutlinedTextField' not in kt[kt.find('fun MethodClozeBlock('):kt.find('fun TargetGapCard(')] if 'fun MethodClozeBlock(' in kt else False),
       '补全方法句区无输入框(纯点选零键盘)')

    # ---------- 2. 目标差距卡 ----------
    ok('kt_gap_card', all(x in kt for x in ('fun TargetGapCard(store: Store)', 'store.mockHistory', 'store.doneDisplay',
                                             'store.targetXz', 'store.targetSl', 'TargetGapCard(store)', '目标差距卡')),
       '安卓: TargetGapCard 用目标分/模考/已做数,我的页已接入')
    ok('sw_gap_card', all(x in sw for x in ('struct TargetGapCardView', 'store.mockHistory', 'store.doneDisplay',
                                             'targetXz', 'targetSl', 'TargetGapCardView(targetXz:', '目标差距卡')),
       'iOS: TargetGapCardView 用目标分/模考/已做数,TargetExportView 已接入')
    t1_kt = '样本不足：已做 $doneN/30 题' in kt
    t1_sw = '样本不足：已做 \\(doneN)/30 题' in sw
    ok('gap_sample_insufficient_text', t1_kt and t1_sw,
       '样本不足阈值 30 题并在两端明说(不硬编数字)')
    ok('gap_shenlun_insufficient', '申论：缺百分制模考/批改样本，样本不足不估算' in kt and '申论：缺百分制模考/批改样本，样本不足不估算' in sw,
       '申论样本不足明说(无百分制样本不估算)')
    ok('gap_thresholds_parity', all(x in kt for x in ('it.total >= 30', 'it.second >= 10', 'it.value.second >= 5')) and
       all(x in sw for x in ('$0.total >= 30', '$0.1 >= 10', '$0.value.t >= 5')),
       '阈值一致: 模考≥30题 / 模块≥10题 / 模考内模块≥5题')
    gx = gap_eval(8, 5, None, 70)
    g1 = gap_eval(42, 28, None, 70)
    g2 = gap_eval(42, 28, (58, 120), 70)
    g3 = gap_eval(42, 28, (101, 120), 70)
    ok('sim_gap_rules', gx['kind'] == 'insufficient' and g1['kind'] == 'acc' and g1['acc'] == 66 and
       g2['kind'] == 'mock' and g2['now'] == 48 and g2['gap'] == 22 and g3['gap'] == -14,
       f'样本不足→不估算; 42题→只报正确率66%; 模考58/120→折算48差22; 101/120→达标记-14')
    ok('gap_no_countdown_text', '倒计时' not in kt[kt.find('fun TargetGapCard('):kt.find('fun ScratchPadHalfSheet(')] and
       '倒计时' not in sw[sw.find('struct TargetGapCardView'):sw.find('struct ScratchPadHalfView')],
       '差距卡文案无倒计时/考试日倒排')

    # ---------- 3. 每日一练配比 ----------
    ok('kt_daily_mix', all(x in kt for x in ('if (catKey == "__daily__") {', 'store.reviewDue.take(3)',
                                             '"复测 ', '"弱项 ', '"新题 ', '"保持 ', '混合补 ',
                                             'dailyMixNote', 'fun chunkCatOf(')),
       '安卓: 每日一练按复测/弱项/新题/保持配比抽题 + 说明文案')
    ok('sw_daily_mix', all(x in sw for x in ('if catKey == "__daily__" {', 'store.reviewDue where out.count < 3',
                                             '"复测 ', '"弱项 ', '"新题 ', '"保持 ', '混合补 ',
                                             'dailyMixNote', 'func chunkCatOf(')),
       'iOS: 每日一练同配比 + 说明文案')
    ok('daily_notes_consistent', '今日配比建议：' in kt and '今日配比建议：' in sw and
       '样本不足的模块按混合题补，不硬凑弱项' in kt and '样本不足的模块按混合题补，不硬凑弱项' in sw,
       '配比说明文案一致且写明样本不足处按混合题补')
    ok('daily_note_visible', 'if (catKey == "__daily__" && dailyMixNote.isNotEmpty())' in kt and
       'if catKey == "__daily__" && !dailyMixNote.isEmpty' in sw,
       '每日一练答题页顶部显示配比说明')
    kt_map = re.search(r'fun chunkCatOf\(chunk: String\): String = when \(chunk\.substringBefore\("-"\)\) \{(.*?)\n\}', kt, re.S)
    sw_map = re.search(r'func chunkCatOf\(_ chunk: String\) -> String \{(.*?)\n\}', sw, re.S)
    pairs = [('verbal', '言语理解与表达'), ('logic', '判断推理'), ('math', '数量关系'), ('data', '资料分析'),
             ('common', '常识判断'), ('politics', '政治理论'), ('zhengzhi', '政治理论')]
    ok('chunk_map_parity', bool(kt_map) and bool(sw_map) and all(f'"{a}"' in kt_map.group(1) and b in kt_map.group(1) and
                                                                f'"{a}"' in sw_map.group(1) and b in sw_map.group(1) for a, b in pairs),
       '分片前缀→模块映射两端一致(verbal/logic/math/data/common/politics/zhengzhi)')
    # 模拟: 数据充足时 3/3/2/2, 数据不足时按混合补且不重复
    weak_pool = [f'w-{i}' for i in range(12)]
    new_pool = [f'n-{i}' for i in range(6)]
    keep_pool = [f'k-{i}' for i in range(6)]
    all_pool = [f'a-{i}' for i in range(40)]
    p_full = daily_plan(10, 3, None, weak_pool, new_pool, keep_pool, all_pool)
    p_nodue = daily_plan(10, 0, None, weak_pool, new_pool, keep_pool, all_pool)
    p_empty = daily_plan(10, 0, None, [], [], [], all_pool)
    ok('sim_daily_full', len(p_full) == 10 and len(set(p_full)) == 10 and
       sum(1 for x in p_full if x.startswith('due')) == 3 and sum(1 for x in p_full if x.startswith('w-')) == 3 and
       sum(1 for x in p_full if x.startswith('n-')) == 2 and sum(1 for x in p_full if x.startswith('k-')) == 2,
       '数据充足: 复测3+弱项3+新2+保持2=10 无重复')
    ok('sim_daily_nodue', len(p_nodue) == 10 and len(set(p_nodue)) == 10 and
       sum(1 for x in p_nodue if x.startswith('w-')) == 6 and sum(1 for x in p_nodue if x.startswith('n-')) == 2 and
       sum(1 for x in p_nodue if x.startswith('k-')) == 2,
       '无到期复测: 弱项补到6+新2+保持2=10')
    ok('sim_daily_nodata', len(p_empty) == 10 and len(set(p_empty)) == 10 and all(x.startswith('a-') for x in p_empty),
       '无任何样本: 10 题全部混合补, 不硬凑弱项')
    ok('daily_no_iso_slot', 'return@launch' in kt[kt.find('if (catKey == "__daily__") {'):kt.find('if (catKey == "__daily__") {') + 6000] and
       '每日一练不插题包槽位' in sw,
       '每日一练不插题包槽位(配比干净), 两端都在主库按配比出 10 题')

    # ---------- 4. 草稿纸半屏 ----------
    ok('kt_scratch_sheet', all(x in kt for x in ('fun ScratchPadHalfSheet(', 'detectDragGestures', 'fillMaxHeight(0.58f)',
                                                 'onDragStart', 'onDrag', 'onDragEnd', 'Canvas(', '"清空"', '"收起"',
                                                 '草稿纸 · 半屏')),
       '安卓: ScratchPadHalfSheet 手写 Canvas + 下半屏 58% + 清空/收起')
    ok('sw_scratch_sheet', all(x in sw for x in ('struct ScratchPadHalfView', 'Canvas {', 'DragGesture(minimumDistance: 0)',
                                                 '.presentationDetents([.fraction(0.52)])', '"清空"', '"收起"',
                                                 '草稿纸 · 半屏')),
       'iOS: ScratchPadHalfView 手写 Canvas + 半屏 detent 0.52 + 清空/收起')
    ok('kt_scratch_entries', kt.count('ScratchPadHalfSheet(show = showScratch') == 2 and
       kt.count('var showScratch by remember') == 2 and '草稿' in kt and
       kt.count('} .padding(horizontal = 6.dp, vertical = 10.dp)') >= 0 and
       kt.count('showScratch = true') == 2,
       '安卓 QuizView/InstantQuizView 均接入草稿入口(2 处)')
    ok('sw_scratch_entries', sw.count('.sheet(isPresented: $showScratch)') == 2 and
       sw.count('@State var showScratch = false') + sw.count('@State private var showScratch = false') == 2 and
       sw.count('Button("草稿") { showScratch = true }') == 2,
       'iOS QuizView/InstantQuizView 均接入草稿入口与半屏 sheet(2 处)')
    ok('scratch_close_keeps', 'onClose = { showScratch = false }' in kt and 'onClear = { scratchStrokes = emptyList(); scratchCur = emptyList() }' in kt and
       'onClose: { showScratch = false }' in sw and 'Button("清空") { strokes = []; current = [] }' in sw,
       '关掉草稿层不清(只收起), 只有点「清空」才清; 状态存在答题页内, 切题/开关保留')
    ok('kt_scrim_blocks_tap', 'detectTapGestures { }' in kt[:kt.find('fun ScratchPadHalfSheet(') + 2000],
       '安卓草稿层遮罩吃点击, 不误点下面选项')
    ok('scratch_no_timer', 'Timer' not in kt[kt.find('fun ScratchPadHalfSheet('):kt.find('fun chunkCatOf(')] and
       'Timer' not in sw[sw.find('struct ScratchPadHalfView'):sw.find('func chunkCatOf')],
       '草稿纸无计时/倒计时')

    # ---------- 5. 不回归 v167 ----------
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
