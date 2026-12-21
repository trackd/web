import test from 'node:test';
import assert from 'node:assert/strict';
import {cachedReleaseHtml} from '../src/lib/release-html.mjs';
import {releaseCacheSignature} from '../src/lib/release-pages.mjs';

test('published notes contain rendered HTML without depending on a browser API call',()=>{
  const html=cachedReleaseHtml({url:'https://github.com/trackd/TextMate/releases/tag/v1',html:'<h2>Changes</h2><ul><li>Fixed</li></ul><table><tr><td>Value</td></tr></table><pre><code>if (a &lt; b) { }</code></pre>'});
  for(const fragment of ['<h2>Changes</h2>','<li>Fixed</li>','<table>','class="shiki shiki-themes'])assert.ok(html.includes(fragment));
  assert.match(html,/if \(a (?:&lt;|&#x3C;) b\) \{ \}/i);
});
test('published HTML is sanitized before it reaches a visitor',()=>{
  const html=cachedReleaseHtml({url:'https://github.com/trackd/TextMate/releases/tag/v1',html:'<script>bad()</script><svg><a href="javascript:bad()">bad</a></svg><p onclick="bad()" style="position:fixed">Notes</p><a href="java&#x73;cript:bad()">bad link</a><a href="https://example.com/?a=1&amp;b=2">safe</a><img src="data:image/svg+xml,bad" onerror="bad()" alt="diagram">'});
  assert.ok(html.includes('<p>Notes</p>'));
  assert.ok(html.includes('https://example.com/?a=1&amp;b=2'));
  for(const forbidden of ['<script','<svg','onclick','onerror','style=','javascript:','data:image'])assert.ok(!html.includes(forbidden),forbidden);
});
test('cache signatures detect edits, publication and removal but ignore order and unrelated counters',()=>{
  const first={module:{slug:'TextMate'},release:{tag:'v1',name:'v1',body:'Original',url:'https://github.com/trackd/TextMate/releases/tag/v1',published:'2026-12-12T00:00:00Z',prerelease:false}};
  const second={...first,release:{...first.release,tag:'v2'}};
  const original=releaseCacheSignature([first,second]);
  assert.equal(original,releaseCacheSignature([second,first]));
  assert.equal(original,releaseCacheSignature([first,{...second,release:{...second.release,downloads:100}}]));
  assert.notEqual(original,releaseCacheSignature([first]));
  for(const change of [{body:'Edited'},{name:'Renamed'},{prerelease:true}])assert.notEqual(original,releaseCacheSignature([first,{...second,release:{...second.release,...change}}]));
});

test('server renderer retains task checkboxes and code while rejecting unsafe URLs',()=>{
  const html=cachedReleaseHtml({url:'https://github.com/trackd/TextMate/releases/tag/v1',html:'<ul><li><input type="checkbox" checked onclick="bad()">Fixed</li></ul><pre><code class="language-powershell arbitrary">Get-Process</code></pre><img src="https://example.com/image.png" onerror="bad()" alt="Image">'});
  assert.match(html,/<input[^>]*type="checkbox"[^>]*disabled/);
  assert.match(html,/class="shiki shiki-themes/);
  assert.match(html,/--shiki-light:[^;]+;--shiki-dark:[^";]+">Get-Process/);
  assert.match(html,/src="https:\/\/example.com\/image.png"/);
  assert.doesNotMatch(html,/onclick|onerror|arbitrary/);
  assert.equal(cachedReleaseHtml({text:'No notes yet.'}),'<p>No notes yet.</p>');
});

test('GitHub highlighted blocks are re-rendered with both themes and unsafe code cannot become markup',()=>{
  const html=cachedReleaseHtml({html:'<div class="highlight highlight-source-powershell"><pre><span class="pl-c1">Get-Process</span> | Select-Object Name\n&lt;script&gt;bad()&lt;/script&gt;</pre></div><pre><code class="language-unknown">example &amp; text</code></pre>'});
  assert.equal((html.match(/class="shiki shiki-themes/g)??[]).length,2);
  assert.match(html,/--shiki-light:[^;]+;--shiki-dark:[^";]+">Get-Process/);
  assert.doesNotMatch(html,/<script>|pl-c1/);
  assert.match(html,/example (?:&amp;|&#x26;) text/i);
});

test('release code preserves decoded HTML entities and highlights the GitHub HTML fence scope',()=>{
  const html=cachedReleaseHtml({html:'<div class="highlight highlight-text-html-basic"><pre>&LT;div class=&quot;notice&quot;&gt;&copy; &amp;copy; &#x1F680;&lt;/div&gt;</pre></div>'});
  assert.match(html,/&(?:lt;|#x3C;)\/?/i);
  assert.match(html,/©/);
  assert.match(html,/🚀/);
  assert.match(html,/&(?:amp;|#x26;)copy;/i);
  assert.match(html,/--shiki-light:[^;]+;--shiki-dark:[^";]+">div/);
  assert.doesNotMatch(html,/<div class="notice">|&amp;LT;/);
});
