/* Splash.jsx —— 开屏组件
 *
 * （已完成）：先以**同源 markup** 渲染（`splashMarkup.js` + dangerouslySetInnerHTML），保证像素一致、把整条链打通。
 * （进行中）：在**同一判据（轻量比对 ≤0.01% 且 maxΔ≤32）**保护下逐段转成真 JSX。
 *
 * ---- 当前进度： **已完成**（3 步走完，脚手架已清除）----
 * 为什么第 1 步是"骨架"而不是口径里的 G1 defs：React 里一个元素**不能同时**用 children 与
 *   dangerouslySetInnerHTML ⇒ 想把任何一段字符串换成 JSX 元素，**它的祖先骨架必须先写成 JSX**
 *   （见 历史记录 原记录；步骤切分已定为 3 步）。
 * 已做（每步都过两把尺子：结构逐节点比对 + 轻量像素交叉比对）：
 *   第 1 步（骨架）—— `#xlrSplash` 以下的外层骨架（span/div/b/button 与全部文本）写成真 JSX，
 *     属性、class、顺序、文本逐字照抄；
 *   第 2 步（渐变）—— `<defs>`（5 linearGradient + 7 radialGradient + 40 stop）由 `SplashDefs.jsx` 渲染
 *     （由 tools/gen-splash-jsx.mjs **机械生成**，零转录误差）；
 *   第 3 步（图形）—— 图形与路径（3 ellipse + 14 circle + 12 path + 1 g）由 `SplashShapes.jsx` 渲染；
 *     **宿主元素已全部清除**。
 * 判据①②（React 完全接管）：静态 0 处 `dangerouslySetInnerHTML`；运行时开屏子树 **0 次**字符串注入；
 *   `#xlrSplash` 子树节点数 = **109**（与 legacy 逐字一致）。详见 历史记录 原记录。
 * 规矩（口径：）：**等价翻译，不是重画** —— 不许顺手改样式、改结构、改命名、改顺序；
 *   只换"挂载方式"。
 *
 * 行为归属（不变）：退场/珠子飞走仍由 legacy 逻辑驱动 —— legacy 的 `out()` / `killSplash()` 用
 *   `getElementById('xlrSplash')`，作用到的就是本组件渲染的节点（见 shell/main.jsx 的  段）。
 */
import { useLayoutEffect, useRef } from 'react';
import { SkinsCore } from '../data/skinsCore.js';
import SplashDefs from './SplashDefs.jsx';
import SplashShapes from './SplashShapes.jsx';
import SplashOrbit from './SplashOrbit.jsx';

/* ---------------- 开屏的「画」（从安卓端移植的环绕动效） ----------------
 * 原来是九张静态星图（#xlrSplash::after + splash-art.css 里九条 data URI）；
 * 现在换成安卓 2.261102.2 的「二十四宿沿倾斜椭圆环绕北斗」：
 *   · 舞台盒子（left:-8% / top:50% / min(66vw,94vh) / opacity .55）在 splash-art.css，
 *     与旧静态星图**同一组数** ⇒ 构图、位置、大小、透明度都不变；
 *   · 宿组/星芒/北斗的贴图与运行时在 SplashOrbit.jsx + splash-orbit-tiles.css（生成物）。
 * 本组件只负责这件事之外的部分：背景星点 + 文字 + 退场路由。
 */
/* 背景星点：固定种子的伪随机（每次重绘一模一样，不会闪），150 颗，
   深色皮肤＝白点、浅色＝墨点，约两成用该皮肤的 accent 点睛——与安卓 StarField 同参。 */
function buildStarField(dark, accent) {
  const dots = [];
  // 与手机 StarField 一样按 64 位溢出后取 14 位。Number 连乘会丢掉低位，星点叠到原点。
  let s = 0x5EED20261031n;
  const rnd = () => {
    s = BigInt.asUintN(64, s * 6364136223846793005n + 1442695040888963407n);
    return Number((s >> 40n) & 0x3fffn) / 16383;
  };
  for (let i = 0; i < 150; i++) {
    const x = rnd() * 100;
    const y = rnd() * 100;
    const t = rnd();
    dots.push({
      x, y,
      r: 0.5 + t * 1.2,
      a: (0.07 + t * 0.28) * (t > 0.82 ? 1 : 0.75),
      c: t > 0.82 ? accent : (dark ? '#ffffff' : '#0f1013'),
    });
  }
  return dots;
}

