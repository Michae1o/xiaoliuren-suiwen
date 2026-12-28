/* walkCore.js —— 早期版本走宫与桌面端即时落盘。
   来源：apps/desktop-web/src/legacy/parts/16-script.txt（走宫本体）+ 38-script.txt（瞬时化）
   生成：node tools/extract-walk-core.mjs
   初版由工具提取。即时模式只控制本组件的时序，不修改页面全局计时器与系统动效偏好。
   ⚠ 与 legacy 的共存：外壳在「load」时把「window.playWalk」换成这里这一份 ⇒
     legacy 的 wireWalk / calmWalk 两层包装成为**不可达的死代码**；show() 里那句
     playWalk(c) 调到的就是本模块。
*/
/* eslint-disable */
import { G } from '@xlr/shared-judgment';

function esc(s) {
  return String(s == null ? '' : s).replace(/[&<>"]/g, function (m) {
    return ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[m];
  });
}
function chip(l, v, a) {
  return '<span class="tag' + (a ? ' a' : '') + '">' + esc(l) + ' <b>' + esc(v) + '</b></span>';
}
function playWalk(c, instant = false) {
  var walk = document.getElementById('walk');
  var cells = walk ? walk.querySelectorAll('.wc') : [];
  var dot = document.getElementById('wDot');
  var cntEl = document.getElementById('wCount');
  var phEl = document.getElementById('wPhase');
  var card = document.getElementById('guaCard');
  var targets = [c.n1, c.n2, c.n3], names = [c.g1, c.g2, c.g3];
  var marks = ['天', '地', '人'];
  const reduce = instant || window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var total = targets[0] + targets[1] + targets[2];

  /* 六宫的圆心（建盘时量一次，之后只写 transform —— 绝不逐帧量） */
  var pts = null;
  function measure() {
    if (!walk || !cells.length) return;
    var W = walk.getBoundingClientRect();
    pts = [];
    for (var i = 0; i < cells.length; i++) {
      var r = cells[i].getBoundingClientRect();
      pts.push([Math.round(r.left - W.left + r.width / 2), Math.round(r.top - W.top + r.height / 2)]);
    }
  }
  /* 光珠滑到第 n 宫：位移走 CSS transition ⇒ 是「滑过去」，不是「闪一下」 */
  function moveDot(n, ms) {
    if (!dot || !pts || !pts[n]) return;
    dot.style.setProperty('--hop', (ms || 0) + 'ms');
    dot.style.transform = 'translate(' + (pts[n][0] - 16) + 'px,' + (pts[n][1] - 16) + 'px)';
  }

  function reveal() {
    // 即时模式要在下一步按钮出现前同步填好三宫名和标签，避免空白帧。
    const present = (draw, ms) => reduce ? draw() : setTimeout(draw, ms);
    if (card) card.classList.add('on');
    [['gA', 'arA'], ['gB', 'arB'], ['gC']].forEach(function (grp, i) {
      present(function () {
        var el = document.getElementById(grp[0]);
        if (el) { el.textContent = names[i]; el.classList.remove('hold'); }
        grp.slice(1).forEach(function (id) {
          var e2 = document.getElementById(id); if (e2) e2.classList.remove('hold');
        });
      }, 90 + i * 170);
    });
    present(function () {
      var ch = document.getElementById('guaChips');
      if (ch) {
        ch.innerHTML =
          chip('落宫', c.g3 + (c.g3 === G[c.g3].jx ? '' : ' · ' + G[c.g3].jx), true) +
          chip('五行', G[c.g3].wx) +
          chip('体用', c.bu.t + ' · ' + c.bu.jx) +
          chip('事类', c.cat.name);
        ch.classList.remove('hold');
      }
      var sr = document.getElementById('guaSrc');
      if (sr) sr.classList.remove('hold');
      /* */
      if (c.withXiang && typeof xiangBoardHtml === 'function' && sr && sr.insertAdjacentHTML && !document.getElementById('xiangBoard')) {
        sr.insertAdjacentHTML('afterend', xiangBoardHtml(c));
      }
    }, 640);
  }

  if (!cells.length || reduce || !total || total <= 0 || total > 400) { reveal(); return; }

  /*
     ① 节奏放慢：每格 120~215ms（原来 26~115ms，一格一闪，看着就是抽筋）；
     ② 走法换掉：不再逐格闪背景，改成**一颗光珠沿着圈滑行**（transform 过渡），
        走到哪一格，那一格才柔柔亮起（背景过渡 .34s），落宫时补一圈涟漪。
     全程约 2.5~3 秒走完，收尾再逐个落定三宫名。 */
  var delay = Math.max(120, Math.min(215, Math.round(2600 / total)));
  var pos = 0, phase = 0, count = 0, first = true;

  function tick() {
    for (var i = 0; i < cells.length; i++) cells[i].classList.remove('lit');
    var cell = cells[pos];
    if (cell) cell.classList.add('lit');
    moveDot(pos, first ? 0 : delay);
    first = false;
    count++;
    if (cntEl) cntEl.textContent = String(count);
    if (phEl) phEl.textContent = marks[phase] + '宫';
    if (count >= targets[phase]) {
      if (cell) cell.classList.add('land', 'wpop');
      var m = cell ? cell.querySelector('.wm') : null;
      /* 同一个格可能被落两次（如地宫与人宫同宫），标记要累加、不能覆盖 */
      if (m) m.textContent = (m.textContent ? m.textContent + '·' : '') + marks[phase];
      (function (cc) { setTimeout(function () { if (cc) cc.classList.remove('wpop'); }, 660); })(cell);
      phase++; count = 0;
      if (phase >= 3) { setTimeout(reveal, 360); return; }
      if (cntEl) cntEl.textContent = '0';
      setTimeout(tick, delay * 2.2);
      return;
    }
    pos = (pos + 1) % 6;
    setTimeout(tick, delay);
  }
  /* 起步前留半拍：让滚动与入场先落定，光珠从大安静静地亮起来 */
  measure();
  setTimeout(function () { measure(); moveDot(0, 0); }, 80);
  setTimeout(tick, 300);
}
function calmWalk() {
  if (window.__pwCalm || typeof window.playWalk !== 'function') return;
  const draw = window.playWalk;
  window.__pwCalm = 1;
  window.playWalk = function (c) {
    const ring = document.getElementById('walk');
    ring?.classList.add('calm');
    draw.call(this, c, true);
    if (!ring) return;
    // 四拍已包含光珠飞行。落定时只保留天、地、人标记和最后一宫的底色。
    for (const el of ring.querySelectorAll('#wDot, #wCount')) el.style.display = 'none';
    const phase = ring.querySelector('#wPhase');
    if (phase) phase.textContent = '天 · 地 · 人';
    const names = [c.g1, c.g2, c.g3];
    const marks = ['天', '地', '人'];
    for (const cell of ring.querySelectorAll('.wc')) {
      const name = cell.querySelector('.wg')?.textContent.trim();
      const label = cell.querySelector('.wm');
      if (label) label.textContent = marks.filter((_, i) => names[i] === name).join(' · ');
      // React 复用六个宫位。再次起卦时上一卦的高亮也必须收回。
      cell.classList.toggle('land', name === c.g3);
    }
  };
}

