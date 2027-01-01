import assert from 'node:assert/strict';
import test from 'node:test';
import { pathToFileURL } from 'node:url';
import { reportDesignerErrors } from './designer-diagnostics.mjs';


test('trackd/web navigation opens the embedded WASM designer', { timeout: 60000 }, async t => {
    const site = process.env.DESIGNER_SITE_ROOT;
    assert.ok(site, 'Set DESIGNER_SITE_ROOT to the built trackd/web output/site directory.');
    const helpers = process.env.DESIGNER_BROWSER_HELPERS;
    assert.ok(helpers, 'Set DESIGNER_BROWSER_HELPERS to the fullscreen browser helper path.');
    const { openBrowser, readFrame, readFramePixels, serve } = await import(pathToFileURL(helpers));
    const origin = await serve(t, site);
    const page = await openBrowser(t, origin);
    reportDesignerErrors(page,origin);
    await page.goto(origin);
    const nav = page.getByRole('navigation', { name: 'Main navigation' });
    const tools = process.env.DIAGRAMMA_EDITOR_DIST ? ['Designer', 'Editor'] : ['Designer'];
    assert.deepEqual(await nav.getByRole('link').allTextContents(), ['Projects', ...tools, 'Notes', 'About']);
    await nav.getByRole('link', { name: 'Designer' }).click();
    assert.equal(await nav.getByRole('link', { name: 'Designer' }).getAttribute('aria-current'), 'page');
    await page.getByRole('heading', { name: 'fullscreen Designer', exact: true }).waitFor();
    const workspace = page.frameLocator('iframe[title="fullscreen Designer workspace" i]');
    const frame = workspace.locator('.terminal-frame');
    await frame.waitFor();
    assert.equal(await workspace.getByLabel('XenoAtom native only').count(), 0);
    assert.equal(await workspace.locator('h1.brand').textContent(), '⌘fullscreen Designer');
    assert.match(await readFrame(frame), /Contact details/);
    const designerPage = await frame.locator('canvas').evaluate(canvas => ({
        theme: canvas.ownerDocument.documentElement.dataset.siteTheme,
        font: getComputedStyle(canvas).fontFamily
    }));
    assert.match(designerPage.font, /monospace/);
    assert.doesNotMatch(designerPage.font, /Caskaydia|Nerd Font/);
    assert.equal(designerPage.theme, await page.locator('html').getAttribute('data-theme'));
    const fonts = await frame.evaluate(element => element.ownerDocument.defaultView.performance.getEntriesByType('resource')
        .filter(entry => /\.(?:woff2?|ttf)(?:[?#]|$)/.test(entry.name)).map(entry => entry.name));
    assert.deepEqual(fonts, [], 'The Designer should not download playback fonts.');
    const initialCells = await readFramePixels(frame);
    await page.locator('[data-theme-toggle]').click();
    const nextTheme = designerPage.theme === 'light' ? 'dark' : 'light';
    await workspace.locator(`html[data-site-theme="${nextTheme}"]`).waitFor();
    assert.equal(await readFramePixels(frame), initialCells, 'The site theme should not change the selected terminal palette.');
    assert.equal(await workspace.locator('html').evaluate(root => getComputedStyle(root).backgroundColor),
        await page.locator('body').evaluate(body => getComputedStyle(body).backgroundColor));
    await workspace.getByRole('button', { name: 'Copy PowerShell' }).click();
    await workspace.getByText('PowerShell copied.', { exact: true }).waitFor();
    await page.waitForFunction(async () => (await navigator.clipboard.readText()).includes('Invoke-Tui'), undefined, {timeout: 5000});
    assert.match(await page.evaluate(() => navigator.clipboard.readText()), /Invoke-Tui/);
    await workspace.getByRole('button', { name: 'Templates', exact: true }).click();
    const library = workspace.getByRole('dialog', { name: 'Templates' });
    await library.getByRole('searchbox').fill('Show-Commander');
    await library.getByRole('button', { name: /File workspace/ }).click();
    assert.equal(await workspace.getByLabel('App title').inputValue(), 'File workspace');
    assert.match(await readFrame(frame), /Release notes\.md/);

    await page.setViewportSize({ width: 320, height: 820 });
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), 320);
    await page.locator('[data-mobile-navigation] > summary').click();
    const mobileNav = page.getByRole('navigation', { name: 'Mobile navigation' });
    await mobileNav.getByRole('link', { name: 'About', exact: true }).click();
    await page.getByRole('heading', { name: 'Andree Renneus', exact: true }).waitFor();
    await page.locator('[data-mobile-navigation] > summary').click();
    assert.equal(await mobileNav.getByRole('link', { name: 'About', exact: true }).getAttribute('aria-current'), 'page');
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), 320);

    for (const route of ['/fullscreen/', '/fullscreen/cmdlets/show-tuidesigner/']) {
        await page.goto(origin + route);
        assert.equal(await page.getByRole('link', { name: 'Open browser designer', exact: true }).getAttribute('href'), '/fullscreen/designer/');
    }
});

test('mobile module navigation expands without trapping page scrolling', { timeout: 60000 }, async t => {
    const { openBrowser, serve } = await import(pathToFileURL(process.env.DESIGNER_BROWSER_HELPERS));
    const origin = await serve(t, process.env.DESIGNER_SITE_ROOT);
    const page = await openBrowser(t, origin);
    await page.setViewportSize({ width: 390, height: 700 });
    await page.goto(origin + '/TextMate/');

    const navigation = page.locator('[data-module-navigation]');
    const summary = navigation.locator('summary');
    assert.equal(await navigation.evaluate(element => element.open), false);
    await page.getByRole('heading', { name: 'TextMate', exact: true }).waitFor();
    await summary.click();
    assert.equal(await navigation.evaluate(element => element.open), true);
    assert.equal(await navigation.locator('[data-version-select]').isVisible(), true);
    const filter = navigation.getByRole('textbox', { name: 'Filter TextMate commands' });
    await filter.fill('Out-Page');
    assert.equal(await navigation.getByRole('link', { name: 'Out-Page', exact: true }).isVisible(), true);
    assert.equal(await navigation.getByRole('link', { name: 'Format-TextMate', exact: true }).isVisible(), false);
    await filter.fill('');
    const commands = navigation.locator('.commands');
    assert.equal(await commands.evaluate(element => getComputedStyle(element).overflowY), 'visible');
    await commands.hover();
    await page.mouse.wheel(0, 500);
    await page.waitForFunction(() => window.scrollY > 0);
    assert.equal(await commands.evaluate(element => element.scrollTop), 0);

    await page.setViewportSize({ width: 1024, height: 800 });
    await page.waitForFunction(() => document.querySelector('[data-module-navigation]').open);
    assert.equal(await summary.isVisible(), false);
    assert.equal(await navigation.getByRole('link', { name: 'Out-Page', exact: true }).isVisible(), true);
});
