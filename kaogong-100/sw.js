/* 考公学习 · 反复学 — offline cache */
var CACHE = 'kaogong100-v132'; /* v132:零基础样板15屏(申论9+资料6点选无空白写/申5例子先行/资料今年去年/术语最后/范文仿写点选) */ /* v130:教学P0+KG130机制内联/题包v7(3196题计分2159)/门禁隔离1814并集2942/解析补246/计数41105计分38163 */ /* v129:题包v6(1196题计分856/河南组卷)/66课独立步未露面题兜底+38课对口映射/答错错1次提示再选/死按钮修复/计数39802计分38653/术语人话/同步码不回填 */ /* v127:教学脚手架渐退/资料8压6/公式卡/补救环/工具压屏/复测≤7/题包v3去重447/UI消空白适配 */ /* v126:河南模拟+补充题库(qid错题键统一/bundle version覆盖旧包/入口文案) */ /* v124:卡片化层级/首页主卡课程卡工具2列/河南模拟合进题库/课程三段/计数统一派生模考计已做 */ /* v123:河南模拟解析清洗/方格100格双校验/多选实际勾选/河南错题只存题号/计数同源/河南模拟题包预缓存/进度14步口径/范文仿写/英文人话化 */ /* v118:申论方格答题卡并入书写屏(每行25格/输入同步/占格与字数对应,判分草稿不变)  v105:续学入口优先+分步示范模仿填空+同步重试清黄字按钮反馈 v104:公式图保留不剥离+坏公式题隔离+私教同课去重 v103:把握度/错因大按钮52px等宽选中高亮+答后解析完整不截断短解析分步讲解兜底 v102:四项推荐(8选项字母A-H隔离标签/复测统一1/3/7/14失败退一档/教学五条:三级提示不计独立+自报错因先行+二稿回显四步+把握度理由+复测不预告错因) v101:私教计分题未标把握度选项置灰强提示(今天训练点不动) v100:共行恢复默认关(每台隔离,显式勾选才互通) v99:共行互通默认开(已回退) v98:D1申论入口直达(今日带练审题四步/诊断对症/六类短训首屏/二稿空态可点/自评存一稿+二稿卡常驻/写作页审题四步+加工五步同屏/练习页已做文案) v97:D2退出结算已答题(错题入本)+D3学习进度整行节点/错题本空状态入口/展开文案 v96:申论P0五项(私教首屏/带练链支架/六类短训/分层批改证据账本逐字校验/二稿1-3-7-14阶梯+陌生复测)+经验树精简为学习进度(砍轮回开新轮,节点全可点,错题红标整行)+二级留白收紧 v94:录屏验收同步(示范选错标红/讲解展开其余步去重/官方原文明示) v93:P0同步止血(GET熔断/CAS/细粒度合并/因果墓碑/schema v6/quality-index SWR动态治理名单/同步前快照) v92:二稿diff闭环+批改严格校验+提示词规范+错因动作映射+回归测试 */ /* v90: 2026-12-23 零期+P0(未知字段透传/墓碑合并/共行改码/coach备份/模考把握度落盘/weakKp诊断直达/复测未见新题优先回退标注) v89:间距修复 v88: 2026-12-23 GPT审查+三家审查材料加工(五步示范/短写产出关键词判定3套轮换/错因查漏自动推荐/好句对照/六类非模板动词句结合主语语境查漏扩项) v87: 2026-12-23 Keenable搜公开教学+三家审查原创改写(申论要素标签/动词句找做法/定输出任务单只写要的部分/查漏加要素错配与字数项/动手练加2题,拒绝宁多勿漏) v86: 2026-12-23 周优化(SW导航缓存修复:ciyu/coach等子页不再覆盖index.html离线缓存,旧缓存随版本升级清除) v80: 2026-12-22 申论审题第一步(写前三问判题型/圈限定/分段找点,一次一问答错重选,审题卡带入初写+查漏首项) v77: 2026-12-22 防背答案(示范模仿变式独立每轮换题轮换+选项洗牌,种子锁定续学,顺序依赖选项锁定,解析选X清洗) v76: 2026-12-22 教学改进(诊断分流+方法三步/示范先预测/把握度蒙对不算/错题写纠错句/独立门禁/申论清单逐项+重写对照/复测失败降级/题库抽题续学稳定) v74: 2026-12-22 B站抖音静音采样原创改写卡(图推拆元素/资料结构阅读/申论机制/逻辑填空搭配,插入对应私教课讲解后示范前,未看满如实标) v73: 2026-12-22 P0修(资料材料展示/提示不跳题/复测逐阶段/日期补零/申论不自动过)+v72 UI精修(私教选项卡片/复测小条只第一步/讲解解析分段限宽/首页减密/经验树空状态/刷题防重叠/结课分段/禁用态明显) v69: 2026-12-22 GPT全盘试点3课14天(L3/L9/L13,35分钟带做,模仿2变式3独立5逐题批改,掌握度M门禁,1/3/7/14复测,每日120编排)  v67: 2026-12-22 P0单结论冲突16道四方仲裁(改键2/解析重写11) v66: 2026-12-21 GPT教学五项(苏格拉底卡/错题7类错因+变式/每日独立验收5题选理由/申论追问≤2轮只查漏/经验树L0-L4+红点)+暂停续学resume首屏继续上次; v64: 2026-12-21 范文全文整卡(真题展开内嵌/官方整卡外链+OF兜底)+五页精简查重(每页核心卡+入口≤4/列表折叠3条/66课自然序/申论分页/B站截断); v60: 2026-12-21 每日范文28卡(daily-essays-v1.json走SWR)+申论页顶部卡/仿写门槛/7天回看; v59: 2026-12-21 %断行真修(U+2060遍历+nowrap)+主题残留收口(手动全变量/color-scheme/去!important锁色); v58: 2026-12-21 B站卡点卡只展开总结(仅去B站看跳转)+主题深色被v50!important锁浅色修复+首页去分类刷题入口+申论只留一个AI批改/Key只在我的(无Key引导)+%断行补.rev-why等; v55: 2026-12-21 时政缓存秒开（有缓存先渲染、后台更新条数变了才重画）+ 四方首跑 */   /* v40: 2026-12-20 全面测试修复：答题中途选错因交卷后保留（原只写已入本错题、即时判分时丢失）、背题结束不弹未答交卷确认、错题重做再错更新错因；v39: 2026-12-20 去掉100天计划表，改反复学·轮回经验树法（轮次/经验树/红标弱项/今日任务按进度生成）；   /* v32: 2026-12-16 解析区flex顺序修复、模考自动保存防丢、练习未答交卷确认、OTA成功后记版本、manifest走SWR；同日周优化：指南数据来源题量改对（39,276/资料3,673）、删死代码 dsKey；v31: 2026-12-15 对标粉笔小修：模考倒计时按截止时刻（后台/锁屏真实计时）、暂停遮题停表、最后5分钟变红提醒、答题卡图例+跳第一道未答+小题量也有、练习上一题回看、错题复盘全呈现、再考一次按卷型分发（修真题卷/自定义卷/回看页必失败）、自定义卷过关线按题量一半、续考保留标记与用时、全卷解析图片懒加载；   /* v30: 2026-12-15 模考倒计时修复（showView 进答题页不清计时）、申论占位题加载失败停循环+提示、首屏延后预取；SW：申论索引改 SWR、导航成功回填缓存；   /* v29: 2026-12-14 真坏题558道跳出练习池、填词空白补下划线；   /* v28: 2026-12-14 OTA 热更新（Capgo 手动模式）+ data 远程兜底；   /* v27: 2026-12-14 长列表 content-visibility+分片渲染、空闲预取申论、输入框16px、overscroll；   /* v26: 2026-12-14 图标改内嵌 data URI（不再依赖 Supabase 存储）、meta mobile-web-app-capable、密码框包 form；   /* v25: 2026-12-11 申论页签按题型分 24 类（题干关键词规则，index.html 内分类；data 文件未动）；v24: 2026-12-11 申论扩至 3,566 道（第二批 893 套已并入，范文全文改拆两文件 essay-fulltexts-1/2.json，须清旧缓存）；v23: 2026-12-11 申论写作扩至 181 道，data/essay-fulltexts.json 已更新（cache-first，须清旧缓存）；v22: 2026-12-05 课程页/解析回看/申论写作顶栏安全区（index.html §36：#view-player 裸 .crumb 加 env + html.android 兜底） — old v21 cache is purged on activation; images load from the user's own Supabase on first view, then cached here for offline use */
var PRECACHE = ['index.html', 'data/manifest.json', 'data/iso-bundle.json']; /* 河南模拟+补充题库题包首开离线可用 */
self.addEventListener('install', function (e) {
  e.waitUntil(caches.open(CACHE).then(function (c) { return Promise.all(PRECACHE.map(function (u) { return c.add(u).catch(function () {}); })); }).catch(function () {})); /* 逐个预缓存:单个失败不拖垮整包 */
  self.skipWaiting();
});
self.addEventListener('activate', function (e) {
  e.waitUntil(caches.keys().then(function (keys) {
    return Promise.all(keys.filter(function (k) { return k !== CACHE; }).map(function (k) { return caches.delete(k); }));
  }));
  self.clients.claim();
});
self.addEventListener('fetch', function (e) {
  if (e.request.method !== 'GET') return;  /* let POST etc. pass through; caches.match would reject */
  var url = e.request.url;
  var isData = url.indexOf('/data/') !== -1;
  var isImg = url.indexOf('supabase.co/storage/v1/object/public/kaogong-img/') !== -1;
  var isShizheng = url.indexOf('/data/shizheng.json') !== -1 || url.indexOf('/data/bilibili-path.json') !== -1 || url.indexOf('/data/shenlun-tutorial.json') !== -1; /* 时政快照常更新：后台刷新，下次打开即新版，不用升缓存名 */
  var isEssayIndex = url.indexOf('/data/essays-index.json') !== -1 || url.indexOf('/data/manifest.json') !== -1 || url.indexOf('/data/daily-essays-v1.json') !== -1 || url.indexOf('/data/quality-index.json') !== -1 || url.indexOf('/data/iso-bundle.json') !== -1; /* v126:题包走SWR,新版bundle后台刷新、下次打开按version覆盖旧包 */ /* v30：申论索引同理走 SWR，索引重生成不用等升缓存名，避免占位与全文对不上 */
  if (isShizheng || isEssayIndex) {
    /* stale-while-revalidate：有缓存先给缓存，同时后台拉新版写进缓存；没缓存就等网络，断网回缓存 */
    e.respondWith(caches.match(e.request).then(function (hit) {
      var net = fetch(e.request).then(function (res) {
        if (res && res.ok) {
          var copy = res.clone();
          caches.open(CACHE).then(function (c) { c.put(e.request, copy); }).catch(function () {});
        }
        return res;
      }).catch(function () { return hit || null; });
      if (hit) { e.waitUntil(net); return hit; }
      return net;
    }));
  } else if (isData || isImg) {
    e.respondWith(caches.match(e.request).then(function (hit) {
      if (hit) return hit;
      return fetch(e.request).then(function (res) {
        if (res && res.ok) {
          var copy = res.clone();
          caches.open(CACHE).then(function (c) { c.put(e.request, copy); }).catch(function () {});
        }
        return res;
      }).catch(function () { return caches.match(e.request); });
    }));
  } else if (e.request.mode === 'navigate') {
    /* v30：导航拉到新版顺手回填缓存，断网打开的也是最近一版，不再是首次 precache 的旧版。
       v86 修：只有 App 首页（目录或 index.html）才回填 'index.html'；ciyu.html/coach.html
       等子页按自身地址缓存，否则点过背诵手册后离线打开 App 会变成词语页。 */
    var path = '';
    try { path = new URL(url).pathname; } catch (err) {}
    var isAppHome = path.charAt(path.length - 1) === '/' || /\/index\.html$/.test(path);
    e.respondWith(fetch(e.request).then(function (res) {
      if (res && res.ok) {
        var copy = res.clone();
        caches.open(CACHE).then(function (c) { c.put(isAppHome ? 'index.html' : e.request, copy); }).catch(function () {});
      }
      return res;
    }).catch(function () {
      return caches.match(isAppHome ? 'index.html' : e.request).then(function (hit) {
        return hit || caches.match('index.html');
      });
    }));
  } else {
    e.respondWith(fetch(e.request).catch(function () { return caches.match(e.request); }));
  }
});
