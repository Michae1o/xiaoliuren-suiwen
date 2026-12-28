/* FogControls.jsx —— 设置页「背景雾气」的两件控件（液态玻璃 + 跟手 + 非线性收尾）
 *
 * 移植自安卓 SettingsText.kt：
 *   · FogLevelControl()：三档（静态雾景 / 轻柔流动 / 实时流雾），横拖跟手、松手就近吸附，
 *     头尾用各自的阻尼弹簧，连点可接续当前形状。
 *   · GlassSwitch()：44×26 轨道、20 旋钮、可走 18；拖多少给多少，松手过半数即开；
 *     轨道主色浓度 0.58×p。
 *
 * 分段动效用 RAF，开关用可中断的 CSS 过渡。两者都跟随系统减弱动效。
 */
import { useLayoutEffect, useRef, useState } from 'react';
import { FogCore } from '../data/fogCore.js';

/* 三档分段控件。头尾各自阻尼，切档时保留当前两端的位置与速度。 */
const clampFog = (value, min, max) => Math.max(min, Math.min(max, value));

export function FogLevelControl({ level, onLevel }) {
  const trackRef = useRef(null);
  const thumbRef = useRef(null);
  const motion = useRef({
    left: level, right: level + 1, leftV: 0, rightV: 0,
    target: level, direction: 1, press: 0, pressTarget: 0,
    width: 0, frame: 0, last: 0, reduced: false, gesture: null, ignoreClickUntil: 0,
  });
  const s = motion.current;

  const paint = () => {
    const thumb = thumbRef.current;
    if (!thumb || !s.width) return;
    const cell = s.width / 3;
    const span = clampFog(s.right - s.left, 0.76, 1.42);
    const center = clampFog((s.left + s.right) * 0.5, span * 0.5, 3 - span * 0.5);
    const height = 1 - s.press - Math.min(0.09, Math.abs(span - 1) * 0.22);
    thumb.style.width = Math.max(1, span * cell - 6) + 'px';
    thumb.style.transform = 'translate3d(' + ((center - span * 0.5) * cell + 3) +
      'px,0,0) scaleY(' + height + ')';
  };

  const settle = () => {
    if (s.frame) cancelAnimationFrame(s.frame);
    s.frame = 0;
    s.last = 0;
    s.left = s.target;
    s.right = s.target + 1;
    s.leftV = s.rightV = 0;
    s.press = 0;
    paint();
  };

  const frame = (now) => {
    s.frame = 0;
    if (s.reduced) { settle(); return; }
    const dt = s.last ? clampFog((now - s.last) / 1000, 0, 0.04) : 1 / 60;
    s.last = now;
    // Substeps keep rebounds stable if the WebView drops one or two frames.
    const steps = Math.max(1, Math.ceil(dt * 120)), h = dt / steps;
    const dragging = s.gesture?.dragging;
    const frontK = dragging ? 815 : 485, frontD = dragging ? 45 : 28;
    const backK = dragging ? 530 : 278, backD = dragging ? 36 : 21;
    const kL = s.direction < 0 ? frontK : backK, dL = s.direction < 0 ? frontD : backD;
    const kR = s.direction > 0 ? frontK : backK, dR = s.direction > 0 ? frontD : backD;
    for (let i = 0; i < steps; i++) {
      s.leftV += (kL * (s.target - s.left) - dL * s.leftV) * h;
      s.rightV += (kR * (s.target + 1 - s.right) - dR * s.rightV) * h;
      s.left += s.leftV * h;
      s.right += s.rightV * h;
    }
    s.press += (s.pressTarget - s.press) * (1 - Math.exp(-dt * 27));
    if (Math.abs(s.target - s.left) < 0.0015 && Math.abs(s.target + 1 - s.right) < 0.0015 &&
        Math.abs(s.leftV) + Math.abs(s.rightV) < 0.022 && Math.abs(s.press - s.pressTarget) < 0.001) {
      s.left = s.target;
      s.right = s.target + 1;
      s.leftV = s.rightV = 0;
      s.press = s.pressTarget;
      s.last = 0;
      paint();
      return;
    }
    paint();
    s.frame = requestAnimationFrame(frame);
  };
  const wake = () => {
    if (s.reduced) settle();
    else if (!s.frame) s.frame = requestAnimationFrame(frame);
  };
  const aim = (next) => {
    if (next !== s.target) s.direction = Math.sign(next - s.target);
    s.target = next;
    wake();
  };
  const measure = () => {
    s.width = trackRef.current?.clientWidth || 0;
    paint();
  };

  useLayoutEffect(() => {
    const track = trackRef.current;
    // Respect the Windows accessibility preference even though the physics
    // uses RAF (legacy CSS disables only CSS transitions in reduced mode).
    const prefers = window.matchMedia('(prefers-reduced-motion: reduce)');
    const syncPreference = () => {
      s.reduced = prefers.matches;
      if (s.reduced) settle();
    };
    syncPreference();
    measure();
    const observer = typeof ResizeObserver === 'function' ? new ResizeObserver(measure) : null;
    if (track) observer?.observe(track);
    prefers.addEventListener?.('change', syncPreference);
    window.addEventListener('resize', measure);
    return () => {
      observer?.disconnect();
      prefers.removeEventListener?.('change', syncPreference);
      window.removeEventListener('resize', measure);
      if (s.frame) cancelAnimationFrame(s.frame);
      s.frame = s.last = 0;
    };
  }, []);
  useLayoutEffect(() => {
    if (!s.gesture) aim(level);
  }, [level]);

  const pointerCell = (e) => {
    const bounds = trackRef.current.getBoundingClientRect();
    return 3 * (e.clientX - bounds.left) / Math.max(1, bounds.width);
  };
  const down = (e) => {
    if (e.button !== 0 || e.isPrimary === false || s.gesture) return;
    const cell = pointerCell(e);
    const center = (s.left + s.right) * 0.5;
    s.ignoreClickUntil = 0;
    s.gesture = {
      id: e.pointerId, x: e.clientX, dragging: false,
      offset: Math.abs(cell - center) <= 0.5 ? cell - center : 0,
    };
    s.pressTarget = 0.045;
    // Capture on the button (not the rail) so an ordinary tap still produces
    // its native click. Only a real drag suppresses that click.
    try { e.target.closest('button')?.setPointerCapture?.(e.pointerId); } catch { /* pointer already ended */ }
    wake();
  };
  const move = (e) => {
    const g = s.gesture;
    if (!g || g.id !== e.pointerId) return;
    if (!g.dragging && Math.abs(e.clientX - g.x) < 5) return;
    g.dragging = true;
    s.pressTarget = 0.075;
    aim(clampFog(pointerCell(e) - g.offset - 0.5, 0, 2));
  };
  const finish = (e, cancel = false) => {
    const g = s.gesture;
    if (!g || g.id !== e.pointerId) return;
    s.gesture = null;
    s.pressTarget = 0;
    if (g.dragging) s.ignoreClickUntil = performance.now() + 420;
    if (cancel || !g.dragging) { aim(level); return; }
    const next = Math.round(clampFog(pointerCell(e) - g.offset - 0.5, 0, 2));
    aim(next);
    if (next !== level) onLevel(next);
  };
  const select = (e, index) => {
    if (e.detail && performance.now() < s.ignoreClickUntil) {
      s.ignoreClickUntil = 0;
      return;
    }
    aim(index);
    if (index !== level) onLevel(index);
  };

  return (
    <div className="fg-seg fg-glass" id="stFogLevel" ref={trackRef}
      role="group" aria-label="背景雾气"
      onPointerDown={down} onPointerMove={move} onPointerUp={finish}
      onPointerCancel={(e) => finish(e, true)} onLostPointerCapture={(e) => finish(e, true)}>
      <span className="fg-thumb" ref={thumbRef} aria-hidden="true"></span>
      <div className="fg-cells">
        {FogCore.FOG_LEVELS.map((t, i) => (
          <button key={t} type="button" aria-current={i === level ? 'true' : 'false'}
            onClick={(e) => select(e, i)}>{t}</button>
        ))}
      </div>
    </div>
  );
}

