import assert from 'node:assert/strict';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';
import test from 'node:test';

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
