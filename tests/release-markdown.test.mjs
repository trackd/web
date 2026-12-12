import test from 'node:test';
import assert from 'node:assert/strict';
import {copyReleaseContent,releaseContentUrl,renderReleaseNotes} from '../assets/release-markdown.js';

// Small DOM adapter for policy tests. Actual HTML parsing/rendering is checked
// in the browser against GitHub release notes.
function node(tag, attributes = {}, children = []) {
  return {
    nodeType: tag === '#text' ? 3 : tag === '#fragment' ? 11 : 1,
    localName: tag, attributes: {...attributes}, childNodes: children,
    getAttribute(name) { return this.attributes[name] ?? null; },
    hasAttribute(name) { return name in this.attributes; },
    setAttribute(name,value) { this.attributes[name] = value; },
    append(child) { this.childNodes.push(...(child.nodeType === 11 ? child.childNodes : [child])); }
  };
}
const doc = {createElement: tag => node(tag),createDocumentFragment: () => node('#fragment'),createTextNode: text => ({nodeType:3,textContent:text})};
const base='https://github.com/trackd/TextMate/releases/tag/v0.4.0';
test('release content preserves headings, lists, tables, code and disabled task checkboxes',()=>{
  const tree=node('div',{},[
    node('h2',{},[doc.createTextNode('Changes')]),
    node('ul',{},[node('li',{},[node('input',{type:'checkbox',checked:'',onclick:'bad()'}),doc.createTextNode('Fixed')])]),
    node('table',{},[node('tbody',{},[node('tr',{},[node('td',{},[doc.createTextNode('Native')])])])]),
    node('pre',{},[node('code',{class:'language-powershell arbitrary'},[doc.createTextNode('Get-Process')])])
  ]);
  const result=copyReleaseContent(tree,base,doc);
  assert.deepEqual(result.childNodes.map(child=>child.localName),['h2','ul','table','pre']);
  assert.deepEqual(result.childNodes[1].childNodes[0].childNodes[0].attributes,{type:'checkbox',disabled:'',checked:''});
  assert.equal(result.childNodes[3].childNodes[0].attributes.class,'language-powershell');
});
test('release HTML cannot carry scripts, event handlers, inline CSS or executable links',()=>{
  const tree=node('div',{onclick:'bad()',style:'position:fixed'},[
    node('script',{},[doc.createTextNode('bad()')]),node('svg',{},[node('a',{href:'javascript:bad()'})]),
    node('a',{href:'javascript:bad()',onmouseover:'bad()'},[doc.createTextNode('Unsafe')]),
    node('a',{href:'/trackd/TextMate/pull/49',target:'_blank'},[doc.createTextNode('PR')]),
    node('img',{src:'data:image/svg+xml,bad',alt:'diagram',onerror:'bad()'}),
    node('img',{src:'https://example.com/image.png',onerror:'bad()',alt:'Image'})
  ]);
  const result=copyReleaseContent(tree,base,doc);
  assert.deepEqual(result.attributes,{});
  assert.equal(result.childNodes.length,4);
  assert.equal(result.childNodes[0].getAttribute('href'),null);
  assert.equal(result.childNodes[1].getAttribute('href'),'https://github.com/trackd/TextMate/pull/49');
  assert.equal(result.childNodes[2].textContent,'diagram');
  assert.deepEqual(result.childNodes[3].attributes,{src:'https://example.com/image.png',alt:'Image',loading:'lazy'});
  for(const url of ['javascript:alert(1)','data:text/html,bad','https://user:password@example.com/'])assert.equal(releaseContentUrl(url,base),null);
});
test('missing rendered content falls back to readable text rather than a code box',()=>{
  const result=renderReleaseNotes({text:'No notes yet.',url:base},doc);
  assert.equal(result.className,'release-markdown');
  assert.equal(result.childNodes[0].localName,'p');
  assert.equal(result.childNodes[0].textContent,'No notes yet.');
});