/* 保留原生按钮的点击和键盘操作。拖动从当前旋钮位置接手，取消时回到已保存的状态。 */
export function FogSwitch({ checked, onChange, label, hint, reduced }) {
  const gesture = useRef(null);
  const knob = useRef(null);
  const suppressClick = useRef(false);
  const [drag, setDrag] = useState(null);
  const travel = 18;

  const down = (e) => {
    if (e.button !== 0 || !e.isPrimary || gesture.current) return;
    const offset = new DOMMatrixReadOnly(getComputedStyle(knob.current).transform).m41;
    gesture.current = { id: e.pointerId, start: e.clientX, offset, moved: false };
    suppressClick.current = false;
    try { e.currentTarget.setPointerCapture(e.pointerId); } catch { /* 指针可能已离开窗口。 */ }
  };
  const move = (e) => {
    const g = gesture.current;
    if (!g || e.pointerId !== g.id) return;
    const distance = e.clientX - g.start;
    if (!g.moved && Math.abs(distance) < 4) return;
    g.moved = true;
    setDrag(clampFog((g.offset + distance) / travel, 0, 1));
  };
  const finish = (e, cancel = false) => {
    const g = gesture.current;
    if (!g || e.pointerId !== g.id) return;
    gesture.current = null;
    setDrag(null);
    suppressClick.current = g.moved && !cancel;
    if (cancel || !g.moved) return;
    const next = g.offset + e.clientX - g.start >= travel / 2;
    if (next !== checked) onChange(next);
  };

  return (
    <label className="fg-freeze" id="stFogFreezeRow" htmlFor="stFogFreeze">
      <span className="fg-lab">
        <span className="fg-t">{label}
          <em className={checked ? '' : 'off'} id="stFogFreezeState">
            {checked ? '已冻结' : reduced ? '已暂停' : '流动中'}
          </em>
        </span>
        <span className="fg-d" id="stFogFreezeHint">{hint}</span>
      </span>
      <button type="button" className="fg-sw" id="stFogFreeze" role="switch"
        aria-checked={checked} aria-label={label} aria-describedby="stFogFreezeHint"
        data-dragging={drag == null ? undefined : ''}
        style={drag == null ? undefined : { '--position': drag }}
        onPointerDown={down} onPointerMove={move} onPointerUp={finish}
        onPointerCancel={(e) => finish(e, true)} onLostPointerCapture={(e) => finish(e, true)}
        onClick={(e) => {
          if (!suppressClick.current || !e.detail) onChange(!checked);
          suppressClick.current = false;
        }}>
        <span className="fg-sw-track" />
        <span className="fg-sw-on" />
        <span className="fg-sw-knob" ref={knob} />
      </button>
    </label>
  );
}