export default function Splash() {
  const leaving = useRef(false);
  const panel = useRef(null);
  /* 开屏挂上之前，把整页藏住（样式在 make-doc-entry 注入的 <head> 里）。
     页面现在 ~9.7 MB、440 多张贴图，React 挂载要几十到几百毫秒；不挡的话这段时间会先画一遍
     问卦页骨架再被开屏盖住 ⇒ 用户看到的就是「一打开闪一下」。data-sl 在 layout effect 里设，
     和开屏同一次绘制，等于「先黑/先底色，然后直接是开屏」，中间没有别的东西。 */
  useLayoutEffect(() => {
    try { document.documentElement.setAttribute('data-sl', '1'); } catch (e) { }
    panel.current?.focus({ preventScroll: true });
    // 加载层移除时焦点可能回到 body，Tab 仍然只能进入开屏按钮。
    const onKey = (event) => {
      if (event.key !== 'Tab' || !panel.current?.isConnected) return;
      event.preventDefault();
      panel.current.querySelector('.sl-go')?.focus();
    };
    document.addEventListener('keydown', onKey, true);
    return () => document.removeEventListener('keydown', onKey, true);
  }, []);
  const skinKey = SkinsCore.cur();
  const skinDef = SkinsCore.SKINS.filter((x) => x.k === skinKey)[0] || { ac: '#0f1013' };
  const dark = !!SkinsCore.DARK[skinKey];
  const dots = buildStarField(dark, skinDef.ac);
  // 只有箭头按钮可以退场。问候语的动效可降级，退场本身交给 SplashCore。
  const exit = (e) => {
    e.stopPropagation();
    if (leaving.current || typeof window.__xlrSplashOut !== 'function') return;
    leaving.current = true;
    if (!window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      try {
        // 延迟期借用第一帧，结束直接回到底层样式，避免短暂闪回透明。
        document.getElementById('greetWrap')?.animate?.([
          { opacity: 0, transform: 'translateY(-6px)' },
          { opacity: 1, transform: 'none' },
        ], { delay: 990, duration: 350, easing: 'cubic-bezier(.2,.7,.25,1)', fill: 'backwards' });
      } catch { /* 早期版本 WebView 无法播放时仍然进入问卦页。 */ }
    }
    window.__xlrSplashOut();
  };
  return (
    <div id="xlrSplash" ref={panel} tabIndex={-1} role="dialog" aria-modal="true"
      aria-labelledby="splashTitle">
      {/* 背景星点（固定种子、静态，只铺气氛）*/}
      <svg className="sl-field" width="100%" height="100%" aria-hidden="true">
        {dots.map((d, i) => (
          <circle key={i} cx={d.x + '%'} cy={d.y + '%'} r={d.r} fill={d.c} opacity={d.a} />
        ))}
      </svg>
      {/* 开屏的「画」：二十八宿环绕北斗（安卓端同一套轨道与素材；点了圆钮随开屏一起淡出）*/}
      <SplashOrbit />
      <span className="sl-axis sl-axis-t" aria-hidden="true" />
      <div className="sl-in">
        <div className="sl-orbwrap">
          <span className="sl-line" />
          <span className="sl-dot" />
          <span className="sl-orb">
            <svg className="sl-taiji" viewBox="0 0 120 120" aria-hidden="true">
              <SplashDefs />
              <SplashShapes />
            </svg>
            <b />
          </span>
          <span className="sl-dot" />
          <span className="sl-line" />
        </div>
        <div className="sl-title" id="splashTitle">道家小六壬</div>
        <div className="sl-sub">基于邵一尘老师 · 道家小六壬所作</div>
        <div className="sl-sep" />
        <div className="sl-motto">无事不卦 · 心动即卦 · 一事不二卦</div>
        <div className="sl-notes"><div>问题要具体：问什么，卦就答什么</div><div>越拆细越容易错 —— 够用即止</div><div>结果只到「参考」层级，决定权在你</div></div>
        <span className="sl-axis sl-axis-b" aria-hidden="true" />
        <button className="sl-go" type="button" aria-label="点击进入" onClick={exit}><svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round"><path d="M4 12h14.5" /><path d="M12.8 6.2 18.6 12l-5.8 5.8" /></svg></button>
        <div className="sl-hint"><span />点击进入<span /></div>
      </div>
    </div>
  );
}
