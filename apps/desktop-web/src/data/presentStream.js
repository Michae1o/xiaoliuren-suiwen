import { deltaOf } from './llmEndpoint.js';

// 一个网络分片可以包含多行，也可能停在一个汉字中间。末行没有换行符时也要交付。
export async function readSSE(response, onDelta) {
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let remainder = '';
  try {
    while (true) {
      const { value, done } = await reader.read();
      const lines = (remainder + decoder.decode(value, { stream: !done })).split('\n');
      if (!done) remainder = lines.pop();
      for (const raw of lines) {
        const line = raw.trim();
        if (!line.startsWith('data:')) continue;
        const data = line.slice(5).trim();
        if (data === '[DONE]') return;
        let parsed;
        try { parsed = JSON.parse(data); } catch { continue; }
        const text = deltaOf(parsed);
        if (text) onDelta(text);
      }
      if (done) return;
    }
  } finally {
    reader.releaseLock?.();
  }
}

/**
 * 每个分片立即进入当前答案，同一绘制帧仅提交最后一次排版。
 * 完成时同步收尾，后台标签页没有动画帧也不会漏掉末段。
 */
export async function presentStream(read, paint, onText, active = () => true) {
  let text = '', frame = null;
  const flush = () => {
    frame = null;
    if (active()) paint(text, true);
  };
  try {
    await read(delta => {
      if (!active()) return;
      text += delta;
      onText(text);
      if (frame === null) frame = requestAnimationFrame(flush);
    });
  } finally {
    if (frame !== null) cancelAnimationFrame(frame);
  }
  if (active()) paint(text, false);
}
