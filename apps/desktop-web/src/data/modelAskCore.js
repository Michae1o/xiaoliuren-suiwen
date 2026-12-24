/* modelAskCore.js —— 「让模型解卦」那条链唯一一份：设置读取 · 请求 · 流式读取 · 落笔 · 补进记录。
 *
 * 来源（**逐字**）：上游 `(upstream)`，sha256[:16] = 56c9970ea6be9bfa
 *   loadSet L2063–2068 · apiURL L2253–2257 · hdr L2258–2262 · payloadOf L2263–2267 ·
 *   needsKey L2268–2272 · readSSE L2274–2300 · askModel L2319–2370 · recAskHtml L2833–2843
 *
 * 为什么要有它：变更记录 砍段时这一整块没搬进新仓
 *   ⇒ 产物里 `window.askModel` 不存在 ⇒ DivinationPane 的守卫式调用静默什么都不做（不报错）。
 *   `recAskHtml` 同一批丢的 ⇒ 记录行里那块「接着问」区（`r.ans === 'model'` 时）渲染成空。
 * 自由变量现在**全部走本仓/包内**（不再经 window）：
 *   plainAll + SYS → 包 `@xlr/shared-judgment`（plainAll 在 plain-text.js；SYS 在 prompt.js）
 *   DEF → settingsCore.js · renderDoc/esc → docRender.js
 *   updateCaseDuanci/markModelAnswered → recordsStore.js
 * ⛔ 别再退回 window.xxx；也别在这里再抄一份 `plainAll`（那是 R4 要防的「判据副本」）。
 */
import { plainAll, SYS, zhi, buildBlocks as pkgBuildBlocks, followupUser as pkgFollowupUser } from '@xlr/shared-judgment';
/* ★ 「问着…」不要文字，换成**开屏那款液态太极**（含从按钮到太极的过渡）。
   markup 当时直接 import 复用开屏那一份（`splashMarkup.js`，零复制）。
   ⇒ 桌面端也换成**手机端同款位图徽章**（`askTaijiImg.js`，两端各存一份逐字节相同的 PNG ——
     `check-isolation` 的 R1/R3 不许跨 app import），尺寸同步抬到 **44 太极 / 48 按钮**。
     **开屏那份画稿一字未动**（变更记录 的纯黑白口径照旧）。 */
import { ASK_TAIJI_IMG_MARKUP } from '../components/askTaijiImg.js';
import { SettingsCore } from './settingsCore.js';
/* ★ 地址换算 / 请求头 / 正文形状 / 流式增量 / 非流式正文，全走 llmEndpoint 一处
   （智谱官方地址在网页版与安卓上要换成本站中转；Anthropic 协议地址要换形状）。 */
import { endpoint as epOf, headers as hdrsOf, payload as pyOf, deltaOf, textOf, IS_TAURI, isLocalBase, trimJudgeInjection, isCtxOverflow, localCtxHint } from './llmEndpoint.js';
/* 真正发请求那一下住 src/llm/（`src/data/**` 不许出现网络原语，见该文件头） */
import { fetchLLM } from '../llm/llmFetch.js';
import { renderDoc, htmlEsc as esc } from './docRender.js';
import { RecordsStore } from './recordsStore.js';
import { ReviewCore } from '../review/reviewCore.js';   /* ruleBlock / reviewBlock：源里那两条钩子 */
import { ensureChips } from './askBoxUi.js';

var DEF = SettingsCore.DEF;   /* loadSet() 的兜底默认值——与设置界面同一份（一处定义） */
var updateCaseDuanci = RecordsStore.updateCaseDuanci, markModelAnswered = RecordsStore.markModelAnswered;

