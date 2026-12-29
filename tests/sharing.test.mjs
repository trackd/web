import {test} from 'node:test';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {cachedPreview,previewKey,savePreview} from '../src/lib/preview-cache.mjs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import sharp from 'sharp';
import {makePreview,previewFrames} from '../src/lib/recording-previews.mjs';
import assert from 'node:assert/strict';
import {primaryRecordings,recordingPath,recordingSharePath,sharingUrls} from '../src/lib/sharing.mjs';
import {embedPayload} from '../src/lib/stage-sharing.mjs';
import {site} from '../src/lib/catalog.mjs';
test('NormalCommandPageOwnsItsRecordingPreviewAndEmbed',()=>{
  const recording={id:'demo.syntax',title:'Syntax example'};
  const module={name:'Alpha',version:'1.0',path:'/Alpha/versions/1.0',commands:[{help:{name:'Show-Alpha'},primary:recording,additional:[]}]};
  assert.equal(recordingPath(module,recording),'/Alpha/versions/1.0/cmdlets/show-alpha');
  const site={title:'Docs',url:'https://example.test',basePath:'/nested/docs'};
  const urls=sharingUrls(site,module,recording);
  assert.equal(urls.page,'https://example.test/nested/docs/Alpha/versions/1.0/cmdlets/show-alpha/');
  assert.equal(urls.embed,urls.page+'embed/');
  assert.equal(urls.poster,urls.page+'poster.png');
  assert.equal(urls.gif,urls.page+'preview.gif');
  const payload=embedPayload(site,module,recording);
  assert.equal(embedPayload(site,module,recording,true).thumbnail_url,urls.gif);
  assert.equal(payload.type,'rich');assert.equal(payload.thumbnail_url,urls.poster);assert.ok(payload.html.includes(urls.embed));
});
test('PreviewUsesTheFirstCuratedRecordingAndAdditionalLinksStayOnTheCommand',()=>{
  const strongest={id:'tour',title:'Interactive tour'};
  const additional={id:'detail',title:'A second example'};
  const module={path:'/Alpha',commands:[{help:{name:'Show-Alpha'},primary:strongest,additional:[additional]}]};
  assert.deepEqual(primaryRecordings(module),[strongest]);
  assert.equal(recordingPath(module,additional),'/Alpha/cmdlets/show-alpha');
  assert.equal(recordingSharePath(module,strongest),'/Alpha/cmdlets/show-alpha/');
  assert.equal(recordingSharePath(module,additional),'/Alpha/cmdlets/show-alpha/#recording-detail');
  assert.throws(()=>recordingPath(module,{id:'unknown'}),/no command page/);
});
test('A shared recording links to its position on the selected command page',()=>{
  const primary={id:'shared',command:'Show-Alpha'};
  const additional={id:'shared',command:'Show-Beta'};
  const module={path:'/Alpha',commands:[
    {help:{name:'Show-Alpha'},primary,additional:[]},
    {help:{name:'Show-Beta'},primary:null,additional:[additional]}
  ]};
  assert.deepEqual(primaryRecordings(module),[primary]);
  assert.equal(recordingSharePath(module,primary),'/Alpha/cmdlets/show-alpha/');
  assert.equal(recordingSharePath(module,additional),'/Alpha/cmdlets/show-beta/#recording-shared');
});
test('EveryLatestAndPinnedCommandSharesItsFirstRecordingWithoutDuplicateExamplePages',()=>{
  for(const module of [...site.modules,...site.snapshots]){
    assert.deepEqual(primaryRecordings(module),module.commands.map(command=>command.primary).filter(Boolean));
    for(const command of module.commands){
      if(!command.primary)continue;
      const urls=sharingUrls(site,module,command.primary);
      assert.equal(new URL(urls.page).pathname,`${module.path}/cmdlets/${command.help.name.toLowerCase()}/`);
      assert.ok(!urls.page.includes('/examples/'));
      assert.equal(embedPayload(site,module,command.primary).title,`${module.name}: ${command.primary.title}`);
    }
  }
});


test('Preview selection honors a timestamp and derives the PNG from the first GIF frame',async t=>{
  const root=mkdtempSync(join(tmpdir(),'rewind-card-'));
  t.after(()=>rmSync(root,{recursive:true,force:true}));
  const source=join(root,'source.gif');
  const pixels=Buffer.from([255,0,0,0,0,0,0,255,0,0,0,0,0,0,255,0,0,0]);
  await sharp(pixels,{raw:{width:2,height:3,channels:3,pageHeight:1}})
    .gif({delay:[100,2000,1000]}).toFile(source);
  assert.deepEqual(previewFrames([100,2000,1000]),[1,2]);
  assert.deepEqual(previewFrames([500,2000,1000],0),[0,1,2]);
  assert.deepEqual(previewFrames([100,7000]),[1,0]);
  await makePreview(source,root,0.1);
  const gif=join(root,'preview.gif');
  const {pages,loop,width,height}=await sharp(readFileSync(gif)).metadata();
  assert.deepEqual([pages,loop,width,height],[2,0,1200,630]);
  const first=await sharp(readFileSync(gif),{page:0}).removeAlpha().raw().toBuffer();
  const poster=await sharp(readFileSync(join(root,'poster.png'))).removeAlpha().raw().toBuffer();
  assert.ok(first.equals(poster));
  const middle=3*(315*width+300);
  assert.deepEqual([...first.subarray(middle,middle+3)],[0,255,0]);
});

test('Preview reuse checks selection, renderer and every published file',t=>{
  const root=mkdtempSync(join(tmpdir(),'rewind-preview-cache-'));
  t.after(()=>rmSync(root,{recursive:true,force:true}));
  const cache=join(root,'cache');
  const key=previewKey('renderer','recording',{marker:'Poster'});
  const preview={directory:root,animated:true,complete:true};
  for(const name of ['poster.png','preview.gif','playback.gif'])writeFileSync(join(root,name),name);
  savePreview(cache,key,preview);
  assert.equal(cachedPreview(cache,key).complete,true);
  assert.equal(cachedPreview(cache,previewKey('renderer','recording',{marker:'Other'})),undefined);
  assert.equal(cachedPreview(cache,previewKey('new renderer','recording',{marker:'Poster'})),undefined);
  assert.equal(cachedPreview(cache,previewKey('renderer','new recording',{marker:'Poster'})),undefined);
  writeFileSync(join(cache,key,'playback.gif'),'damaged');
  assert.equal(cachedPreview(cache,key),undefined);
  savePreview(cache,key,{...preview,complete:false});
  assert.equal(cachedPreview(cache,key).complete,false);
  rmSync(join(cache,key,'poster.png'));
  assert.equal(cachedPreview(cache,key),undefined);
});
