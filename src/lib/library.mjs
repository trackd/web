import {existsSync,readFileSync,readdirSync} from 'node:fs';
import {decodeHTML} from 'entities';
import {highlightCode} from './code-highlight.mjs';

// A .NET library on the site. content/libraries/<slug>.json says what stands on its first page and in which groups its guide is;
// content/<slug>/ has the guide (index.md lists its pages) and, in reference/, the API reference. Both are copied from the library's repository.
const cache=new Map();
/** Every library whose content is here. */
export const libraries=()=>readdirSync('content/libraries').map(file=>library(file.replace(/\.json$/,''))).filter(Boolean);
export function library(slug) {
  if(cache.has(slug))return cache.get(slug);
  const folder=`content/${slug}`,config=`content/libraries/${slug}.json`;
  if(!existsSync(config)||!existsSync(`${folder}/index.md`)){cache.set(slug,null);return null;}
  const data=JSON.parse(readFileSync(config,'utf8'));
  if(data.source.versionProject){
    const release=JSON.parse(readFileSync(`${folder}/release.json`,'utf8'));
    data.version=release.version;
    data.install=`dotnet add package ${data.package} --version ${release.version}`;
    if(release.version.startsWith('0.'))data.status='The API can still change before version 1.0.';
  }
  if(data.source.reference&&!existsSync(`${folder}/reference/index.md`))throw new Error(`Missing API reference for ${slug}. Run tools/sync-library.mjs again.`);
  const listed=[...readFileSync(`${folder}/index.md`,'utf8').matchAll(/^- \[([^\]]+)\]\(([\w-]+)\.md\): (.+)$/gm)].map(([,title,page,summary])=>({slug:page,title,summary:sentence(plainText(summary))}));
  const files=readdirSync(folder).filter(file=>file.endsWith('.md')&&file!=='index.md').map(file=>file.slice(0,-3));
  const redirects=data.moduleRedirects??[];
  if(redirects.length&&!data.module)throw new Error(`${config} needs a module for its redirects.`);
  const named=data.guides.flatMap(group=>group.pages).concat(redirects.filter(name=>files.includes(name)||listed.some(page=>page.slug===name)));
  const index=listed.map(page=>page.slug);
  const wrong=[...new Set([...files,...named,...index])].filter(file=>
    !files.includes(file)||named.filter(name=>name===file).length!==1||index.filter(name=>name===file).length!==1);
  if(wrong.length>0)throw new Error(`${config} and ${folder}/index.md must each name every page of the guide once: ${wrong.join(', ')}.`);
  const guides=data.guides.map(group=>({title:group.title,pages:group.pages.map(name=>({...listed.find(page=>page.slug===name),group:group.title}))}));
  const made={...data,hasEditor:Boolean(data.editorBuild&&process.env[data.editorBuild]),guides,pages:guides.flatMap(group=>group.pages),...reference(folder)};
  cache.set(slug,made);
  return made;
}