/* ★ 声明差异（唯一 1 处，实测三次）：源里那个 `plainAll` 调用 **不带参**、内部自己读
   `window.__ctx` / `window.__blocks`；包内那份（`@xlr/shared-judgment` 的 plain-text.js）是
   **三参纯函数** `plainAll(c, B, hooks)`，其中：
     · `B` 要的是「块」形状 `{n, t, items:[{lb,tx}]}`（第 23–29 行按 `b.items.forEach` 读）
     · `hooks` 取 `ruleBlock()` / `reviewBlock()`（第 30–37 行，**可省**但不是可有可无：准则那一块
       排在一般判据前面，漏了模型就看不到用户已确认的准则）
   ⇒ 这里按包内签名喂上：`B` 用 `window.__blocks`，形状不对就现搭（`buildBlocks`）；钩子走 `ReviewCore`。
   ⛔ 别再往这里塞第二份 plainAll 实现（那是 R4 要防的「判据副本」，实测会被链拦下）。 */
function plainAllOf() {
  var c = window.__ctx, B = window.__blocks;
  if (!Array.isArray(B) || !B.length || !B[0] || !Array.isArray(B[0].items)) B = pkgBuildBlocks(c);
  return plainAll(c, B, { ruleBlock: ReviewCore.ruleBlock, reviewBlock: ReviewCore.reviewBlock });
}

function loadSet() {
  var s = {};
  try { s = JSON.parse(localStorage.getItem('xlr-llm') || '{}') || {}; } catch (e) { s = {}; }
  for (var k in DEF) if (s[k] === undefined) s[k] = DEF[k];
  return s;
}

/* ===== 本机模型专用：注入量压一档（云端不动）=====
   压的只有「六宫属性 · 类象 · 备查」这一节（落宫留全量，其余五宫只留核心那一行）；
   判据规则、本类断法、所问、卦体一律不动。工具本体在 llmEndpoint（解卦/接着问/复盘共用）。 */

/* 这一次要发出去的判据正文：本机压一档，云端原样 */
function judgeText() {
  var c = window.__ctx, full = plainAllOf();
  return isLocalBase(loadSet().base) ? trimJudgeInjection(full, c && c.g3) : full;
}

/* ★ 这三支改成薄壳、转发给 llmEndpoint（行为比以前多两件事：
   ① 非 Tauri（网页版 / 安卓）里智谱官方地址换成本站中转；② 带 /anthropic 的地址走 Anthropic 形状）。
   签名里 `proxy` 那一参换成 `ep`（endpoint() 的返回值），调用点已同步。 */
function apiURL() { return epOf(loadSet()); }

function hdr(s, ep) { return hdrsOf(s, ep); }

function payloadOf(s, msgs, stream, maxTokens) { return pyOf(s, msgs, stream, maxTokens); }

function needsKey(s) {
  if (!s.model || !s.base) return '还没配模型。点右上角「设置」。';
  if (s.wire === 'direct' && !s.key && !/localhost|127\.0\.0\.1/.test(s.base)) return '直连需要 API Key，请在「设置」里填。';
  return '';
}

function readSSE(resp, onDelta) {
  return new Promise(function (resolve, reject) {
    var reader = resp.body.getReader(), dec = new TextDecoder(), buf = '';
    (function pump() {
      reader.read().then(function (r) {
        if (r.done) { resolve(); return; }
        buf += dec.decode(r.value, { stream: true });
        var i;
        while ((i = buf.indexOf('\n')) >= 0) {
          var line = buf.slice(0, i).replace(/\r$/, '').trim();
          buf = buf.slice(i + 1);
          if (!line || line.charAt(0) === ':') continue;
          if (line.indexOf('data:') === 0) {
            var d = line.slice(5).trim();
            if (d === '[DONE]') { resolve(); return; }
            try {
              var j = JSON.parse(d);
              var t = deltaOf(j);          /* ★ OpenAI 与 Anthropic 两种流式事件都认 */
              if (t) onDelta(t);
            } catch (e) { }
          }
        }
        pump();
      }, reject);
    })();
  });
}

