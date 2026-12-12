import test from 'node:test';
import assert from 'node:assert/strict';
import {site} from '../src/lib/catalog.mjs';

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
