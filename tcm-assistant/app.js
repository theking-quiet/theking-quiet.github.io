/* 中医助理题库 v1.0 — 离线单页应用
 * 题库：window.TCM_QUESTIONS（data/questions.js，16,057 道）
 * 记录全部存在 localStorage，卸载 App 会丢失。 */
(function () {
  'use strict';

  var SUBJECTS = [
    '中医基础理论', '中医诊断学', '中药学', '方剂学', '中医内科学',
    '中医外科学', '中医妇科学', '中医儿科学', '针灸学', '诊断学基础',
    '内科学（西医）', '传染病学', '卫生法规', '医学伦理学', '中医经典',
    '其他/未分类'
  ];
  var QUESTIONS = window.TCM_QUESTIONS || [];
  var BY_ID = {};
  QUESTIONS.forEach(function (q) { BY_ID[q.source_id] = q; });

  /* ---------- 本地存储 ---------- */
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
    answers: lsGet('tcm_answers', {}),   // sid -> {c:0|1, t:ts}
    wrong: lsGet('tcm_wrong', []),       // [sid...] 最近做错在前
    fav: lsGet('tcm_fav', []),           // [sid...]
    reports: lsGet('tcm_reports', []),   // [{sid, reason, note, time}]
    exams: lsGet('tcm_exams', [])        // [{date, total, score, seconds, per:{}}]
  };
  function saveStore() {
    lsSet('tcm_answers', store.answers);
    lsSet('tcm_wrong', store.wrong);
    lsSet('tcm_fav', store.fav);
    lsSet('tcm_reports', store.reports);
    lsSet('tcm_exams', store.exams);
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
    store.answers[q.source_id] = { c: correct ? 1 : 0, t: Date.now() };
    var wi = store.wrong.indexOf(q.source_id);
    if (correct) {
      if (wi !== -1) store.wrong.splice(wi, 1);
    } else if (wi === -1) {
      store.wrong.unshift(q.source_id);
    }
    saveStore();
  }

  /* ---------- 视图切换 ---------- */
  var VIEWS = ['home', 'practice', 'exam', 'exam-result', 'wrong', 'mine'];
  function showView(name) {
    VIEWS.forEach(function (v) { $('view-' + v).hidden = (v !== name); });
    document.querySelectorAll('.tab').forEach(function (tab) {
      tab.classList.toggle('active', tab.getAttribute('data-view') === name ||
        (name === 'exam-result' && tab.getAttribute('data-view') === 'exam'));
    });
    window.scrollTo(0, 0);
    if (name === 'home') renderHome();
    if (name === 'wrong') renderWrong();
    if (name === 'mine') renderMine();
  }
  document.querySelectorAll('.tab').forEach(function (tab) {
    tab.addEventListener('click', function () { showView(tab.getAttribute('data-view')); });
  });

  /* ---------- 首页 ---------- */
  function subjectStats(subject) {
    var total = 0, done = 0, correct = 0;
    QUESTIONS.forEach(function (q) {
      if (q.subject !== subject) return;
      total++;
      var a = store.answers[q.source_id];
      if (a) { done++; if (a.c) correct++; }
    });
    return { total: total, done: done, correct: correct };
  }
  function renderHome() {
    var answered = Object.keys(store.answers).length;
    var correct = 0;
    Object.keys(store.answers).forEach(function (k) { if (store.answers[k].c) correct++; });
    $('stat-total').textContent = QUESTIONS.length;
    $('stat-answered').textContent = answered;
    $('stat-rate').textContent = answered ? Math.round(correct / answered * 100) + '%' : '—';
    $('stat-wrong').textContent = store.wrong.length;
    $('progress-fill').style.width = QUESTIONS.length ?
      Math.round(answered / QUESTIONS.length * 100) + '%' : '0%';
    $('progress-note').textContent = answered ?
      ('已做 ' + answered + ' / ' + QUESTIONS.length + ' 题，答对 ' + correct + ' 题') :
      '还没开始刷题，从下面选一个科目开始吧';

    var html = '';
    SUBJECTS.forEach(function (s) {
      var st = subjectStats(s);
      var pct = st.total ? Math.round(st.done / st.total * 100) : 0;
      var rate = st.done ? Math.round(st.correct / st.done * 100) + '% 正确率' : '未开始';
      html += '<button class="subject-item" data-subject="' + esc(s) + '">' +
        '<div class="subject-name">' + esc(s) + '</div>' +
        '<div class="subject-meta">' + st.total + ' 道 · 已做 ' + st.done + ' 道</div>' +
        '<div class="subject-rate">' + rate + '</div>' +
        '<div class="subject-bar"><div style="width:' + pct + '%"></div></div>' +
        '</button>';
    });
    $('subject-list').innerHTML = html;
    document.querySelectorAll('.subject-item').forEach(function (btn) {
      btn.addEventListener('click', function () {
        var s = btn.getAttribute('data-subject');
        $('practice-subject').value = s;
        updatePracticeSetupNote();
        showView('practice');
      });
    });
  }

  /* ---------- 刷题 ---------- */
  var practice = {
    subject: SUBJECTS[0], mode: 'seq',
    order: [], idx: 0, answered: false, selected: null
  };
  function fillSubjectSelect() {
    var sel = $('practice-subject');
    sel.innerHTML = SUBJECTS.map(function (s) {
      return '<option value="' + esc(s) + '">' + esc(s) + '</option>';
    }).join('');
    sel.value = practice.subject;
  }
  function updatePracticeSetupNote() {
    var s = $('practice-subject').value;
    var st = subjectStats(s);
    $('practice-setup-note').textContent =
      s + ' 共 ' + st.total + ' 道，已做 ' + st.done + ' 道' +
      (st.done ? '（正确率 ' + Math.round(st.correct / st.done * 100) + '%）' : '') + '。';
  }
  $('practice-subject').addEventListener('change', updatePracticeSetupNote);
  document.querySelectorAll('#practice-mode .seg-btn').forEach(function (btn) {
    btn.addEventListener('click', function () {
      document.querySelectorAll('#practice-mode .seg-btn').forEach(function (b) { b.classList.remove('active'); });
      btn.classList.add('active');
      practice.mode = btn.getAttribute('data-mode');
    });
  });
  $('btn-start-practice').addEventListener('click', function () {
    var subject = $('practice-subject').value;
    var pool = QUESTIONS.filter(function (q) { return q.subject === subject; });
    if (!pool.length) { toast('这个科目暂无题目'); return; }
    practice.subject = subject;
    practice.order = practice.mode === 'rand' ? shuffle(pool) : pool;
    practice.idx = 0;
    $('practice-setup').hidden = true;
    $('practice-area').hidden = false;
    renderPracticeCard();
  });
  $('btn-practice-prev').addEventListener('click', function () {
    if (practice.idx > 0) { practice.idx--; renderPracticeCard(); }
  });
  $('btn-practice-next').addEventListener('click', function () {
    if (practice.idx < practice.order.length - 1) { practice.idx++; renderPracticeCard(); }
    else { toast('本组已刷完，可换科目或换随机再来一组'); }
  });

  /* 通用题目卡片：practice（即时判分）与 exam（先选后判）共用结构 */
  function buildCardHTML(q, opts) {
    opts = opts || {};
    var html = '<div class="card">' +
      '<div class="q-subject-tag">' + esc(q.subject) + '</div>' +
      '<div class="q-stem">' + esc(q.question) + '</div>' +
      '<div class="options">';
    ['A', 'B', 'C', 'D', 'E'].forEach(function (key) {
      var text = q.options[key];
      if (text == null || text === '') return;
      var cls = 'option';
      if (opts.reveal) {
        if (key === q.answer) cls += ' correct';
        else if (opts.selected === key) cls += ' wrong';
        else cls += ' dim';
      } else if (opts.selected === key) {
        cls += ' selected';
      }
      html += '<button class="' + cls + '" data-key="' + key + '"' +
        (opts.reveal ? ' disabled' : '') + '>' +
        '<span class="opt-key">' + key + '</span><span>' + esc(text) + '</span></button>';
    });
    html += '</div>';
    if (opts.reveal) {
      html += '<div class="explain' + (q.explanation ? '' : ' no-exp') + '">' +
        '<div class="explain-title">' +
        (opts.selected === q.answer ? '答对了' : '答错了，正确答案是 ' + q.answer) +
        '</div>' +
        (q.explanation ? esc(q.explanation) : '暂无解析') +
        '</div>';
    }
    html += '<div class="q-tools">' +
      '<button class="btn" data-tool="fav">' +
      (store.fav.indexOf(q.source_id) !== -1 ? '★ 已收藏' : '☆ 收藏') + '</button>' +
      '<button class="btn" data-tool="report">报错</button>' +
      '</div></div>';
    return html;
  }
  function bindCardTools(container, q) {
    container.querySelectorAll('[data-tool]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        if (btn.getAttribute('data-tool') === 'fav') {
          var i = store.fav.indexOf(q.source_id);
          if (i === -1) { store.fav.unshift(q.source_id); toast('已收藏'); }
          else { store.fav.splice(i, 1); toast('已取消收藏'); }
          saveStore();
          btn.textContent = store.fav.indexOf(q.source_id) !== -1 ? '★ 已收藏' : '☆ 收藏';
          btn.classList.toggle('on', store.fav.indexOf(q.source_id) !== -1);
        } else {
          openReportModal(q);
        }
      });
    });
  }
  function renderPracticeCard() {
    var q = practice.order[practice.idx];
    if (!q) return;
    $('practice-pos').textContent = '第 ' + (practice.idx + 1) + ' / ' + practice.order.length + ' 题';
    $('practice-subject-name').textContent = practice.subject +
      (practice.mode === 'rand' ? ' · 随机' : ' · 顺序');
    practice.answered = false;
    practice.selected = null;
    var card = $('practice-card');
    card.innerHTML = buildCardHTML(q, {});
    bindCardTools(card, q);
    card.querySelectorAll('.option').forEach(function (btn) {
      btn.addEventListener('click', function () {
        if (practice.answered) return;
        practice.answered = true;
        practice.selected = btn.getAttribute('data-key');
        recordAnswer(q, practice.selected === q.answer);
        card.innerHTML = buildCardHTML(q, { reveal: true, selected: practice.selected });
        bindCardTools(card, q);
        renderHomeStatsOnly();
      });
    });
  }
  function renderHomeStatsOnly() {
    /* 刷题时不重绘首页列表，只在回首页时刷新 */
  }

  /* ---------- 模拟考 ---------- */
  var exam = {
    size: 50, questions: [], idx: 0,
    answers: {}, startTs: 0, timer: null, elapsed: 0
  };
  document.querySelectorAll('#exam-size .seg-btn').forEach(function (btn) {
    btn.addEventListener('click', function () {
      document.querySelectorAll('#exam-size .seg-btn').forEach(function (b) { b.classList.remove('active'); });
      btn.classList.add('active');
      exam.size = parseInt(btn.getAttribute('data-size'), 10);
    });
  });
  $('btn-start-exam').addEventListener('click', function () {
    if (QUESTIONS.length < exam.size) { toast('题库数量不足'); return; }
    exam.questions = shuffle(QUESTIONS).slice(0, exam.size);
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
      if (exam.answers[q.source_id] != null) cls += ' answered';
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
      ' 题 · 已做 ' + Object.keys(exam.answers).length + ' 题';
    var card = $('exam-card');
    var selected = exam.answers[q.source_id];
    card.innerHTML = buildCardHTML(q, { selected: selected || null });
    bindCardTools(card, q);
    card.querySelectorAll('.option').forEach(function (btn) {
      btn.addEventListener('click', function () {
        exam.answers[q.source_id] = btn.getAttribute('data-key');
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
      var ok = exam.answers[q.source_id] === q.answer;
      if (ok) score++;
      per[q.subject] = per[q.subject] || { total: 0, correct: 0 };
      per[q.subject].total++;
      if (ok) per[q.subject].correct++;
      recordAnswer(q, ok);
    });
    var seconds = Math.floor((Date.now() - exam.startTs) / 1000);
    store.exams.unshift({
      date: Date.now(), total: total, score: score,
      seconds: seconds, per: per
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
    $('result-time').textContent = '用时 ' + fmtTime(seconds) + ' · ' + fmtDate(Date.now());
    var rows = '';
    Object.keys(per).sort(function (a, b) { return per[b].total - per[a].total; })
      .forEach(function (s) {
        var p = per[s];
        rows += '<div class="result-subject-row"><span>' + esc(s) + '</span><span>' +
          p.correct + ' / ' + p.total + '（' + Math.round(p.correct / p.total * 100) + '%）</span></div>';
      });
    $('result-subjects').innerHTML = rows;
    showView('exam-result');
    renderReview('all');
  }
  var reviewState = { filter: 'all', shown: 0 };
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
      if (filter === 'wrong') return exam.answers[q.source_id] !== q.answer;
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
      var ua = exam.answers[q.source_id];
      var ok = ua === q.answer;
      html += '<div class="review-item' + (ok ? '' : ' wrong-item') + '">' +
        '<div class="review-flag ' + (ok ? 'ok' : 'bad') + '">' +
        '第 ' + (exam.questions.indexOf(q) + 1) + ' 题 · ' +
        (ok ? '答对了' : '答错了，你选了 ' + (ua || '未作答') + '，正确答案是 ' + q.answer) +
        '</div>' +
        '<div class="q-subject-tag">' + esc(q.subject) + '</div>' +
        '<div class="q-stem">' + esc(q.question) + '</div>' +
        '<div class="options">';
      ['A', 'B', 'C', 'D', 'E'].forEach(function (key) {
        var text = q.options[key];
        if (text == null || text === '') return;
        var cls = 'option';
        if (key === q.answer) cls += ' correct';
        else if (ua === key) cls += ' wrong';
        else cls += ' dim';
        html += '<button class="' + cls + '" disabled>' +
          '<span class="opt-key">' + key + '</span><span>' + esc(text) + '</span></button>';
      });
      html += '</div><div class="explain' + (q.explanation ? '' : ' no-exp') + '">' +
        '<div class="explain-title">解析</div>' +
        (q.explanation ? esc(q.explanation) : '暂无解析') + '</div></div>';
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
  var wrongPractice = { order: [], idx: 0 };
  function renderWrong() {
    $('wrong-count').textContent = '错题 ' + store.wrong.length + ' 道';
    $('btn-practice-wrong').disabled = !store.wrong.length;
    var list = $('wrong-list');
    if (!store.wrong.length) {
      list.innerHTML = '<div class="empty-note">错题本是空的，做错的题会自动收进来</div>';
      return;
    }
    var html = '';
    store.wrong.slice(0, 100).forEach(function (sid) {
      var q = BY_ID[sid];
      if (!q) return;
      html += '<div class="list-item"><div class="q-subject-tag">' + esc(q.subject) + '</div>' +
        '<div class="q-stem">' + esc(q.question) + '</div>' +
        '<div class="list-answer">正确答案：<b>' + esc(q.answer) + '</b> ' +
        esc(q.options[q.answer] || '') + '</div>' +
        '<div class="list-meta">' + (q.explanation ? esc(q.explanation).slice(0, 90) : '暂无解析') + '</div>' +
        '<div class="list-actions"><button class="btn small" data-remove="' + sid + '">移出</button></div></div>';
    });
    if (store.wrong.length > 100) html += '<div class="empty-note">只显示前 100 道，共 ' + store.wrong.length + ' 道</div>';
    list.innerHTML = html;
    list.querySelectorAll('[data-remove]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        var sid = parseInt(btn.getAttribute('data-remove'), 10);
        var i = store.wrong.indexOf(sid);
        if (i !== -1) store.wrong.splice(i, 1);
        saveStore();
        renderWrong();
        toast('已移出错题本');
      });
    });
  }
  $('btn-practice-wrong').addEventListener('click', function () {
    if (!store.wrong.length) { toast('错题本是空的'); return; }
    var pool = store.wrong.map(function (sid) { return BY_ID[sid]; })
      .filter(function (q) { return !!q; });
    practice.subject = '错题本';
    practice.order = pool;
    practice.idx = 0;
    showView('practice');
    $('practice-setup').hidden = true;
    $('practice-area').hidden = false;
    $('practice-subject-name').textContent = '错题本 · 答对即移出';
    renderPracticeCard();
  });

  /* ---------- 收藏 ---------- */
  function renderFavList() {
    var list = $('fav-list');
    if (!store.fav.length) {
      list.innerHTML = '<div class="empty-note">还没有收藏，做题时点“收藏”即可收进来</div>';
      return;
    }
    var html = '';
    store.fav.forEach(function (sid) {
      var q = BY_ID[sid];
      if (!q) return;
      html += '<div class="list-item"><div class="q-subject-tag">' + esc(q.subject) + '</div>' +
        '<div class="q-stem">' + esc(q.question) + '</div>' +
        '<div class="list-answer">正确答案：<b>' + esc(q.answer) + '</b> ' +
        esc(q.options[q.answer] || '') + '</div>' +
        '<div class="list-actions"><button class="btn small" data-unfav="' + sid + '">取消收藏</button></div></div>';
    });
    list.innerHTML = html;
    list.querySelectorAll('[data-unfav]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        var sid = parseInt(btn.getAttribute('data-unfav'), 10);
        var i = store.fav.indexOf(sid);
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
          ' · 用时 ' + fmtTime(e.seconds) + '</div>' +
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
        var q = BY_ID[r.sid];
        return '<div class="list-item"><div class="list-meta">' + fmtDate(r.time) +
          ' · ' + esc(r.reason) + (r.note ? ' · ' + esc(r.note) : '') + '</div>' +
          '<div class="q-stem">' + esc(q ? q.question : ('题目 ' + r.sid)) + '</div></div>';
      }).join('');
    }
  }
  $('btn-export-reports').addEventListener('click', function () {
    if (!store.reports.length) { toast('还没有报错记录'); return; }
    var blob = new Blob([JSON.stringify(store.reports, null, 2)], { type: 'application/json' });
    var a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = 'tcm-error-reports.json';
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
    ['tcm_answers', 'tcm_wrong', 'tcm_fav', 'tcm_reports', 'tcm_exams'].forEach(function (k) {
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
      sid: reportQ.source_id,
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
  fillSubjectSelect();
  updatePracticeSetupNote();
  if (!QUESTIONS.length) {
    $('subject-list').innerHTML = '<div class="empty-note">题库加载失败：data/questions.js 未找到或为空</div>';
  }
  renderHome();
})();
