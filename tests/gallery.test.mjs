import test from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync,readdirSync} from 'node:fs';
import {site} from '../src/lib/catalog.mjs';

test('OnlyVerifiedGalleryPackagesAppearInTheSiteAndRecordingPlan',()=>{
  for(const module of site.modules){
    const identity=module.documentationId??module.slug;
    const lock=JSON.parse(readFileSync(new URL('../input/'+identity+'/module.lock.json',import.meta.url),'utf8'));
    const packageInput=lock.packages.find(item=>item.slug===identity);
    assert.equal(packageInput.name.toLowerCase(),module.package.toLowerCase());
    assert.match(packageInput.sha256,/^[a-f0-9]{64}$/);
    assert.equal(packageInput.url,`https://www.powershellgallery.com/api/v2/package/${packageInput.name}/${packageInput.version}`);
  }
  for(const entry of readdirSync(new URL('../input/',import.meta.url),{withFileTypes:true})){
    if(!entry.isDirectory()||entry.name==='shared-presentation')continue;
    const folder=new URL('../input/'+entry.name+'/',import.meta.url);
    const registration=JSON.parse(readFileSync(new URL('module.json',folder),'utf8'));
    const listed=site.modules.filter(module=>(module.documentationId??module.slug)===entry.name);
    if(registration.firstVersion&&!existsSync(new URL('module.lock.json',folder))){
      assert.match(registration.firstVersion,/^\d+\.\d+\.\d+$/);
      assert.equal(listed.length,0,'Unpublished modules must stay out of the public catalog');
      continue;
    }
    assert.equal(listed.length,1,'Module inputs must have one registration');
  }
});

test('fullscreen uses its published lowercase identity and routes',()=>{
  const module=site.modules.find(module=>module.slug==='fullscreen');
  assert.equal(module.name,'fullscreen');
  assert.equal(module.package,'fullscreen');
  assert.equal(module.path,'/fullscreen');
  assert.equal(module.assetPath,'/documentation/fullscreen');
  assert.equal(module.inputPath,'input/fullscreen');
  assert.ok(module.documentationPath.startsWith('output/modules/fullscreen/'));
  assert.equal(module.packageIndex.id,'fullscreen');
  const layout=module.commands.find(command=>command.help.name==='Invoke-Tui').primary;
  assert.equal(layout.id,'fullscreen.layout-workflow');
  assert.equal(layout.meta.cast,'fullscreen.layout-workflow.cast.zst');
  assert.equal(layout.metadataPath,'recordings/fullscreen.layout-workflow.cast.zst.playback.json');
  assert.equal(layout.detailsMetadataPath,'recordings/fullscreen.layout-workflow.cast.zst.details.json');
  for(const file of module.packageIndex.files)assert.ok(!file.path.split('/').some(part=>/^Fullscreen(?:\.|$)/.test(part)),'Noncanonical module URL: '+file.path);
  assert.ok(site.snapshots.filter(snapshot=>snapshot.slug==='fullscreen').every(snapshot=>snapshot.path.startsWith('/fullscreen/versions/')));
  for(const command of module.commands)for(const match of (command.help.syntax??'').matchAll(/\b(\w+)\\/g))assert.equal(match[1],module.name);
});
