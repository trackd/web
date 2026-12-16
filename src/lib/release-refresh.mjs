import {readFileSync,writeFileSync,mkdirSync,rmSync,existsSync,readdirSync} from 'node:fs';
import {resolve,relative,isAbsolute,dirname} from 'node:path';
import {createHash} from 'node:crypto';
import {parse,renderSync} from 'ultrahtml';
import {querySelector} from 'ultrahtml/selector';
import {releasePagePath} from '../../assets/releases-api.js';
import {cachedReleaseHtml} from './release-html.mjs';
import {releaseCacheSignature} from './release-data.mjs';
import {releaseArticle,releaseList,noteCards,notesFeed,escape} from './release-render.mjs';

const json=path=>JSON.parse(readFileSync(path,'utf8'));
function within(root,path) {
  const target=resolve(root,path),part=relative(resolve(root),target);
  if(isAbsolute(part)||part==='..'||part.startsWith('../')||part.startsWith('..\\'))throw Error('Release path escapes site: '+path);
  return target;
}
const pageFile=path=>path.replace(/^\//,'')+'index.html';
const write=(root,path,value)=>{const file=within(root,path);mkdirSync(dirname(file),{recursive:true});writeFileSync(file,value);};
function replace(root,selector,html) {
  const node=querySelector(root,selector);
  if(!node)throw Error('Published release template is missing '+selector+'; run a full site build.');
  node.children=parse(html).children;
  return node;
}
function page(html,title,description,url) {
  const doc=parse(html);
  replace(doc,'title',escape(title));
  for(const [selector,attribute,value] of [
    ['meta[name="description"]','content',description],['meta[property="og:title"]','content',title],
    ['meta[property="og:description"]','content',description],['meta[property="og:url"]','content',url],['link[rel="canonical"]','href',url]
  ]) {
    const node=querySelector(doc,selector);
    if(!node)throw Error('Published page metadata is incomplete: '+selector);
    node.attributes[attribute]=escape(value);
  }
  return doc;
}
export function prepareReleaseRefresh(root,site,{origin=site.url,base=site.basePath??'',sourceCommit=''}={}) {
  base=base.replace(/\/$/,'');
  const modules=site.modules.map(({slug,name,repository})=>({slug,name,repository}));
  const records=modules.flatMap(module=>json(within(root,`release-cache/${module.slug}.json`)).releases.map(release=>({module,release})));
  const releasePaths=records.filter(({release})=>release.tag!=='read').map(({module,release})=>pageFile(releasePagePath(module,release.tag)));
  const releaseUrls=new Set(records.map(({module,release})=>new URL(base+releasePagePath(module,release.tag),origin).href));
  const fixedSitemap=[...readFileSync(within(root,'sitemap.xml'),'utf8').matchAll(/<loc>(.*?)<\/loc>/g)].map(match=>match[1].replaceAll('&amp;','&')).filter(url=>!releaseUrls.has(url));
  const manifest={version:1,sourceCommit,origin,base,title:site.title,description:site.description,modules,posts:site.posts,
    lists:[...site.modules,...site.snapshots].map(module=>({slug:module.slug,path:pageFile(module.path+'/releases/')})),releasePaths,fixedSitemap};
  write(root,'release-refresh.json',JSON.stringify(manifest));
}
export function refreshReleaseSite(root,records,{force=false}={}) {
  const manifest=json(within(root,'release-refresh.json'));
  if(manifest.version!==1)throw Error('Unsupported release-refresh manifest; run a full site build.');
  const {base,origin}=manifest,signature=releaseCacheSignature(records);
  if(!force&&json(within(root,'release-cache.json')).signature===signature)return {changed:false,signature};
  const known=new Map(manifest.modules.map(module=>[module.slug,module]));
  for(const file of manifest.releasePaths) {
    if(!manifest.modules.some(module=>file.startsWith(`${module.slug}/releases/`))||!file.endsWith('/index.html')||file.endsWith('/releases/read/index.html'))throw Error('Invalid managed release page.');
    within(root,file);
  }
  for(const list of manifest.lists) {
    if(!known.has(list.slug)||!new RegExp(`^${list.slug}/(?:versions/[^/]+/)?releases/index\\.html$`).test(list.path))throw Error('Invalid managed release list.');
    within(root,list.path);
  }
  for(const {module,release} of records) {
    if(!known.has(module.slug)||known.get(module.slug).repository!==module.repository||!release.published)throw Error('Unexpected release source.');
    const path=releasePagePath(module,release.tag);
    if(path.includes('?'))continue;
    if(!path.startsWith('/'+module.slug+'/releases/')||release.tag.split('/').some(part=>!part||part==='.'||part==='..'))throw Error('Invalid release tag path.');
    within(root,pageFile(path));
  }
  const shells=new Map(manifest.modules.map(module=>[module.slug,readFileSync(within(root,`${module.slug}/releases/read/index.html`),'utf8')]));
  const releasePaths=[];
  for(const {module,release} of records) {
    if(release.tag==='read')continue;
    const path=releasePagePath(module,release.tag),file=pageFile(path);
    const doc=page(shells.get(module.slug),`${module.name} ${release.name} · ${manifest.title}`,`Release notes for ${module.name} ${release.tag}.`,new URL(base+path,origin).href);
    const article=replace(doc,'[data-refresh-release]',releaseArticle(module,release,base));
    delete article.attributes['data-release-page'];
    const fallback=querySelector(doc,'[data-release-fallback]');
    if(fallback)fallback.parent.children=fallback.parent.children.filter(node=>node!==fallback);
    write(root,file,renderSync(doc));releasePaths.push(file);
  }
  for(const file of manifest.releasePaths)if(!releasePaths.includes(file))rmSync(within(root,file),{force:true});
  for(const module of manifest.modules) {
    const releases=records.filter(record=>record.module.slug===module.slug).map(({release})=>({...release,html:cachedReleaseHtml(release)}));
    write(root,`release-cache/${module.slug}.json`,JSON.stringify({releases}));
    for(const list of manifest.lists.filter(list=>list.slug===module.slug)) {
      const doc=parse(readFileSync(within(root,list.path),'utf8'));
      replace(doc,'[data-refresh-release-list]',releaseList(module,releases,base));write(root,list.path,renderSync(doc));
    }
  }
  const notes=parse(readFileSync(within(root,'notes/index.html'),'utf8'));
  replace(notes,'[data-refresh-notes]',noteCards(manifest,records,base));write(root,'notes/index.html',renderSync(notes));
  const feed=notesFeed(manifest,records,origin,base);
  for(const file of ['notes/feed.xml','blog/feed.xml'])if(existsSync(within(root,file)))write(root,file,feed);
  const urls=[...new Set([...manifest.fixedSitemap,...records.map(({module,release})=>new URL(base+releasePagePath(module,release.tag),origin).href)])];
  write(root,'sitemap.xml',`<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">${urls.map(url=>`<url><loc>${escape(url)}</loc></url>`).join('')}</urlset>`);
  write(root,'release-cache.json',JSON.stringify({signature,checkedAt:new Date().toISOString()}));
  write(root,'release-refresh.json',JSON.stringify({...manifest,releasePaths}));
  return {changed:true,signature,releases:records.length};
}
export function siteHashes(root) {
  const hashes=new Map();
  function visit(folder) {for(const entry of readdirSync(folder,{withFileTypes:true})) {
    const path=resolve(folder,entry.name);
    if(entry.isDirectory())visit(path);
    else if(entry.isFile())hashes.set(relative(root,path).replaceAll('\\','/'),createHash('sha256').update(readFileSync(path)).digest('hex'));
    else throw Error('Unsupported file in published site.');
  }}
  visit(resolve(root));return hashes;
}
