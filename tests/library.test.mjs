import test from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readdirSync,readFileSync} from 'node:fs';
import {editorPath,guidePath,libraries,library,libraryPages,packagePath,plainText,referencePath,siteHtml,typeHtml} from '../src/lib/library.mjs';

test('Diagramma keeps the module root and groups its .NET packages under lib',()=>{
  const config=JSON.parse(readFileSync('content/libraries/diagramma.json','utf8'));
  assert.equal(config.module,'Diagramma');
  assert.equal(guidePath(config.slug),'/lib/diagramma/');
  assert.equal(editorPath(config.slug),'/editor/');
  assert.equal(siteHtml('<a href="https://x64.se/lib/diagramma/editor/?a=1#d=abc">Open</a>',config.slug,'/docs'),
    '<a href="/docs/editor/?a=1#d=abc">Open</a>');
  assert.equal(packagePath(config.slug,'Diagramma.Blazor'),'/lib/diagramma/reference/packages/#diagramma.blazor');
});

test('PowerShell guides link directly to the module and leave the library index',{skip:!library('diagramma')},()=>{
  const item=library('diagramma');
  for(const name of ['powershell','powershell-library']){
    assert.ok(item.moduleRedirects.includes(name));
    assert.ok(!libraryPages(item).some(page=>page.path===guidePath(item.slug,name)));
    assert.equal(siteHtml(`<a href="${name}.md#old-heading">Module</a>`,item.slug,'/docs'),'<a href="/docs/Diagramma/">Module</a>');
  }
});

for(const it of libraries()) {
  const {slug}=it;
  if(it.source.versionProject)test(`${slug}: the install command uses the version from the source build`,()=>{
    const release=JSON.parse(readFileSync(`content/${slug}/release.json`,'utf8'));
    assert.match(release.commit,/^[a-f0-9]{40}$/);
    assert.match(release.version,/^\d+\.\d+\.\d+$/);
    assert.equal(it.version,release.version);
    assert.equal(it.install,`dotnet add package ${it.package} --version ${release.version}`);
    if(it.source.reference)assert.ok(it.types.length>0);
  });
  test(`${slug}: every page of the guide is in one group, and the first page's links lead to one`,()=>{
    assert.ok(it.pages.length>5&&it.pages.every(page=>page.title&&page.summary));
    for(const name of [it.example.next,...it.packages.map(item=>item.page)])assert.ok(it.pages.some(page=>page.slug===name),name);
    assert.ok(existsSync(`content/${slug}/${it.example.image}`));
  });
  test(`${slug}: the reference has every type once, with its kind, package and namespace`,{skip:!existsSync(`content/${slug}/reference/index.md`)},()=>{
    assert.equal(it.types.length,readdirSync(`content/${slug}/reference`).length-1);
    for(const type of it.types)assert.ok(type.title&&type.summary&&type.namespace&&type.kind!=='type'&&!/[`\]]\(/.test(type.summary)&&it.packages.some(item=>item.name===type.packageName),type.slug);
  });
  test(`${slug}: no two pages have one address, and the live editor's is free`,()=>{
    const paths=libraryPages(it).map(page=>page.path);
    assert.equal(new Set(paths.map(path=>path.toLowerCase())).size,paths.length);
    assert.equal(paths.includes(editorPath(slug)),it.hasEditor);
    assert.ok(paths.every(path=>path===editorPath(slug)||path.startsWith(`/lib/${slug}/`)));
  });
}

test('a library without its content has no pages',()=>{assert.equal(library('nothing'),null);});

test('links, tables and code get the site paths and colours',()=>{
  const html=siteHtml('<a href="themes.md#dark">x</a><a href="index.md">y</a><a href="https://example.com/a.md">z</a><table></table><pre><code class="language-csharp">var a = &quot;1 &lt; 2&quot;;\n</code></pre>','diagramma','/docs');
  assert.ok(html.includes('href="/docs/lib/diagramma/themes/#dark"'));
  assert.ok(html.includes('href="/docs/lib/diagramma/"'));
  assert.ok(html.includes('href="https://example.com/a.md"'));
  assert.ok(html.includes('class="table-scroll"'));
  assert.ok(html.includes('class="shiki'));
  assert.ok(!html.includes('&amp;quot;'));
});

test('links inside the reference stay there, and the guide can link to it',()=>{
  assert.equal(siteHtml('<a href="diagram.md#new">x</a><a href="index.md">y</a>','diagramma','/docs',{inReference:true}),'<a href="/docs/lib/diagramma/reference/diagram/#new">x</a><a href="/docs/lib/diagramma/reference/">y</a>');
  assert.equal(siteHtml('<a href="reference/index.md">x</a>','diagramma',''),'<a href="/lib/diagramma/reference/">x</a>');
  assert.equal(siteHtml('<a href="../themes.md">x</a>','diagramma','',{inReference:true}),'<a href="/lib/diagramma/themes/">x</a>');
  assert.equal(guidePath('diagramma','editor'),'/lib/diagramma/editor-guide/');
  assert.equal(referencePath('diagramma','diagram'),'/lib/diagramma/reference/diagram/');
});

test('a type is a lead, its declaration and a section for each member',()=>{
  const {lead,declaration,rest}=typeHtml('<h1 id="a">A</h1><p>Package <code>P</code>, namespace <code>N</code></p><p>What it is.</p><pre>class A</pre><h2 id="methods">Methods</h2><h3 id="b">B</h3><p>One.</p><h3 id="c">C</h3><p><strong>Returns</strong> Two.</p>');
  assert.equal(lead.trim(),'<p>What it is.</p>');
  assert.equal(declaration,'<pre>class A</pre>');
  assert.equal(rest.match(/<section class="param member">/g).length,2);
  assert.equal(rest.match(/<\/section>/g).length,2);
  assert.ok(rest.includes('<h4 class="part">Returns</h4><p>Two.'));
  assert.equal(plainText('Draws [`A\\<T\\>`](a.md) and `b`.'),'Draws A<T> and b.');
});
