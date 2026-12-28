import { useLayoutEffect } from 'react';

// 键盘进入弹层后保持在当前层。关闭时回到原来的按钮，列表滚动位置不随焦点变化。
export function useOverlayFocus(open, root, first) {
  useLayoutEffect(() => {
    if (!open || !root.current) return;
    const trigger = document.activeElement;
    const panel = root.current;
    panel.querySelector(first)?.focus({ preventScroll: true });
    return () => {
      if (trigger?.isConnected && !panel.contains(trigger)) trigger.focus({ preventScroll: true });
    };
  }, [open, root, first]);
}

export function containTab(event) {
  if (event.key !== 'Tab' || event.defaultPrevented) return;
  const controls = [...event.currentTarget.querySelectorAll(
    'button:enabled, input:enabled, a[href], textarea:enabled, select:enabled, summary, [tabindex="0"]'
  )].filter(el => el.tabIndex >= 0 && el.getClientRects().length &&
    getComputedStyle(el).visibility !== 'hidden' && !el.closest('[inert], [hidden]'));
  const first = controls[0], last = controls.at(-1);
  if (event.target === (event.shiftKey ? first : last)) {
    event.preventDefault();
    (event.shiftKey ? last : first)?.focus();
  }
}
