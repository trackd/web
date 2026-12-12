// Embedded into the HTML so a cached copy of the loader cannot defeat revalidation.
export async function loadFreshPlayer(config) {
  let controlled = false;
  if ('serviceWorker' in navigator) {
    let timer;
    try {
      await navigator.serviceWorker.register(config.worker, {scope: config.scope, updateViaCache: 'none'});
      await Promise.race([
        (async () => {
          await navigator.serviceWorker.ready;
          if (!navigator.serviceWorker.controller) {
            await new Promise(resolve => navigator.serviceWorker.addEventListener('controllerchange', resolve, {once: true}));
          }
        })(),
        new Promise((_, reject) => { timer = setTimeout(() => reject(new Error('Player cache worker timed out.')), 10000); })
      ]);
      controlled = true;
    } catch { /* Restricted browsers use the HTTP-cache refresh below. */ }
    finally { clearTimeout(timer); }
  }
  if (!controlled) {
    // reload bypasses stale entries AND updates the HTTP cache used by imports.
    // no-store would leave stale dependencies available to the module loader.
    await Promise.all(config.files.map(async url => {
      const response = await fetch(url, {cache: 'reload'});
      if (!response.ok) throw new Error('Could not refresh player assets.');
      await response.arrayBuffer();
    }));
  }
  const style = document.createElement('link');
  style.rel = 'stylesheet';
  style.href = config.style;
  await new Promise((resolve, reject) => {
    style.onload = resolve;
    style.onerror = () => reject(new Error('Could not load player styles.'));
    document.head.append(style);
  });
  const script = document.createElement('script');
  script.type = 'module';
  script.src = config.entry;
  await new Promise((resolve, reject) => {
    script.onload = resolve;
    script.onerror = () => reject(new Error('Could not load player code.'));
    document.head.append(script);
  });
}