function askModel() {
  var c = window.__ctx;
  if (!c) return;
  var s = loadSet();
  var doc = document.getElementById('doc'), stat = document.getElementById('stat'), btn = document.getElementById('btnSolve');   /* ★ 声明差异：源里是早期实现的 `btnAsk`；本仓 React 版这颗按钮 id = `btnSolve`（实测产物里只有它） */
  var bad = needsKey(s);
  if (bad) { doc.innerHTML = '<span style="color:var(--bad)">' + esc(bad) + '</span>'; return; }

  var sysC = SYS, usrC = '请按格式解这一卦：\n\n' + judgeText();
  var LOCAL = isLocalBase(s.base);
  /* ★ 结果部分要能解三宫具象——勾了三宫具象时，
     断辞里要把三盘读出来再合回落宫（不显示依据，但解读要有它）。 */
  if (c.withXiang) usrC += '\n\n【附】这一卦带三宫具象：请在断辞里把三盘读出来（前因 → 中段 → 后果），再合回落宫；只读象、不越出这一卦。';
  var ep = apiURL();
  btn.disabled = true; btn.textContent = '解卦中…';
  stat.textContent = '模型推演中 · 请稍候';
  window.__md = '';
  var t0 = Date.now();

  var waitNormal = [
    '夜观天象，细参气机',
    '静心起念，推演六宫',
    '察体用生克，候时而断',
    '观象玩辞，细辨吉凶',
    '拨云见雾，寻迹落宫',
    '三宫已定，正在细推',
    '凝神静气，以象观事',
    '顺时察微，斟酌断辞',
    '五行流转，静候落子',
    '起念已成，细察应期',
    '审时度势，参悟此局',
    '气机初动，正待落笔',
    '虚静观复，细核盘象',
    '执象而推，稍候片刻'
  ];
  var waitGold = [
    '灵光忽现，气机豁然贯通',
    '心念相感，此局机锋已明',
    '天机微露，正合此时落笔',
    '一念通明，象意自此而显',
    '云开月见，此卦脉络已清',
    '气机朗照，灵犀一点即通'
  ];
  var isGolden = Math.random() < 0.15;
  var waitIdx = Math.floor(Math.random() * (isGolden ? waitGold.length : waitNormal.length));
  var waitTimer = null;
  function renderWait(burst) {
    var txt = isGolden ? waitGold[waitIdx % waitGold.length] : waitNormal[waitIdx % waitNormal.length];
    /* 灵光一现：触发时 ::before 漫起横向淡金雾气（雾纹理）；字面继续金光扫过 */
    doc.innerHTML =
      '<div class="xlr-wait' + (isGolden ? ' gold' : '') + (burst ? ' burst' : '') + '">' +
        '<div class="xlr-wait-row">' +
          '<span class="xlr-wait-text">' + esc(txt) + '</span>' +
        '</div>' +
        (isGolden ? '<div class="xlr-wait-sub">灵光一现 · 气机正合</div>' : '') +
      '</div>';
  }
  function stopWait() {
    if (waitTimer) { clearInterval(waitTimer); waitTimer = null; }
  }
  renderWait(isGolden);
  waitTimer = setInterval(function () {
    if (window.__md) { stopWait(); return; }
    var burstNow = false;
    if (!isGolden && Math.random() < 0.06) {
      isGolden = true;
      burstNow = true;
      waitIdx = Math.floor(Math.random() * waitGold.length);
    } else {
      var len = isGolden ? waitGold.length : waitNormal.length;
      waitIdx = (waitIdx + 1 + Math.floor(Math.random() * Math.max(1, len - 1))) % len;
    }
    renderWait(burstNow);
  }, 2500);

  fetchLLM(s, [{ role: 'system', content: sysC }, { role: 'user', content: usrC }], true, 8192)
    .then(function (resp) {
      if (!resp.ok) return resp.text().then(function (t) { throw new Error('HTTP ' + resp.status + ' ' + String(t).slice(0, 260)); });
      if (!resp.body || !resp.body.getReader) {
        return resp.json().then(function (j) {
          stopWait();
          window.__md = textOf(j) || '(空响应)';
          doc.innerHTML = renderDoc(window.__md);
        });
      }
      return readSSE(resp, function (d) {
        stopWait();
        window.__md += d;
        doc.innerHTML = renderDoc(window.__md) + '<span class="cur"></span>';
      }).then(function () { stopWait(); doc.innerHTML = renderDoc(window.__md); });
    })
    .then(function () {
      stopWait();
      var sec = ((Date.now() - t0) / 1000).toFixed(1);
      stat.textContent = '模型 ' + s.model + ' · 用时 ' + sec + ' 秒 · 连接方式：' + (ep.proxy ? '本地中转' : (LOCAL ? '本机直发' : '浏览器直连'));
      var ab = document.getElementById('askBox');
      if (ab) ab.classList.remove('off');   /* ★ 解过卦之后，「接着问」才出现 */
      updateCaseDuanci();                    /* ★ 自动记录的那一卦：补上断辞 */
      markModelAnswered();                   /* ★ 记录标记：模型解过（记录页「接着问」门槛） */
      fetchFollowSuggestions(window.__ctx, window.__md, window.__askSeq | 0);
    })
    .catch(function (e) {
      stopWait();
      var m = String(e && e.message || e);
      /* ★ 本机模型：上下文超限只说一句，其余不铺 */
      if (LOCAL && isCtxOverflow(m)) {
        doc.innerHTML = '<span style="color:var(--bad)">' + localCtxHint(sysC, usrC) + '</span>';
        return;
      }
      /* 本机模型太慢/被掐断：一句话说清是我们等超时了，不是它报错 */
      if (LOCAL && /decoding response body|timed out|timeout|超时/i.test(m)) {
        doc.innerHTML = '<span style="color:var(--bad)">本机模型生成超时（等了 15 分钟还没跑完）。换个更小的模型，或把 GPU offload 拉满、上下文降到 16K 再试。</span>';
        return;
      }
      /* ★ （已定的口径）：「无法连接。请检查网络设置，或更换供应商。
         」—— 网络层失败不甩 Failed to fetch，
         HTTP 错误（Key 错 / 余额不足）保留服务商原话。
         ★ 设置里「联系」并入「关于」、那一栏已删 ⇒ 文案改指【关于】。 */
      var netFail = !ep.proxy && /Failed to fetch|NetworkError|Load failed|网络/i.test(m);
      doc.innerHTML = '<span style="color:var(--bad)">' + (netFail ? '无法连接。' : '调用失败：' + esc(m)) + '</span>' +
        '<div class="warn" style="margin-top:10px">请检查网络设置，或更换供应商。</div>';
    })
    .then(function () { stopWait(); btn.disabled = false; btn.textContent = '让模型解卦'; });
}