/** The API reference: its tasks in the order of its index, each with its types, those to start from first. */
function reference(folder) {
  if(!existsSync(`${folder}/reference/index.md`))return {tasks:[],types:[]};
  const read=name=>readFileSync(`${folder}/reference/${name}.md`,'utf8').replaceAll('\r\n','\n');
  const seen=new Set(),tasks=[];
  for(const [,title,text] of read('index').matchAll(/^## (.+)\n([\s\S]*?)(?=^## |$(?![\s\S]))/gm)) {
    const starts=new Set([...text.matchAll(/^- \[`[^`]+`\]\(([\w-]+)\.md\)/gm)].map(([,name])=>name)),types=[];
    for(const [,name] of text.matchAll(/\]\(([\w-]+)\.md\)/g)) {
      if(seen.has(name))continue;
      seen.add(name);
      types.push({...typeOf(name,read(name)),task:title,isStart:starts.has(name)});
    }
    tasks.push({title,id:anchorOf(title),about:text.trim().split('\n\n')[0],types});
  }
  return {tasks,types:tasks.flatMap(task=>task.types)};
}

// A page starts with its title, its package and namespace, a note when it is experimental, what the type is, and its declaration.
function typeOf(name,text) {
  const [title,place,...rest]=text.split('\n\n');
  const [,packageName,namespace]=place.match(/^Package `([^`]+)`, namespace `([^`]+)`$/)??[];
  if(!namespace)throw new Error(`${name}.md does not begin with its package and namespace.`);
  const isExperimental=rest[0].startsWith('> Experimental');
  const summary=rest[isExperimental?1:0];
  const declaration=text.match(/```csharp\n([\s\S]*?)\n```/)?.[1]??'';
  return {slug:name,title:unescaped(title.replace(/^# /,'')),packageName,namespace,isExperimental,summary:summary.startsWith('```')?'':firstSentence(plainText(summary)),kind:kindOf(declaration)};
}
const kindOf=declaration=>{
  const [,words]=declaration.replace(/^\[.*\]\n/gm,'').match(/^public ((?:[a-z]+ )+)/)??[,''];
  if(/\brecord struct\b/.test(words))return 'record struct';
  return ['enum','interface','delegate','record','struct','class'].find(kind=>words.split(' ').includes(kind))?.replace('class',words.includes('static ')?'static class':'class')??'type';
};
const unescaped=text=>text.replace(/\\(?=[^\w\s])/g,'');
export const plainText=markdown=>unescaped(markdown.replace(/\[(`[^`]+`|[^\]]+)\]\([^)]*\)/g,'$1').replace(/`+/g,'')).replace(/\s+/g,' ').trim();
const firstSentence=text=>text.match(/^(?:\([^)]*\)|[^(])*?\.(?= \p{Lu}|$)/u)?.[0]??text;
const sentence=text=>text.slice(0,1).toUpperCase()+text.slice(1).replace(/\.$/,'')+'.';
export const anchorOf=text=>text.toLowerCase().replaceAll(' ','-');

// ---- Addresses ----

export const routes={guide:slug=>slug==='editor'?'editor-guide':slug,type:slug=>`reference/${slug}`};
export const libraryPath=slug=>`/lib/${slug}/`;
export const editorPath=slug=>slug==='diagramma'?'/editor/':libraryPath(slug)+'editor/';
export const directoryPage={path:'/lib/',title:'.NET libraries',summary:'Browse NuGet packages, C# guides and API references.'};
export function libraryIndex(){
  const items=libraries();
  return items.length?[directoryPage,...items.flatMap(libraryPages)]:[];
}
/** The address, title and summary of every page of a library, for the site's search and its map. */
export function libraryPages({slug}) {
  const it=library(slug);
  return [
    {path:libraryPath(slug),title:`${it.name} · .NET`,summary:it.description},
    ...it.hasEditor?[{path:editorPath(slug),title:`${it.name} live editor`,summary:'Edit and export diagrams in your browser.'}]:[],
    ...it.pages.map(page=>({path:guidePath(slug,page.slug),title:`${page.title} · ${it.name}`,summary:page.summary})),
    ...it.types.length?[{path:referencePath(slug),title:`API reference · ${it.name}`,summary:`Every public type of the ${it.name} packages, by what you want to do.`},
      {path:referencePath(slug,'packages'),title:`Packages · ${it.name}`,summary:it.packages.map(item=>item.name).join(', ')},
      {path:referencePath(slug,'namespaces'),title:`Namespaces · ${it.name}`,summary:`Every public type of the ${it.name} packages, by namespace.`}]:[],
    ...it.types.map(type=>({path:referencePath(slug,type.slug),title:`${type.title} · ${it.name}`,summary:type.summary})),
  ];
}
export const guidePath=(slug,page='')=>libraryPath(slug)+(page&&page!=='index'?`${routes.guide(page)}/`:'');
export const referencePath=(slug,type='')=>libraryPath(slug)+'reference/'+(type&&type!=='index'?`${type}/`:'');
export const packagePath=(slug,name)=>referencePath(slug,'packages')+'#'+anchorOf(name);

// ---- Text ----

/** The HTML of a page with the site's addresses and its colours for code. */
export function siteHtml(html,slug,base,{inReference=false,guide=false}={}) {
  return html
    .replaceAll('href="https://x64.se/lib/diagramma/editor/','href="'+base+editorPath('diagramma'))
    .replace(/<pre><code(?: class="language-([\w-]+)")?>([\s\S]*?)<\/code><\/pre>/g,(_,language,code)=>{
      const block=highlightCode(decodeHTML(code).replace(/\n$/,''),language??'shellscript',{compact:true,copy:guide&&language!=='text'});
      return language==='text'?`<div class="text-drawing">${block}</div>`:block;
    })
    .replace(/href="(reference\/|\.\.\/)?([\w-]+)\.md(#[^"]*)?"/g,(_,folder,page,hash='')=>{
      if(folder?folder==='reference/':inReference)return `href="${base}${referencePath(slug,page)}${hash}"`;
      const item=library(slug);
      if(item?.moduleRedirects?.includes(page))return `href="${base}/${item.module}/"`;
      return `href="${base}${guidePath(slug,page)}${hash}"`;
    })
    .replace(/<table>/g,'<div class="table-scroll" tabindex="0"><table>').replace(/<\/table>/g,'</table></div>');
}

/** Without its title: the page says that itself, with where it belongs above it. */
export const withoutTitle=html=>html.replace(/<h1[^>]*>[\s\S]*?<\/h1>\s*/,'');

/** A type's page in parts: `lead`, its declaration, and the rest with each member as a section of its own, as a command's parameters are. */
export function typeHtml(html) {
  let body=withoutTitle(html).replace(/^\s*<p>Package [\s\S]*?<\/p>\s*/,'').replace(/^\s*<blockquote>[\s\S]*?<\/blockquote>\s*/,'');
  const at=body.search(/<pre/),lead=at<0?'':body.slice(0,at);
  body=at<0?body:body.slice(at);
  const end=body.indexOf('</pre>')+6,declaration=at<0?'':body.slice(0,end);
  const parts=(at<0?body:body.slice(end)).split(/(?=<h[23][ >])/);
  const rest=parts.map(part=>part.startsWith('<h3')?`<section class="param member">${part}</section>`:part).join('')
    .replace(/<p><strong>(Parameters|Throws|Example)<\/strong><\/p>/g,'<h4 class="part">$1</h4>')
    .replace(/<p><strong>Returns<\/strong> ?/g,'<h4 class="part">Returns</h4><p>');
  return {lead,declaration,rest};
}
