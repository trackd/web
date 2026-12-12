/* Rewind image addon for pinned unmodified asciinema-player 3.19.0. */
export function imageLayer(image) {
  if (image.protocol === 'sixel' || image.protocol === 'iterm2') return 'raster';
  if (image.protocol !== 'kitty') return 'unsupported';
  return image.z < -1073741824 ? 'deep' : image.z < 0 ? 'middle' : 'front';
}

export function attachImages(player, recording, base, onFrame, resources) {
  const term = player.el.querySelector('.ap-term');
  if (!term) throw new Error('Pinned official terminal geometry is unavailable.');
  const layers = [];
  for (const front of [false, true]) {
    const layer = document.createElement('div');
    layer.className = 'rewind-image-layer';
    layer.style.zIndex = front ? '5' : '2';
    layer.style.position = 'absolute';
    layer.style.inset = 'var(--pad-y) auto auto var(--pad-x)';
    layer.style.width = 'calc(var(--term-cols) * 1ch)';
    layer.style.height = 'calc(var(--term-rows) * var(--term-line-height))';
    layer.style.overflow = 'hidden';
    layer.style.pointerEvents = 'none';
    if (front) term.appendChild(layer);
    else term.insertBefore(layer, term.querySelector('.ap-term-foreground, .ap-term-symbols'));
    layers.push(layer);
  }
  const deep = layers[0].cloneNode(false);
  deep.style.zIndex = '1';
  deep.classList.add('rewind-image-deep');
  term.insertBefore(deep, layers[0]);
  const rowMasks = new Map();
  const template = document.createElement('template');
  let backgroundRects = [];
  function explicitBackgrounds(frame) {
    const rectangles = [];
    for (let row = 0; row < frame.rows.length; row++) {
      const id = frame.rows[row];
      let runs = rowMasks.get(id);
      if (!runs) {
        // Parse inertly; no recording HTML is attached to the document.
        template.innerHTML = recording.rowPool[id];
        runs = [];
        let x = 0;
        for (const run of template.content.children) {
          if (run.tagName !== 'SPAN' || !run.hasAttribute('data-cells')) throw new Error('Unsupported background-mask row.');
          const width = Number.parseFloat(run.style.width);
          if (!Number.isFinite(width) || width <= 0 || !run.style.width.endsWith('px') || x + width > recording.columns * 10)
            throw new Error('Invalid background-mask geometry.');
          if (run.dataset.background !== '0') runs.push({x, width});
          x += width;
        }
        if (x !== recording.columns * 10) throw new Error('Incomplete background-mask row.');
        rowMasks.set(id, runs);
        template.innerHTML = '';
      }
      for (const run of runs) rectangles.push({x:run.x,y:row*20,width:run.width,height:20});
    }
    return rectangles;
  }
  const nodes = new Map(), urls = new Map(), failedAssets = new Set();
  if (!resources) for (const [id, asset] of Object.entries(recording.assets)) urls.set(id, new URL(asset.url, base).href);
  let frameIndex = -1, request = 0, disposed = false, running = false, unsupported = 0;
  function releaseNode(node) {
    node.bitmap.removeEventListener('error', node.onError);
    node.bitmap.removeEventListener('load', node.onLoad);
    node.bitmap.removeAttribute('src');
    node.element.remove();
  }
  function retirePreviousImages() {
    // Keep the preceding raster visible until the replacement PNGs decode.
    // Removing it when src is assigned causes blank charts during playback.
    if ([...nodes.values()].some(node => node.seen && !node.ready)) return;
    for (const [key,node] of nodes) if (!node.seen) { releaseNode(node); nodes.delete(key); }
    resources?.trim();
  }
  function render() {
    if (disposed) return;
    const time = player.getCurrentTime() ?? 0;
    let low = 0, high = recording.frames.length;
    while (low < high) {
      const middle = (low + high) >>> 1;
      if (recording.frames[middle].time <= time) low = middle + 1;
      else high = middle;
    }
    const next = low - 1;
    if (next === frameIndex) return;
    frameIndex = next;
    for (const node of nodes.values()) node.seen = false;
    unsupported = 0;
    const sourceImages = next < 0 ? [] : recording.frames[next].images;
    const images = sourceImages.filter(image => !image.status);
    unsupported = sourceImages.length - images.length;
    // Preserve other protocols' paint order. Within Kitty slots, the spec orders
    // equal-z overlapping images by image ID, independently of upload order.
    const kittyOrder = images.filter(image => image.protocol === 'kitty')
      .sort((a, b) => a.z - b.z || a.imageId - b.imageId);
    let kittyIndex = 0;
    for (let index = 0; index < images.length; index++)
      if (images[index].protocol === 'kitty') images[index] = kittyOrder[kittyIndex++];
    resources?.selectFrame(images.filter(image => imageLayer(image) !== 'unsupported'));
    for (let index = 0; index < images.length; index++) {
      const image = images[index];
      const plane = imageLayer(image);
      if (plane === 'unsupported') { unsupported++; continue; }
      let url;
      try { url = resources ? resources.url(image.asset) : urls.get(image.asset); }
      catch { failedAssets.add(image.asset); continue; }
      if (!url) { unsupported++; continue; }
      const key = `${image.asset}:${image.imageId}:${image.placementId}:${index}`;
      let node = nodes.get(key);
      if (!node) {
        const element = document.createElement('div'), bitmap = document.createElement('img');
        // Never paint a pending raster or its broken-image/alt placeholder.
        // `complete` can be true before decode (and for failed images).
        element.style.visibility = 'hidden';
        bitmap.alt = ''; bitmap.draggable = false;
        const onError = () => {
          if (disposed) return;
          failedAssets.add(image.asset);
          element.style.visibility = 'hidden';
          retirePreviousImages();
          onFrame?.(frameIndex < 0 ? null : recording.frames[frameIndex], unsupported + failedAssets.size);
        };
        const onLoad = async () => {
          try { await bitmap.decode(); }
          catch { onError(); return; }
          if (disposed) return;
          node.ready = true;
          if (node.seen) element.style.visibility = '';
          retirePreviousImages();
          if (failedAssets.delete(image.asset))
            onFrame?.(frameIndex < 0 ? null : recording.frames[frameIndex], unsupported + failedAssets.size);
        };
        bitmap.addEventListener('error', onError);
        bitmap.addEventListener('load', onLoad);
        Object.assign(element.style, {position:'absolute',overflow:'hidden'});
        Object.assign(bitmap.style, {width:'100%',height:'100%',display:'block',maxWidth:'none'});
        element.appendChild(bitmap);
        node = {element, bitmap, onError, onLoad, seen: true, ready: false}; nodes.set(key, node);
        bitmap.src = url;
      }
      node.seen = true;
      node.element.style.visibility = node.ready ? '' : 'hidden';
      const layer = plane === 'deep' ? deep : layers[plane === 'middle' ? 0 : 1];
      layer.appendChild(node.element);
      node.element.dataset.protocol = image.protocol;
      node.element.dataset.plane = plane;
      node.element.dataset.asset = image.asset;
      node.element.dataset.imageId = String(image.imageId);
      node.element.dataset.placementId = String(image.placementId);
      Object.assign(node.element.style, {
        left: `${100 * image.x / (recording.columns * 10)}%`, top: `${100 * image.y / (recording.rows * 20)}%`,
        width: `${100 * image.width / (recording.columns * 10)}%`, height: `${100 * image.height / (recording.rows * 20)}%`,
        zIndex: String(image.protocol === 'kitty' ? image.z : 0),
        clipPath: `inset(${100*(image.clipTop||0)/image.height}% ${100*(image.clipRight||0)/image.width}% ${100*(image.clipBottom||0)/image.height}% ${100*(image.clipLeft||0)/image.width}%)`
      });
      const asset = recording.assets[image.asset];
      const sourceWidth = image.sourceWidth || asset.width, sourceHeight = image.sourceHeight || asset.height;
      const sourceX = image.sourceX || 0, sourceY = image.sourceY || 0;
      const cropped = sourceX || sourceY || sourceWidth !== asset.width || sourceHeight !== asset.height;
      Object.assign(node.bitmap.style, {
        position: cropped ? 'absolute' : 'static',
        width: cropped ? `${100*asset.width/sourceWidth}%` : '100%',
        height: cropped ? `${100*asset.height/sourceHeight}%` : '100%',
        left: `${-100*sourceX/sourceWidth}%`, top: `${-100*sourceY/sourceHeight}%`,
        objectFit: cropped ? 'fill' : image.preserveAspect ? 'contain' : 'fill'
      });
    }
    retirePreviousImages();
    if (images.some(image => imageLayer(image) === 'deep')) {
      backgroundRects = explicitBackgrounds(recording.frames[next]);
      const holes = backgroundRects.map(rect => `<rect x="${rect.x}" y="${rect.y}" width="${rect.width}" height="${rect.height}" fill="black"/>`).join('');
      const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${recording.columns*10}" height="${recording.rows*20}"><defs><mask id="m" maskUnits="userSpaceOnUse"><rect width="100%" height="100%" fill="white"/>${holes}</mask></defs><rect width="100%" height="100%" fill="white" mask="url(#m)"/></svg>`;
      deep.style.maskImage = `url("data:image/svg+xml,${encodeURIComponent(svg)}")`;
      deep.style.maskSize = '100% 100%';
      deep.style.maskRepeat = 'no-repeat';
    } else { backgroundRects = []; deep.style.maskImage = ''; }
    onFrame?.(next < 0 ? null : recording.frames[next], unsupported + failedAssets.size);
  }
  function tick() { request = 0; render(); if (running && !disposed) request = requestAnimationFrame(tick); }
  function schedule() { if (!request && !disposed) request = requestAnimationFrame(tick); }
  player.addEventListener('playing', () => { running = true; schedule(); });
  // The official renderer can seek internally after a resize. Resuming that
  // seek emits timing/seeked rather than another playing event. Follow its
  // clock rate and output as well so the overlay cannot remain on an old frame.
  player.addEventListener('timing', timing => { running = timing.rate > 0; render(); schedule(); });
  player.addEventListener('output', render);
  for (const event of ['pause','ended']) player.addEventListener(event, () => { running = false; schedule(); });
  for (const event of ['seeked','reset','resize']) player.addEventListener(event, schedule);
  schedule();
  return {
    render,
    get frameIndex() { return frameIndex; },
    get unsupported() { return unsupported; },
    get backgroundMaskRects() { return backgroundRects; },
    get elements() { return [...nodes.values()].map(node => node.bitmap); },
    dispose() {
      if (disposed) return;
      disposed = true; running = false; cancelAnimationFrame(request);
      for (const node of nodes.values()) releaseNode(node);
      for (const layer of layers) { layer.replaceChildren(); layer.remove(); }
      deep.replaceChildren(); deep.style.maskImage = '';
      deep.remove();
      nodes.clear(); urls.clear(); rowMasks.clear(); failedAssets.clear(); backgroundRects = [];
      template.innerHTML = '';
      recording = null; onFrame = null; resources = null;
      // The public API lacks removeEventListener. Dispose the owned player too;
      // callbacks then become unreachable. Do not repeatedly attach to one player.
    }
  };
}
