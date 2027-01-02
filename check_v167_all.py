# -*- coding: utf-8 -*-
"""v167 回归检查（只读，可复跑）：
  python check_v167_all.py [--round N]
检查项：
  1. 改动边界：只允许 NativeActivity.kt / NativeApp.swift / 本脚本 / 偏差脚本 / 检查账
  2. 红线：新增行不得出现倒计时；不得改题库数据、同步、题库分片
  3. 两端源码括号配平（先剥注释与字符串）
  4. 间隔重复：t130NextDays 死分支修复、record 到期生成/完成对账、completeReview 传参、安卓主线程 post
  5. 解析逐项讲错项：两端绑定/匹配函数、调用点、长选项短标签、占位符防二次替换
  6. 逻辑移植测试：t130NextDays / 复测阶梯 / 解析匹配不串题（不是编译，是行为等价的 Python 对照）
  7. 选项位置长度偏差脚本可运行且字段齐全
退出码 0 全 PASS，1 有 FAIL。
"""
import os, re, sys, json, subprocess, tempfile, difflib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = HERE if os.path.isdir(os.path.join(HERE, 'kaogong-100')) else r'D:/考公/_work/github-main'
KT = os.path.join(ROOT, 'kaogong-ios', 'android', 'app', 'src', 'main', 'java', 'com', 'kaogong', 'app', 'ai', 'NativeActivity.kt')
SW = os.path.join(ROOT, 'kaogong-ios', 'ios', 'App', 'App', 'NativeApp.swift')
BIAS = os.path.join(ROOT, 'check_v167_option_bias.py')
ALLOWED = {
    'kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/NativeActivity.kt',
    'kaogong-ios/ios/App/App/NativeApp.swift',
    'check_v167_all.py',
    'check_v167_option_bias.py',
}

results = []


def ok(cid, cond, msg=''):
    results.append((cid, bool(cond), msg))
    print(('[PASS] ' if cond else '[FAIL] ') + cid + ((' · ' + msg) if msg else ''))
    return bool(cond)


# ---------- 源码遮罩：注释与字符串替换为空格（保留换行与长度） ----------
def mask_code(text, lang):
    out = list(text)
    n = len(text)
    i = 0
    while i < n:
        c = text[i]
        nxt = text[i + 1] if i + 1 < n else ''
        if c == '/' and nxt == '/':
            j = i
            while j < n and text[j] != '\n':
                out[j] = ' '; j += 1
            i = j; continue
        if c == '/' and nxt == '*':
            depth = 1; out[i] = ' '; out[i + 1] = ' '; i += 2
            while i < n and depth > 0:
                if text.startswith('/*', i):
                    depth += 1; out[i] = ' '; out[i + 1] = ' '; i += 2; continue
                if text.startswith('*/', i):
                    depth -= 1; out[i] = ' '; out[i + 1] = ' '; i += 2; continue
                if text[i] != '\n':
                    out[i] = ' '
                i += 1
            continue
        if lang == 'kt' and c == '"' and text.startswith('"""', i):
            out[i] = out[i + 1] = out[i + 2] = ' '; i += 3
            while i < n and not text.startswith('"""', i):
                if text[i] != '\n':
                    out[i] = ' '
                i += 1
            if i + 2 < n:
                out[i] = out[i + 1] = out[i + 2] = ' '; i += 3
            continue
        if lang == 'swift' and c == '"' and text.startswith('"""', i):
            out[i] = out[i + 1] = out[i + 2] = ' '; i += 3
            while i < n and not text.startswith('"""', i):
                if text[i] != '\n':
                    out[i] = ' '
                i += 1
            if i + 2 < n:
                out[i] = out[i + 1] = out[i + 2] = ' '; i += 3
            continue
        if c == '"':
            out[i] = ' '; i += 1
            while i < n:
                if text[i] == '\\':
                    out[i] = ' '
                    if i + 1 < n:
                        if text[i + 1] != '\n':
                            out[i + 1] = ' '
                        i += 2
                    continue
                if text[i] == '"':
                    out[i] = ' '; i += 1; break
                if text[i] != '\n':
                    out[i] = ' '
                i += 1
            continue
        if lang == 'kt' and c == "'":
            j = i + 1
            if j < n and text[j] == '\\':
                j += 2
            else:
                j += 1
            while j < n and text[j] != "'" and text[j] != '\n':
                j += 1
            if j < n and text[j] == "'":
                j += 1
            for k in range(i, min(j, n)):
                if text[k] != '\n':
                    out[k] = ' '
            i = j; continue
        i += 1
    return ''.join(out)


