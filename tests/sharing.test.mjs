import {test} from 'node:test';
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
  const payload=embedPayload(site,module,recording);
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
test('EveryLatestAndPinnedCommandSharesItsFirstRecordingWithoutDuplicateExamplePages',()=>{
  for(const module of [...site.modules,...site.snapshots]){
    assert.deepEqual(primaryRecordings(module),module.commands.map(command=>command.primary).filter(Boolean));
    for(const command of module.commands){
      const urls=sharingUrls(site,module,command.primary);
      assert.equal(new URL(urls.page).pathname,`${module.path}/cmdlets/${command.help.name.toLowerCase()}/`);
      assert.ok(!urls.page.includes('/examples/'));
      assert.equal(embedPayload(site,module,command.primary).title,`${module.name}: ${command.primary.title}`);
    }
  }
});
