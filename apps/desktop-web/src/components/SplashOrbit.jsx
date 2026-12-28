/* SplashOrbit.jsx —— 开屏「二十八宿环绕北斗」（从安卓端移植）
 *
 * 来源：apps/android/kuikly/shared/src/commonMain/kotlin/com/xlr/k/pages/SplashOrbit.kt
 *   数据：src/data/splashOrbitData.js（由 tools/import-splash-orbit.py 从安卓端生成）
 *   素材：src/assets/splash-orbit/<皮肤>/{s01..s24,f01..f24,north}.webp
 *         （安卓端 PNG 原样转 WebP q95；CSS 规则在 src/styles/splash-orbit-tiles.css，构建时内联）
 *
 * 移植口径（**只搬动画，不重画**）：
 *   · 轨道 = 安卓端各皮肤原图拟合出来的倾斜椭圆；相位按**弧长**走（等角度 ≠ 等距离，会忽快忽慢）
 *   · 24 个宿组沿轨道平移，24 秒一圈、**线性**匀速（环绕是持续自转，套缓动会一顿一顿）
 *   · 每宿按原图 ID 错开起伏（振幅 8–11 画布像素，周期 3/4/4.8/6 秒，都整除 24 秒 ⇒ 回到零不跳）
 *   · 星芒层（f）跟宿组同一个位移，只变透明度（正弦脉冲；黑夜/莫高窟给更高的底）
 *   · 北斗整块轻浮动（上下约 3dp，4 秒一轮），画在最上层
 *   · 点了圆钮以后整层随开屏一起淡出（#xlrSplash.out 的 opacity），组件卸载时停 rAF
 *
 * 尺寸口径（**与 PC 原来的静态星图一致，构图不动**）：
 *   原来那张星图 = 1254 画布按 0.74 屏宽摆出来、内容最长边 1130/1254、内容底边 1206/1254；
 *   这里把内容 bbox 归一化到同一组数（内容最长边 → 1130 画布单位、底边 → 1206），
 *   外层 .sl-orbit 仍用旧的 left/top/width/opacity 那套（splash-art.css），所以九套的
 *   视觉大小、落点与旧静态星图一模一样。
 */
import { useLayoutEffect, useRef } from 'react';
import { SkinsCore } from '../data/skinsCore.js';
import { ORBIT_SETS } from '../data/splashOrbitData.js';

const TURN_MS = 24000;          /* 一圈 24 秒 */
const ARC_N = 1440;             /* 弧长表精度（与安卓端同一个数） */
const TWO_PI = Math.PI * 2;
const BOB_PERIODS = [3000, 4000, 4800, 6000];
const PHI = 2.399963229728653;  /* 黄金角：按 ID 错峰 */
const CANVAS = 1254;            /* 安卓/预览共用的画布 */
const CONTENT_W = 1130;         /* 旧静态星图：内容最长边 = 1130/1254 画布 */
const CONTENT_BOTTOM = 1206;    /* 旧静态星图：内容底边 = 1206/1254 画布 */
const pad2 = (n) => (n < 10 ? '0' + n : '' + n);

/* 椭圆弧长表（参数角 ↔ 弧长），与安卓端 OrbitPath 同一份算法 */
function buildPath(set) {
  const th = (set.tiltDeg * Math.PI) / 180;
  const cs = Math.cos(th);
  const sn = Math.sin(th);
  const ar = new Float32Array(ARC_N + 1);
  let acc = 0;
  let prevX = 0;
  let prevY = 0;
  for (let i = 0; i <= ARC_N; i++) {
    const t = (i * TWO_PI) / ARC_N;
    const a = set.a * Math.cos(t), b = set.b * Math.sin(t);
    const x = set.cx + a * cs - b * sn;
    const y = set.cy + a * sn + b * cs;
    if (i > 0) acc += Math.hypot(x - prevX, y - prevY);
    prevX = x;
    prevY = y;
    ar[i] = acc;
  }
  const total = acc;
  const n = set.g.length / 7;

  const arcAt = (phase) => {
    let p = phase % TWO_PI;
    if (p < 0) p += TWO_PI;
    const q = (p / TWO_PI) * ARC_N;
    const i = Math.min(ARC_N - 1, Math.max(0, Math.floor(q)));
    const f = q - i;
    return ar[i] + (ar[i + 1] - ar[i]) * f;
  };

  const angleAt = (pos) => {
    let v = pos % total;
    if (v < 0) v += total;
    let lo = 0;
    let hi = ARC_N;
    while (hi - lo > 1) {
      const m = (lo + hi) >> 1;
      if (ar[m] < v) lo = m;
      else hi = m;
    }
    const d = ar[hi] - ar[lo];
    const f = d > 0 ? (v - ar[lo]) / d : 0;
    return ((lo + f) * TWO_PI) / ARC_N;
  };

  const s0 = new Float32Array(n);
  for (let i = 0; i < n; i++) s0[i] = arcAt(set.g[i * 7 + 6]);

  return { cs, sn, total, angleAt, s0 };
}

