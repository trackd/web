// Font ink need not reach cell edges. Decorate isolated light box glyphs emitted
// by pinned official3.19.0 with cell-sized CSS masks, keeping its original text.
// No extra DOM nodes or per-frame full-screen scan; only changed rows are visited.
const boxPaths = {
  '─':'M0 10H10', '│':'M5 0V20', '┌':'M5 20V10H10', '┐':'M0 10H5V20',
  '└':'M5 0V10H10', '┘':'M0 10H5V0', '├':'M5 0V20M5 10H10',
  '┤':'M5 0V20M0 10H5', '┬':'M0 10H10M5 10V20', '┴':'M0 10H10M5 0V10',
  '┼':'M0 10H10M5 0V20', '╭':'M5 20V15Q5 10 10 10',
  '╮':'M0 10Q5 10 5 15V20', '╰':'M5 0V5Q5 10 10 10', '╯':'M0 10Q5 10 5 5V0'
};
const boxMasks = new Map(Object.entries(boxPaths).map(([glyph,path]) => [glyph,
  `url("data:image/svg+xml,${encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 20" preserveAspectRatio="none"><path d="${path}" fill="none" stroke="white" stroke-width="1"/></svg>`)}")`]));
// Fill complete terminal cells for Powerline caps rather than clipping font ink.
for(const [glyph,path] of [['\ue0b0','M0 0L10 10L0 20Z'],['\ue0b2','M10 0L0 10L10 20Z'],['\ue0b4','M0 0A10 10 0 0 1 0 20Z'],['\ue0b6','M10 0A10 10 0 0 0 10 20Z']])
  boxMasks.set(glyph,`url("data:image/svg+xml,${encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 20" preserveAspectRatio="none"><path d="${path}" fill="white"/></svg>`)}")`);
const doublePaths = {
  '║':'M3.5 0V20M6.5 0V20', '═':'M0 8.5H10M0 11.5H10',
  '╔':'M3.5 20V8.5H10M6.5 20V11.5H10', '╗':'M0 8.5H6.5V20M0 11.5H3.5V20',
  '╚':'M3.5 0V11.5H10M6.5 0V8.5H10', '╝':'M0 11.5H6.5V0M0 8.5H3.5V0',
  '╠':'M3.5 0V20M6.5 0V8.5H10M6.5 20V11.5H10',
  '╣':'M6.5 0V20M3.5 0V8.5H0M3.5 20V11.5H0',
  '╦':'M0 8.5H10M0 11.5H3.5V20M10 11.5H6.5V20',
  '╩':'M0 11.5H10M0 8.5H3.5V0M10 8.5H6.5V0',
  '╬':'M0 8.5H3.5V0M6.5 0V8.5H10M0 11.5H3.5V20M6.5 20V11.5H10'
};
for (const [glyph,path] of Object.entries(doublePaths)) boxMasks.set(glyph,
  `url("data:image/svg+xml,${encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 20" preserveAspectRatio="none"><path d="${path}" fill="none" stroke="white" stroke-width="1"/></svg>`)}")`);
// Complements of the standard left/right Powerline triangles (Contour E0D6/7).
for (const [glyph,cutout] of [['\ue0d6','M10 0V20L0 10Z'],['\ue0d7','M0 0V20L10 10Z']]) {
  boxMasks.set(glyph,`url("data:image/svg+xml,${encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 20" preserveAspectRatio="none"><path d="M0 0H10V20H0Z${cutout}" fill="white" fill-rule="evenodd"/></svg>`)}")`);
}

export function attachTerminalGlyphs(player) {
  const text = player.el.querySelector('.ap-player');
  if (!text) throw new Error('Pinned official text geometry is unavailable.');
  function mark(element,mask) {
    element.dataset.rewindBox = '';
    element.style.setProperty('--rewind-box-mask',mask);
  }
  function containsMask(value) {
    for (let index=0;index<value.length;index++) if (value.charCodeAt(index)>0x2400 && boxMasks.has(value[index])) return true;
    return false;
  }
  function decorate(span) {
    if(span.hasAttribute('data-rewind-vector'))return;
    const value = span.textContent, mask = boxMasks.get(value);
    if (mask) {
      mark(span,mask);
    } else if (containsMask(value)) {
      // Fallback glyphs can share a text run. Split only runs containing supported
      // glyphs and preserve every original character and cell.
      const fragment = document.createDocumentFragment();
      let start = 0;
      for (let index = 0; index < value.length; index++) {
        const mask = boxMasks.get(value[index]);
        if (!mask) continue;
        if (index > start) fragment.append(value.slice(start,index));
        const glyph = document.createElement('i');
        glyph.textContent = value[index]; mark(glyph,mask);
        fragment.append(glyph); start = index + 1;
      }
      if (start < value.length) fragment.append(value.slice(start));
      span.replaceChildren(fragment);
    }
  }
  function visit(node) {
    if (node.nodeType !== 1) return;
    if (node.matches('.ap-row > span,.rewind-cell')) decorate(node);
    else for (const span of node.querySelectorAll('.ap-row > span,.rewind-cell')) decorate(span);
  }
  visit(text);
  const observer = new MutationObserver(records => {
    for (const record of records) for (const node of record.addedNodes) visit(node);
  });
  observer.observe(text,{childList:true,subtree:true});
  return {dispose() { observer.disconnect(); }};
}

