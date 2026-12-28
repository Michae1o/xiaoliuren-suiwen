/* 断辞、详情、追问共用一套转义和排版。正文清洗使用判据包的 tidyDuanci。 */
import { tidyDuanci } from '@xlr/shared-judgment';

export function htmlEsc(s) {
  return String(s == null ? '' : s).replace(/[&<>"]/g, (m) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[m]);
}

function boldStr(s) {
  /* 落单的 ** 也清掉：速断/模型现在写「**正文**（括注）」，
     判定句正则会把闭口的 ** 吞进正文，boldStr 找不到成对就漏出来。 */
  return String(s == null ? '' : s).replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>').replace(/\*\*/g, '');
}

export function renderDoc(t, model = false) {
  return renderLines(tidyDuanci(t), { hasBody: false, model });
}

// 完整渲染和流式追加都走同一套转义、判词和标题规则。
function verdict(s) {
  const m = s.match(/^(\*\*)?([^（）()*]{1,16})(?:\*\*)?（([^（）]{0,44})）(\*\*)?(.*)$/);
  if (!m) return boldStr(s);
  return '<span class="vd">' + m[2] + '</span><span class="jx">（' + m[3] + '）</span>' + boldStr(m[5]);
}

// 只拆展示段落。每两三行寻找句末，保留短尾句和成对标记内的文字。
function modelParagraphs(text, first) {
  if (text.length < 52) return [text]
  const parts = []
  let start = 0, depth = 0, emphasis = false, code = false
  for (let i = 0; i < text.length - 10; i++) {
    const c = text[i]
    if (c === '`') { code = !code; continue }
    if (code) continue
    if (c === '*' && text[i + 1] === '*') { emphasis = !emphasis; i++; continue }
    if ('（(【「『“《['.includes(c)) depth++
    if ('）)】」』”》]'.includes(c)) depth = Math.max(0, depth - 1)
    if (depth || emphasis || !'。！？；'.includes(c) || '。！？；…'.includes(text[i + 1])) continue
    if (!first && i + 1 - start < (c === '；' ? 54 : 42)) continue
    parts.push(text.slice(start, i + 1))
    first = false
    start = i + 1
  }
  parts.push(text.slice(start))
  return parts
}

const LONG_NOTE = /^([^（）]{17,72})(（[^（）]{1,32}）)$/

function paragraph(s, state) {
  const first = !state.hasBody;
  state.hasBody = true;
  const parts = state.model ? modelParagraphs(s, first) : [s];
  return parts.map((part, index) => {
    const escaped = htmlEsc(part);
    if (!first || index > 0) return '<div>' + boldStr(escaped) + '</div>';
    if (state.model) {
      const clean = part.replace(/\*\*/g, '');
      const note = LONG_NOTE.exec(clean);
      if (note) return '<div class="jy reading-long">' + htmlEsc(note[1])
        + '<span class="jx">' + htmlEsc(note[2]) + '</span></div>';
      if (clean.length > 16 && !clean.includes('（')) {
        return '<div class="jy reading-long">' + boldStr(escaped) + '</div>';
      }
    }
    return '<div class="jy">' + verdict(escaped) + '</div>';
  }).join('<div class="reading-gap"></div>');
}

function renderLines(text, state) {
  let out = '';
  for (const line of text.split('\n')) {
    const s = line.trim();
    if (!s) { out += '<div style="height:7px"></div>'; continue; }
    const m = s.match(/^【(.+?)】\s*(.*)$/);
    if (m) {
      out += '<h4>【' + htmlEsc(m[1]) + '】</h4>';
      if (m[2]) out += paragraph(m[2], state);
    } else {
      out += paragraph(s, state);
    }
  }
  return out;
}

/** 只更新未结束的行。已完成段落与光标保留原节点，选字和闪烁不随分词重置。 */
export function streamRenderer(target, model = false) {
  const cursor = target.ownerDocument.createElement('span');
  cursor.className = 'cur';
  let prefix = '', lastLine = null, boundary = null;
  const state = { hasBody: false, model };

  return (raw, streaming) => {
    const text = tidyDuanci(raw);
    // 清洗可能回改前文。此前已经提交的部分不一致时，从头重建。
    if (cursor.parentNode !== target || !text.startsWith(prefix)) {
      target.replaceChildren(cursor);
      boundary = lastLine = null;
      prefix = '';
      state.hasBody = false;
    }
    const tail = text.slice(prefix.length);
    if (tail !== lastLine) {
      while (cursor.previousSibling && cursor.previousSibling !== boundary) {
        cursor.previousSibling.remove();
      }
      const split = tail.lastIndexOf('\n');
      if (split >= 0) {
        cursor.insertAdjacentHTML('beforebegin', renderLines(tail.slice(0, split), state));
        boundary = cursor.previousSibling;
        prefix = text.slice(0, prefix.length + split + 1);
      }
      lastLine = tail.slice(split + 1);
      // 末行的「首段」资格只能在换行后提交，否则标题分两段到达时会错误地改变样式。
      cursor.insertAdjacentHTML('beforebegin', renderLines(lastLine, { hasBody: state.hasBody, model }));
    }
    if (!streaming) cursor.remove();
  };
}
