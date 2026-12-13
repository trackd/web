import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,readdirSync} from 'node:fs';
import {site} from '../src/lib/catalog.mjs';

test('OnlyVerifiedGalleryPackagesAppearInTheSiteAndRecordingPlan',()=>{
  const verified=JSON.parse(readFileSync(new URL('../content/gallery-packages.json',import.meta.url),'utf8'));
  assert.equal(verified.repository,'PSGallery');
  for(const module of site.modules){
    assert.ok(verified.packages.some(item=>item.name.toLowerCase()===module.package.toLowerCase()&&item.version===module.version),`Verify ${module.name} ${module.version} on PowerShell Gallery before including it`);
  }
  for(const entry of readdirSync(new URL('../examples/',import.meta.url),{withFileTypes:true}).filter(entry=>entry.isDirectory()&&entry.name!=='presentation'))assert.ok(site.modules.some(module=>(module.documentationId??module.slug)===entry.name),'Showcase folders must belong to registered modules');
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
