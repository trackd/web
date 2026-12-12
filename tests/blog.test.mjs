import test from 'node:test';
import assert from 'node:assert/strict';
import {site} from '../src/lib/catalog.mjs';
import {newestUpdates,releaseUpdates} from '../assets/updates-data.js';

test('BlogPostsHaveUniqueSafeSlugsAndResolvableModuleLinks',()=>{
  const slugs=new Set();
  for(const post of site.posts){
    assert.match(post.slug,/^[a-z0-9]+(?:-[a-z0-9]+)*$/);
    assert.ok(!slugs.has(post.slug));slugs.add(post.slug);
    assert.match(post.date,/^\d{4}-\d{2}-\d{2}$/);
    assert.ok(post.title&&post.summary&&Array.isArray(post.paragraphs));
    for(const section of post.sections??[]) for(const link of section.links??[]) {
      if(!link.path)continue;
      const [,slug,kind,command]=link.path.split('/');
      const module=site.modules.find(module=>module.slug===slug);
      assert.ok(module,`Unknown module in ${link.path}`);
      if(kind==='cmdlets')assert.ok(module.commands.some(item=>item.help.name.toLowerCase()===command));
    }
  }
});

test('release updates include edits, prereleases and posts in date order',async()=>{
  let title='v1.0';
  const modules=[{name:'Example',repository:'https://github.com/trackd/Example'},{name:'Unavailable',repository:'https://github.com/trackd/Unavailable'}];
  const request=async url=>url.includes('/Unavailable/')?new Response('{}',{status:403}):new Response(JSON.stringify([
    {name:title,tag_name:'v1.0',html_url:'https://github.com/trackd/Example/releases/tag/v1.0',published_at:'2026-12-10T12:00:00Z',body:'# Notes\nFixed the pager.',body_text:'Notes\n\nFixed the pager.'},
    {tag_name:'v2-rc1',html_url:'https://github.com/trackd/Example/releases/tag/v2-rc1',published_at:'2026-12-12T12:00:00Z',prerelease:true},
    {draft:true}
  ]));
  const first=await releaseUpdates(modules,request);
  assert.deepEqual(first.unavailable,['Unavailable']);
  assert.equal(first.items[0].kind,'Prerelease');
  assert.equal(first.items[1].summary,'Fixed the pager.');
  assert.equal(first.items[1].body,'# Notes\nFixed the pager.','Keep full notes for the inline release disclosure');
  title='Updated release title';
  assert.equal((await releaseUpdates(modules,request)).items[1].title,'Example Updated release title');
  const merged=newestUpdates([...first.items,{date:'2026-12-11T00:00:00Z',url:'https://example.com/post',kind:'Post'}]);
  assert.deepEqual(merged.map(item=>item.kind),['Prerelease','Post','Release']);
});