function recAskHtml(r) {
  var h = '';
  (r.thread || []).forEach(function (it) {
    h += '<div class="ask-item"><div class="ask-q">' + esc(it.q) + '</div><div class="ask-a">' + renderDoc(it.a || '') + '</div></div>';
  });
  h += '<div class="ask-line">' +
       '<input type="text" data-askq="' + r.id + '" autocomplete="off" placeholder="在这个卦里，〔谁／什么事〕怎么样？">' +
       '<button class="btn sm pri" type="button" data-askgo="' + r.id + '">问</button></div>' +
       '<div class="ask-note" data-asknote="' + r.id + '"></div>';
  return h;
}

/* ============================================================================
 * 「接着问」（结果页：输入框 + 按钮 + 回车）—— 2026-10-15 (会话)补搬（登记 变更记录）
 *
 * 来源（**逐字**）：上游 `apps/mobile-web/chunks/a10.html`（**进产物的那份**）
 *   plainCore L333–337 · followupUser L339–360 · streamAsk L362–387 · runFollowup L389–393 ·
 *   noModelAskHint L610–613 · threadMerge L616–624 · persistThread L626–635 · askMore L638–662 ·
 *   事件委托（click L755–769 / keydown L770–776）
 *
 * 为什么补：报「接着问的视觉倒是没问题，但是点了按钮没用，而且也不支持回车提交」——
 *   实测本仓只有 `showCore.js` 里那段 HTML（`#askBox`/`#askQ`/`#btnAskMore` 都在），
 *   **没有任何人在听这两个事件**（早期版本靠 a10.html 末尾那两条 document 委托）。
 *
 * ★ 声明差异（3 处，逐条注明）：
 *   ① 委托里 `btnNew → newCast()` 那条**不搬** —— 本仓已由 `DivinationPane.jsx` 的 React `onClick` 接；
 *      再搬一份会让同一个动作跑两遍。
 *   ② `askXiang` / `openRecAsk` / `recAskGo` **本批未搬**（三宫具象 / 记录页那条，登记 变更记录）⇒
 *      锚点保留、用 `typeof … === 'function'` 守卫（未接时静默跳过，不抛错）。
 *   ③ `loadCases/saveCases` 从 `RecordsStore` 取（本模块已 import 它）；取不到时退化为空操作
 *      —— 早期版本读的是 legacy 全局，本仓没有那套全局。
 * ========================================================================== */

