import {attachImages} from './images.js';
import {loadBundle} from './bundle.js';
import {attachTerminalGlyphs} from './terminal-glyphs.js';
import {recordingMetadata} from './metadata.js';

export const addonVersion = 'official-addon-2';

// Sidecar rows are untrusted input. Rebuild only text and bounded span styles;
// recording HTML, links, event attributes and embedded elements are never attached.
export function statusRowFragment(html) {
  if (typeof html !== 'string' || html.length > 262144) throw new Error('Invalid status row.');
  const parsed = document.createElement('template');
  parsed.innerHTML = html;
  const result = document.createDocumentFragment();
  function copy(source, parent, depth) {
    if (depth > 16) throw new Error('Status row nesting exceeds limit.');
    for (const child of source.childNodes) {
      if (child.nodeType === 3) { parent.append(document.createTextNode(child.data)); continue; }
      if (child.nodeType !== 1 || !['SPAN','A'].includes(child.tagName)) continue;
      const span = document.createElement('span');
      for (const name of ['color','background-color','font-weight','font-style','text-decoration']) {
        const value = child.style.getPropertyValue(name);
        if (value && !/url\(|var\(|expression|[<>]/i.test(value)) span.style.setProperty(name,value);
      }
      const width = Number.parseFloat(child.style.width);
      if (child.tagName === 'SPAN' && Number.isFinite(width) && width > 0 && width <= 4000) {
        span.style.display = 'inline-block'; span.style.width = `${width/10}ch`;
      }
      copy(child,span,depth+1); parent.append(span);
    }
  }
  copy(parsed.content,result,0);
  return result;
}

// Own the player, image addon and bundle URLs as one lifetime.
export async function createAddon(root, {imageCache = {}} = {}) {
  const host = root.querySelector('[data-player-host]');
  const health = root.querySelector('[data-health]');
  const metadata = root.querySelector('[data-shell-details]');
  const metadataParent = metadata?.parentNode, metadataNext = metadata?.nextSibling;
  const download = root.querySelector('[data-raw-download]');
  if (!host || !health || !metadata) throw new Error('Incomplete Rewind addon container.');
  const ownsStyleClass = !root.classList.contains('rewind-addon');
  root.classList.add('rewind-addon');
  const stop = new AbortController();
  let bundle, player, images, boxes, fidelityNotes, status, details, geometry, disposed = false;
  function dispose() {
    if (disposed) return;
    disposed = true; stop.abort();
    fidelityNotes?.remove(); fidelityNotes = undefined;
    status?.remove();
    geometry?.disconnect(); geometry = undefined;
    if (details && metadata.parentNode === details && metadataParent) {
      metadataParent.insertBefore(metadata,metadataNext?.parentNode === metadataParent ? metadataNext : null);
    }
    details?.remove(); status = details = undefined;
    boxes?.dispose(); images?.dispose(); player?.dispose();
    if (bundle && download?.href === bundle.rawUrl) { download.removeAttribute('href'); download.setAttribute('aria-disabled','true'); }
    bundle?.dispose();
    boxes = images = bundle = undefined;
    if (ownsStyleClass) root.classList.remove('rewind-addon');
    window.removeEventListener('pagehide', onPageHide);
  }
  function onPageHide(event) { if (!event.persisted) dispose(); }
  window.addEventListener('pagehide', onPageHide);
  try {
    const current=await recordingMetadata(root,stop.signal);
    const expectedHash=current?.outputFiles?.find(file=>file.path===current.bundle)?.sha256;
    let recording, timeline, cast;
    if (root.dataset.bundle) {
      timeline = new URL(root.dataset.bundle, document.baseURI);
      bundle = await loadBundle(timeline, {signal:stop.signal,imageCache,expectedSha256:expectedHash});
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
    if (recording.presentationCast !== undefined) {
      if (recording.presentationCast !== 'presentation.cast') throw new Error('Invalid presentation cast reference.');
      cast = bundle ? bundle.presentationUrl : new URL('presentation.cast',timeline).href;
      if (!cast) throw new Error('Missing presentation cast.');
    }
    if (!Number.isInteger(recording.columns) || !Number.isInteger(recording.rows) || recording.columns < 1 || recording.rows < 1 ||
        recording.columns > 1000 || recording.rows > 1000 || !Number.isFinite(recording.duration) || recording.duration < 0)
      throw new Error('Invalid recording dimensions or duration.');
    if (!Array.isArray(recording.rowPool) || !recording.assets || Array.isArray(recording.assets)) throw new Error('Invalid recording resources.');
    let previous = -1;
    for (const frame of recording.frames) {
      if (!Number.isFinite(frame.time) || frame.time < 0 || frame.time < previous || !Array.isArray(frame.images) || frame.images.length > 4096 ||
          !Array.isArray(frame.rows) || frame.rows.length !== recording.rows) throw new Error('Invalid image timeline frame.');
      for (const id of frame.rows) if (!Number.isInteger(id) || typeof recording.rowPool[id] !== 'string') throw new Error('Invalid image-mask row reference.');
      if (frame.statusVisible && (!Number.isInteger(frame.statusRow) || typeof recording.rowPool[frame.statusRow] !== 'string')) throw new Error('Invalid status row reference.');
      for (const image of frame.images) {
        if (!image || typeof image !== 'object') throw new Error('Invalid image placement.');
        if (!['kitty','sixel','iterm2'].includes(image.protocol)) continue;
        if (!Object.hasOwn(recording.assets,image.asset) || ![image.x,image.y,image.width,image.height].every(Number.isFinite) ||
            image.width <= 0 || image.height <= 0 || image.width > 32768 || image.height > 32768) throw new Error('Invalid image geometry or resource reference.');
      }
      previous = frame.time;
    }
    for (const [id, asset] of Object.entries(recording.assets)) {
      const allowed = bundle?.imageResources ? bundle.imageResources.has(id) :
        bundle ? bundle.assetUrls.has(asset.url) : /^assets\/[a-f0-9]{64}\.png$/.test(asset.url);
      if (!allowed) throw new Error('Unsupported image resource URL.');
    }
    // Recording notes are inert, bounded metadata, never recording HTML. Keep
    // them separate from live image failures so supported content keeps playing.
    const notes = Array.isArray(recording.warnings) ? recording.warnings.slice(0,32).filter(note => typeof note === 'string') : [];
    if (notes.length) {
      fidelityNotes = document.createElement('details');
      fidelityNotes.setAttribute('data-rewind-fidelity','');
      const summary = document.createElement('summary'), list = document.createElement('ul');
      summary.textContent = `Recording fidelity notes (${notes.length}${recording.warnings.length > 32 ? '+' : ''})`;
      for (const note of notes) {
        const item = document.createElement('li');
        item.textContent = note.length > 4096 ? note.slice(0,4095) + '…' : note;
        list.append(item);
      }
      fidelityNotes.append(summary,list);
      health.after(fidelityNotes);
    }
    if (bundle && download) { download.href = bundle.rawUrl; download.download = 'recording.cast'; download.removeAttribute('aria-disabled'); }
    const assetCount = Object.keys(recording.assets).length;
    const resourceSummary = assetCount ? `${assetCount} image resource${assetCount === 1 ? '' : 's'}` : 'Terminal recording ready';
    let lastUnsupported = -1, lastCwd, lastCommand, lastProgress;
    player = AsciinemaPlayer.create(cast, host, {
      preload:true, adaptivePalette:false, controls:true,
      // Sidecar and official clock use source time; do not compress idle time on one side only.
      idleTimeLimit:Infinity
    });
    player.addEventListener('error', error => { health.textContent = 'Playback failed: ' + error.message; });
    await player.seek(0);
    if (disposed) throw new DOMException('Playback was disposed.', 'AbortError');
    boxes = attachTerminalGlyphs(player);
    const term = player.el.querySelector('.ap-term');
    const surface = player.el.querySelector('.ap-player') ?? player.el;
    status = document.createElement('div');
    status.className = 'rewind-status-display'; status.hidden = true;
    status.setAttribute('aria-label','Recorded host-writable status line');
    term.after(status);
    function layoutStatus() {
      if (!status || status.hidden) { surface.style.paddingBottom = '0px'; return; }
      const style = getComputedStyle(term);
      status.style.fontFamily = style.fontFamily; status.style.fontSize = style.fontSize;
      status.style.lineHeight = style.lineHeight; status.style.width = `${term.getBoundingClientRect().width}px`;
      status.style.paddingLeft = style.paddingLeft; status.style.paddingRight = style.paddingRight;
      surface.style.paddingBottom = `${status.getBoundingClientRect().height + 4}px`;
    }
    geometry = new ResizeObserver(layoutStatus); geometry.observe(term);
    details = document.createElement('details');
    details.dataset.rewindDetails = '';
    const summary = document.createElement('summary'), diagnostic = document.createElement('pre');
    const shellDetails = document.createElement('dl'), contextDetails = document.createElement('div');
    shellDetails.dataset.rewindShell = ''; contextDetails.dataset.rewindContexts = '';
    diagnostic.dataset.rewindDiagnostic = '';
    summary.textContent = 'Recording details'; details.append(summary,shellDetails,contextDetails,diagnostic); metadata.after(details); details.append(metadata);
    let detailFrame;
    let renderedDetails;
    function field(list, name, value) {
      if (value === undefined || value === null || value === '') return;
      const label = document.createElement('dt'), content = document.createElement('dd');
      label.textContent = name;
      content.textContent = String(value).slice(0,8192);
      list.append(label,content);
    }
    function updateDetails() {
      if (!details?.open) return;
      const frame = detailFrame;
      if (renderedDetails === frame) return;
      renderedDetails = frame;
      shellDetails.replaceChildren(); contextDetails.replaceChildren();
      const shell = frame?.shell;
      field(shellDetails,'Integration',shell?.protocol);
      field(shellDetails,'Phase',shell?.phase);
      field(shellDetails,'Prompt',shell?.promptKind);
      field(shellDetails,'Command',shell?.command || frame?.command);
      field(shellDetails,'Exit code',shell?.exitCode);
      field(shellDetails,'Duration',Number.isFinite(shell?.duration) ? `${shell.duration.toFixed(3)} s` : undefined);
      field(shellDetails,'Directory',frame?.cwd);
      field(shellDetails,'Directory source',shell?.directorySource);
      field(shellDetails,'Windows producer',shell?.isWindows);
      field(shellDetails,'Reflow request',typeof shell?.reflow === 'boolean' ? (shell.reflow ? 'enabled' : 'disabled') : undefined);
      const contexts = Array.isArray(shell?.contexts) ? shell.contexts.slice(0,32) : [];
      for (const [index,context] of [...contexts,...(shell?.lastCompletedContext ? [shell.lastCompletedContext] : [])].entries()) {
        if (!context || typeof context !== 'object') continue;
        const group = document.createElement('section'), heading = document.createElement('h4'), values = document.createElement('dl');
        heading.textContent = index < contexts.length ? `Active ${context.type === 'command' ? 'command' : 'shell'} context` : 'Last completed context';
        for (const [label,key] of [['ID','id'],['Type','type'],['Host','hostname'],['User','user'],['Process ID','processId'],['Directory','directory'],['Command','command'],['Started at','startedAt'],['Ended at','endedAt'],['Outcome','outcome'],['Exit code','exitCode']]) field(values,label,context[key]);
        group.append(heading,values); contextDetails.append(group);
      }
      diagnostic.textContent = JSON.stringify({
        time:frame?.time ?? 0, viewport:`${recording.columns} × ${recording.rows}`,
        title:frame?.title ?? '', directory:frame?.cwd ?? '', command:frame?.command ?? '',
        progress:frame?.progress ?? '', statusVisible:!!frame?.statusVisible,
        fidelity:frame?.complete === false ? 'Best effort; see fidelity notes' : 'Within modeled profile',
        playback:recording.presentationCast ? 'Main-display projection; download retains original raw cast' : 'Original cast',
        latestContextAnnotation:frame?.context ?? '', images:frame?.images.length ?? 0
      },null,2);
    }
    details.addEventListener('toggle',updateDetails);
    let statusId = -1;
    images = attachImages(player, recording, timeline, (frame, unsupported) => {
      status.hidden = !frame?.statusVisible;
      if (frame?.statusVisible) {
        layoutStatus();
        status.style.backgroundColor = frame.background;
        if (statusId !== frame.statusRow) { status.replaceChildren(statusRowFragment(recording.rowPool[frame.statusRow])); statusId = frame.statusRow; }
      }
      detailFrame = frame; updateDetails();
      if (unsupported !== lastUnsupported) {
        health.textContent = resourceSummary + (unsupported ? ` · ${unsupported} image warning${unsupported === 1 ? '' : 's'}` : '');
        lastUnsupported = unsupported;
      }
      if (frame && (frame.cwd !== lastCwd || frame.command !== lastCommand || frame.progress !== lastProgress)) {
        metadata.textContent = [frame.cwd,frame.command,frame.progress].filter(Boolean).join(' · ');
        lastCwd=frame.cwd; lastCommand=frame.command; lastProgress=frame.progress;
      } else if (!frame) { metadata.textContent=''; lastCwd=lastCommand=lastProgress=undefined; }
    }, bundle?.imageResources);
    const controller = {player,dispose,get imageCacheStats() { return bundle?.imageResources?.stats; }};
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
