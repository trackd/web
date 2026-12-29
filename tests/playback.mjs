import assert from 'node:assert/strict';
import {pathToFileURL} from 'node:url';
import test from 'node:test';

test('Playback waits for visibility or an explicit action and retains keyboard controls', {timeout:60000}, async t=>{
  const {openBrowser,serve}=await import(pathToFileURL(process.env.DESIGNER_BROWSER_HELPERS));
  const origin=await serve(t,process.env.DESIGNER_SITE_ROOT);
  const page=await openBrowser(t,origin);
  const requests=[];
  page.on('request',request=>requests.push(new URL(request.url()).pathname));
  await page.route('**/*',route=>route.request().url().startsWith(origin)?route.continue():route.abort());
  const manifests=()=>requests.filter(path=>path.endsWith('.playback.json')||path.endsWith('rewind-docs.json'));
  // The site uses these text fonts itself; other fonts and player assets stay deferred.
  const siteFonts=new Set(['/assets/fonts/JetBrainsMono-Regular.woff2','/assets/fonts/JetBrainsMono-Bold.woff2']);
  const resources=()=>requests.filter(path=>!siteFonts.has(path)&&/\/assets\/(?:fonts|player)\/|\/recordings\//.test(path));
  await page.setViewportSize({width:320,height:550});
  await page.goto(origin+'/fullscreen/cmdlets/out-chart/',{waitUntil:'networkidle'});
  assert.deepEqual(resources(),[]);
  const root=page.locator('[data-recording-id]').first();
  await root.scrollIntoViewIfNeeded();
  await root.locator('.ap-playback-button[aria-label="Pause"]').waitFor({timeout:15000});
  assert.deepEqual(manifests(),[]);
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth),false);

  await page.setViewportSize({width:1440,height:980});
  await page.emulateMedia({reducedMotion:'reduce'});
  requests.length=0;
  await page.goto(origin+'/',{waitUntil:'networkidle'});
  assert.deepEqual(resources(),[]);
  assert.ok(requests.includes('/fullscreen/cmdlets/show-systemmonitor/player.webp'));
  assert.ok(!requests.some(path=>path.endsWith('.gif')));
  const play=root.getByRole('button',{name:'Play recording'});
  assert.ok(await play.isVisible());
  assert.equal(await play.textContent(),'');
  requests.length=0;
  await page.goto(origin+'/DnsResolver/cmdlets/resolve-dnsrecord/',{waitUntil:'networkidle'});
  assert.deepEqual(resources(),[]);
  await root.locator('.load-recording').focus();
  await page.keyboard.press('Enter');
  const pause=root.locator('.ap-playback-button[aria-label="Pause"]');
  await pause.waitFor({timeout:15000});
  const typography=await root.evaluate(element=>{
    const options=JSON.parse(element.dataset.playerOptions);
    return {family:options.terminalFontFamily,height:options.terminalLineHeight,
      font:element.style.getPropertyValue('--rewind-term-font-family')};
  });
  assert.match(typography.family,/JetBrains Mono/);
  assert.equal(typography.height,1.4);
  assert.equal(typography.font,typography.family);
  await page.waitForFunction(()=>document.activeElement?.classList.contains('ap-playback-button'),null,{timeout:5000});
  assert.ok(!resources().some(path=>path.endsWith('.gif')));
  assert.ok(!resources().some(path=>path.endsWith('.webp')));
  await root.getByRole('button',{name:'Switch to WebP'}).click();
  await root.locator('.rewind-source:not([aria-label="Switch to WebP"])').waitFor({timeout:15000});
  assert.ok(resources().some(path=>path.endsWith('.webp')));
  assert.ok(!resources().some(path=>path.endsWith('.gif')));
  await root.locator('.rewind-source').click();
  await root.getByRole('button',{name:'Switch to WebP'}).waitFor({timeout:15000});
  assert.deepEqual(manifests(),[]);
});

test('A stale page cannot play media that differs from its embedded hash', {timeout:60000}, async t=>{
  const {openBrowser,serve}=await import(pathToFileURL(process.env.DESIGNER_BROWSER_HELPERS));
  const origin=await serve(t,process.env.DESIGNER_SITE_ROOT);
  const page=await openBrowser(t,origin);
  await page.emulateMedia({reducedMotion:'reduce'});
  for(const path of ['/DnsResolver/cmdlets/resolve-dnsrecord/','/fullscreen/cmdlets/out-chart/']){
    await page.goto(origin+path,{waitUntil:'networkidle'});
    const root=page.locator('[data-recording-id]').first();
    // Isolate the cast path from the animation fallbacks.
    await root.evaluate(element=>{
      delete element.dataset.gif;
      delete element.dataset.webp;
      const manifest=JSON.parse(decodeURIComponent(element.dataset.metadata.split(',')[1]));
      manifest.sha256='0'.repeat(64);
      element.dataset.metadata='data:application/json,'+encodeURIComponent(JSON.stringify(manifest));
    });
    await root.locator('.load-recording').click();
    await root.getByText(/Recording and metadata differ/).waitFor({timeout:15000});
    assert.equal(await root.locator('.ap-playback-button').count(),0);
  }
});

test('Long parameter names and types fit when the sidebar appears', {timeout:60000}, async t=>{
  const {openBrowser,serve}=await import(pathToFileURL(process.env.DESIGNER_BROWSER_HELPERS));
  const origin=await serve(t,process.env.DESIGNER_SITE_ROOT);
  const page=await openBrowser(t,origin);
  await page.emulateMedia({reducedMotion:'reduce'});
  await page.route('**/*',route=>route.request().url().startsWith(origin)?route.continue():route.abort());
  for(const name of ['new-decompilerformattingoption','new-decompilersetting']){
    await page.goto(origin+'/ISpy/cmdlets/'+name+'/',{waitUntil:'load'});
    for(const width of [760,761,768,820]){
      await page.setViewportSize({width,height:820});
      const overflow=await page.evaluate(async()=>{
        await document.fonts.ready;
        return [...document.querySelectorAll('html,.param,.param h3,.param .meta span')]
          .filter(element=>element.scrollWidth>element.clientWidth+1)
          .map(element=>element.id||element.tagName);
      });
      assert.deepEqual(overflow,[],name+' at '+width+'px');
    }
  }
});