/* L333–337 逐字 */
function plainCore(c, B) {
  var oc = window.__ctx, ob = window.__blocks;
  window.__ctx = c; window.__blocks = B;
  try { return plainAllOf(); } finally { window.__ctx = oc; window.__blocks = ob; }   /* ★ 声明差异 ④（2026-10-15 修）：早期版本这里是**零参** `plainAll()`（早期实现的全局版，从 window 读卦）；本仓 `plainAll` 是包内**三参纯函数** `plainAll(c,B,hooks)` —— 照旧搬会传进 undefined、它去读 `c.q` 就抛「Cannot read properties of undefined (reading 'q')」。⇒ 走本模块已有的三参适配器 `plainAllOf()`（它读 window.__ctx/__blocks，并在形状不对时现搭 buildBlocks）。 */
}

/* L339–360 逐字（规格 v2 §5 补两处：判据整段放最前、当时的断辞别漏 —— 断辞取本次解卦落下的 window.__md） */
function followupUser(c, B, thread, q) {
  /* ★ 内容只有一份：包内 followup.js（桌面/安卓/iOS/小程序共用）。这里只负责喂料与清洗。 */
  var th = (thread || []).map(function (it) {
    return { q: it.q, a: String(it.a || '').replace(/<[^>]+>/g, '') };
  });
  var du = (typeof window !== 'undefined' && window.__md) || '';
  var judge = plainCore(c, B);
  /* 本机模型注入量压一档（与解卦同口径）；云端原样 */
  if (isLocalBase(loadSet().base)) judge = trimJudgeInjection(judge, c && c.g3);
  return pkgFollowupUser({
    judgeText: judge,
    duanci: String(du).replace(/<[^>]+>/g, ''),
    thread: th,
    q: q
  });
}

