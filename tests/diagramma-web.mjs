import assert from 'node:assert/strict';
import test from 'node:test';
import {pathToFileURL} from 'node:url';
import {deflateRawSync} from 'node:zlib';

test('Diagramma guide, API and live editor open from the site', {timeout:60000}, async t=>{
  const {openBrowser,serve}=await import(pathToFileURL(process.env.DESIGNER_BROWSER_HELPERS));
  const origin=await serve(t,process.env.DESIGNER_SITE_ROOT);
  const page=await openBrowser(t,origin);
  await page.goto(origin);
  const nav=page.getByRole('navigation',{name:'Main navigation'});
  const tools=process.env.FULLSCREEN_DESIGNER_DIST?['Designer','Editor']:['Editor'];
  const links=['Projects',...tools,'Notes','About'];
  assert.deepEqual(await nav.getByRole('link').allTextContents(),links);
  for(const width of [761,820,960,1024,1200,1440]){
    await page.setViewportSize({width,height:900});
    assert.ok(await page.locator('header').evaluate(el=>el.scrollWidth<=el.clientWidth),String(width));
  }
  await nav.getByRole('link',{name:'Editor',exact:true}).click();
  assert.equal(new URL(page.url()).pathname,'/editor/');
  assert.equal(await nav.getByRole('link',{name:'Editor',exact:true}).getAttribute('aria-current'),'page');
  await page.setViewportSize({width:390,height:844});
  await page.locator('[data-mobile-navigation] > summary').click();
  const mobile=page.getByRole('navigation',{name:'Mobile navigation'});
  assert.deepEqual(await mobile.getByRole('link').allTextContents(),[...links,'GitHub']);
  assert.equal(await mobile.getByRole('link',{name:'Editor',exact:true}).getAttribute('aria-current'),'page');
  await mobile.getByRole('link',{name:'Projects'}).click();
  await page.setViewportSize({width:1440,height:980});
  await page.getByRole('link',{name:'Browse NuGet packages'}).click();
  assert.equal(new URL(page.url()).pathname,'/lib/');
  assert.equal(await page.locator('.library-packages a').count(),6);
  await page.locator('main a[href="/lib/diagramma/"]').first().click();
  const build=await (await page.request.get(origin+'/build.json')).json();
  if(build.modules.includes('Diagramma')){
    for(const name of ['powershell','powershell-library']){
      await page.goto(origin+'/lib/diagramma/'+name+'/');
      await page.waitForURL(origin+'/Diagramma/');
    }
    await page.goto(origin+'/lib/diagramma/');
    await page.locator('.sidebar a[href="/Diagramma/"]').click();
    await page.locator('a[href="/Diagramma/cmdlets/show-diagram/"]').first().click();
    assert.equal(new URL(page.url()).pathname,'/Diagramma/cmdlets/show-diagram/');
    await page.locator('main #examples').waitFor();
    await page.locator('main #description').waitFor({state:'attached'});
    await page.goto(origin+'/lib/diagramma/');
  }
  await page.getByRole('link',{name:'Get started',exact:true}).first().click();
  assert.equal(new URL(page.url()).pathname,'/lib/diagramma/getting-started/');
  await page.locator('.sidebar a[href="/lib/diagramma/reference/"]').click();
  await page.locator('main a[href^="/lib/diagramma/reference/"]:not([href$="/namespaces/"])').first().click();
  await page.locator('main pre').first().waitFor();
  await page.locator('main .meta a[href*="/reference/packages/#"]').click();
  assert.equal(new URL(page.url()).pathname,'/lib/diagramma/reference/packages/');
  assert.equal(await page.locator('main .library-prose h2').count(),6);
  await page.locator('main a[href="/lib/diagramma/command-line/"]').click();
  assert.equal(new URL(page.url()).pathname,'/lib/diagramma/command-line/');
  await page.setViewportSize({width:390,height:844});
  for(const path of ['/lib/','/lib/diagramma/','/lib/diagramma/reference/packages/']){
    await page.goto(origin+path);
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),path);
  }
  await page.setViewportSize({width:1440,height:980});
  await page.goto(origin+'/lib/diagramma/');
  await page.getByRole('link',{name:'Open live editor'}).click();
  const editor=page.frameLocator('iframe.editor-workspace');
  await editor.locator('html[data-ready]').waitFor({state:'attached'});
  const source='flowchart LR\n  VerifyStart --> VerifyEnd';
  const hash=deflateRawSync(source).toString('base64url');
  const suffix='?key=a%2Bb&key=c+d#d='+hash;
  // The editor removes the fragment from history as soon as it imports the document.
  const redirected=page.waitForURL(url=>url.href===origin+'/editor/'+suffix,{waitUntil:'commit'});
  await page.goto(origin+'/lib/diagramma/editor/'+suffix,{waitUntil:'commit'});
  await redirected;
  await editor.locator('.drawing-holder svg text').filter({hasText:'VerifyEnd'}).first().waitFor();
  const shared=await editor.locator('diagramma-editor').evaluate(element=>element.toLink(element.value));
  assert.ok(shared.startsWith(origin+'/editor/#d='),shared);
  for(const width of [1440,390]){
    await page.setViewportSize({width,height:844});
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  }
});
