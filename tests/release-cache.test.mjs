import test from 'node:test';
import assert from 'node:assert/strict';
import {cachedReleaseHtml} from '../src/lib/release-html.mjs';
import {releaseCacheSignature} from '../src/lib/release-pages.mjs';

test('published notes contain rendered HTML without depending on a browser API call',()=>{
  const html=cachedReleaseHtml({url:'https://github.com/trackd/TextMate/releases/tag/v1',html:'<h2>Changes</h2><ul><li>Fixed</li></ul><table><tr><td>Value</td></tr></table><pre><code>if (a &lt; b) { }</code></pre>'});
  for(const fragment of ['<h2>Changes</h2>','<li>Fixed</li>','<table>','if (a &lt; b) { }'])assert.ok(html.includes(fragment));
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