/* L362–387 逐字 */
function streamAsk(userText, elA, onDone) {
  var s = loadSet(), ep = apiURL(), answer = '';
  var LOCAL = isLocalBase(s.base);
  var sysAsk = SYS;
  var askPhrases = [
    '细参前卦，斟酌断辞',
    '凝神推演，稍候片刻',
    '察微观象，正在落笔',
    '顺势而推，细核脉络'
  ];
  var askIdx = Math.floor(Math.random() * askPhrases.length);
  var askTimer = null;
  function renderAskWait() {
    elA.innerHTML = '<span class="xlr-wait-mini">' + esc(askPhrases[askIdx % askPhrases.length]) + '</span>';
  }
  function stopAskWait() {
    if (askTimer) { clearInterval(askTimer); askTimer = null; }
  }
  renderAskWait();
  askTimer = setInterval(function () {
    if (answer) { stopAskWait(); return; }
    askIdx = (askIdx + 1) % askPhrases.length;
    renderAskWait();
  }, 2500);
  fetchLLM(s, [
    { role: 'system', content: SYS },
    { role: 'user', content: userText }
  ], true, 4096)
    .then(function (resp) {
      if (!resp.ok) return resp.text().then(function (t) { throw new Error('HTTP ' + resp.status + ' ' + String(t).slice(0, 240)); });
      if (!resp.body || !resp.body.getReader) {
        return resp.json().then(function (j) {
          stopAskWait();
          answer = textOf(j) || '(空响应)';
          elA.innerHTML = renderDoc(answer);
        });
      }
      return readSSE(resp, function (d) {
        stopAskWait();
        answer += d;
        elA.innerHTML = renderDoc(answer) + '<span class="cur"></span>';
      }).then(function () { stopAskWait(); elA.innerHTML = renderDoc(answer); });
    })
    .then(function () { stopAskWait(); onDone(null, answer); })
    .catch(function (e) {
      stopAskWait();
      var m = String(e && e.message || e);
      /* 本机模型上下文超限：给出可操作的说明，不甩原始英文报错 */
      if (LOCAL && isCtxOverflow(m)) {
        onDone(localCtxHint(sysAsk, userText), null);
        return;
      }
      if (LOCAL && /decoding response body|timed out|timeout|超时/i.test(m)) {
        onDone('本机模型生成超时（等了 15 分钟还没跑完）', null);
        return;
      }
      onDone(m, null);
    });
}

/* L389–393 逐字 */
function runFollowup(c, B, thread, q, elA, onDone) {
  var bad = needsKey(loadSet());
  if (bad) { onDone(bad, null); return; }
  streamAsk(followupUser(c, B, thread, q), elA, onDone);
}

/* L610–613 逐字 */
function noModelAskHint(el) {
  if (window.__askHooks && window.__askHooks.noModel) { window.__askHooks.noModel(el); return; }
  if (el) el.innerHTML = '还没配模型。点「设置」配一个再来；或先看上面那份速断结果。';
}

/* L616–624 逐字 */
function threadMerge(x, y) {
  var out = [], seen = {};
  (x || []).concat(y || []).forEach(function (it) {
    if (!it) return;
    var k = String(it.q) + '\u0000' + String(it.a || '');
    if (!seen[k]) { seen[k] = 1; out.push(it); }
  });
  return out;
}

/* 声明差异 ③：早期版本读 legacy 全局 loadCases/saveCases；本仓取 RecordsStore 的导出，取不到则退化为空操作 */
var RC_loadCases = (RecordsStore && typeof RecordsStore.loadCases === 'function') ? RecordsStore.loadCases : function () { return []; };
var RC_saveCases = (RecordsStore && typeof RecordsStore.saveCases === 'function') ? RecordsStore.saveCases : function () { };

/* L626–635 逐字（只把 loadCases/saveCases 换成上面两份） */
function persistThread() {
  if (!window.__recId) return;
  var a = RC_loadCases();
  for (var i = 0; i < a.length; i++) if (a[i].id === window.__recId) {
    var out = threadMerge(a[i].thread, window.__thread);
    a[i].thread = out;
    window.__thread = out.slice();
  }
  RC_saveCases(a);
}

/* ★★ （本批）：这个函数按用户两条新口径改了三处（其余仍与早期版本逐字一致）——
   ① 按钮**不再写「问着…」文字**，改走 `asking` 类 ⇒ 按钮形变成开屏那款液态太极；
   ② **提交即清空输入框**（早期版本只在成功后 `inp.value=''`；原文「提交之后，文本框里不要保留文字了」）；
   ③ 太极 markup 从 `splashMarkup.js` import（零复制）。
   ⚠ 提交即清 ⇒ 失败时输入的字不在框里了；但那条问题已被写进问答项（`.ask-q`）、错误也显示在同一项里，
     要重试可从问答项复制 —— 与「不留字」的口径一致。 */