/* 安装器（手写，非切片）：语义照 38-script 的 wireWalk()，但只留它**切得出**的那部分。
   ⚠⚠ 时序（实测，别想当然）：**模块脚本在 DCL 之前执行** ⇒ 明文臂里本安装跑在 legacy 的 ready()（DCL 注册）
      **之前** ⇒ 之后 legacy 的 wireWalk() 还会再看一眼 window.playWalk，而它有幂等守卫 __xlrWrapped
      ⇒ **必须给自己这份盖上那个旗**，否则 legacy 会再包一层 = 两套都在跑（切步跑两次、watchReveal 又挂一个
   ⚠ __pwCalm：legacy 的 calmWalk() 用同一个旗做幂等 ⇒ 这里先用切片版 calmWalk 把它置 1（它自己会置），
      legacy 那份到 DCL 时直接 return。
   ⚠ __xlrWalkLegacy：安装那一刻 window.playWalk 是什么就存什么（明文臂 = 16-script 的原始 playWalk；
      若 legacy 那侧已先跑过，存到的就是它那层包装）—— **运行时不再调用**，只作对照。
   ⚠ autoTimer：wireWalk 里那句 clearTimeout(autoTimer) **照抄不了**（闭包变量），实测它**永远是 null**
      */
export function installWalk(opts) {
  const hooks = opts || {};
  if (window.__xlrWalkInstalled) return false;
  window.__xlrWalkInstalled = 1;
  window.__xlrWalkLegacy = window.playWalk;
  window.playWalk = playWalk;                 /* ① 换成切片版 */
  try { window.__pwCalm = 0; } catch (e0) { }
  calmWalk();                                 /* ② 用切片版 calmWalk 压成瞬时版（它会把 __pwCalm 置回 1） */
  /* ③ 兜底：万一切片版 calmWalk 早退（守卫/环境变了）⇒ 照样把这一层包装装上（否则「切步 + 看断辞按钮」
        */
  const settle = (window.playWalk === playWalk) ? playWalk : window.playWalk;
  if (settle === playWalk) { try { window.__xlrWalkCalmFail = 1; } catch (eF) { } }
  window.playWalk = function (c) {
    try { if (typeof window.__xlrSetStep === 'function') window.__xlrSetStep('gua'); } catch (eS) { }
    const r = settle.call(this, c);
    if (hooks.onSettle) { try { hooks.onSettle(); } catch (eH) { } }
    return r;
  };
  /* ④ **关键**：盖上 legacy 的幂等旗 __xlrWrapped，挡住 wireWalk() 再包一层（见上面时序说明）。
     不盖的后果实测：#guaCard 里出现两个「看断辞 · 结果 →」。 */
  try { window.playWalk.__xlrWrapped = true; } catch (eW2) { }
  return true;
}

export const WalkCore = { installWalk, playWalk, calmWalk };
