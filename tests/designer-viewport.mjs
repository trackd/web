import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import test from 'node:test';
import { reportDesignerErrors } from './designer-diagnostics.mjs';

test('wide designer presets fit the web workspace on large monitors', { timeout: 60000 }, async t => {
  const site = process.env.DESIGNER_SITE_ROOT;
  const helpers = process.env.DESIGNER_BROWSER_HELPERS;
  assert.ok(site && helpers, 'Set DESIGNER_SITE_ROOT and DESIGNER_BROWSER_HELPERS.');
  const { openBrowser, serve } = await import(pathToFileURL(resolve(helpers)));
  const origin = await serve(t, site);
  const page = await openBrowser(t, origin);
  reportDesignerErrors(page,origin);
  await page.setViewportSize({ width: 2560, height: 1440 });
  const suffix = '?key=a%2Bb&key=c+d#view%2F1';
  await page.goto(origin + '/fullscreen/designer/' + suffix);
  await page.waitForURL(url => url.href === origin + '/designer/' + suffix);
  const designer = page.frameLocator('iframe[title="fullscreen Designer workspace" i]');
  const frame = designer.locator('.terminal-frame');
  const stage = designer.locator('.stage');
  await frame.waitFor();
  await designer.getByRole('button', { name: /Wide.*120 × 40/ }).click();
  assert.equal(await designer.getByLabel('Columns').inputValue(), '120');
  assert.ok(await stage.evaluate(element => element.scrollWidth <= element.clientWidth + 1),
    'The Wide preset should fit without horizontal scrolling on a 2560px display.');

  await page.setViewportSize({ width: 3440, height: 1440 });
  const workspace = designer.locator('.workspace');
  assert.ok(await workspace.evaluate(element => element.clientWidth >= element.ownerDocument.documentElement.clientWidth - 1),
    'The workspace should use the iframe width on an ultrawide display.');
  await designer.getByLabel('Columns').fill('240');
  await designer.getByLabel('Columns').press('Tab');
  assert.ok(await stage.evaluate(element => element.scrollWidth <= element.clientWidth + 1),
    'A 240-column preview should fit on a 3440px display with the default cell size.');

  await page.setViewportSize({ width: 320, height: 820 });
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), 320,
    'Wide terminal previews should stay inside the scrollable stage on mobile.');
});