function askTaijiOn(btn) {
  if (!btn) return;
  var lbl = btn.querySelector('.lbl');
  if (!lbl) {                     /* 首次：把原来的文字包进 .lbl（不改 HTML 源，那份是生成物） */
    lbl = document.createElement('span'); lbl.className = 'lbl';
    lbl.textContent = (btn.textContent || '').trim();
    btn.textContent = ''; btn.appendChild(lbl);
  }
  if (!btn.querySelector('.sl-orb')) {
    var tpl = document.createElement('div');
    tpl.innerHTML = ASK_TAIJI_IMG_MARKUP;
    var orb = tpl.querySelector('.sl-orb');
    if (orb) { orb.setAttribute('aria-hidden', 'true'); btn.appendChild(orb); }
  }
  btn.classList.add('asking');
  btn.style.pointerEvents = 'none';   /* 不用 disabled：那会把太极也变灰 */
}
function askTaijiOff(btn) {
  if (!btn) return;
  btn.classList.remove('asking');
  btn.style.pointerEvents = '';
}

var FOLLOW_SUGGEST_SYS =
  '你是道家小六壬解卦助手。请根据用户的所问、本卦结果和刚给出的断辞，提炼 3 个用户最可能紧接着追问的短问题。' +
  '要求：1）必须紧扣本卦具体事由与断辞细节，绝不泛泛而谈；2）每条不超过 15 个字，自然口语、直接可发；' +
  '3）只输出 3 行纯问题文本，每行一条，不要编号、不要引号、不要多余说明。';

