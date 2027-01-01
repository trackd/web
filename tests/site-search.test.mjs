import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync,mkdirSync,writeFileSync,readFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {dirname,join} from 'node:path';
import {writeSearchIndex,catalogSearchIndex} from '../src/lib/site-search.mjs';
import {searchEntries} from '../assets/search-query.mjs';

test('indexes current and archived pages without navigation or embeds',t=>{
  const root=mkdtempSync(join(tmpdir(),'site-search-'));
  t.after(()=>rmSync(root,{recursive:true,force:true}));
  const write=(path,html)=>{const file=join(root,path);mkdirSync(dirname(file),{recursive:true});writeFileSync(file,html);};
  write('index.html','<html><title>Home</title><header>Common navigation</header><main><h1>Home &amp; projects</h1><p>Terminal images</p><script>hiddenCode()</script><footer>Shared footer</footer></main></html>');
  write('Sixel/versions/1.0/cmdlets/show-image/index.html','<main><h1>Show-Image</h1><p>Render pixels</p></main>');
  write('Sixel/cmdlets/show-image/index.html','<main><h1>Show-Image</h1><p>Render pixels</p></main>');
  write('Sixel/releases/v1/index.html','<main><h1>Release v1</h1><p>Published notes</p></main>');
  write('fullscreen/designer/index.html','<main><h1>fullscreen Designer</h1><iframe title="Designer workspace"></iframe></main>');
  write('fullscreen/designer/app.html','<html>Designer bundle</html>');
  write('Sixel/cmdlets/show-image/embed/index.html','<main><h1>Duplicate embed</h1></main>');
  write('assets/example/index.html','<main><h1>Asset</h1></main>');
  const entries=writeSearchIndex(root,'/docs');
  assert.equal(entries.length,5);
  assert.deepEqual(entries.find(entry=>entry.url==='/docs/'),{title:'Home & projects',url:'/docs/',body:'Home & projects Terminal images'});
  assert.ok(entries.some(entry=>entry.url==='/docs/Sixel/cmdlets/show-image/'&&entry.body.includes('Render pixels')));
  assert.ok(entries.some(entry=>entry.url==='/docs/Sixel/releases/v1/'));
  assert.ok(entries.some(entry=>entry.url==='/docs/fullscreen/designer/'&&entry.title==='fullscreen Designer'));
  assert.ok(entries.some(entry=>entry.url.includes('/versions/')));
  assert.deepEqual(JSON.parse(readFileSync(join(root,'search-index.json'),'utf8')),entries);
  rmSync(join(root,'fullscreen/designer/app.html'));
  assert.ok(!writeSearchIndex(root,'/docs').some(entry=>entry.url==='/docs/fullscreen/designer/'));
});

test('development index includes commands and omits draft notes',()=>{
  const module={name:'Example',path:'/Example',description:'Terminal tools',commands:[{help:{name:'Get-Thing',synopsis:'Find something',description:['More details']}}]};
  const entries=catalogSearchIndex({description:'Docs',modules:[module],snapshots:[{...module,path:'/Example/versions/1.0'}],posts:[{title:'Draft',slug:'draft',draft:true},{title:'Published',slug:'published',summary:'A note'}]},'/docs');
  assert.ok(entries.some(entry=>entry.url==='/docs/Example/cmdlets/get-thing/'&&entry.body.includes('More details')));
  assert.ok(entries.some(entry=>entry.url==='/docs/notes/published/'));
  assert.ok(!entries.some(entry=>entry.title==='Draft'));
  assert.ok(entries.some(entry=>entry.url.includes('/versions/')));
});

test('returns one page per command, preferring the latest matching version',()=>{
  const entry=(url,body)=>({url,title:'Get-Thing',body});
  const entries=[entry('/docs/Example/versions/1.9/cmdlets/get-thing/','common legacy'),entry('/docs/Example/versions/1.10/cmdlets/get-thing/','common legacy'),entry('/docs/Example/cmdlets/get-thing/','common current'),entry('/docs/Other/cmdlets/get-thing/','common')];
  assert.deepEqual(searchEntries(entries,'common').map(match=>match.entry.url),['/docs/Example/cmdlets/get-thing/','/docs/Other/cmdlets/get-thing/']);
  assert.deepEqual(searchEntries(entries,'legacy').map(match=>match.entry.url),['/docs/Example/versions/1.10/cmdlets/get-thing/']);
  assert.deepEqual(searchEntries(entries,'current').map(match=>match.entry.url),['/docs/Example/cmdlets/get-thing/']);
});

test('selects stable and prerelease versions in version order',()=>{
  const entries=['1.0-beta.2','1.0-beta.11','1.0'].map(version=>({title:'Example',url:`/Example/versions/${version}/`,body:'old feature'}));
  assert.equal(searchEntries(entries,'feature')[0].entry.url,'/Example/versions/1.0/');
  assert.equal(searchEntries(entries.slice(0,2),'feature')[0].entry.url,'/Example/versions/1.0-beta.11/');
});
test('only includes the Designer in the development index when available',()=>{
  const site={description:'Docs',modules:[],snapshots:[],posts:[]};
  assert.ok(!catalogSearchIndex(site).some(entry=>entry.url==='/fullscreen/designer/'));
  assert.ok(catalogSearchIndex(site,'/docs',{designer:true}).some(entry=>entry.url==='/docs/fullscreen/designer/'));
});

test('development index includes the Diagramma guide',()=>{
  const entries=catalogSearchIndex({description:'Docs',modules:[],snapshots:[],posts:[]},'/docs',{pages:[{title:'Themes · Diagramma',path:'/lib/diagramma/themes/',body:'Colours'}]});
  assert.deepEqual(entries.find(entry=>entry.url==='/docs/lib/diagramma/themes/'),{title:'Themes · Diagramma',url:'/docs/lib/diagramma/themes/',body:'Colours'});
});
