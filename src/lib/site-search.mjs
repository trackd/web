import {existsSync,readdirSync,readFileSync,writeFileSync} from 'node:fs';
import {join,relative} from 'node:path';
import {parse} from 'ultrahtml';
import {querySelector} from 'ultrahtml/selector';
import {decodeHTML} from 'entities';

function textContent(node) {
  if(!node||['script','style','svg','nav','footer'].includes(node.name?.toLowerCase()))return '';
  if(typeof node.value==='string')return node.value;
  return (node.children??[]).map(textContent).join(' ');
}
const clean=value=>decodeHTML(value).replace(/\s+/g,' ').trim();

// Index current and archived documentation so older-only content remains searchable.
export function writeSearchIndex(root,base='') {
  const entries=[];
  function visit(directory) {
    for(const entry of readdirSync(directory,{withFileTypes:true})) {
      const path=join(directory,entry.name);
      if(entry.isDirectory()) {
        if(!['assets','documentation','embed'].includes(entry.name))visit(path);
      } else if(entry.isFile()&&entry.name==='index.html') {
        const location=relative(root,directory).replaceAll('\\','/');
        if(['fullscreen/designer','lib/diagramma/editor'].includes(location)&&!existsSync(join(directory,'app.html')))continue;
        const doc=parse(readFileSync(path,'utf8'));
        const main=querySelector(doc,'main');
        if(!main)continue;
        const title=clean(textContent(querySelector(main,'h1'))||textContent(querySelector(doc,'title')));
        const body=clean(textContent(main));
        if(!title||!body)continue;
        const url=(base.replace(/\/$/,'')+'/'+(location?location+'/':''));
        entries.push({title,url,body});
      }
    }
  }
  visit(root);
  entries.sort((a,b)=>a.url.localeCompare(b.url));
  writeFileSync(join(root,'search-index.json'),JSON.stringify(entries));
  return entries;
}

// Development mode has no generated output to crawl yet.
export function catalogSearchIndex(site,base='',{designer=false,pages=[]}={}) {
  const url=path=>base.replace(/\/$/,'')+path;
  const values=value=>typeof value==='string'?value:Array.isArray(value)?value.map(values).join(' '):value&&typeof value==='object'?Object.values(value).map(values).join(' '):'';
  const entries=[{title:'Home',url:url('/'),body:site.description},{title:'About',url:url('/about/'),body:'Andree Renneus trackd PowerShell C# open source'},{title:'Notes',url:url('/notes/'),body:'Notes and release notes'}];
  if(designer)entries.push({title:'fullscreen Designer',url:url('/fullscreen/designer/'),body:'Design and preview fullscreen terminal apps in your browser.'});
  for(const page of pages)entries.push({title:page.title,url:url(page.path),body:page.body});
  for(const module of [...site.modules,...site.snapshots]) {
    entries.push({title:module.name,url:url(module.path+'/'),body:[module.description,module.tagline].filter(Boolean).join(' ')});
    for(const command of module.commands)entries.push({title:command.help.name,url:url(`${module.path}/cmdlets/${command.help.name.toLowerCase()}/`),body:[module.name,values(command.help)].filter(Boolean).join(' ')});
  }
  for(const post of site.posts.filter(post=>!post.draft))entries.push({title:post.title,url:url(`/notes/${post.slug}/`),body:post.summary??''});
  return entries;
}