function parseFollowSuggestions(raw) {
  var lines = String(raw || '').replace(/\r/g, '\n').split('\n');
  var out = [], seen = {};
  for (var i = 0; i < lines.length; i++) {
    var s = lines[i].trim()
      .replace(/^[\d.\-、·•●▪*①②③（）()\[\]【】「」"'“”‘’\s]+/, '')
      .replace(/["'”’」】\s]+$/, '');
    if (s.length >= 4 && s.length <= 26 && !seen[s]) {
      seen[s] = 1;
      out.push(s);
      if (out.length >= 3) break;
    }
  }
  return out;
}

function hideFollowChips() {
  var el = document.getElementById('askChips');
  if (el) { el.innerHTML = ''; el.classList.add('off'); }
}

function fetchFollowSuggestions(c, duanci, askSeq) {
  if (!c || !duanci || (window.__thread && window.__thread.length)) return;
  var s = loadSet();
  if (needsKey(s)) return;
  var box = document.getElementById('askBox');
  var el = ensureChips(box);
  if (!el) return;
  el.classList.remove('off');
  el.innerHTML = '<span class="xlr-wait-mini">正在结合本卦推敲追问思路</span>';
  var user = '所问：' + String(c.q || '') + '\n' +
    (c.bg ? '背景：' + String(c.bg) + '\n' : '') +
    '卦象：' + String(c.g1 || '') + ' · ' + String(c.g2 || '') + ' · ' + String(c.g3 || '') + '\n' +
    '断辞摘要：\n' + String(duanci).replace(/<[^>]+>/g, '').slice(0, 700);
  fetchLLM(s, [
    { role: 'system', content: FOLLOW_SUGGEST_SYS },
    { role: 'user', content: user }
  ], false, 256)
    .then(function (resp) {
      if (!resp.ok) throw new Error('HTTP ' + resp.status);
      return resp.json();
    })
    .then(function (j) {
      if ((window.__askSeq | 0) !== askSeq || (window.__thread && window.__thread.length)) return;
      var items = parseFollowSuggestions(textOf(j));
      if (!items.length) { hideFollowChips(); return; }
      var html = '<div class="ask-chips-lbl">顺势追问</div>';
      items.forEach(function (q) {
        html += '<button type="button" class="ask-chip" data-askchip="' + esc(q) + '">' + esc(q) + '</button>';
      });
      el.innerHTML = html;
      el.classList.remove('off');
    })
    .catch(function () {
      if ((window.__askSeq | 0) === askSeq) hideFollowChips();
    });
}

/* L638–662（改动见上方说明） */
export function askMore(overrideQ) {
  var c = window.__ctx, inp = document.getElementById('askQ'), list = document.getElementById('askList');
  if (!c || !inp || !list) return;
  var q = String(overrideQ != null ? overrideQ : (inp.value || '')).trim();
  if (!q) { inp.focus(); return; }
  if (needsKey(loadSet())) { noModelAskHint(document.getElementById('askNote')); return; }
  inp.value = '';                                          /* ② 提交即清 */
  hideFollowChips();
  var note = document.getElementById('askNote');
  if (note) note.textContent = '';
  var item = document.createElement('div');
  item.className = 'ask-item';
  item.innerHTML = '<div class="ask-q"></div><div class="ask-a"></div>';
  item.querySelector('.ask-q').textContent = q;
  list.appendChild(item);
  var elA = item.querySelector('.ask-a');
  var btn = document.getElementById('btnAskMore');
  if (btn) askTaijiOn(btn);                                /* ① 太极接棒 */
  /* ★ 记下「这是第几卦」。用户这一问还在路上时又起了一卦 ⇒ 既不该往新的记录条里塞，
     也不该把答案画到已经被清空的列表上（resetAskBox 会 +1）。 */
  var askSeq = window.__askSeq | 0;
  runFollowup(c, window.__blocks, window.__thread, q, elA, function (err, ans) {
    askTaijiOff(btn);
    if ((window.__askSeq | 0) !== askSeq) return;           /* 已经换卦：这一问不算这一卦的 */
    if (err) { elA.innerHTML = '<span style="color:var(--bad)">' + esc(err) + '</span>'; return; }
    window.__thread.push({ q: q, a: ans });
    persistThread();
    if (note) note.textContent = '已答。可继续追问，够用即止。';
  });
}

/* ===== 事件委托（L755–769 / L770–776 逐字；声明差异 ①② = btnNew 不搬、未搬的三条加 typeof 守卫）===== */
document.addEventListener('click', function (ev) {
  var t = ev.target;
  while (t && t !== document) {
    if (t.id === 'btnAskMore') { askMore(); return; }
    if (t.id === 'btnXiang') { if (typeof askXiang === 'function') askXiang(); return; }
    /* ① 早期版本这里还有一条 `if (t.id === 'btnNew') { newCast(); return; }` —— 本仓由 DivinationPane 的 React onClick 接，不重复 */
    if (t.getAttribute) {
      var chip = t.getAttribute('data-askchip');
      if (chip) { askMore(chip); return; }
      var a1 = t.getAttribute('data-ask');
      if (a1) { if (typeof openRecAsk === 'function') openRecAsk(a1); return; }
      var a2 = t.getAttribute('data-askgo');
      if (a2) { if (typeof recAskGo === 'function') recAskGo(a2); return; }
    }
    t = t.parentNode;
  }
});
document.addEventListener('keydown', function (ev) {
  if (ev.key !== 'Enter') return;
  var t = ev.target;
  if (!t || !t.getAttribute) return;
  if (t.id === 'askQ') { askMore(); }
  else { var aq = t.getAttribute('data-askq'); if (aq && typeof recAskGo === 'function') recAskGo(aq); }
});

/* ★ 把出口那四个**旧全局**重指到本仓这份 —— 复盘（src/review/reviewCore.js 经 window 转发）
   以及任何还走旧全局的路径，因此也跟着走「智谱中转 / Anthropic 形状」，不会一半能连一半不能。
   ⚠ 旧签名是 `hdr(s, proxy)` / `payloadOf(s, proxy, msgs, stream)` ⇒ 各加一层薄适配再挂，别直接换。 */
function hdrLegacy(s, proxy) { return hdrsOf(s, { proxy: !!proxy }); }
function payloadOfLegacy(s, proxy, msgs, stream) { return pyOf(s, msgs, stream, 8192); }
try {
  window.apiURL = apiURL;
  window.hdr = hdrLegacy;
  window.payloadOf = payloadOfLegacy;
  window.readSSE = readSSE;
} catch (e) { }

export { SYS, plainAll, readSSE, askModel, recAskHtml };   /* ← 唯一的出口，调用点直接 import */
