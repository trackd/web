import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync,mkdirSync,writeFileSync,readFileSync,rmSync,existsSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,dirname} from 'node:path';
import {prepareReleaseRefresh,refreshReleaseSite,siteHashes} from '../src/lib/release-refresh.mjs';
import {releaseCacheSignature} from '../src/lib/release-data.mjs';
import {releaseTitle} from '../src/lib/release-render.mjs';

const module={slug:'Alpha',name:'Alpha',repository:'https://github.com/trackd/Alpha',path:'/Alpha',version:'1.0'};
test('release titles keep the project name once and distinguish similar prefixes',()=>{
  assert.equal(releaseTitle(module,{name:'alpha 1.0'}),'alpha 1.0');
  assert.equal(releaseTitle(module,{name:'Introducing Alpha 1.0'}),'Introducing Alpha 1.0');
  assert.equal(releaseTitle({name:'A.B'},{name:'v2 (A.B)'}),'v2 (A.B)');
  assert.equal(releaseTitle({name:'A.B'},{name:'AxB integration'}),'A.B AxB integration');
  assert.equal(releaseTitle(module,{name:'v1.0'}),'Alpha v1.0');
  assert.equal(releaseTitle(module,{name:'Alphabet support'}),'Alpha Alphabet support');
});
const release=(tag,body='Initial notes')=>({tag,name:tag,published:'2026-12-16T10:00:00Z',prerelease:false,body,text:body,html:`<h2>${body}</h2><ul><li>Change</li></ul>`,url:`https://github.com/trackd/Alpha/releases/tag/${tag}`});
function fixture(t) {
  const root=mkdtempSync(join(tmpdir(),'release-refresh-'));
  t.after(()=>rmSync(root,{recursive:true,force:true}));
  const write=(path,data)=>{mkdirSync(dirname(join(root,path)),{recursive:true});writeFileSync(join(root,path),data);};
  const initial=[{module,release:release('v1')}];
  const site={url:'https://example.test',basePath:'/nested',title:'trackd',description:'Docs',modules:[module],snapshots:[{...module,path:'/Alpha/versions/0.9',version:'0.9'}],posts:[{slug:'example',title:'An example',date:'2026-12-15',summary:'A note'}]};
  const shell='<!doctype html><html><head><title>Release</title><meta name="description" content="old"><meta property="og:title" content="old"><meta property="og:description" content="old"><meta property="og:url" content="old"><link rel="canonical" href="old"></head><body><header>Brand</header><main><article data-refresh-release></article></main><footer>Footer</footer></body></html>';
  write('release-template/index.html',shell);
  write('Alpha/releases/v1/index.html','Old page');
  for(const path of ['Alpha/releases/index.html'])write(path,'<html><section data-refresh-release-list>Old list</section></html>');
  write('notes/index.html','<html><div data-refresh-notes>Old cards</div></html>');
  write('notes/feed.xml','old');write('blog/feed.xml','old');
  write('sitemap.xml','<urlset><url><loc>https://example.test/nested/Alpha/releases/v1/</loc></url><url><loc>https://example.test/nested/Alpha/cmdlets/get-alpha/</loc></url></urlset>');
  write('release-refresh.json',JSON.stringify({version:2,sourceCommit:'a'.repeat(40),origin:site.url,base:site.basePath,title:site.title,description:site.description,modules:[module],posts:site.posts,lists:site.modules.map(item=>({slug:item.slug,path:item.path.replace(/^\//,'')+'/releases/index.html'})),releasePaths:['Alpha/releases/v1/index.html'],signature:releaseCacheSignature(initial)}));
  write('documentation/Alpha/recordings/example.cast.zst',Buffer.from([0,255,42,128]));
  write('assets/player/addon.js','pinned-player');write('designer/app.wasm',Buffer.from([1,2,3]));
  write('Alpha/cmdlets/get-alpha/index.html','command help');
  prepareReleaseRefresh(root);
  return {root,initial,write,read:path=>readFileSync(join(root,path),'utf8')};
}
test('unchanged release data leaves every deployed byte untouched',t=>{
  const f=fixture(t),before=siteHashes(f.root);
  assert.equal(refreshReleaseSite(f.root,f.initial).changed,false);
  assert.deepEqual(siteHashes(f.root),before);
});
test('new and edited releases refresh real pages, lists, Notes, feeds and sitemap while preserving docs and binaries',t=>{
  const f=fixture(t),before=siteHashes(f.root);
  const edited=release('v1','Corrected notes');
  edited.name='Alpha 1.0';
  const added=release('v2');added.name='Version "2" <unsafe>';added.html='<h2>New version</h2><script>evil()</script><a href="javascript:evil()">bad</a><ul><li>Fixed</li></ul>';
  refreshReleaseSite(f.root,[{module,release:edited},{module,release:added}]);
  const page=f.read('Alpha/releases/v2/index.html');
  assert.match(page,/<h2>New version<\/h2>/);assert.match(page,/<ul>/);
  assert.ok(page.includes('Version &quot;2&quot; &lt;unsafe&gt;'));
  assert.ok(page.includes('https://example.test/nested/Alpha/releases/v2/'));
  assert.doesNotMatch(page,/evil\(|data-release-page|data-release-fallback/);
  assert.ok(f.read('Alpha/releases/v1/index.html').includes('Corrected notes'));
  for(const path of ['Alpha/releases/v1/index.html','notes/index.html','notes/feed.xml']){
    assert.match(f.read(path),/>Alpha 1\.0(?: ·|<)/);
    assert.doesNotMatch(f.read(path),/Alpha Alpha/);
  }
  for(const path of ['Alpha/releases/index.html','notes/index.html','notes/feed.xml','blog/feed.xml','sitemap.xml'])assert.ok(f.read(path).includes('/nested/Alpha/releases/v2/'),path);
  const after=siteHashes(f.root);
  for(const path of ['documentation/Alpha/recordings/example.cast.zst','assets/player/addon.js','designer/app.wasm','Alpha/cmdlets/get-alpha/index.html'])assert.equal(before.get(path),after.get(path),path);
});
test('deleted and unpublished releases disappear without removing fixed sitemap entries',t=>{
  const f=fixture(t);
  refreshReleaseSite(f.root,[]);
  assert.equal(existsSync(join(f.root,'Alpha/releases/v1/index.html')),false);
  assert.equal(existsSync(join(f.root,'release-template/index.html')),false);
  assert.doesNotMatch(f.read('release-refresh.json'),/Initial notes|Corrected notes|release-cache/);
  assert.ok(f.read('sitemap.xml').includes('/Alpha/cmdlets/get-alpha/'));
  assert.ok(!f.read('sitemap.xml').includes('/releases/v1/'));
  assert.ok(f.read('notes/index.html').includes('An example'));
});
test('invalid sources and escaping tags cannot change the site',t=>{
  const f=fixture(t),before=siteHashes(f.root);
  assert.throws(()=>refreshReleaseSite(f.root,[{module:{...module,repository:'https://github.com/other/Alpha'},release:release('v2')}]),/source/);
  assert.throws(()=>refreshReleaseSite(f.root,[{module,release:release('../escape')}]),/tag path/);
  assert.deepEqual(siteHashes(f.root),before);
});
test('release refresh updates the site search index',t=>{
  const f=fixture(t);
  f.write('search-index.json','[]');
  refreshReleaseSite(f.root,[{module,release:release('v2','Distinctive release change')}]);
  const entries=JSON.parse(f.read('search-index.json'));
  assert.ok(entries.some(entry=>entry.url==='/nested/Alpha/releases/v2/'&&entry.body.includes('Distinctive release change')));
  assert.ok(!entries.some(entry=>entry.url==='/nested/Alpha/releases/v1/'));
});