def balance_check(masked):
    pairs = {')': '(', ']': '[', '}': '{'}
    stack = []
    line = 1
    for ch in masked:
        if ch == '\n':
            line += 1
        elif ch in '([{':
            stack.append((ch, line))
        elif ch in ')]}':
            if not stack or stack[-1][0] != pairs[ch]:
                return False, f'第 {line} 行 {ch} 不匹配' + (f'（栈顶 {stack[-1][0]}@{stack[-1][1]}）' if stack else '（空栈）')
            stack.pop()
    if stack:
        return False, f'未闭合 {stack[-1][0]} 在第 {stack[-1][1]} 行'
    return True, 'ok'


def _body_span(masked, m):
    """从正则匹配末尾起先跳过参数括号(参数里可能有默认 lambda {}),再取配对花括号区间"""
    i = m.end() - 1
    depth = 0
    while i < len(masked):
        ch = masked[i]
        if ch == '(':
            depth += 1
        elif ch == ')':
            depth -= 1
            if depth == 0:
                break
        i += 1
    j = masked.find('{', i)
    if j < 0:
        return None
    d = 0
    for k in range(j, len(masked)):
        if masked[k] == '{':
            d += 1
        elif masked[k] == '}':
            d -= 1
            if d == 0:
                return (m.start(), k + 1)
    return None


def func_body(masked, raw, start_pat, lang, must_contain=None):
    """返回原文切片(保留字符串字面量)。同名函数多处出现时，可用 must_contain 过滤，默认取最长体"""
    cands = []
    for m in re.finditer(start_pat, masked):
        sp = _body_span(masked, m)
        if not sp:
            continue
        body = raw[sp[0]:sp[1]]
        if must_contain and must_contain not in body:
            continue
        cands.append(body)
    return max(cands, key=len) if cands else None


def func_body_masked(masked, start_pat, must_contain=None):
    """只含代码、字符串/注释已抹空的函数体（用于查禁用标识符/括号等）"""
    cands = []
    for m in re.finditer(start_pat, masked):
        sp = _body_span(masked, m)
        if not sp:
            continue
        body = masked[sp[0]:sp[1]]
        if must_contain and must_contain not in body:
            continue
        cands.append(body)
    return max(cands, key=len) if cands else None


# ---------- 1. 改动边界 ----------
def check_scope():
    try:
        status = subprocess.run(['git', '-C', ROOT, '-c', 'core.quotepath=false', 'status', '--porcelain'], capture_output=True, text=True, encoding='utf-8').stdout
        diff_names = subprocess.run(['git', '-C', ROOT, '-c', 'core.quotepath=false', 'diff', 'origin/main', '--name-only'], capture_output=True, text=True, encoding='utf-8').stdout
    except Exception as e:
        return ok('diff_scope', False, f'git 调用失败 {e!r}')
    changed = set()
    for line in status.splitlines():
        p = line[3:].strip().strip('"')
        if ' -> ' in p:
            p = p.split(' -> ')[-1]
        changed.add(p)
    for line in diff_names.splitlines():
        if line.strip():
            changed.add(line.strip())
    illegal = []
    for p in sorted(changed):
        if p in ALLOWED:
            continue
        if p.startswith('检查账/') and p.endswith('.md'):
            continue
        illegal.append(p)
    ok('diff_scope', not illegal, f'改动 {len(changed)} 个文件；越界 {illegal if illegal else "无"}')
    # 红线：新增行不得出现倒计时；不得触碰题库数据/同步
    diff = subprocess.run(['git', '-C', ROOT, 'diff', 'origin/main', '-U0', '--', 'kaogong-ios'], capture_output=True, text=True, encoding='utf-8').stdout
    added = [l[1:] for l in diff.splitlines() if l.startswith('+') and not l.startswith('+++')]
    cd = [l.strip()[:90] for l in added if re.search(r'倒计时|countdown|CountDownTimer|TimerTask', l, re.I)]
    ok('no_countdown', not cd, f'新增行 {len(added)} 行，倒计时命中 {len(cd)}' + (f'：{cd[:2]}' if cd else ''))
    data_touch = [p for p in changed if p.startswith('kaogong-100/') or p.startswith('kaogong-ios/android/app/src/main/assets')]
    ok('no_bank_touch', not data_touch, f'题库/资源目录改动 {data_touch if data_touch else "无"}')


