/* 妇产科主治题库 v2.0 — 离线单页应用
 * 题库：window.OBGYN_QUESTIONS（data/questions-*.js，73,804 道）
 * 知识库：window.OBGYN_KNOWLEDGE（data/knowledge.js，16 讲）
 * 记录全部存在 localStorage（键名前缀 obgyn-），卸载/清浏览器数据会丢失。
 * 分区：妇产科中文（默认）/ 妇产科英文 / 其他 42 个专科，各区题目互不混。
 * 级别标注：cmb 旧库 = 中级职称真题；cmexam/mlec-qa = 执业医师级；
 * medical-quiz/fuchan-quiz = 本科水平练习题；cmb-extra 各专科按来源 level 原样标注。
 * 多选题计分：全部选对且不多选才算答对（exact-match，无部分分）。 */
(function () {
  'use strict';

  var CHAPTERS = [
    '1.女性生殖系统解剖', '2.女性生殖系统生理', '3.妊娠生理', '4.妊娠诊断',
    '5.孕期监护与保健', '6.正常分娩', '7.正常产褥', '8.新生儿生理特点及处理',
    '9.妊娠病理', '10.妊娠合并症', '11.异常分娩', '12.晚期妊娠引产',
    '13.分娩并发症', '14.异常产褥', '15.新生儿常见疾病',
    '16.妇科病史及体格检查', '17.女性生殖系统炎症', '18.女性生殖系统肿瘤',
    '19.妊娠滋养细胞疾病', '20.月经异常', '21.子宫内膜异位症与子宫腺肌病',
    '22.女性生殖器官发育异常和两性畸形', '23.女性生殖器官损伤性疾病',
    '24.不孕症', '25.计划生育', '26.妇女保健', '27.妇产科常用特殊检查',
    '28.盆底', '29.妊娠抗磷脂综合征', '30.其他', '未分类'
  ];
  var EN_CHAPTERS = [
    'English · Obstetrics & Gynecology', 'English · Obstetrics',
    'English · Gynecology', 'English · Reproductive Health'
  ];
  var SOURCE_LABEL = {
    cmb: '中级职称真题',
    cmexam: '执业医师级',
    'mlec-qa': '执业医师级',
    'medical-quiz': '本科水平练习题',
    'fuchan-quiz': '本科水平练习题',
    medmcqa: 'MedMCQA',
    'medqa-usmle': 'USMLE',
    afrimedqa: 'AfriMed-QA'
  };
  var SOURCE_FULL = {
    cmb: '中级职称真题（妇产科主治医师）',
    cmexam: '执业医师级（非职称真题）',
    'mlec-qa': '执业医师级（非职称真题）',
    'medical-quiz': '本科水平练习题（非职称真题）',
    'fuchan-quiz': '本科水平练习题（非职称真题）',
    medmcqa: 'MedMCQA（印度 NEET PG / AIIMS）',
    'medqa-usmle': 'MedQA-USMLE',
    afrimedqa: 'AfriMed-QA（非洲医师执照考试）'
  };
  /* cmb-extra 各专科的 level 按来源原样显示；只有妇产科中文区的几个级别需要一句说明 */
  var LEVEL_NOTE = {
    '妇产科主治医师': '中级职称真题',
    '妇产科学副主任、主任医师职称考试': '高级职称（副主任·主任）',
    '执业医师级': '执业医师级（非职称真题）',
    '本科水平练习题': '本科水平练习题（非职称真题）',
    '妇产科': '级别未标注（来源只写“妇产科”，不标为职称真题）',
    '妇产科护理学': '护理学（非医师职称题）',
    '妇产科主管护师': '护理职称（非医师职称题）'
  };
  var LETTERS = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I'];
  var QUESTIONS = window.OBGYN_QUESTIONS || [];
  var KNOWLEDGE = window.OBGYN_KNOWLEDGE || [];
  var BY_ID = {};
  QUESTIONS.forEach(function (q) { BY_ID[q.id] = q; });
  function isMulti(q) { return q.answer && q.answer.length > 1; }
  function normAns(s) { return String(s || '').split('').sort().join(''); }
  function isCorrect(q, selected) { return normAns(selected) === normAns(q.answer); }
  function sourceTag(q) {
    var s = SOURCE_FULL[q.source] || q.source;
    if (q.level) s += ' · ' + q.level;
    return s;
  }

  /* ---------- 分区 ---------- */
  function buildSections() {
    var secs = [
      { key: 'obgyn-zh', label: '妇产科（中文）', specialty: '妇产科', lang: 'zh', filterKind: 'level' },
      { key: 'en', label: '妇产科 · English', specialty: '妇产科', lang: 'en', filterKind: 'exam' }
    ];
    var bySpec = {};
    QUESTIONS.forEach(function (q) {
      if (q.lang !== 'zh' || q.specialty === '妇产科') return;
      bySpec[q.specialty] = (bySpec[q.specialty] || 0) + 1;
    });
    Object.keys(bySpec).sort(function (a, b) { return bySpec[b] - bySpec[a]; })
      .forEach(function (sp) {
        secs.push({ key: 'sp:' + sp, label: sp, specialty: sp, lang: 'zh', filterKind: 'level' });
      });
    return secs;
  }
  var SECTIONS = buildSections();
  var state = { section: 'obgyn-zh', filter: '全部' };
  function currentSection() {
    for (var i = 0; i < SECTIONS.length; i++) {
      if (SECTIONS[i].key === state.section) return SECTIONS[i];
    }
    return SECTIONS[0];
  }
  function sectionBasePool(sec) {
    return QUESTIONS.filter(function (q) { return q.specialty === sec.specialty && q.lang === sec.lang; });
  }
  function sectionPool(sec) {
    sec = sec || currentSection();
    var pool = sectionBasePool(sec);
    if (state.filter !== '全部') {
      var kind = sec.filterKind;
      pool = pool.filter(function (q) { return q[kind] === state.filter; });
    }
    return pool;
  }
  function filterValues(sec) {
    var kind = sec.filterKind;
    var seen = {}, vals = [];
    sectionBasePool(sec).forEach(function (q) {
      var v = q[kind];
      if (v && !seen[v]) { seen[v] = true; vals.push(v); }
    });
    return vals;
  }
  function sectionChapters(sec) {
    var pool = sectionPool(sec);
    var present = {};
    pool.forEach(function (q) { present[q.chapter] = true; });
    var all = sec.lang === 'en' ? EN_CHAPTERS : (sec.specialty === '妇产科' ? CHAPTERS : [sec.specialty]);
    return all.filter(function (c) { return present[c]; });
  }

  /* ---------- 本地存储（obgyn-*，不与 TCM 应用冲突） ---------- */
  function lsGet(key, fallback) {
    try {
      var v = localStorage.getItem(key);
      return v ? JSON.parse(v) : fallback;
    } catch (e) { return fallback; }
  }
  function lsSet(key, val) {
    try { localStorage.setItem(key, JSON.stringify(val)); } catch (e) {}
  }
  var store = {
    answers: lsGet('obgyn_answers', {}),
    wrong: lsGet('obgyn_wrong', []),
    fav: lsGet('obgyn_fav', []),
    reports: lsGet('obgyn_reports', []),
    exams: lsGet('obgyn_exams', [])
  };
  function saveStore() {
    lsSet('obgyn_answers', store.answers);
    lsSet('obgyn_wrong', store.wrong);
    lsSet('obgyn_fav', store.fav);
    lsSet('obgyn_reports', store.reports);
    lsSet('obgyn_exams', store.exams);
  }

  /* ---------- 工具 ---------- */
  function $(id) { return document.getElementById(id); }
  function esc(s) {
    return String(s == null ? '' : s)
      .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }
  function shuffle(arr) {
    var a = arr.slice();
    for (var i = a.length - 1; i > 0; i--) {
      var j = Math.floor(Math.random() * (i + 1));
      var t = a[i]; a[i] = a[j]; a[j] = t;
    }
    return a;
  }
  function fmtTime(sec) {
    var m = Math.floor(sec / 60), s = sec % 60;
    return (m < 10 ? '0' + m : m) + ':' + (s < 10 ? '0' + s : s);
  }
  function fmtDate(ts) {
    var d = new Date(ts);
    return d.getFullYear() + '-' + (d.getMonth() + 1) + '-' + d.getDate() +
      ' ' + (d.getHours() < 10 ? '0' : '') + d.getHours() + ':' +
      (d.getMinutes() < 10 ? '0' : '') + d.getMinutes();
  }
  var toastTimer = null;
  function toast(msg) {
    var t = $('toast');
    t.textContent = msg;
    t.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () { t.hidden = true; }, 2200);
  }
  function recordAnswer(q, correct) {
    store.answers[q.id] = { c: correct ? 1 : 0, t: Date.now() };
    var wi = store.wrong.indexOf(q.id);
    if (correct) {
      if (wi !== -1) store.wrong.splice(wi, 1);
    } else if (wi === -1) {
      store.wrong.unshift(q.id);
    }
    saveStore();
  }

  /* ---------- 视图切换 ---------- */
  var VIEWS = ['home', 'practice', 'exam', 'exam-result', 'wrong', 'kb', 'mine'];
  function showView(name) {
    VIEWS.forEach(function (v) { $('view-' + v).hidden = (v !== name); });
    document.querySelectorAll('.tab').forEach(function (tab) {
      tab.classList.toggle('active', tab.getAttribute('data-view') === name ||
        (name === 'exam-result' && tab.getAttribute('data-view') === 'exam'));
    });
    window.scrollTo(0, 0);
    if (name === 'home') renderHome();
    if (name === 'practice') { fillChapterSelect(); updatePracticeSetupNote(); }
    if (name === 'exam') updateExamNote();
    if (name === 'wrong') renderWrong();
    if (name === 'kb') renderKB();
    if (name === 'mine') renderMine();
  }
  document.querySelectorAll('.tab').forEach(function (tab) {
    tab.addEventListener('click', function () { showView(tab.getAttribute('data-view')); });
  });

  /* ---------- 章节统计（在当前池内实时算出） ---------- */
  function chapterStats(chapter, pool) {
    var total = 0, done = 0, correct = 0, multi = 0, explained = 0;
    var src = {};
    pool.forEach(function (q) {
      if (q.chapter !== chapter) return;
      total++;
      src[q.source] = (src[q.source] || 0) + 1;
      if (isMulti(q)) multi++;
      if (q.explanation) explained++;
      var a = store.answers[q.id];
      if (a) { done++; if (a.c) correct++; }
    });
    return { total: total, done: done, correct: correct, multi: multi,
      single: total - multi, explained: explained, src: src };
  }
  function poolSourceLine(pool) {
    var src = {};
    pool.forEach(function (q) { src[q.source] = (src[q.source] || 0) + 1; });
    return Object.keys(src).sort(function (a, b) { return src[b] - src[a]; })
      .map(function (s) { return (SOURCE_LABEL[s] || s) + ' ' + src[s] + ' 道'; }).join(' · ');
  }

  /* ---------- 首页 ---------- */
  function renderSections() {
    var html = '';
    SECTIONS.forEach(function (sec) {
      var n = sectionBasePool(sec).length;
      html += '<button class="chip' + (sec.key === state.section ? ' active' : '') +
        '" data-section="' + esc(sec.key) + '">' + esc(sec.label) + '（' + n + '）</button>';
    });
    $('section-list').innerHTML = html;
    document.querySelectorAll('#section-list .chip').forEach(function (btn) {
      btn.addEventListener('click', function () {
        state.section = btn.getAttribute('data-section');
        state.filter = '全部';
        renderHome();
      });
    });
    var sec = currentSection();
    $('section-note').textContent = sec.key === 'obgyn-zh'
      ? '默认分区：妇产科中文题。模拟考与刷题只抽本区题目，不混入其他专科或英文题。'
      : sec.key === 'en'
      ? '英文区：题目未翻译，按来源考试区分（MedMCQA / USMLE / AfriMed），与中文区完全分开。'
      : '专科分区：' + sec.label + '题目，与妇产科分开练习、单独模拟考。';
  }
  function renderFilters() {
    var sec = currentSection();
    var vals = filterValues(sec);
    var counts = {};
    sectionBasePool(sec).forEach(function (q) {
      var v = q[sec.filterKind];
      if (v) counts[v] = (counts[v] || 0) + 1;
    });
    var html = '<button class="chip' + (state.filter === '全部' ? ' active' : '') +
      '" data-filter="全部">全部（' + sectionBasePool(sec).length + '）</button>';
    vals.forEach(function (v) {
      html += '<button class="chip' + (state.filter === v ? ' active' : '') +
        '" data-filter="' + esc(v) + '">' + esc(v) + '（' + (counts[v] || 0) + '）</button>';
    });
    $('filter-list').innerHTML = html;
    document.querySelectorAll('#filter-list .chip').forEach(function (btn) {
      btn.addEventListener('click', function () {
        state.filter = btn.getAttribute('data-filter');
        renderHome();
      });
    });
  }
  function renderHome() {
    renderSections();
    renderFilters();
    var sec = currentSection();
    var pool = sectionPool(sec);
    var poolIds = {};
    pool.forEach(function (q) { poolIds[q.id] = true; });
    var answered = 0, correct = 0;
    Object.keys(store.answers).forEach(function (k) {
      if (!poolIds[k]) return;
      answered++;
      if (store.answers[k].c) correct++;
    });
    var wrongInPool = store.wrong.filter(function (id) { return poolIds[id]; }).length;
    $('stat-total').textContent = pool.length;
    $('stat-answered').textContent = answered;
    $('stat-rate').textContent = answered ? Math.round(correct / answered * 100) + '%' : '—';
    $('stat-wrong').textContent = wrongInPool;
    $('progress-fill').style.width = pool.length ?
      Math.round(answered / pool.length * 100) + '%' : '0%';
    $('progress-note').textContent = answered ?
      ('本区已做 ' + answered + ' / ' + pool.length + ' 题，答对 ' + correct + ' 题') :
      '还没开始刷题，从下面选一个章节开始吧';
    $('source-mix').textContent = '本区来源构成：' + (poolSourceLine(pool) || '无');
    $('global-mix').textContent = '全库共 ' + QUESTIONS.length + ' 道（中文 ' +
      QUESTIONS.filter(function (q) { return q.lang === 'zh'; }).length + ' · 英文 ' +
      QUESTIONS.filter(function (q) { return q.lang === 'en'; }).length + '）· 当前分区：' +
      sec.label + (state.filter !== '全部' ? ' · 筛选：' + state.filter : '');
    $('exam-entry-text').textContent = '全真模拟：50 / 100 / 300 题，计时交卷，交卷后看分章节正确率与逐题解析。'
      + '只抽「' + sec.label + (state.filter !== '全部' ? ' · ' + state.filter : '') + '」范围内的题。'
      + '多选题按全部选对计分。';

    var chapters = sectionChapters(sec);
    $('chapter-title').textContent = sec.lang === 'en' ? '按类别刷题（英文）'
      : sec.specialty === '妇产科' ? '按章节刷题（30 章 + 未分类）' : '按本科刷题';
    var html = '';
    chapters.forEach(function (c) {
      var st = chapterStats(c, pool);
      var pct = st.total ? Math.round(st.done / st.total * 100) : 0;
      var rate = st.done ? Math.round(st.correct / st.done * 100) + '% 正确率' : '未开始';
      html += '<button class="subject-item" data-chapter="' + esc(c) + '">' +
        '<div class="subject-name">' + esc(c) + '</div>' +
        '<div class="subject-meta">' + st.total + ' 道 · 单选 ' + st.single + ' · 多选 ' + st.multi +
        ' · 有解析 ' + st.explained + '</div>' +
        '<div class="subject-meta">已做 ' + st.done + ' 道 · ' + rate + '</div>' +
        '<div class="subject-bar"><div style="width:' + pct + '%"></div></div>' +
        '</button>';
    });
    if (!chapters.length) html = '<div class="empty-note">当前筛选下没有题目，换个级别试试</div>';
    $('chapter-list').innerHTML = html;
    document.querySelectorAll('.subject-item').forEach(function (btn) {
      btn.addEventListener('click', function () {
        var c = btn.getAttribute('data-chapter');
        practice.chapter = c;
        showView('practice');
      });
    });
  }

  /* ---------- 刷题 ---------- */
  var practice = {
    chapter: CHAPTERS[0], mode: 'seq', label: '',
    order: [], idx: 0, answered: false, selected: [],
    setCorrect: 0, setDone: 0
  };
  function fillChapterSelect() {
    var sec = currentSection();
    var chapters = sectionChapters(sec);
    var sel = $('practice-chapter');
    sel.innerHTML = chapters.map(function (c) {
      return '<option value="' + esc(c) + '">' + esc(c) + '</option>';
    }).join('');
    if (chapters.indexOf(practice.chapter) === -1) practice.chapter = chapters[0];
    sel.value = practice.chapter;
    var sec2 = currentSection();
    $('practice-section-note').textContent = '当前分区：' + sec2.label +
      (state.filter !== '全部' ? ' · 筛选：' + state.filter : '') + '。换分区请回首页。';
  }
  function updatePracticeSetupNote() {
    var c = $('practice-chapter').value;
    if (!c) { $('practice-setup-note').textContent = ''; return; }
    var st = chapterStats(c, sectionPool());
    $('practice-setup-note').textContent =
      c + ' 共 ' + st.total + ' 道（单选 ' + st.single + ' · 多选 ' + st.multi +
      ' · 有解析 ' + st.explained + '），已做 ' + st.done + ' 道' +
      (st.done ? '（正确率 ' + Math.round(st.correct / st.done * 100) + '%）' : '') + '。';
  }
  $('practice-chapter').addEventListener('change', updatePracticeSetupNote);
  document.querySelectorAll('#practice-mode .seg-btn').forEach(function (btn) {
    btn.addEventListener('click', function () {
      document.querySelectorAll('#practice-mode .seg-btn').forEach(function (b) { b.classList.remove('active'); });
      btn.classList.add('active');
      practice.mode = btn.getAttribute('data-mode');
    });
  });
  $('btn-start-practice').addEventListener('click', function () {
    var chapter = $('practice-chapter').value;
    var pool = sectionPool().filter(function (q) { return q.chapter === chapter; });
    if (!pool.length) { toast('这个章节暂无题目'); return; }
    practice.chapter = chapter;
    practice.label = chapter;
    practice.order = practice.mode === 'rand' ? shuffle(pool).slice(0, 10) : pool;
    practice.idx = 0;
    practice.setCorrect = 0;
    practice.setDone = 0;
    $('practice-setup').hidden = true;
    $('practice-area').hidden = false;
    $('practice-set-result').hidden = true;
    renderPracticeCard();
  });
  $('btn-practice-prev').addEventListener('click', function () {
    if (practice.idx > 0) { practice.idx--; renderPracticeCard(); }
  });
  $('btn-practice-next').addEventListener('click', function () {
    if (practice.idx < practice.order.length - 1) { practice.idx++; renderPracticeCard(); }
    else { toast('本组已刷完，可换章节或换随机再来一组'); }
  });

  /* 通用题目卡片：practice（即时判分）与 exam（先选后判）共用结构 */
  function buildCardHTML(q, opts) {
    opts = opts || {};
    var multi = isMulti(q);
    var selected = opts.selected || [];
    if (typeof selected === 'string') selected = selected.split('').filter(Boolean);
    var html = '<div class="card">' +
      '<div class="q-subject-tag">' + esc(q.chapter) + '</div>' +
      '<span class="q-source-tag">来源：' + esc(sourceTag(q)) + '</span>' +
      '<span class="q-type-tag">' + (multi ? '多选题（全对才得分）' : (q.options.length === 2 ? '判断题' : '单选题')) + '</span>' +
      '<div class="q-stem">' + esc(q.question) + '</div>' +
      '<div class="options">';
    q.options.forEach(function (text, i) {
      var key = LETTERS[i];
      var cls = 'option';
      if (opts.reveal) {
        var isAns = normAns(q.answer).indexOf(key) !== -1;
        var isSel = selected.indexOf(key) !== -1;
        if (isAns && isSel) cls += ' correct';
        else if (isAns && !isSel) cls += ' missed';
        else if (!isAns && isSel) cls += ' wrong';
        else cls += ' dim';
      } else if (selected.indexOf(key) !== -1) {
        cls += ' selected';
      }
      html += '<button class="' + cls + '" data-key="' + key + '"' +
        (opts.reveal ? ' disabled' : '') + '>' +
        '<span class="opt-key">' + key + '</span><span>' + esc(text) + '</span></button>';
    });
    html += '</div>';
    if (multi && !opts.reveal && opts.confirmBtn) {
      html += '<div class="confirm-row"><button class="btn primary block" id="btn-confirm-multi" ' +
        (selected.length ? '' : 'disabled') + '>确认答案（已选 ' + selected.length + ' 项）</button></div>';
    }
    if (opts.reveal) {
      var ok = isCorrect(q, selected.join(''));
      html += '<div class="explain' + (q.explanation ? '' : ' no-exp') + '">' +
        '<div class="explain-title">' +
        (ok ? '答对了' : '答错了，正确答案是 ' + normAns(q.answer)) +
        (multi && !ok && selected.length ? '（你选了 ' + normAns(selected.join('')) + '，多选题须全部选对）' : '') +
        '</div>' +
        (q.explanation ? esc(q.explanation) : '暂无解析（本题来源不带解析，未编造）') +
        '</div>';
    }
    html += '<div class="q-tools">' +
      '<button class="btn' + (store.fav.indexOf(q.id) !== -1 ? ' on' : '') + '" data-tool="fav">' +
      (store.fav.indexOf(q.id) !== -1 ? '★ 已收藏' : '☆ 收藏') + '</button>' +
      '<button class="btn" data-tool="report">报错</button>' +
      '</div></div>';
    return html;
  }
  function bindCardTools(container, q) {
    container.querySelectorAll('[data-tool]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        if (btn.getAttribute('data-tool') === 'fav') {
          var i = store.fav.indexOf(q.id);
          if (i === -1) { store.fav.unshift(q.id); toast('已收藏'); }
          else { store.fav.splice(i, 1); toast('已取消收藏'); }
          saveStore();
          btn.textContent = store.fav.indexOf(q.id) !== -1 ? '★ 已收藏' : '☆ 收藏';
          btn.classList.toggle('on', store.fav.indexOf(q.id) !== -1);
        } else {
          openReportModal(q);
        }
      });
    });
  }
  function showSetResultIfDone() {
    if (practice.mode !== 'rand') return;
    if (practice.setDone < practice.order.length) return;
    var el = $('practice-set-result');
    var pass = practice.setCorrect >= Math.ceil(practice.order.length * 0.6);
    el.innerHTML = '<div class="result-score" style="font-size:28px">' + practice.setCorrect +
      ' / ' + practice.order.length + '</div>' +
      '<div class="result-verdict ' + (pass ? 'pass' : 'fail') + '">' +
      (pass ? '达到过关线（≥60%），可以进入下一组' : '未达到过关线（≥60%），建议重做本章或看错题本') +
      '</div><button class="btn primary block" id="btn-again-set">再来一组（随机 10 题）</button>';
    el.hidden = false;
    $('btn-again-set').addEventListener('click', function () {
      var pool = sectionPool().filter(function (q) { return q.chapter === practice.chapter; });
      practice.order = shuffle(pool).slice(0, 10);
      practice.idx = 0;
      practice.setCorrect = 0;
      practice.setDone = 0;
      el.hidden = true;
      renderPracticeCard();
    });
  }
  function renderPracticeCard() {
    var q = practice.order[practice.idx];
    if (!q) return;
    $('practice-pos').textContent = '第 ' + (practice.idx + 1) + ' / ' + practice.order.length + ' 题';
    $('practice-chapter-name').textContent = practice.label +
      (practice.mode === 'rand' ? ' · 随机 10 题' : ' · 顺序');
    practice.answered = false;
    practice.selected = [];
    var card = $('practice-card');
    card.innerHTML = buildCardHTML(q, { confirmBtn: isMulti(q) });
    bindCardTools(card, q);
    var multi = isMulti(q);
    card.querySelectorAll('.option').forEach(function (btn) {
      btn.addEventListener('click', function () {
        if (practice.answered) return;
        var key = btn.getAttribute('data-key');
        if (multi) {
          var i = practice.selected.indexOf(key);
          if (i === -1) practice.selected.push(key);
          else practice.selected.splice(i, 1);
          card.innerHTML = buildCardHTML(q, { selected: practice.selected, confirmBtn: true });
          bindCardTools(card, q);
          bindPracticeOptions(card, q);
          bindConfirm(card, q);
        } else {
          answerPractice(q, [key]);
        }
      });
    });
    bindConfirm(card, q);
  }
  function bindPracticeOptions(card, q) {
    card.querySelectorAll('.option').forEach(function (btn) {
      btn.addEventListener('click', function () {
        if (practice.answered) return;
        var key = btn.getAttribute('data-key');
        if (isMulti(q)) {
          var i = practice.selected.indexOf(key);
          if (i === -1) practice.selected.push(key);
          else practice.selected.splice(i, 1);
          card.innerHTML = buildCardHTML(q, { selected: practice.selected, confirmBtn: true });
          bindCardTools(card, q);
          bindPracticeOptions(card, q);
          bindConfirm(card, q);
        } else {
          answerPractice(q, [key]);
        }
      });
    });
  }
  function bindConfirm(card, q) {
    var c = document.getElementById('btn-confirm-multi');
    if (!c) return;
    c.addEventListener('click', function () {
      if (!practice.selected.length) { toast('请先选至少一项'); return; }
      answerPractice(q, practice.selected.slice());
    });
  }
  function answerPractice(q, selected) {
    practice.answered = true;
    practice.selected = selected;
    var ok = isCorrect(q, selected.join(''));
    recordAnswer(q, ok);
    if (practice.mode === 'rand') {
      practice.setDone++;
      if (ok) practice.setCorrect++;
    }
    var card = $('practice-card');
    card.innerHTML = buildCardHTML(q, { reveal: true, selected: selected });
    bindCardTools(card, q);
    showSetResultIfDone();
  }

  /* ---------- 模拟考 ---------- */
  var exam = {
    size: 50, questions: [], idx: 0,
    answers: {}, startTs: 0, timer: null, elapsed: 0, sectionLabel: ''
  };
  function updateExamNote() {
    var sec = currentSection();
    var pool = sectionPool(sec);
    $('exam-section-note').textContent = '当前分区：' + sec.label +
      (state.filter !== '全部' ? ' · 筛选：' + state.filter : '') +
      '，共 ' + pool.length + ' 道题。换分区或级别请回首页。';
  }
  document.querySelectorAll('#exam-size .seg-btn').forEach(function (btn) {
    btn.addEventListener('click', function () {
      document.querySelectorAll('#exam-size .seg-btn').forEach(function (b) { b.classList.remove('active'); });
      btn.classList.add('active');
      exam.size = parseInt(btn.getAttribute('data-size'), 10);
    });
  });
  $('btn-start-exam').addEventListener('click', function () {
    var pool = sectionPool();
    if (pool.length < exam.size) { toast('本区题量不足（' + pool.length + ' 道），请换分区或级别'); return; }
    exam.questions = shuffle(pool).slice(0, exam.size);
    exam.sectionLabel = currentSection().label + (state.filter !== '全部' ? ' · ' + state.filter : '');
    exam.answers = {};
    exam.idx = 0;
    exam.startTs = Date.now();
    exam.elapsed = 0;
    $('exam-setup').hidden = true;
    $('exam-area').hidden = false;
    $('exam-sheet').hidden = true;
    clearInterval(exam.timer);
    exam.timer = setInterval(function () {
      exam.elapsed = Math.floor((Date.now() - exam.startTs) / 1000);
      $('exam-timer').textContent = fmtTime(exam.elapsed);
    }, 1000);
    $('exam-timer').textContent = '00:00';
    renderExamCard();
    renderExamSheet();
  });
  $('btn-exam-prev').addEventListener('click', function () {
    if (exam.idx > 0) { exam.idx--; renderExamCard(); renderExamSheet(); }
  });
  $('btn-exam-next').addEventListener('click', function () {
    if (exam.idx < exam.questions.length - 1) { exam.idx++; renderExamCard(); renderExamSheet(); }
  });
  $('btn-exam-sheet').addEventListener('click', function () {
    var sh = $('exam-sheet');
    sh.hidden = !sh.hidden;
  });
  $('btn-exam-submit').addEventListener('click', function () {
    var done = Object.keys(exam.answers).length;
    var total = exam.questions.length;
    var msg = done < total ?
      '还有 ' + (total - done) + ' 道题没做，确定现在交卷吗？' : '确定交卷吗？';
    if (!window.confirm(msg)) return;
    submitExam();
  });
  function renderExamSheet() {
    var html = '';
    exam.questions.forEach(function (q, i) {
      var cls = '';
      if (exam.answers[q.id] != null && exam.answers[q.id] !== '') cls += ' answered';
      if (i === exam.idx) cls += ' current';
      html += '<button class="' + cls + '" data-i="' + i + '">' + (i + 1) + '</button>';
    });
    $('exam-sheet').innerHTML = html;
    $('exam-sheet').querySelectorAll('button').forEach(function (btn) {
      btn.addEventListener('click', function () {
        exam.idx = parseInt(btn.getAttribute('data-i'), 10);
        renderExamCard();
        renderExamSheet();
      });
    });
  }
  function renderExamCard() {
    var q = exam.questions[exam.idx];
    if (!q) return;
    $('exam-pos').textContent = '第 ' + (exam.idx + 1) + ' / ' + exam.questions.length +
      ' 题 · 已做 ' + Object.keys(exam.answers).filter(function (k) { return exam.answers[k] !== ''; }).length + ' 题';
    var card = $('exam-card');
    var selected = exam.answers[q.id] || '';
    card.innerHTML = buildCardHTML(q, { selected: selected });
    bindCardTools(card, q);
    card.querySelectorAll('.option').forEach(function (btn) {
      btn.addEventListener('click', function () {
        var key = btn.getAttribute('data-key');
        if (isMulti(q)) {
          var cur = (exam.answers[q.id] || '').split('').filter(Boolean);
          var i = cur.indexOf(key);
          if (i === -1) cur.push(key); else cur.splice(i, 1);
          exam.answers[q.id] = normAns(cur.join(''));
          if (!exam.answers[q.id]) delete exam.answers[q.id];
        } else {
          exam.answers[q.id] = key;
        }
        renderExamCard();
        renderExamSheet();
      });
    });
  }
  function submitExam() {
    clearInterval(exam.timer);
    var total = exam.questions.length;
    var score = 0;
    var per = {};
    exam.questions.forEach(function (q) {
      var ok = isCorrect(q, exam.answers[q.id] || '');
      if (ok) score++;
      per[q.chapter] = per[q.chapter] || { total: 0, correct: 0 };
      per[q.chapter].total++;
      if (ok) per[q.chapter].correct++;
      recordAnswer(q, ok);
    });
    var seconds = Math.floor((Date.now() - exam.startTs) / 1000);
    store.exams.unshift({
      date: Date.now(), total: total, score: score,
      seconds: seconds, per: per, section: exam.sectionLabel
    });
    if (store.exams.length > 20) store.exams.length = 20;
    saveStore();

    var passLine = Math.ceil(total * 0.6);
    $('result-score').textContent = score;
    $('result-total').textContent = '/ ' + total;
    var verdict = $('result-verdict');
    if (score >= passLine) {
      verdict.textContent = '达到合格线（≥' + passLine + ' 分），继续保持';
      verdict.className = 'result-verdict pass';
    } else {
      verdict.textContent = '未达到合格线（≥' + passLine + ' 分），重点看下面的错题';
      verdict.className = 'result-verdict fail';
    }
    $('result-time').textContent = '用时 ' + fmtTime(seconds) + ' · ' + fmtDate(Date.now()) +
      (exam.sectionLabel ? ' · ' + exam.sectionLabel : '');
    var rows = '';
    Object.keys(per).sort(function (a, b) { return per[b].total - per[a].total; })
      .forEach(function (s) {
        var p = per[s];
        rows += '<div class="result-subject-row"><span>' + esc(s) + '</span><span>' +
          p.correct + ' / ' + p.total + '（' + Math.round(p.correct / p.total * 100) + '%）</span></div>';
      });
    $('result-chapters').innerHTML = rows;
    showView('exam-result');
    renderReview('all');
  }
  var reviewState = { filter: 'all', shown: 0, list: [] };
  document.querySelectorAll('#review-filter .seg-btn').forEach(function (btn) {
    btn.addEventListener('click', function () {
      document.querySelectorAll('#review-filter .seg-btn').forEach(function (b) { b.classList.remove('active'); });
      btn.classList.add('active');
      renderReview(btn.getAttribute('data-filter'));
    });
  });
  function renderReview(filter) {
    reviewState.filter = filter;
    reviewState.shown = 0;
    var list = exam.questions.filter(function (q) {
      if (filter === 'wrong') return !isCorrect(q, exam.answers[q.id] || '');
      return true;
    });
    reviewState.list = list;
    $('review-list').innerHTML = '';
    renderReviewMore();
  }
  function renderReviewMore() {
    var list = reviewState.list || [];
    var start = reviewState.shown;
    var end = Math.min(start + 50, list.length);
    var html = '';
    for (var i = start; i < end; i++) {
      var q = list[i];
      var ua = exam.answers[q.id] || '';
      var ok = isCorrect(q, ua);
      html += '<div class="review-item' + (ok ? '' : ' wrong-item') + '">' +
        '<div class="review-flag ' + (ok ? 'ok' : 'bad') + '">' +
        '第 ' + (exam.questions.indexOf(q) + 1) + ' 题 · ' +
        (ok ? '答对了' : '答错了，你选了 ' + (ua || '未作答') + '，正确答案是 ' + normAns(q.answer)) +
        '</div>' +
        '<div class="q-subject-tag">' + esc(q.chapter) + '</div>' +
        '<span class="q-source-tag">来源：' + esc(sourceTag(q)) + '</span>' +
        '<span class="q-type-tag">' + (isMulti(q) ? '多选题' : '单选题') + '</span>' +
        '<div class="q-stem">' + esc(q.question) + '</div>' +
        '<div class="options">';
      q.options.forEach(function (text, oi) {
        var key = LETTERS[oi];
        var isAns = normAns(q.answer).indexOf(key) !== -1;
        var isSel = ua.indexOf(key) !== -1;
        var cls = 'option';
        if (isAns && isSel) cls += ' correct';
        else if (isAns && !isSel) cls += ' missed';
        else if (!isAns && isSel) cls += ' wrong';
        else cls += ' dim';
        html += '<button class="' + cls + '" disabled>' +
          '<span class="opt-key">' + key + '</span><span>' + esc(text) + '</span></button>';
      });
      html += '</div><div class="explain' + (q.explanation ? '' : ' no-exp') + '">' +
        '<div class="explain-title">解析</div>' +
        (q.explanation ? esc(q.explanation) : '暂无解析（本题来源不带解析，未编造）') + '</div></div>';
    }
    $('review-list').insertAdjacentHTML('beforeend', html);
    reviewState.shown = end;
    $('btn-review-more').hidden = end >= list.length;
    if (!list.length) {
      $('review-list').innerHTML = '<div class="empty-note">没有符合条件的题目</div>';
    }
  }
  $('btn-review-more').addEventListener('click', renderReviewMore);
  $('btn-back-exam').addEventListener('click', function () {
    $('exam-setup').hidden = false;
    $('exam-area').hidden = true;
    showView('exam');
  });

  /* ---------- 错题本 ---------- */
  function renderWrong() {
    $('wrong-count').textContent = '错题 ' + store.wrong.length + ' 道';
    $('btn-practice-wrong').disabled = !store.wrong.length;
    var list = $('wrong-list');
    if (!store.wrong.length) {
      list.innerHTML = '<div class="empty-note">错题本是空的，做错的题会自动收进来</div>';
      return;
    }
    var html = '';
    store.wrong.slice(0, 100).forEach(function (id) {
      var q = BY_ID[id];
      if (!q) return;
      var ansText = q.options.map(function (t, i) {
        return normAns(q.answer).indexOf(LETTERS[i]) !== -1 ? t : null;
      }).filter(function (t) { return t != null; }).join('；');
      html += '<div class="list-item"><div class="q-subject-tag">' + esc(q.chapter) + '</div>' +
        '<span class="q-source-tag">来源：' + esc(SOURCE_LABEL[q.source] || q.source) + '</span>' +
        '<div class="q-stem">' + esc(q.question) + '</div>' +
        '<div class="list-answer">正确答案：<b>' + esc(normAns(q.answer)) + '</b> ' +
        esc(ansText) + '</div>' +
        '<div class="list-meta">' + (q.explanation ? esc(q.explanation).slice(0, 90) : '暂无解析') + '</div>' +
        '<div class="list-actions"><button class="btn small" data-remove="' + esc(id) + '">移出</button></div></div>';
    });
    if (store.wrong.length > 100) html += '<div class="empty-note">只显示前 100 道，共 ' + store.wrong.length + ' 道</div>';
    list.innerHTML = html;
    list.querySelectorAll('[data-remove]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        var id = btn.getAttribute('data-remove');
        var i = store.wrong.indexOf(id);
        if (i !== -1) store.wrong.splice(i, 1);
        saveStore();
        renderWrong();
        toast('已移出错题本');
      });
    });
  }
  $('btn-practice-wrong').addEventListener('click', function () {
    if (!store.wrong.length) { toast('错题本是空的'); return; }
    var pool = store.wrong.map(function (id) { return BY_ID[id]; })
      .filter(function (q) { return !!q; });
    practice.chapter = pool[0].chapter;
    practice.label = '错题本';
    practice.mode = 'seq';
    document.querySelectorAll('#practice-mode .seg-btn').forEach(function (b) {
      b.classList.toggle('active', b.getAttribute('data-mode') === 'seq');
    });
    practice.order = pool;
    practice.idx = 0;
    practice.setCorrect = 0;
    practice.setDone = 0;
    showView('practice');
    $('practice-setup').hidden = true;
    $('practice-area').hidden = false;
    $('practice-set-result').hidden = true;
    $('practice-chapter-name').textContent = '错题本 · 答对即移出';
    renderPracticeCard();
  });

  /* ---------- 知识库：16 讲讲义 + 章节题库统计 ---------- */
  function kbCoveredChapters() {
    var covered = {};
    KNOWLEDGE.forEach(function (lec) {
      lec.chapters.forEach(function (c) { covered[c] = true; });
    });
    return covered;
  }
  function renderKB() {
    $('kb-list-wrap').hidden = false;
    $('kb-detail').hidden = true;
    var obPool = QUESTIONS.filter(function (q) { return q.specialty === '妇产科' && q.lang === 'zh'; });
    var html = '';
    KNOWLEDGE.forEach(function (lec) {
      var stats = lec.chapters.map(function (c) {
        var st = chapterStats(c, obPool);
        return c + ' ' + st.total + ' 道';
      }).join(' · ');
      html += '<div class="list-item"><div class="subject-name">第 ' + esc(lec.num) + ' 讲 · ' +
        esc(lec.title) + '</div>' +
        '<div class="kb-meta">对应章节：' + esc(lec.chapters.join('、')) + '<br>' +
        '讲义约 ' + lec.words + ' 字 · 对应章节题量：' + esc(stats) + '<br>' +
        (lec.notes.length ? '本讲有修正/加注 ' + lec.notes.length + ' 处（见讲义末尾）。' : '本讲无修正。') +
        '</div><div class="list-actions"><button class="btn small" data-lec="' +
        esc(lec.num) + '">阅读本讲</button></div></div>';
    });
    $('kb-list').innerHTML = html;
    $('kb-list').querySelectorAll('[data-lec]').forEach(function (btn) {
      btn.addEventListener('click', function () { showLecture(btn.getAttribute('data-lec')); });
    });
    var covered = kbCoveredChapters();
    var missing = CHAPTERS.filter(function (c) { return !covered[c]; });
    var mhtml = '';
    missing.forEach(function (c) {
      var st = chapterStats(c, obPool);
      mhtml += '<div class="list-item"><div class="subject-name">' + esc(c) + '</div>' +
        '<div class="kb-meta">暂无已核实的讲义内容（16 讲未覆盖本章）。本章题量 ' + st.total +
        ' 道，有解析 ' + st.explained + ' 道，可先刷题。</div></div>';
    });
    mhtml += '<div class="list-item"><div class="subject-name">指南目录（待收集）</div>' +
      '<div class="kb-meta">fuchankedaquan 指南目录只有标题、无正文，暂未收录。本页不编造指南内容。</div></div>';
    $('kb-missing').innerHTML = mhtml;
  }
  function showLecture(num) {
    var lec = null;
    KNOWLEDGE.forEach(function (l) { if (l.num === num) lec = l; });
    if (!lec) return;
    var obPool = QUESTIONS.filter(function (q) { return q.specialty === '妇产科' && q.lang === 'zh'; });
    var stats = lec.chapters.map(function (c) {
      var st = chapterStats(c, obPool);
      return c + '：' + st.total + ' 道题，其中有解析 ' + st.explained + ' 道';
    }).join('；');
    $('kb-detail-body').innerHTML =
      '<div class="kb-lecture-head"><div class="subject-name">第 ' + esc(lec.num) + ' 讲 · ' +
      esc(lec.title) + '</div>' +
      '<div class="kb-meta">对应章节：' + esc(lec.chapters.join('、')) + ' · 讲义约 ' + lec.words +
      ' 字<br>对应章节题量：' + esc(stats) + '<br>' +
      '来源：llf48/fuchan-quiz guide.html（佛脚题库导出，仅限个人学习）；以人卫《妇产科学》第 9 版为底本的 AI 生成讲义。</div></div>' +
      '<div class="kb-body">' + lec.html + '</div>';
    $('kb-list-wrap').hidden = true;
    $('kb-detail').hidden = false;
    window.scrollTo(0, 0);
  }
  $('btn-kb-back').addEventListener('click', renderKB);

  /* ---------- 收藏 ---------- */
  function renderFavList() {
    var list = $('fav-list');
    if (!store.fav.length) {
      list.innerHTML = '<div class="empty-note">还没有收藏，做题时点“收藏”即可收进来</div>';
      return;
    }
    var html = '';
    store.fav.forEach(function (id) {
      var q = BY_ID[id];
      if (!q) return;
      var ansText = q.options.map(function (t, i) {
        return normAns(q.answer).indexOf(LETTERS[i]) !== -1 ? t : null;
      }).filter(function (t) { return t != null; }).join('；');
      html += '<div class="list-item"><div class="q-subject-tag">' + esc(q.chapter) + '</div>' +
        '<span class="q-source-tag">来源：' + esc(SOURCE_LABEL[q.source] || q.source) + '</span>' +
        '<div class="q-stem">' + esc(q.question) + '</div>' +
        '<div class="list-answer">正确答案：<b>' + esc(normAns(q.answer)) + '</b> ' +
        esc(ansText) + '</div>' +
        '<div class="list-actions"><button class="btn small" data-unfav="' + esc(id) + '">取消收藏</button></div></div>';
    });
    list.innerHTML = html;
    list.querySelectorAll('[data-unfav]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        var id = btn.getAttribute('data-unfav');
        var i = store.fav.indexOf(id);
        if (i !== -1) store.fav.splice(i, 1);
        saveStore();
        renderMine();
      });
    });
  }

  /* ---------- 我的 ---------- */
  function renderMine() {
    $('fav-count').textContent = store.fav.length;
    renderFavList();
    var hist = $('exam-history');
    if (!store.exams.length) {
      hist.innerHTML = '<div class="empty-note">还没有模拟考记录</div>';
    } else {
      hist.innerHTML = store.exams.map(function (e) {
        var pass = e.score >= Math.ceil(e.total * 0.6);
        return '<div class="list-item"><div class="list-meta">' + fmtDate(e.date) +
          ' · 用时 ' + fmtTime(e.seconds) + (e.section ? ' · ' + esc(e.section) : '') + '</div>' +
          '<div class="list-answer">' + e.total + ' 题，得分 <b>' + e.score + '</b>（' +
          Math.round(e.score / e.total * 100) + '%）' + (pass ? ' · 合格' : ' · 未合格') + '</div></div>';
      }).join('');
    }
    $('report-count').textContent = store.reports.length;
    var rl = $('report-list');
    if (!store.reports.length) {
      rl.innerHTML = '<div class="empty-note">还没有报错记录</div>';
    } else {
      rl.innerHTML = store.reports.slice(0, 50).map(function (r) {
        var q = BY_ID[r.id];
        return '<div class="list-item"><div class="list-meta">' + fmtDate(r.time) +
          ' · ' + esc(r.reason) + (r.note ? ' · ' + esc(r.note) : '') + '</div>' +
          '<div class="q-stem">' + esc(q ? q.question : ('题目 ' + r.id)) + '</div></div>';
      }).join('');
    }
  }
  $('btn-export-reports').addEventListener('click', function () {
    if (!store.reports.length) { toast('还没有报错记录'); return; }
    var blob = new Blob([JSON.stringify(store.reports, null, 2)], { type: 'application/json' });
    var a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = 'obgyn-error-reports.json';
    document.body.appendChild(a);
    a.click();
    setTimeout(function () {
      URL.revokeObjectURL(a.href);
      a.remove();
    }, 500);
    toast('已导出 ' + store.reports.length + ' 条报错记录');
  });
  $('btn-clear-data').addEventListener('click', function () {
    if (!window.confirm('确定清除全部答题记录吗？错题本、收藏、模拟考记录都会清空，题库本身不受影响。')) return;
    ['obgyn_answers', 'obgyn_wrong', 'obgyn_fav', 'obgyn_reports', 'obgyn_exams'].forEach(function (k) {
      try { localStorage.removeItem(k); } catch (e) {}
    });
    store.answers = {}; store.wrong = []; store.fav = []; store.reports = []; store.exams = [];
    renderHome();
    renderMine();
    toast('已清除');
  });

  /* ---------- 举报错题 ---------- */
  var reportQ = null;
  var reportReason = null;
  function openReportModal(q) {
    reportQ = q;
    reportReason = null;
    $('report-modal-q').textContent = q.question.length > 60 ?
      q.question.slice(0, 60) + '…' : q.question;
    document.querySelectorAll('#report-reasons button').forEach(function (b) { b.classList.remove('active'); });
    $('report-note').value = '';
    $('report-modal').hidden = false;
  }
  document.querySelectorAll('#report-reasons button').forEach(function (btn) {
    btn.addEventListener('click', function () {
      document.querySelectorAll('#report-reasons button').forEach(function (b) { b.classList.remove('active'); });
      btn.classList.add('active');
      reportReason = btn.getAttribute('data-reason');
    });
  });
  $('btn-report-cancel').addEventListener('click', function () {
    $('report-modal').hidden = true;
  });
  $('report-modal').addEventListener('click', function (e) {
    if (e.target === $('report-modal')) $('report-modal').hidden = true;
  });
  $('btn-report-submit').addEventListener('click', function () {
    if (!reportQ) return;
    if (!reportReason) { toast('请先选一个报错原因'); return; }
    store.reports.unshift({
      id: reportQ.id,
      reason: reportReason,
      note: $('report-note').value.trim(),
      time: Date.now()
    });
    saveStore();
    $('report-modal').hidden = true;
    toast('已记录，感谢反馈');
  });

  /* ---------- 启动 ---------- */
  $('btn-go-exam').addEventListener('click', function () { showView('exam'); });
  if (!QUESTIONS.length) {
    $('chapter-list').innerHTML = '<div class="empty-note">题库加载失败：data/questions-*.js 未找到或为空</div>';
  }
  renderHome();
  if ('serviceWorker' in navigator) {
    window.addEventListener('load', function () {
      navigator.serviceWorker.register('./sw.js').catch(function () {});
    });
  }
})();
