import {parse, ELEMENT_NODE, TEXT_NODE, DOCUMENT_NODE} from 'ultrahtml';
import {allowed,blocked,releaseContentUrl} from './release-policy.mjs';
import {highlightCode} from './code-highlight.mjs';

const escape=value=>String(value).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
function decode(value) {
  const named={amp:'&',lt:'<',gt:'>',quot:'"',apos:"'",colon:':',Tab:'\t',NewLine:'\n',nbsp:'\u00a0'};
  return String(value).replace(/&(#x[0-9a-f]+|#\d+|amp|lt|gt|quot|apos|colon|Tab|NewLine|nbsp);/gi,(whole,entity)=>{
    if(entity[0]!=='#')return named[entity]??whole;
    const number=entity[1].toLowerCase()==='x'?Number.parseInt(entity.slice(2),16):Number.parseInt(entity.slice(1),10);
    return number>0&&number<=0x10ffff?String.fromCodePoint(number):'\ufffd';
  });
}
function text(value) {
  // Keep encoded characters as text; literal angle brackets must never become markup.
  return String(value).replace(/&(?!(?:#\d+|#x[0-9a-f]+|[a-z][a-z0-9]+);)/gi,'&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
}
export function cachedReleaseHtml(release) {
  if(!release.html)return `<p>${escape(release.text||release.body||'No release notes were provided.')}</p>`;
  function languageOf(node) {
    const classes=node.attributes?.class??'';
    return classes.match(/(?:^|\s)(?:language-|highlight-(?:source|text)-)([\w+-]+)/)?.[1];
  }
  function codeText(node) {
    if(node.type===TEXT_NODE)return decode(node.value);
    if(node.type!==ELEMENT_NODE||blocked.has(node.name.toLowerCase()))return '';
    if(node.name.toLowerCase()==='br')return '\n';
    return node.children.map(codeText).join('');
  }
  function render(node,language) {
    if(node.type===TEXT_NODE)return text(node.value);
    if(node.type===DOCUMENT_NODE)return node.children.map(child=>render(child,language)).join('');
    if(node.type!==ELEMENT_NODE)return '';
    const tag=node.name.toLowerCase();
    if(blocked.has(tag))return '';
    const inheritedLanguage=languageOf(node)??language;
    if(tag==='pre') {
      const code=node.children.find(child=>child.type===ELEMENT_NODE&&child.name.toLowerCase()==='code');
      return highlightCode(codeText(code??node),languageOf(code??node)??inheritedLanguage??'text');
    }
    const children=()=>node.children.map(child=>render(child,inheritedLanguage)).join('');
    if(!allowed.has(tag))return children();
    const original=Object.fromEntries(Object.entries(node.attributes).map(([key,value])=>[key.toLowerCase(),decode(value)]));
    const attributes={};
    if(tag==='a') {
      const href=releaseContentUrl(original.href||'',release.url);
      if(href)attributes.href=href;
      attributes.rel='noopener noreferrer';
    }
    if(tag==='img') {
      const src=releaseContentUrl(original.src||'',release.url,true);
      if(!src)return escape(original.alt||'');
      Object.assign(attributes,{src,alt:original.alt||'',loading:'lazy'});
    }
    if(tag==='input') {
      if(original.type!=='checkbox')return '';
      Object.assign(attributes,{type:'checkbox',disabled:''});
      if('checked' in original)attributes.checked='';
    }
    if(tag==='ol'&&/^\d{1,6}$/.test(original.start||''))attributes.start=original.start;
    if(tag==='code'||tag==='span') {
      const classes=(original.class||'').split(/\s+/).filter(name=>/^(?:pl-[a-z0-9-]+|language-[a-z0-9-]+)$/.test(name));
      if(classes.length)attributes.class=classes.join(' ');
    }
    const name=tag==='h1'?'h2':tag;
    const attrs=Object.entries(attributes).map(([key,value])=>` ${key}="${escape(value)}"`).join('');
    return ['br','hr','img','input'].includes(tag)?`<${name}${attrs}>`:`<${name}${attrs}>${children()}</${name}>`;
  }
  return render(parse(release.html));
}
