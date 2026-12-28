// 金光属于这一次解卦。第一段正文只结束换词，整段读完或取消后才移除金雾。
const waitNormal = [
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
const waitGold = [
  '灵光忽现，气机豁然贯通',
  '心念相感，此局机锋已明',
  '天机微露，正合此时落笔',
  '一念通明，象意自此而显',
  '云开月见，此卦脉络已清',
  '气机朗照，灵犀一点即通'
];

let current = null;

export function isReading() { return current !== null; }

export function cancelReadingWait() {
  current?.finish();
}

export function beginReadingWait(doc, status, button) {
  cancelReadingWait();
  const surface = doc.parentElement;
  const hint = '模型推演中 · 请稍候';
  const goldHint = '灵光一现 · 气机正合';
  let golden = Math.random() < 0.15;
  let index = Math.floor(Math.random() * (golden ? waitGold.length : waitNormal.length));
  button.disabled = true;
  button.textContent = '解卦中…';
  status.textContent = hint;
  doc.innerHTML = '<div class="xlr-wait"><div class="xlr-wait-row"><span class="xlr-wait-text"></span></div>' +
    '<div class="xlr-wait-sub"></div></div>';
  const banner = doc.firstElementChild;
  const label = banner.querySelector('.xlr-wait-text');
  const subtitle = banner.querySelector('.xlr-wait-sub');
  subtitle.textContent = goldHint;

  function render() {
    surface.classList.toggle('xlr-reading-gold', golden);
    banner.classList.toggle('gold', golden);
    subtitle.hidden = !golden;
    label.textContent = (golden ? waitGold : waitNormal)[index];
  }
  render();
  const timer = setInterval(() => {
    if (document.hidden || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    if (!golden && Math.random() < 0.06) {
      golden = true;
      index = Math.floor(Math.random() * waitGold.length);
    } else {
      const count = golden ? waitGold.length : waitNormal.length;
      index = (index + 1 + Math.floor(Math.random() * (count - 1))) % count;
    }
    render();
  }, 2500);

  const request = {
    get active() { return current === request; },
    streaming() {
      if (current !== request) return;
      clearInterval(timer);
      if (golden) status.textContent = goldHint;
    },
    finish() {
      if (current !== request) return;
      current = null;
      clearInterval(timer);
      surface.classList.remove('xlr-reading-gold');
      if (status.textContent === hint || status.textContent === goldHint) status.textContent = '';
      button.disabled = false;
      button.textContent = '让模型解卦';
    },
  };
  current = request;
  return request;
}