# ---------- 3/4/5 两端静态检查 ----------
def check_sources():
    kt = open(KT, encoding='utf-8').read()
    sw = open(SW, encoding='utf-8').read()
    mkt = mask_code(kt, 'kt')
    msw = mask_code(sw, 'swift')
    for tag, masked in (('kt_balance', mkt), ('swift_balance', msw)):
        b, msg = balance_check(masked)
        ok(tag, b, msg)

    # ---- 间隔重复死代码 ----
    kt_t130 = func_body(mkt, kt, r'fun t130NextDays\s*\(', 'kt')
    body = kt_t130 or ''
    mbody = func_body_masked(mkt, r'fun t130NextDays\s*\(') or ''
    ok('kt_t130_fixed',
       ('lapses > 0' in body) and ('reps >= 3' in body) and ('1.2' in body) and ('minOf(base' not in mbody) and ('0.7' in body),
       'lapses>0 0.7 取早 / reps>=3 1.2 放长 / 无 minOf 压回（注释里的旧公式不算）')
    sw_t130 = func_body(msw, sw, r'func t130NextDays\s*\(', 'swift')
    body = sw_t130 or ''
    mbody = func_body_masked(msw, r'func t130NextDays\s*\(') or ''
    ok('swift_t130_fixed',
       ('lapses > 0' in body) and ('reps >= 3' in body) and ('1.2' in body) and ('min(base' not in mbody) and ('0.7' in body),
       '与安卓同规则，无 min 压回（注释里的旧公式不算）')

    # ---- 安卓 record 对账 ----
    kt_rec = func_body(mkt, kt, r'fun record\s*\(', 'kt') or ''
    ok('kt_record_reconcile',
       ('completeReview(key, true, false, q.seenAnswer, fromStep = rvItem.step)' in kt_rec) and
       ('if (stage != "review")' in kt_rec) and
       ('scheduleReview(module, q, kp,' in kt_rec) and
       ('schedule = stage != "review" || reviewQueue.any { it.key == qk }' in kt_rec),
       '普通刷题答对推进原队列项；污染只顺延；复测会话交给 onAnswer，避免双推进')
    kt_cr = func_body(mkt, kt, r'fun completeReview\s*\(', 'kt') or ''
    ok('kt_complete_review_params',
       ('t130NextDays(backStep, lapses = 1)' in kt_cr) and ('t130NextDays(nextStep, reps = nextStep)' in kt_cr),
       '失败回退传 lapses=1，成功推进传 reps=新档位')
    kt_iq = func_body(mkt, kt, r'fun InstantQuizView\s*\(', 'kt', 'recordMain') or ''
    kt_iq_m = func_body_masked(mkt, r'fun InstantQuizView\s*\(', 'recordMain') or ''
    p_thread = kt_iq.find('Thread {')
    p_post = kt_iq.find('Handler(Looper.getMainLooper()).post')
    p_call = kt_iq.find('onAnswer(idxNow, qNow, okNow)')
    ok('kt_instant_post_order',
       p_thread >= 0 and p_post > p_thread and p_call > p_post and kt_iq_m.count('onAnswer(') == 1 and '} finally {' in kt_iq,
       'onAnswer 只在 record 完成后的 main post 里调用一次（注释不算）')

    # ---- iOS record 阶梯 ----
    sw_rec = func_body(msw, sw, r'func recordQuizQ\s*\(', 'swift', 'reviewQueue') or ''
    ok('swift_record_ladder',
       ('firstIndex(where: { $0.key == rkey })' in sw_rec) and
       ('firstIndex(where: { $0.key == key })' in sw_rec) and
       ('lapses: 1, reps: 0' in sw_rec) and
       (sw_rec.count('lapses: 0, reps: ns') == 2),
       'reviewKey 新题推进原档 + 原题推进 + 失败/成功传参与安卓一致')

    # ---- 解析逐项 ----
    ok('kt_explain_funcs',
       all(x in kt for x in ('fun optExplainLabel(', 'fun kgExplainBindLetters(', 'fun explainPickedNote(', 'fun PickedExplainNote(')) and
       kt.count('\\u0001') >= 2 and 'take(15)' in kt and 'takeLast(6)' in kt and 'length > 20' in kt and
       'val token = "「" + label + "」"' in kt,
       '四函数齐全 / 占位符 / 标签头15+尾6 / 按完整「标签」匹配')
    ok('swift_explain_funcs',
       all(x in sw for x in ('func explainOptLabel(', 'func kgExplainBindLetters(', 'func explainPickedNote(')) and
       sw.count('\\u{0001}') >= 2 and 'prefix(15)' in sw and 'suffix(6)' in sw and 'count > 20' in sw and
       'let token = "「" + label + "」"' in sw,
       '三函数齐全 / 占位符 / 标签头15+尾6 / 按完整「标签」匹配')
    ok('explain_call_sites',
       kt.count('PickedExplainNote(') >= 3 and sw.count('explainPickedNote(') >= 4 and
       'PickedExplainNote(q, picked)' in kt and 'explainPickedNote(q.explain, q.options, picked: p)' in sw,
       f'安卓 QuizView+InstantQuizView 2 处，iOS InstantQuizView/QuizView/回看页 3 处')


