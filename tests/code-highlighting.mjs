import assert from 'node:assert/strict';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';
import test from 'node:test';

test('example blocks copy plain code and syntax stays read-only', {timeout:60000},async t=>{
  const {openBrowser,serve}=await import(pathToFileURL(process.env.DESIGNER_BROWSER_HELPERS));
  const origin=await serve(t,process.env.DESIGNER_SITE_ROOT);
  const page=await openBrowser(t,origin);
  await page.addInitScript(()=>{
    Object.defineProperty(navigator,'clipboard',{value:{
      async writeText(text){
        if(window.denyCopy)throw new Error('Permission denied');
        window.copied=text;
      }
    }});
  });
  const example=page.locator('.code-example:visible').first();
  const copy=example.getByRole('button',{name:'Copy to clipboard'});
  await page.goto(origin+'/fullscreen/cmdlets/invoke-tui/');
  await page.locator('#syntax').waitFor({state:'attached'});
  assert.equal(await page.locator('#syntax + pre.shiki').count(),1);
  const text=await example.locator('code').textContent();
  await copy.focus();
  await copy.press('Enter');
  await example.getByText('Copied',{exact:true}).waitFor();
  assert.equal(await page.evaluate(()=>window.copied),text);
  await page.evaluate(()=>{window.denyCopy=true;});
  await copy.click();
  await example.getByText('Code selected. Copy manually.').waitFor();
  assert.equal(await page.evaluate(()=>getSelection().toString()),text);
  await page.goto(origin+'/fullscreen/releases/v0.5.0/');
  assert.equal(await page.locator('.copy-code').count(),0);
  if(process.env.DIAGRAMMA_EDITOR_DIST){
    await page.setViewportSize({width:390,height:844});
    await page.goto(origin+'/lib/diagramma/getting-started/');
    await copy.click();
    assert.equal(await page.evaluate(()=>window.copied),await example.locator('code').textContent());
    assert.equal(await page.locator('.text-drawing .copy-code').count(),0);
    assert.ok(await example.evaluate(el=>el.querySelector('code').getBoundingClientRect().right<=el.querySelector('button').getBoundingClientRect().left));
  }
});

test('documentation and release code highlighting follows the site theme', {timeout: 60000}, async t=>{
  const {openBrowser,serve}=await import(pathToFileURL(process.env.DESIGNER_BROWSER_HELPERS));
  const origin=await serve(t,process.env.DESIGNER_SITE_ROOT);
  const page=await openBrowser(t,origin);

  for(const [name,route] of [['documentation','/fullscreen/cmdlets/invoke-tui/'],['release','/fullscreen/releases/v0.5.0/']]) {
    await page.goto(origin+route);
    const block=page.locator('pre.shiki:visible').first();
    await block.waitFor();
    const code=await block.locator('code').textContent();
    const colors=async()=>block.evaluate(element=>({
      background:getComputedStyle(element).backgroundColor,
      tokens:[...new Set([...element.querySelectorAll('span[style]')].map(span=>getComputedStyle(span).color))]
    }));
    const screenshots=process.env.HIGHLIGHT_SCREENSHOTS;
    const themes={};
    for(const theme of ['light','dark']) {
      if(await page.locator('html').getAttribute('data-theme')!==theme)await page.locator('[data-theme-toggle]').click();
      await page.locator(`html[data-theme="${theme}"]`).waitFor();
      themes[theme]=await colors();
      assert.ok(themes[theme].tokens.length>1,`${name} has multiple syntax colors in ${theme}`);
      assert.equal(await block.locator('code').textContent(),code);
      if(screenshots)await block.screenshot({path:join(screenshots,`${name}-${theme}.png`)});
    }
    assert.notEqual(themes.light.background,themes.dark.background);
    assert.notDeepEqual(themes.light.tokens,themes.dark.tokens);
  }
});
