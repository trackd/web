import {readFileSync,readdirSync,existsSync,mkdirSync,cpSync,writeFileSync,rmSync} from 'node:fs';
import {resolve,relative,isAbsolute,dirname,join} from 'node:path';
import {createHash} from 'node:crypto';
import {readDocumentationPackage} from './documentation-package.mjs';
export const root=resolve(process.env.DOCS_CONTENT_ROOT??process.cwd());
export function within(base,path) {
  const target=resolve(base,path),part=relative(resolve(base),target);
  if(isAbsolute(part)||part==='..'||part.startsWith('..'+(process.platform==='win32'?'\\':'/')))throw Error('Content path escapes its package: '+path);
  return target;
}
const json=path=>JSON.parse(readFileSync(path,'utf8').replace(/^\uFEFF/,''));
const files=directory=>existsSync(directory)?readdirSync(directory).filter(name=>name.endsWith('.json')).sort():[];
function versionParts(version) {
  if(typeof version!=='string'||!/^\d+(?:\.\d+){1,3}(?:-[0-9A-Za-z]+(?:[.-][0-9A-Za-z]+)*)?$/.test(version))throw Error('Invalid documentation version');
  const [core,...suffix]=version.split('-');
  return {core:core.split('.').map(BigInt),pre:suffix.join('-')};
}
function newestFirst(a,b) {
  const x=versionParts(a.version),y=versionParts(b.version);
  for(let i=0;i<4;i++){const left=x.core[i]??0n,right=y.core[i]??0n;if(left!==right)return left>right?-1:1;}
  if(!x.pre||!y.pre)return x.pre?1:y.pre?-1:0;
  const left=x.pre.split('.'),right=y.pre.split('.');
  for(let i=0;i<Math.max(left.length,right.length);i++){
    if(left[i]===undefined)return 1;if(right[i]===undefined)return -1;
    if(left[i]===right[i])continue;
    const ln=/^\d+$/.test(left[i]),rn=/^\d+$/.test(right[i]);
    if(ln&&rn)return BigInt(left[i])>BigInt(right[i])?-1:1;
    if(ln!==rn)return ln?1:-1;
    return left[i]>right[i]?-1:1;
  }
  return 0;
}
export function loadCatalog(directory) {
  const config=json(join(directory,'site.json')),slugs=new Set();
  const inputs=join(directory,'input');
  const registrations=readdirSync(inputs,{withFileTypes:true}).filter(entry=>entry.isDirectory()&&existsSync(join(inputs,entry.name,'module.json'))).map(entry=>{
    const module=json(join(inputs,entry.name,'module.json'));
    if((module.documentationId??module.slug)!==entry.name)throw Error('Module registration identity must match its input directory');
    return {...module,inputPath:'input/'+entry.name};
  }).sort((a,b)=>(a.order??0)-(b.order??0)||a.slug.localeCompare(b.slug));
  for(const module of registrations){
    if(!/^[A-Za-z0-9][A-Za-z0-9_-]*$/.test(module.slug)||slugs.has(module.slug.toLowerCase()))throw Error('Invalid or duplicate module slug');
    slugs.add(module.slug.toLowerCase());
  }
  const snapshots=registrations.flatMap(module=>{
    const output='output/modules/'+(module.documentationId??module.slug);
    const paths=readdirSync(within(directory,output),{withFileTypes:true}).filter(entry=>entry.isDirectory()&&existsSync(join(directory,output,entry.name,'rewind-docs.json'))).map(entry=>output+'/'+entry.name);
    if(paths.length===0)throw Error('Generate a versioned Rewind.Docs package for '+module.slug);
    const latest=paths.map(path=>({path,version:json(join(directory,path,'rewind-docs.json')).module.version})).sort(newestFirst)[0].path;
    module.documentationPath=latest;
    const loaded=paths.map(documentationPath=>{
    const packageRoot=within(directory,documentationPath),resources=readDocumentationPackage(packageRoot),index=resources.index;
    if(index.format!=='rewind-docs'||![1,2].includes(index.version))throw Error('Unsupported Rewind.Docs package');
    versionParts(index.module.version);
    if(index.module.version!==documentationPath.split('/').at(-1))throw Error('Package version differs from its output directory');
    if(index.id!==(module.documentationId??module.slug))throw Error('Documentation package module identity mismatch');
    const indexed=new Set();
    for(const file of index.files) {
      if(indexed.has(file.path))throw Error('Duplicate package resource');
      indexed.add(file.path);
      const path=within(packageRoot,file.path);
      if(createHash('sha256').update(resources.bytes(file.path)).digest('hex')!==file.sha256)throw Error('Package integrity failed: '+file.path);
    }
    function readIndexed(path) {
      if(!indexed.has(path))throw Error('Unindexed documentation resource: '+path);
      return JSON.parse(resources.bytes(path).toString('utf8').replace(/^\uFEFF/,''));
    }
    const byId=new Map(index.recordings.map(entry=>[entry.id,entry]));
    function recording(id,command) {
      const entry=byId.get(id);
      if(!entry)throw Error('Unknown recording association: '+id);
      const meta=typeof entry.metadata==='string'?readIndexed(entry.metadata):entry.metadata;
      if(!['official','addon'].includes(meta.player))throw Error('Unknown recording player');
      for(const path of [meta.cast,meta.bundle].filter(Boolean))if(!indexed.has('recordings/'+path))throw Error('Missing recording resource: '+path);
      const exampleRoot=within(packageRoot,entry.sourceRoot),bookPath=within(exampleRoot,entry.playbook),book=readIndexed(entry.sourceRoot+'/'+entry.playbook);
      const sourcePath=path=>{
        const logical=relative(exampleRoot,resolve(dirname(bookPath),path)).replaceAll('\\','/');
        const shared=entry.sharedInputs?.find(input=>input.path===logical);
        if(shared&&!indexed.has(shared.resource))throw Error('Unindexed shared captured input');
        return shared?within(packageRoot,shared.resource):within(exampleRoot,logical);
      };
      const readSource=path=>resources.bytes(relative(packageRoot,sourcePath(path)).replaceAll('\\','/')).toString('utf8').replace(/^\uFEFF/,'');
      const source=meta.sourceCode??(book.steps?.some(step=>Object.hasOwn(step,'command'))?book.steps.map(step=>step.scriptPath?readSource(step.scriptPath):Array.isArray(step.command)?step.command.join('\n'):step.command??'').join('\n\n'):book.scriptPath?readSource(book.scriptPath):'');
      const hooks=meta.sourceHooks??['setupScriptPath','teardownScriptPath'].filter(key=>book[key]).map(key=>({name:book[key],source:readSource(book[key])}));
      const informationPath=entry.sourceRoot+'/'+(command??entry.commands[0])+'.example.json';
      const authoredInformationPath=join(directory,module.inputPath,'examples',(command??entry.commands[0])+'.example.json');
      const authoredBookPath=within(directory,module.inputPath+'/examples/'+entry.playbook);
      const authoredInformation=documentationPath===module.documentationPath&&existsSync(authoredBookPath)?json(authoredBookPath).documentation:null;
      const capturedInformation=entry.sharedInputs?.find(input=>input.path===(command??entry.commands[0])+'.example.json')?.resource??informationPath;
      const information=authoredInformation??book.documentation??(documentationPath===module.documentationPath&&existsSync(authoredInformationPath)?json(authoredInformationPath):indexed.has(capturedInformation)?readIndexed(capturedInformation):null);
      return {...entry,title:information?.title??entry.title,meta,source,hooks,information,command,playbookName:entry.playbook,packageBase:true,metadataPath:'recordings/'+meta.cast+'.playback.json',detailsMetadataPath:typeof entry.metadata==='string'?entry.metadata:'rewind-docs.json'};
    }
    const commands=index.commands.map(command=>{
      const help=readIndexed(command.help),primary=command.primary?recording(command.primary,command.name):null;
      if(typeof help.syntax==='string')help.syntax=help.syntax.replaceAll(index.id+'\\',module.name+'\\');
      const additional=command.examples.filter(id=>id!==command.primary).map(id=>recording(id,command.name));
      return {help,primary,additional,hasAddon:[primary,...additional].some(example=>example?.meta.player==='addon')};
    });
    return {...module,version:index.module.version,commands,packageRoot,packageIndex:index,virtualResources:resources.texts};
    }).sort(newestFirst);
    const unique=[];
    for(const entry of loaded){const previous=unique.find(item=>item.version===entry.version);if(previous){if(JSON.stringify(previous.packageIndex)!==JSON.stringify(entry.packageIndex))throw Error('Conflicting documentation snapshots for '+module.slug+' '+entry.version);}else unique.push(entry);}
    const versions=unique.map(entry=>({version:entry.version,path:`/${module.slug}/versions/${entry.version}`,commands:entry.commands.map(command=>command.help.name.toLowerCase())}));
    return unique.map((entry,i)=>({...entry,isLatest:i===0,latestVersion:unique[0].version,versions,path:`/${module.slug}/versions/${entry.version}`,assetPath:`/documentation/${module.slug}/versions/${entry.version}`}));
  });
  const modules=snapshots.filter(module=>module.isLatest).map(module=>({...module,path:`/${module.slug}`,assetPath:`/documentation/${module.slug}`}));
  const posts=files(join(directory,'content','posts')).map(name=>json(join(directory,'content','posts',name))).sort((a,b)=>b.date.localeCompare(a.date));
  return {...config,modules,snapshots,posts};
}
export const site=loadCatalog(root);
export function stageAssets(directory=root,catalog=loadCatalog(directory),player=null) {
  const target=within(directory,'.generated/public');
  rmSync(target,{recursive:true,force:true});
  mkdirSync(target,{recursive:true});
  cpSync(join(directory,'assets'),join(target,'assets'),{recursive:true});
  if(player) {
    cpSync(player.root,join(target,'assets/player'),{recursive:true});
    writeFileSync(join(target,'player-cache-worker.js'),player.cacheWorkerSource);
  }
  for(const module of [...catalog.modules,...catalog.snapshots]) {
    const publicRoot=within(target,'.'+module.assetPath);
    mkdirSync(publicRoot,{recursive:true});
    cpSync(join(module.packageRoot,'rewind-docs.json'),join(publicRoot,'rewind-docs.json'));
    for(const file of module.packageIndex.files) {
      if(module.virtualResources?.has(file.path))continue;
      const destination=within(publicRoot,file.path);
      mkdirSync(dirname(destination),{recursive:true});cpSync(within(module.packageRoot,file.path),destination);
    }
    for(const command of module.commands)for(const recording of [command.primary,...command.additional].filter(Boolean)) {
      const {player,cast,sha256,bundle,outputFiles}=recording.meta;
      const manifest={player,cast,sha256,...(bundle?{bundle,outputFiles:outputFiles?.filter(file=>file.path===bundle)}:{})};
      writeFileSync(within(publicRoot,recording.metadataPath),JSON.stringify(manifest));
    }
  }
  writeFileSync(join(target,'.nojekyll'),'');
  writeFileSync(join(target,'build.json'),JSON.stringify({framework:'astro',siteUrl:process.env.DOCS_SITE_URL??catalog.url,basePath:(process.env.DOCS_BASE_PATH??catalog.basePath??'').replace(/\/$/,''),modules:catalog.modules.map(module=>module.slug)}));
}