# ---------- 6. 逻辑移植测试 ----------
def sim_t130(step, lapses=0, reps=0):
    base = [1, 3, 7, 14][max(0, min(3, step))]
    if lapses > 0:
        # Kotlin Math.round / Swift .rounded() 都是四舍五入(0.5 向上)
        v = base * 0.7
        return max(1, int(v + 0.5))
    if reps >= 3:
        return int(base * 1.2 + 0.5)
    return base


def sim_complete_step(step, ok_flag):
    """对照两端 completeReview/record 阶梯：返回 (新档位或 None=移出, 下次间隔天数)"""
    if not ok_flag:
        back = max(0, step - 1)
        return back, sim_t130(back, lapses=1)
    if step >= 3:
        return None, 0
    ns = step + 1
    return ns, sim_t130(ns, reps=ns)


def opt_label(o):
    c = re.sub(r'<[^>]+>', ' ', o)
    c = re.sub(r'\s+', ' ', c).strip()
    c = re.sub(r'^[A-H][\s、.．:：)）]\s*', '', c)
    if not c:
        return ''
    return (c[:15] + '…' + c[-6:]) if len(c) > 20 else c


def bind_letters(w, options):
    letters = 'ABCDEFGH'
    labels = []
    out = w
    for i, o in enumerate(options):
        if i >= len(letters):
            break
        c = opt_label(o)
        if not c:
            continue
        mark = '\u0001%02d\u0002' % i
        labels.append('「' + c + '」')
        L = letters[i]
        out = out.replace(L + '选项', mark + '项')
        out = out.replace(L + '项', mark + '项')
        out = out.replace('正确答案是' + L, '正确答案是' + mark)
        out = out.replace('正确答案为' + L, '正确答案为' + mark)
        out = out.replace('答案是' + L, '答案是' + mark)
        out = out.replace('答案为' + L, '答案为' + mark)
        out = out.replace('故选' + L, '故选' + mark)
        out = out.replace('应选' + L, '应选' + mark)
        out = out.replace('选' + L, '选' + mark)
    for i, c in enumerate(labels):
        out = out.replace('\u0001%02d\u0002' % i, c)
    return out  # 测试省略 stripExplainLetters：只验证绑定与匹配


