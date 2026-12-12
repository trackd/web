import {attachImages} from './images.js';
import {loadBundle} from './bundle.js';
import {attachTerminalGlyphs} from './terminal-glyphs.js';

export const addonVersion = 'official-addon-1';

// Own the player, image addon and bundle URLs as one lifetime.
export async function createAddon(root) {
  const host = root.querySelector('[data-player-host]');
  const health = root.querySelector('[data-health]');
  const metadata = root.querySelector('[data-shell-details]');
  const download = root.querySelector('[data-raw-download]');
  if (!host || !health || !metadata) throw new Error('Incomplete Rewind addon container.');
  const stop = new AbortController();
  let bundle, player, images, boxes, disposed = false;
  function dispose() {
    if (disposed) return;
    disposed = true; stop.abort();
    boxes?.dispose(); images?.dispose(); player?.dispose();
    if (bundle && download?.href === bundle.rawUrl) { download.removeAttribute('href'); download.setAttribute('aria-disabled','true'); }
    bundle?.dispose();
    window.removeEventListener('pagehide', onPageHide);
  }
  function onPageHide(event) { if (!event.persisted) dispose(); }
  window.addEventListener('pagehide', onPageHide);
  try {
    let recording, timeline, cast;
    if (root.dataset.bundle) {
      timeline = new URL(root.dataset.bundle, document.baseURI);
      bundle = await loadBundle(timeline, {signal:stop.signal});
      recording = bundle.recording; cast = bundle.rawUrl;
    } else {
      timeline = new URL(root.dataset.timeline, document.baseURI);
      cast = new URL(root.dataset.cast, document.baseURI).href;
      const response = await fetch(timeline, {signal:stop.signal});
      if (!response.ok) throw new Error('Could not load image timeline: HTTP ' + response.status);
      recording = await response.json();
    }
    if (recording.format !== 'rewind-enhanced' || recording.version !== 2 || !recording.frames?.length)
      throw new Error('Unsupported Rewind addon timeline. Re-export with current Rewind.');
    if (!Number.isInteger(recording.columns) || !Number.isInteger(recording.rows) || recording.columns < 1 || recording.rows < 1 ||
        recording.columns > 1000 || recording.rows > 1000 || !Number.isFinite(recording.duration) || recording.duration < 0)
      throw new Error('Invalid recording dimensions or duration.');
    if (!Array.isArray(recording.rowPool) || !recording.assets || Array.isArray(recording.assets)) throw new Error('Invalid recording resources.');
    let previous = -1;
    for (const frame of recording.frames) {
      if (!Number.isFinite(frame.time) || frame.time < 0 || frame.time < previous || !Array.isArray(frame.images) || frame.images.length > 4096 ||
          !Array.isArray(frame.rows) || frame.rows.length !== recording.rows) throw new Error('Invalid image timeline frame.');
      for (const id of frame.rows) if (!Number.isInteger(id) || typeof recording.rowPool[id] !== 'string') throw new Error('Invalid image-mask row reference.');
      for (const image of frame.images) {
        if (!image || typeof image !== 'object') throw new Error('Invalid image placement.');
        if (!['kitty','sixel','iterm2'].includes(image.protocol)) continue;
        if (!Object.hasOwn(recording.assets,image.asset) || ![image.x,image.y,image.width,image.height].every(Number.isFinite) ||
            image.width <= 0 || image.height <= 0 || image.width > 32768 || image.height > 32768) throw new Error('Invalid image geometry or resource reference.');
      }
      previous = frame.time;
    }
    for (const asset of Object.values(recording.assets)) {
      if (bundle ? !bundle.assetUrls.has(asset.url) : !/^assets\/[a-f0-9]{64}\.png$/.test(asset.url)) throw new Error('Unsupported image resource URL.');
    }
    if (bundle && download) { download.href = bundle.rawUrl; download.download = 'recording.cast'; download.removeAttribute('aria-disabled'); }
    const assetCount = Object.keys(recording.assets).length;
    const resourceSummary = `${assetCount} image resource${assetCount === 1 ? '' : 's'}`;
    let lastUnsupported = -1, lastCwd, lastCommand, lastProgress;
    player = AsciinemaPlayer.create(cast, host, {
      preload:true, speed:1, adaptivePalette:false,
      // Sidecar and official clock use source time; do not compress idle time on one side only.
      idleTimeLimit:Infinity
    });
    player.addEventListener('error', error => { health.textContent = 'Playback failed: ' + error.message; });
    await player.seek(Math.min(1,recording.duration/2));
    if (disposed) throw new DOMException('Playback was disposed.', 'AbortError');
    boxes = attachTerminalGlyphs(player);
    images = attachImages(player, recording, timeline, (frame, unsupported) => {
      if (unsupported !== lastUnsupported) {
        health.textContent = resourceSummary + (unsupported ? ` · ${unsupported} image warning${unsupported === 1 ? '' : 's'}` : '');
        lastUnsupported = unsupported;
      }
      if (frame && (frame.cwd !== lastCwd || frame.command !== lastCommand || frame.progress !== lastProgress)) {
        metadata.textContent = [frame.cwd,frame.command,frame.progress].filter(Boolean).join(' · ');
        lastCwd=frame.cwd; lastCommand=frame.command; lastProgress=frame.progress;
      } else if (!frame) { metadata.textContent=''; lastCwd=lastCommand=lastProgress=undefined; }
    });
    const controller = {player,dispose};
    root.dispatchEvent(new CustomEvent('rewind-ready',{detail:controller,bubbles:true}));
    return controller;
  } catch (error) { dispose(); throw error; }
}

for (const root of document.querySelectorAll('[data-rewind-addon]')) {
  if (root.hasAttribute('data-bundle-param')) {
    const source = new URL(document.URL).searchParams.get(root.dataset.bundleParam);
    if (!source) { root.querySelector('[data-health]').textContent='Choose a bundle with ?src=recording.rewind.zst'; continue; }
    root.dataset.bundle=source;
  }
  createAddon(root).catch(error => {
    const health=root.querySelector('[data-health]');
    if (health) health.textContent='Could not load recording: '+error.message;
  });
}
