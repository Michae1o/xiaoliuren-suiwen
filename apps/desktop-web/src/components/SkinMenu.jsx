import { useLayoutEffect, useRef } from 'react';
import { SkinsCore } from '../data/skinsCore.js';

// 快速菜单与设置共用同一枚主题色珠。边缘跟随当前底色，芯色取自预览的主题。
export function SkinSwatch({ skin }) {
  return <span aria-hidden="true" className="sw" style={{ background: skin.bg, '--sw-ac': skin.ac }} />;
}

export default function SkinMenu({ cur, anchor, onClose }) {
  const menu = useRef(null);
  useLayoutEffect(() => {
    const panel = menu.current;
    const place = () => {
      const box = anchor.getBoundingClientRect();
      const right = Math.max(12, window.innerWidth - box.right);
      panel.style.setProperty('--menu-right', Math.max(12, Math.min(right, window.innerWidth - panel.offsetWidth - 12)) + 'px');
      panel.style.setProperty('--menu-top', Math.max(8, box.bottom + 8) + 'px');
    };
    place();
    const selected = panel.querySelector('[aria-current="true"]');
    selected?.focus({ preventScroll: true });
    selected?.scrollIntoView({ block: 'nearest', behavior: 'instant' });
    window.addEventListener('resize', place);
    return () => window.removeEventListener('resize', place);
  }, [anchor]);

  const navigate = (event) => {
    const items = [...menu.current.querySelectorAll('button')];
    const i = items.indexOf(event.target);
    const next = { ArrowUp: i - 1, ArrowDown: i + 1, Home: 0, End: items.length - 1 }[event.key];
    if (next === undefined) return;
    event.preventDefault();
    items[(next + items.length) % items.length].focus();
  };

  return (
    <div className="skinmenu" ref={menu} id="skinMenu" role="group" aria-labelledby="skinTitle"
      onKeyDown={navigate} onBlur={event => {
        if (event.relatedTarget && event.relatedTarget !== anchor && !menu.current.contains(event.relatedTarget)) onClose();
      }}>
      <div className="sh" id="skinTitle">主题</div>
      {SkinsCore.SKINS.map((s) => (
        <button key={s.k} type="button" data-k={s.k} aria-current={String(s.k === cur)}>
          <SkinSwatch skin={s} />
          <span className="nm">{s.n}</span><span className="tg">{s.t}</span>
        </button>
      ))}
    </div>
  );
}