def picked_note(w, options, picked):
    if picked < 0 or picked >= len(options):
        return ''
    label = opt_label(options[picked])
    if not label:
        return ''
    token = '「' + label + '」'  # 只认绑定后的完整标签，不按前缀猜
    plain = re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', ' ', w))
    parts = re.split(r'(?<=[。；！？])', plain)
    hit = ''.join(p.strip() for p in parts if p.strip() and token in p and '正确答案' not in p).strip()
    return (hit[:120] + '…') if len(hit) > 120 else hit


def check_sims():
    ok('sim_t130',
       [sim_t130(s) for s in range(4)] == [1, 3, 7, 14] and
       [sim_t130(s, lapses=1) for s in range(4)] == [1, 2, 5, 10] and
       [sim_t130(s, reps=3) for s in range(4)] == [1, 4, 8, 17] and
       sim_t130(3, reps=3) != sim_t130(3) and sim_t130(1, lapses=1) != sim_t130(1),
       '默认 1/3/7/14；失败 0.7 提前；第3档成功 1.2 放长到 17（死分支已通）')
    ladder = []
    step = 0
    for _ in range(4):
        step, d = sim_complete_step(step, True)
        ladder.append(d)
    fail_step, fail_d = sim_complete_step(2, False)
    ok('sim_review_ladder',
       ladder == [3, 7, 17, 0] and fail_step == 1 and fail_d == 2,
       f'成功阶梯 {ladder[:3]}，step3 后移出；step2 失败退到 step1 再 2 天')

    options = [
        '甲方案能明显降低企业运营成本并提升整体效率',           # A > 20 字
        '乙方案只适用于东部沿海地区的大型国有企业',             # B > 20 字
        '丙方案在实施过程中不需要任何财政资金支持',             # C > 20 字
        '丁方案与题干所述政策目标完全相反且无法落地',           # D > 20 字
    ]
    raw = ('A项说法过于绝对，材料未提及成本下降。'
           'B项适用范围被缩小，与原文不符。'
           'C项符合题干定义，是正确答案。'
           'D项与政策目标无关。'
           '正确答案是C。')
    bound = bind_letters(raw, options)
    nA = picked_note(bound, options, 0)
    nB = picked_note(bound, options, 1)
    nC = picked_note(bound, options, 2)
    nD = picked_note(bound, options, 3)
    ok('sim_pick_no_crosstalk',
       ('绝对' in nA) and ('成本' in nA) and ('适用' not in nA) and ('无关' not in nA) and
       ('适用' in nB) and ('绝对' not in nB) and
       (nC == '') and  # 正确项句子含“正确答案”，被排除；UI 也只在选错时才调
       ('政策目标' in nD) and ('绝对' not in nD),
       'A/B/C/D 各只挑到自己那一项的解析原句；正确项句不混入“正确答案”')
    # 长选项头 15 字相同、尾 6 字不同：完整标签区分
    twins = [
        '某市计划通过发放消费券直接拉动居民消费并带动上下游产业增长（甲方案，需要财政直达）',
        '某市计划通过发放消费券直接拉动居民消费并带动上下游产业增长（乙方案，依靠市场自发）',
        '丙方案与扩大内需无关',
        '丁方案只减少供给',
    ]
    lt0, lt1 = opt_label(twins[0]), opt_label(twins[1])
    ok('sim_label_unique_tail',
       (lt0 != lt1) and ('…' in lt0) and ('财政直达' in lt0) and ('市场自发' in lt1),
       '头 15 字相同的长选项靠尾 6 字区分（旧版取前 20 字会相同）')
    # 开头 20 字相同的两个选项：旧版前 8 字/长选项跳过会串，现在完整短标签区分
    b2 = bind_letters('A项需要万亿财政资金，可排除。B项靠市场自发，符合题意。故选B。', twins)
    n0 = picked_note(b2, twins, 0)
    n1 = picked_note(b2, twins, 1)
    ok('sim_pick_same_prefix',
       ('财政资金' in n0) and ('市场自发，符合' not in n0) and ('市场自发' in n1) and ('财政资金' not in n1),
       '头 15 字相同的长选项按完整标签绑定，A/B 各只挑自己那句，不串句')
    # 纯图选项不绑定，返回空串不硬凑
    img_opts = ['<img src="a.png">', '乙项文字', '丙项文字', '丁项文字']
    b3 = bind_letters('乙项错误。', img_opts)
    ok('sim_pick_img_empty', picked_note(b3, img_opts, 0) == '', '纯图选项不绑定、不返回错项解析')
    # 短选项 + 题干字母 C 出现在正确项句时也不串
    short = ['降低成本', '扩大内需', '增加税收', '减少就业']
    b4 = bind_letters('A项不涉及成本，排除。C项增加税收不是目标。正确答案是B。', short)
    ok('sim_pick_short',
       ('不涉及成本' in picked_note(b4, short, 0)) and ('增加税收' in picked_note(b4, short, 2)) and
       (picked_note(b4, short, 1) == '') and (picked_note(b4, short, 9) == ''),
       '短选项正常匹配；正确项无可归句返回空；越界安全')


