import recordingDefaults from '../../tools/recording-defaults-v3.json' with {type:'json'};
import {readFileSync,readdirSync,existsSync,mkdirSync,cpSync,writeFileSync,rmSync} from 'node:fs';
import {resolve,relative,isAbsolute,dirname,join} from 'node:path';
import {createHash} from 'node:crypto';
export const root=resolve(process.env.DOCS_CONTENT_ROOT??process.cwd());
export function within(base,path) {
  const target=resolve(base,path),part=relative(resolve(base),target);
  if(isAbsolute(part)||part==='..'||part.startsWith('..'+(process.platform==='win32'?'\\':'/')))throw Error('Content path escapes its package: '+path);
  return target;
}
const json=path=>JSON.parse(readFileSync(path,'utf8').replace(/^\uFEFF/,''));
const files=directory=>existsSync(directory)?readdirSync(directory).filter(name=>name.endsWith('.json')).sort():[];
// Authored playbooks accept case variants. Package index fields are exact.
function authoredField(value,key) {
  if(!value||typeof value!=='object')return;
  if(Object.hasOwn(value,key))return value[key];
  const lower=key.toLowerCase();
  const match=Object.keys(value).find(name=>name.toLowerCase()===lower);
  return match===undefined?undefined:value[match];
}
function validatePackagePaths(paths) {
  const files=new Set(),directories=new Set();
  for(const path of paths){
    const parts=path.toLowerCase().split('/');
    if(parts.some(part=>!part||/[<>:"\\|?*\x00-\x1f]|[ .]$/.test(part)
      ||/^(?:con|prn|aux|nul|(?:com|lpt)[1-9¹²³]) *(?:\.|$)/.test(part)))
      throw Error('Invalid package path: '+path);
    const file=parts.join('/');
    if(files.has(file)||directories.has(file))throw Error('Conflicting package path: '+path);
    files.add(file);
    for(let i=1;i<parts.length;i++){
      const directory=parts.slice(0,i).join('/');
      if(files.has(directory))throw Error('Conflicting package path: '+path);
      directories.add(directory);
    }
  }
}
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
    if(module.firstVersion&&!existsSync(join(directory,module.inputPath,'module.lock.json'))&&!existsSync(join(directory,output)))return [];
    const paths=readdirSync(within(directory,output),{withFileTypes:true}).filter(entry=>entry.isDirectory()&&existsSync(join(directory,output,entry.name,'rewind-docs.json'))).map(entry=>output+'/'+entry.name);
    if(paths.length===0)throw Error('Generate a versioned Rewind.Docs package for '+module.slug);
    const latest=paths.map(path=>({path,version:json(join(directory,path,'rewind-docs.json')).module.version})).sort(newestFirst)[0].path;
    module.documentationPath=latest;
    const loaded=paths.map(documentationPath=>{
    const packageRoot=within(directory,documentationPath),index=json(join(packageRoot,'rewind-docs.json'));
    const normalized=index.version===3;
    if(index.format!=='rewind-docs'||![1,2,3].includes(index.version))throw Error('Unsupported Rewind.Docs package');
    versionParts(index.module.version);
    if(index.module.version!==documentationPath.split('/').at(-1))throw Error('Package version differs from its output directory');
    if(index.id!==(module.documentationId??module.slug))throw Error('Documentation package module identity mismatch');
    if(normalized)validatePackagePaths(index.files.map(file=>file.path));
    const indexed=new Map();
    for(const file of index.files) {
      if(indexed.has(file.path))throw Error('Duplicate package resource');
      indexed.set(file.path,file.sha256);
      const path=within(packageRoot,file.path);
      if(createHash('sha256').update(readFileSync(path)).digest('hex')!==file.sha256)throw Error('Package integrity failed: '+file.path);
    }
    function readIndexed(path) {
      if(!indexed.has(path))throw Error('Unindexed documentation resource: '+path);
      return json(within(packageRoot,path));
    }
    const sources=new Map();
    if(normalized) {
      for(const [hash,value] of Object.entries(index.sources)) {
        const actual=typeof value==='string'?createHash('sha256').update(value).digest('hex'):indexed.get(value.file);
        if(hash!==actual)throw Error('Captured source integrity failed');
        sources.set(hash,value);
      }
      for(const entry of index.recordings) {
        const capture=entry.metadata.captureCast??entry.id+'.cast';
        if(!/^[A-Za-z0-9][A-Za-z0-9_.-]*$/.test(entry.id)||!/^[A-Za-z0-9_.-]+\.cast$/.test(capture))
          throw Error('Invalid package path: '+entry.id);
        validatePackagePaths([entry.id]);
        validatePackagePaths([capture]);
        validatePackagePaths(Object.keys(entry.inputs));
        for(const hash of Object.values(entry.inputs))if(!sources.has(hash))throw Error('Missing captured source');
      }
    }
    function capturedSource(hash) {
      if(!sources.has(hash))throw Error('Missing captured source');
      const value=sources.get(hash);
      return typeof value==='string'?value:readFileSync(within(packageRoot,value.file),'utf8');
    }
    const byId=new Map(index.recordings.map(entry=>[entry.id,entry]));
    const associations=new Map();
    for(const command of index.commands)for(const id of command.examples){
      if(!associations.has(id))associations.set(id,[]);
      associations.get(id).push(command.name);
    }
    function recording(id,command) {
      const entry=byId.get(id);
      if(!entry)throw Error('Unknown recording association: '+id);
      const meta=normalized?{...entry.metadata}:typeof entry.metadata==='string'?readIndexed(entry.metadata):{...entry.metadata};
      if(normalized) {
        meta.sha256=indexed.get('recordings/'+meta.cast);
        meta.moduleVersion=index.module.version;
        meta.exitCode=0;
        meta.outputFiles=[{path:meta.cast,sha256:meta.sha256}];
        meta.player=meta.cast.endsWith('.rewind.zst')?'addon':'official';
        if(meta.player==='addon')meta.bundle=meta.cast;
        else delete meta.bundle;
        for(const [key,value] of Object.entries(recordingDefaults))meta[key]??=structuredClone(value);
        meta.captureCast??=entry.id+'.cast';
      }
      if(!['official','addon'].includes(meta.player))throw Error('Unknown recording player');
      for(const path of [meta.cast,meta.bundle].filter(Boolean))if(!indexed.has('recordings/'+path))throw Error('Missing recording resource: '+path);
      const exampleRoot=normalized?packageRoot:within(packageRoot,entry.sourceRoot);
      const bookPath=within(exampleRoot,entry.playbook);
      const book=normalized?JSON.parse(capturedSource(entry.inputs[entry.playbook]).replace(/^\uFEFF/,'')):readIndexed(entry.sourceRoot+'/'+entry.playbook);
      const readSource=path=>{
        const target=within(exampleRoot,resolve(dirname(bookPath),path.replaceAll('\\','/')));
        const logical=relative(exampleRoot,target).replaceAll('\\','/');
        if(normalized){
          const key=Object.hasOwn(entry.inputs,logical)?logical:Object.keys(entry.inputs).find(name=>name.toLowerCase()===logical.toLowerCase());
          if(key===undefined)throw Error('Missing captured source');
          return capturedSource(entry.inputs[key]).replace(/^\uFEFF/,'');
        }
        const shared=entry.sharedInputs?.find(input=>input.path===logical);
        if(shared&&!indexed.has(shared.resource))throw Error('Unindexed shared captured input');
        return readFileSync(shared?within(packageRoot,shared.resource):target,'utf8').replace(/^\uFEFF/,'');
      };
      let source=normalized?undefined:meta.sourceCode;
      if(normalized&&entry.code)source=capturedSource(entry.code);
      const scriptPath=authoredField(book,'scriptPath'),steps=authoredField(book,'steps');
      const documentation=authoredField(book,'documentation');
      if(source==null&&steps?.length&&(!scriptPath||authoredField(book,'module')||documentation)){
        source=steps.map(step=>{
          const path=authoredField(step,'scriptPath');
          if(path)return readSource(path);
          const command=authoredField(step,'command');
          return Array.isArray(command)?command.join('\n'):command??'';
        }).join('\n\n');
      }
      source??=scriptPath?readSource(scriptPath):'';
      const hooks=(normalized?(entry.hooks??[]).map(hook=>({name:hook.name,source:capturedSource(hook.source)})):meta.sourceHooks)
        ??['setupScriptPath','teardownScriptPath'].map(key=>authoredField(book,key)).filter(Boolean).map(name=>({name,source:readSource(name)}));
      const informationName=command+'.example.json';
      const authoredInformationPath=join(directory,module.inputPath,'examples',informationName);
      const authoredBookPath=within(directory,module.inputPath+'/examples/'+entry.playbook);
      const authoredInformation=documentationPath===module.documentationPath&&existsSync(authoredBookPath)?authoredField(json(authoredBookPath),'documentation'):null;
      const capturedInformation=()=>{
        if(normalized) {
          const hash=entry.inputs[informationName];
          return hash?JSON.parse(capturedSource(hash).replace(/^\uFEFF/,'')):null;
        }
        const path=entry.sharedInputs?.find(input=>input.path===informationName)?.resource??entry.sourceRoot+'/'+informationName;
        return indexed.has(path)?readIndexed(path):null;
      };
      const information=authoredInformation??documentation??(documentationPath===module.documentationPath&&existsSync(authoredInformationPath)?json(authoredInformationPath):capturedInformation());
      const mediaPath='recordings/'+meta.cast;
      const sourceState=normalized?(entry.legacy===true?'legacy-current':'captured'):entry.sourceState;
      return {...entry,commands:associations.get(id),sourceState,title:information?.title??entry.title,meta,source,hooks,information,command,playbookName:entry.playbook,packageBase:true,
        playbackManifest:JSON.stringify({cast:meta.cast,sha256:meta.sha256}),
        metadataPath:mediaPath+'.playback.json',
        detailsMetadataPath:typeof entry.metadata==='string'?entry.metadata:mediaPath+'.details.json'};
    }
    const commands=index.commands.map(command=>{
      const help=normalized?{...command.help,name:command.name}:readIndexed(command.help),primary=command.primary?recording(command.primary,command.name):null;
      if(typeof help.syntax==='string')help.syntax=help.syntax.replaceAll(index.id+'\\',module.name+'\\');
      const additional=command.examples.filter(id=>id!==command.primary).map(id=>recording(id,command.name));
      return {help,primary,additional,hasAddon:[primary,...additional].some(example=>example?.meta.player==='addon')};
    });
    return {...module,version:index.module.version,commands,packageRoot,packageIndex:index};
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
      const destination=within(publicRoot,file.path);
      mkdirSync(dirname(destination),{recursive:true});cpSync(within(module.packageRoot,file.path),destination);
    }
    const recordings=new Map();
    for(const command of module.commands)for(const recording of [command.primary,...command.additional].filter(Boolean)) {
      if(!recordings.has(recording.id))recordings.set(recording.id,recording);
    }
    for(const recording of recordings.values()) {
      const {cast,sha256,player,kind,dataSource,duration,captureSha256,imageCount,presentationFeatures}=recording.meta;
      writeFileSync(within(publicRoot,recording.metadataPath),recording.playbackManifest);
      // Older packages already supply a per-recording provenance file.
      if(typeof recording.metadata==='string')continue;
      const details={
        id:recording.id, module:module.packageIndex.id, version:module.version, commands:recording.commands,
        title:recording.title, duration, kind, dataSource, imageCount, presentationFeatures,
        media:{cast,sha256,player}, captureSha256, playbook:recording.playbook, inputs:recording.inputs
      };
      writeFileSync(within(publicRoot,recording.detailsMetadataPath),JSON.stringify(details,null,2)+'\n',{flag:'wx'});
    }
  }
  writeFileSync(join(target,'.nojekyll'),'');
  writeFileSync(join(target,'build.json'),JSON.stringify({framework:'astro',siteUrl:process.env.DOCS_SITE_URL??catalog.url,basePath:(process.env.DOCS_BASE_PATH??catalog.basePath??'').replace(/\/$/,''),modules:catalog.modules.map(module=>module.slug)}));
}
