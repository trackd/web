import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {site} from '../src/lib/catalog.mjs';

test('OnlyVerifiedGalleryPackagesAppearInTheSiteAndRecordingPlan',()=>{
  const verified=JSON.parse(readFileSync(new URL('../content/gallery-packages.json',import.meta.url),'utf8'));
  const plan=JSON.parse(readFileSync(new URL('../recording-plan.json',import.meta.url),'utf8'));
  const entries=plan.modulePlans.flatMap(path=>JSON.parse(readFileSync(new URL('../'+path,import.meta.url),'utf8')).modules);
  assert.equal(verified.repository,'PSGallery');
  for(const module of site.modules){
    assert.ok(verified.packages.some(item=>item.name.toLowerCase()===module.package.toLowerCase()&&item.version===module.version),`Verify ${module.name} ${module.version} on PowerShell Gallery before including it`);
  }
  for(const entry of entries)assert.ok(site.modules.some(module=>(module.documentationId??module.slug)===entry.slug),'Curated plans must belong to registered modules');
  assert.equal(verified.packages.length,site.modules.length);
});

test('FullscreenUsesItsPublishedLowercaseNameAndLowercaseRoutes',()=>{
  const module=site.modules.find(module=>module.slug==='fullscreen');
  assert.equal(module.name,'fullscreen');
  assert.equal(module.package,'fullscreen');
  assert.equal(module.path,'/fullscreen');
  assert.equal(module.assetPath,'/documentation/fullscreen');
  assert.ok(site.snapshots.filter(snapshot=>snapshot.slug==='fullscreen').every(snapshot=>snapshot.path.startsWith('/fullscreen/versions/')));
  for(const command of module.commands)assert.ok(!command.help.syntax?.includes('Fullscreen\\'));
});