# ---------- 7. 选项偏差脚本 ----------
def check_bias():
    out_json = os.path.join(tempfile.gettempdir(), 'kaogong_option_bias_check.json')
    env = dict(os.environ, KAOGONG_BIAS_OUT=out_json)
    r = subprocess.run([sys.executable, BIAS], capture_output=True, text=True, encoding='utf-8', env=env)
    good = r.returncode == 0 and os.path.exists(out_json)
    d = {}
    if good:
        d = json.load(open(out_json, encoding='utf-8'))
    need = ['total_scored_bias_eligible', 'position_share', 'chi2', 'p_value',
            'unique_longest_correct_rate', 'unique_shortest_correct_rate', 'modules', 'warnings']
    ok('option_bias_runs', good and all(k in d for k in need),
       f'exit={r.returncode} 样本={d.get("total_scored_bias_eligible")}' + ('' if good else ' stderr=' + r.stderr[-160:]))
    if not good:
        return
    shares = d['position_share']
    ok('option_bias_fields',
       abs(sum(shares.values()) - 1.0) < 1e-3 and
       d['total_scored_bias_eligible'] > 30000 and
       isinstance(d['warnings'], list) and len(d['modules']) >= 5,
       '四位置占比和=1 / 样本>3万 / 6 模块分列 / 告警列表 ' + str(d['warnings']))
    # 复跑一致（只读、确定性）
    out2 = os.path.join(tempfile.gettempdir(), 'kaogong_option_bias_check2.json')
    r2 = subprocess.run([sys.executable, BIAS], capture_output=True, text=True, encoding='utf-8',
                        env=dict(os.environ, KAOGONG_BIAS_OUT=out2))
    same = False
    if r2.returncode == 0 and os.path.exists(out2):
        d2 = json.load(open(out2, encoding='utf-8'))
        same = (d2['position_share'] == shares and d2['chi2'] == d['chi2'] and
                d2['unique_longest_correct_rate'] == d['unique_longest_correct_rate'])
    ok('option_bias_deterministic', same, '两次运行统计完全一致')
    # 脚本不得写仓库/题库
    txt = open(BIAS, encoding='utf-8').read()
    ok('option_bias_readonly',
       ('open(' in txt) and ('\'w\'' in txt) and ('DATA' in txt) and
       ('open(os.path.join(DATA' not in txt or ', \'w\'' not in txt),
       '题库目录只读，唯一写盘是临时 JSON')


def main():
    rnd = ''
    if '--round' in sys.argv:
        i = sys.argv.index('--round')
        if i + 1 < len(sys.argv):
            rnd = sys.argv[i + 1]
    print(f'===== v167 检查 第 {rnd or "?"} 轮 =====')
    check_scope()
    check_sources()
    check_sims()
    check_bias()
    bad = [cid for cid, p, _ in results if not p]
    print(f'----- 第 {rnd or "?"} 轮结果: {len(results) - len(bad)}/{len(results)} PASS -----')
    return 0 if not bad else 1


if __name__ == '__main__':
    sys.exit(main())