export default function SplashOrbit() {
  const skin = SkinsCore.cur();
  const set = ORBIT_SETS[skin] || ORBIT_SETS.bw;

  const stageRef = useRef(null);
  const cvRef = useRef(null);
  const mapRef = useRef(null);
  const tileRefs = useRef([]);   /* 每宿两块：s 在前、f 在后 */
  const northRef = useRef(null);

  const n = set.g.length / 7;

  /* ⚠ 必须是 useLayoutEffect：贴图先按 bbox 原坐标排好、位移要等这里算出来。
     用 useEffect 的话，第一帧会先画一遍「所有宿组挤在原位」的画面，下一帧才跳进轨道 ⇒
     开屏看着「闪一下 / 抖一下」。layout effect 在绘制前跑完，再把首帧同步算一次。 */
  useLayoutEffect(() => {
    const stage = stageRef.current;
    const cv = cvRef.current;
    const map = mapRef.current;
    if (!stage || !cv || !map) return;

    const path = buildPath(set);
    const contentW = set.bx1 - set.bx0;
    const contentH = set.by1 - set.by0;
    const k = CONTENT_W / Math.max(contentW, contentH);
    const offsetX = CANVAS / 2 - ((set.bx0 + set.bx1) / 2) * k;
    const offsetY = CONTENT_BOTTOM - set.by1 * k;
    map.style.transform = 'translate(' + offsetX + 'px,' + offsetY + 'px) scale(' + k + ')';

    /* 北斗那点浮动：安卓 3dp；按「内容宽 = 0.6668 屏宽」折成画布单位 */
    const northBob = 0.0115 * Math.max(contentW, contentH);

    const fit = () => {
      const w = stage.clientWidth || 1;
      cv.style.transform = 'scale(' + w / CANVAS + ')';
    };
    fit();

    let raf = 0;
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
    /* ★ 相位基准用 performance.now() 的**绝对值**，不再从本组件挂载时刻起算。
       加密壳的加载层（protect.py 里的 bootSky）画的是同一片星图，两层各自 rAF：
       若各从自己的起点算，交接那 0.98 秒里两片星相位不同 ⇒ 用户看到「星点重叠成重影」。
       共用绝对时钟后，两层相位逐帧相同，重合得看不出接缝。 */
    const night = set.key === 'hei' || set.key === 'mg';
    const tick = (now) => {
      /* 开屏被 legacy 的 killSplash() 直接从 DOM 摘掉时，React 侧不一定会卸载本组件；
         节点一旦离开文档就停表，别让 星图 transform 每帧写到游离节点上。 */
      if (!stage.isConnected) { return; }
      const p = ((now % TURN_MS) + TURN_MS) % TURN_MS / TURN_MS;
      const g = set.g;
      for (let i = 0; i < n; i++) {
        const gi = i * 7;
        const id = set.ids[i];
        const ang = path.angleAt(path.s0[i] + path.total * p);
        const cx = set.a * Math.cos(ang), cy = set.b * Math.sin(ang);
        const x = set.cx + cx * path.cs - cy * path.sn;
        const y = set.cy + cx * path.sn + cy * path.cs;
        const bob = (8 + (id % 3) * 1.5) *
          Math.sin((p * TURN_MS * TWO_PI) / BOB_PERIODS[id % 4] + id * PHI);
        const dx = (x - g[gi + 4]).toFixed(2);
        const dy = (y - g[gi + 5] + bob).toFixed(2);
        const tr = 'translate(' + dx + 'px,' + dy + 'px)';
        const a = tileRefs.current[i * 2];
        const b = tileRefs.current[i * 2 + 1];
        if (a) a.style.transform = tr;
        if (b) {
          /* 星芒脉冲：与安卓端同一个式子（sin 三次方 ⇒ 亮一下、暗一阵） */
          const w = (1 + Math.sin(p * TWO_PI * (4 + (id % 3)) + id * 2.3999632)) * 0.5;
          const w3 = w * w * w;
          const opacity = (night ? 0.45 + 0.55 * w3 : 0.12 + 0.88 * w3).toFixed(3);
          if (b.style.opacity !== opacity) b.style.opacity = opacity;
        }
      }
      if (northRef.current) {
        northRef.current.style.transform = 'translateY(' + (northBob * Math.sin(p * TWO_PI * 6)).toFixed(2) + 'px)';
      }
      if (!reduced.matches && !document.hidden) raf = requestAnimationFrame(tick);
    };
    /* 首帧同步算一次（不等 rAF）：否则第一次绘制是「没位移」的那一版 */
    const sync = () => {
      cancelAnimationFrame(raf);
      tick(performance.now());
    };
    sync();
    reduced.addEventListener('change', sync);
    document.addEventListener('visibilitychange', sync);

    let ro = null;
    if (typeof ResizeObserver !== 'undefined') {
      ro = new ResizeObserver(fit);
      ro.observe(stage);
    } else {
      window.addEventListener('resize', fit);
    }

    return () => {
      cancelAnimationFrame(raf);
      reduced.removeEventListener('change', sync);
      document.removeEventListener('visibilitychange', sync);
      if (ro) ro.disconnect();
      else window.removeEventListener('resize', fit);
    };
  }, [set]);

  // 星芒与宿组始终同位。外层承担位移，内层只改亮度。
  const cells = [];
  for (let i = 0; i < n; i++) {
    const gi = i * 7;
    const suffix = pad2(i + 1);
    cells.push(
      <span key={set.key + suffix} className={'sl-o sl-o-s so-' + set.key + '-s' + suffix}
        ref={el => { tileRefs.current[i * 2] = el; }}
        style={{ left: set.g[gi], top: set.g[gi + 1], width: set.g[gi + 2], height: set.g[gi + 3] }}>
        <span className={'sl-o sl-o-f so-' + set.key + '-f' + suffix}
          ref={el => { tileRefs.current[i * 2 + 1] = el; }} />
      </span>
    );
  }

  return (
    <div className="sl-orbit" aria-hidden="true" ref={stageRef}>
      <div className="sl-orbit-cv" ref={cvRef}>
        <div className="sl-orbit-map" ref={mapRef}>
          {cells}
          <span
            ref={northRef}
            className={'sl-o sl-o-north so-' + set.key + '-north'}
            style={{ left: set.nx + 'px', top: set.ny + 'px', width: set.nw + 'px', height: set.nh + 'px' }}
          />
        </div>
      </div>
    </div>
  );
}
