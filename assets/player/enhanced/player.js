/* Rewind enhanced POC. Own derived format; no third-party player/runtime dependency. */
(() => {
  "use strict";
  const root = document.querySelector("[data-rewind-source]");
  if (!root) return;
  const get = name => root.querySelector("." + name);
  const health = get("health"), play = get("play"), seek = get("seek");
  const source = new URL(root.dataset.rewindSource, document.baseURI);
  let data, position = 0, playing = false, previous = 0, request = 0, rendered = -1;
  let imageNodes = new Map();
  let cropFrameLimited = false;
  let cropRenderingFailed = false;
  let imageFrameLimited = false;
  let prefetchSecond = -1, prefetchFrame = -1, prefetchQueue = [];
  const prefetched = new Set(), prefetching = new Set();
  const failedAssets = new Set();
  const icons = {
    play: '<path d="m8 5 11 7-11 7Z"/>', pause: '<path d="M7 5h4v14H7zM15 5h4v14h-4z"/>',
    restart: '<path d="M5 5v6h6M5 11a8 8 0 1 1 1 7" fill="none" stroke="currentColor" stroke-width="2"/>',
    fullscreen: '<path d="M8 3H3v5m13-5h5v5M3 16v5h5m13-5v5h-5" fill="none" stroke="currentColor" stroke-width="2"/>'
  };
  function iconButton(button, icon, label) {
    if (button.dataset.icon !== icon) {
      button.innerHTML = `<svg viewBox="0 0 24 24" aria-hidden="true">${icons[icon]}</svg>`;
      button.dataset.icon = icon;
    }
    if (button.getAttribute("aria-label") !== label) { button.setAttribute("aria-label", label); button.title = label; }
  }
  function playIcon() { iconButton(play, playing ? "pause" : "play", playing ? "Pause" : "Play"); }
  playIcon(); iconButton(get("restart"), "restart", "Restart"); iconButton(get("fullscreen"), "fullscreen", "Full screen");
  // Keep old generated pages usable with the separate player distribution.
  for (const name of ["background-plane", "image-middle"]) if (!get(name)) {
    const plane = document.createElement("div"); plane.className = name; plane.setAttribute("aria-hidden", "true"); get("terminal").appendChild(plane);
  }
  function alignCells(row, backgroundRow) {
    if (backgroundRow) backgroundRow.replaceChildren();
    row.querySelectorAll("[data-cells]").forEach(run => {
      if (backgroundRow) {
        const background = document.createElement("span");
        Object.assign(background.style, {display:"inline-block", width:run.style.width, height:data.cellHeight + "px", verticalAlign:"top",
          backgroundColor:run.dataset.background === "0" ? "transparent" : run.style.backgroundColor});
        backgroundRow.appendChild(background); run.style.backgroundColor = "transparent";
      }
      const text = run.textContent, fragment = document.createDocumentFragment();
      const accessible = document.createElement("span");
      accessible.className = "cell-text"; accessible.textContent = text; fragment.appendChild(accessible);
      let offset = 0;
      run.dataset.cells.split(",").forEach(spec => {
        const [length, width] = spec.split(":").map(Number), cell = document.createElement("span");
        cell.className = "terminal-cell"; cell.setAttribute("aria-hidden", "true"); cell.style.width = width * data.cellWidth + "px";
        cell.textContent = text.slice(offset, offset + length);
        if (/[\uE000-\uF8FF\u{F0000}-\u{10FFFD}]/u.test(cell.textContent)) cell.classList.add("nerd-symbol");
        offset += length; fragment.appendChild(cell);
      });
      run.replaceChildren(fragment);
    });
  }
  const formatTime = seconds => `${Math.floor(seconds / 60)}:${String(Math.floor(seconds % 60)).padStart(2, "0")}`;
  function fail(error) { playing = false; playIcon(); health.dataset.error = "true"; health.textContent = String(error.message || error); }
  function renderHealth(frame) {
    const warnings = [];
    if (!frame.complete) warnings.push("Best-effort frame: unsupported VT may affect positions or styling.");
    if (failedAssets.size) warnings.push(`${failedAssets.size} image asset(s) unavailable; text playback continues.`);
    if (cropFrameLimited) warnings.push("Cropped-image canvas budget exceeded; some placements are omitted.");
    if (cropRenderingFailed) warnings.push("Some cropped images could not be rendered; other content continues.");
    if (imageFrameLimited) warnings.push("Visible image pixel budget exceeded; some placements are omitted.");
    const message = warnings.join(" ") || `${Object.keys(data.assets).length} local image assets · recorded display state`;
    health.dataset.error = String(warnings.length !== 0);
    if (health.textContent !== message) health.textContent = message;
  }
  function imageFailure(id) {
    if (!failedAssets.has(id)) {
      const note = document.createElement("li"); note.textContent = "Image asset unavailable or undecodable: " + String(id).slice(0, 64);
      get("notes").querySelector("ul").appendChild(note);
    }
    failedAssets.add(id);
    if (data) renderHealth(data.frames[Math.max(0, rendered)]);
  }
  function pumpPrefetch() {
    while (prefetching.size < 4 && prefetchQueue.length) {
      const id = prefetchQueue.shift();
      if (prefetched.has(id) || prefetching.has(id) || failedAssets.has(id)) continue;
      prefetching.add(id);
      void (async () => {
        try { const image = new Image(); image.src = new URL(data.assets[id].url, source).href; await image.decode(); }
        catch { imageFailure(id); }
        finally { prefetched.add(id); prefetching.delete(id); pumpPrefetch(); }
      })();
    }
  }
  function preloadImages(index) {
    const second = Math.floor(position);
    if (prefetchSecond === second && prefetchFrame === index) return;
    prefetchSecond = second; prefetchFrame = index;
    const wanted = new Set();
    let pixels = 0;
    // At most ten frames/two seconds, twelve assets and 64 MiB of source pixels.
    // Replacing the queue on seek abandons old work that has not started yet.
    for (let next = index + 1; next < Math.min(data.frames.length,index + 11); next++) {
      if (data.frames[next].time > position + 2) break;
      for (const image of data.frames[next].images) {
        const id = image.asset, asset = data.assets[id];
        if (!asset || wanted.has(id) || prefetched.has(id) || prefetching.has(id) || failedAssets.has(id)) continue;
        if (wanted.size >= 12 || pixels + asset.width * asset.height > 16777216) continue;
        wanted.add(id); pixels += asset.width * asset.height;
      }
    }
    prefetchQueue = [...wanted];
    pumpPrefetch();
  }
  function fit() {
    if (!data) return;
    const sourceWidth = data.sourceCellMetricsKnown ? data.sourceCellWidth : data.cellWidth;
    const sourceHeight = data.sourceCellMetricsKnown ? data.sourceCellHeight : data.cellHeight;
    const scale = Math.min(1, get("viewport").clientWidth / (data.columns * sourceWidth));
    const scaleX = scale * sourceWidth / data.cellWidth, scaleY = scale * sourceHeight / data.cellHeight;
    // Scene coordinates stay on the fixed export grid; the viewport restores
    // the source cell aspect, keeping native square pixels square on screen.
    get("terminal").style.transform = `scale(${scaleX},${scaleY})`;
    get("viewport").style.height = `${data.rows * sourceHeight * scale}px`;
    get("status-display").style.height = `${sourceHeight * scale}px`;
    root.querySelectorAll(".status-row").forEach(row => row.style.transform = `scale(${scaleX},${scaleY})`);
  }
  function paintCrop(node) {
    const bitmap = node.firstChild, canvas = node.lastChild;
    if (canvas === bitmap || !node.dataset.crop || !bitmap.complete || !bitmap.naturalWidth) return;
    const [x,y,width,height] = node.dataset.crop.split(',').map(Number);
    if (canvas.width !== width || canvas.height !== height) { canvas.width = width; canvas.height = height; }
    // Crop before browser interpolation, preventing colors outside the source
    // rectangle from bleeding into magnified edges. Never re-encode a PNG.
    try {
      const context = canvas.getContext("2d");
      if (!context) throw new Error("2D canvas unavailable");
      context.clearRect(0,0,width,height);
      context.drawImage(bitmap,x,y,width,height,0,0,width,height);
      delete node.dataset.failedCrop;
      node.style.visibility = "visible";
    } catch {
      node.dataset.failedCrop = node.dataset.crop;
      node.style.visibility = "hidden";
      cropRenderingFailed = true;
      if (data) renderHealth(data.frames[Math.max(0,rendered)]);
    }
  }
  function drawImages(images) {
    const wanted = new Set();
    let cropPixels = 0;
    let imagePixels = 0;
    const frameAssets = new Set();
    cropFrameLimited = false;
    imageFrameLimited = false;
    images.filter(image => !image.status).sort((a, b) => a.z - b.z || a.imageId - b.imageId).forEach((image, index) => {
      const asset = data.assets[image.asset];
      if (!asset || failedAssets.has(image.asset)) { imageFailure(image.asset); return; }
      if (!frameAssets.has(image.asset)) {
        if (imagePixels + asset.width * asset.height > 33554432) { imageFrameLimited = true; return; }
        frameAssets.add(image.asset); imagePixels += asset.width * asset.height;
      }
      const key = `${image.asset}:${image.imageId}:${image.placementId}:${index}`;
      wanted.add(key);
      let node = imageNodes.get(key);
      if (!node) {
        node = document.createElement("div");
        Object.assign(node.style, {position:"absolute", overflow:"hidden"});
        const bitmap = document.createElement("img");
        bitmap.alt = "Recorded terminal image";
        bitmap.draggable = false;
        bitmap.src = new URL(asset.url, source).href;
        bitmap.addEventListener("load", () => paintCrop(node));
        bitmap.addEventListener("error", () => { node.style.visibility = "hidden"; imageFailure(image.asset); });
        node.appendChild(bitmap);
        imageNodes.set(key, node);
      }
      get(image.z < -1073741824 ? "image-back" : image.z < 0 ? "image-middle" : "image-front").appendChild(node);
      Object.assign(node.style, {left: image.x + "px", top: image.y + "px", width: image.width + "px", height: image.height + "px",
        zIndex: String(image.z),
        clipPath:`inset(${image.clipTop || 0}px ${image.clipRight || 0}px ${image.clipBottom || 0}px ${image.clipLeft || 0}px)`});
      const sourceWidth = image.sourceWidth || asset.width, sourceHeight = image.sourceHeight || asset.height;
      const x = image.sourceX || 0, y = image.sourceY || 0;
      const cropped = x !== 0 || y !== 0 || sourceWidth !== asset.width || sourceHeight !== asset.height;
      const signature = `${x},${y},${sourceWidth},${sourceHeight}`;
      if (cropped) {
        cropPixels += sourceWidth * sourceHeight;
        // Bound placement-local native crop buffers to 128 MiB per frame.
        if (cropPixels > 33554432) {
          cropFrameLimited = true;
          node.style.visibility = "hidden";
          if (node.lastChild !== node.firstChild) node.lastChild.remove();
          delete node.dataset.crop;
          return;
        }
        node.style.visibility = node.dataset.failedCrop === signature ? "hidden" : "visible";
        node.firstChild.style.display = "none";
        if (node.lastChild === node.firstChild) {
          const canvas = document.createElement("canvas");
          canvas.setAttribute("role", "img"); canvas.setAttribute("aria-label", "Recorded terminal image crop");
          canvas.style.position = "absolute";
          node.appendChild(canvas);
        }
        if (node.dataset.crop !== signature) { node.dataset.crop = signature; paintCrop(node); }
      } else {
        if (node.lastChild !== node.firstChild) node.lastChild.remove();
        node.firstChild.style.display = "block";
        node.style.visibility = "visible";
        delete node.dataset.crop;
      }
      let scaleX = image.width / sourceWidth, scaleY = image.height / sourceHeight;
      if (image.preserveAspect) {
        const aspect = image.sourcePixelAspect || 1;
        scaleY = Math.min(scaleX / aspect, scaleY);
        scaleX = scaleY * aspect;
      }
      Object.assign(node.lastChild.style, {
        left:(image.width-sourceWidth*scaleX)/2 + "px",
        top:(image.height-sourceHeight*scaleY)/2 + "px",
        width:sourceWidth*scaleX + "px", height:sourceHeight*scaleY + "px"
      });
    });
    for (const [key, node] of imageNodes) if (!wanted.has(key)) { node.remove(); imageNodes.delete(key); }
  }
  function render() {
    if (!data) return;
    let low = 0, high = data.frames.length;
    while (low < high) { const mid = (low + high) >>> 1; if (data.frames[mid].time <= position) low = mid + 1; else high = mid; }
    const index = Math.max(0, low - 1), frame = data.frames[index];
    preloadImages(index);
    if (index !== rendered) {
      rendered = index;
      const plane = get("text-plane");
      frame.rows.forEach((id, row) => {
        let node = plane.children[row];
        if (!node) { node = document.createElement("div"); node.className = "text-row"; plane.appendChild(node); }
        if (node.dataset.row !== String(id)) {
          let background = get("background-plane").children[row];
          if (!background) { background = document.createElement("div"); background.className = "background-row"; get("background-plane").appendChild(background); }
          node.innerHTML = data.rowPool[id]; alignCells(node, background); node.dataset.row = String(id);
        }
      });
      const status = get("status-display");
      status.style.display = frame.statusVisible ? "block" : "none";
      if (!status.firstChild) { const row = document.createElement("div"); row.className = "status-row"; status.appendChild(row); }
      if (status.firstChild.dataset.row !== String(frame.statusRow)) {
        status.firstChild.innerHTML = data.rowPool[frame.statusRow];
        alignCells(status.firstChild);
        status.firstChild.dataset.row = String(frame.statusRow);
      }
      drawImages(frame.images);
      Object.assign(get("cursor").style, {left: frame.column * 10 + "px", top: (frame.row + 1) * 20 - 2 + "px", display: frame.cursorVisible ? "block" : "none"});
      get("terminal").style.background = frame.background;
      get("terminal-title").textContent = frame.title || data.title;
      get("cwd").textContent = frame.cwd; get("command").textContent = frame.command;
      const progress = frame.progress.split(";"), state = Number(progress[0]);
      get("progress").textContent = !frame.progress || state === 0 ? "" : `${({1:"Running",2:"Error",3:"Working",4:"Paused"})[state] || "Progress"}${progress[1] ? " · " + progress[1] + "%" : ""}`;
      renderHealth(frame);
      fit();
    }
    seek.value = String(position); get("clock").textContent = `${formatTime(position)} / ${formatTime(data.duration)}`;
    playIcon();
    const active = data.chapters.findLastIndex(chapter => chapter.time <= position);
    get("chapters").querySelectorAll("button").forEach((button, index) => {
      const current = String(index === active);
      if (button.getAttribute("aria-current") !== current) button.setAttribute("aria-current", current);
    });
    const chapter = data.chapters[active];
    const markInfo = chapter ? `${formatTime(chapter.time)} · ${chapter.label || "Untitled mark"}` : "";
    if (get("mark-info").textContent !== markInfo) get("mark-info").textContent = markInfo;
    seek.setAttribute("aria-valuetext", `${formatTime(position)} of ${formatTime(data.duration)}${chapter ? ", " + chapter.label : ""}`);
  }
  function setPosition(time) { position = Math.max(0, Math.min(data.duration, time)); render(); }
  function tick(now) {
    if (!playing) { request = 0; return; }
    const elapsed = previous ? (now - previous) / 1000 : 0; previous = now;
    position = Math.min(data.duration, position + elapsed * Number(get("speed").value));
    if (position >= data.duration) playing = false;
    render(); request = playing ? requestAnimationFrame(tick) : 0;
  }
  function toggle() {
    if (!data) return;
    if (playing) { playing = false; cancelAnimationFrame(request); request = 0; }
    else { if (position >= data.duration) setPosition(0); playing = true; previous = 0; request = requestAnimationFrame(tick); }
    render();
  }
  play.addEventListener("click", toggle);
  get("restart").addEventListener("click", () => { playing = false; cancelAnimationFrame(request); request = 0; setPosition(0); });
  seek.addEventListener("input", () => { previous = 0; setPosition(Number(seek.value)); });
  get("speed").addEventListener("change", () => { previous = 0; });
  get("fullscreen").addEventListener("click", async () => { try { if (document.fullscreenElement) await document.exitFullscreen(); else await get("player").requestFullscreen(); } catch (error) { fail(error); } });
  document.addEventListener("fullscreenchange", () => {
    get("fullscreen").setAttribute("aria-label", document.fullscreenElement ? "Exit full screen" : "Full screen");
    get("fullscreen").title = document.fullscreenElement ? "Exit full screen" : "Full screen";
    fit();
  });
  document.addEventListener("visibilitychange", () => { if (document.hidden && playing) toggle(); });
  new ResizeObserver(fit).observe(get("viewport"));
  fetch(source).then(response => { if (!response.ok) throw new Error("Could not load timeline: HTTP " + response.status); return response.json(); }).then(async recording => {
    if (recording.format !== "rewind-enhanced" || ![1,2].includes(recording.version) || !recording.frames.length) throw new Error("Unsupported enhanced recording format.");
    data = recording;
    root.querySelector("h1").textContent = data.title;
    Object.assign(get("terminal").style, {width: data.columns * 10 + "px", height: data.rows * 20 + "px"});
    // Recorded cells are 10px wide. Match the selected local font's actual ASCII advance.
    await document.fonts.ready;
    const probe = document.createElement("div");
    probe.className = "text-row";
    Object.assign(probe.style,{position:"absolute",width:"max-content",letterSpacing:"0px",visibility:"hidden"});
    probe.textContent = "M";
    get("text-plane").appendChild(probe);
    root.style.setProperty("--cell-spacing", (10 - probe.getBoundingClientRect().width) + "px");
    get("text-plane").replaceChildren();
    seek.max = String(data.duration); seek.disabled = play.disabled = get("restart").disabled = false;
    const notes = get("notes").querySelector("ul");
    data.warnings.forEach(warning => { const li = document.createElement("li"); li.textContent = warning; notes.appendChild(li); });
    data.chapters.forEach((chapter, index) => {
      const next = data.chapters[index + 1]?.time ?? data.duration;
      const frame = data.frames.findLast(frame => frame.time <= chapter.time);
      const detail = `${formatTime(chapter.time)} · ${chapter.label || "Untitled mark"} · ${Math.max(0, next - chapter.time).toFixed(1)}s to next mark${frame?.command ? " · Command: " + frame.command : ""}`;
      const jump = () => { previous = 0; setPosition(chapter.time); };
      const button = document.createElement("button"); button.type = "button"; button.textContent = `${formatTime(chapter.time)} · ${chapter.label || "Untitled mark"}`;
      button.title = detail; button.addEventListener("click", jump); get("chapters").appendChild(button);
      const mark = document.createElement("button"); mark.type = "button"; mark.className = "timeline-mark";
      mark.style.left = `${data.duration > 0 ? chapter.time / data.duration * 100 : 0}%`;
      mark.title = detail; mark.setAttribute("aria-label", "Seek to " + detail); mark.addEventListener("click", jump);
      const tooltip = document.createElement("span"); tooltip.className = "mark-tooltip"; tooltip.textContent = detail; mark.appendChild(tooltip);
      get("timeline-marks").appendChild(mark);
    });
    render();
  }).catch(fail);
})();
