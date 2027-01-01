// Copies a .NET library's guide into the site, and makes its API reference beside it: node tools/sync-library.mjs <name> <its checkout>
// content/libraries/<name>.json says where both are in the checkout. Edit them there, not here. The reference needs the .NET 10 SDK.
import {spawnSync} from 'node:child_process';
import {cpSync,existsSync,mkdtempSync,readFileSync,renameSync,rmSync,writeFileSync} from 'node:fs';
import {join,resolve} from 'node:path';

const [name,checkout]=process.argv.slice(2);
if(!/^[\w-]+$/.test(name??'')||!existsSync(`content/libraries/${name}.json`))throw new Error('Name a library of content/libraries.');
const {source}=JSON.parse(readFileSync(`content/libraries/${name}.json`,'utf8'));
const root=checkout&&resolve(checkout);
if(!root||!existsSync(join(root,source.guide,'index.md')))throw new Error(`Give the path of a checkout with ${source.guide}/index.md.`);
function run(command,args,capture=false){
  const result=spawnSync(command,args,{cwd:root,encoding:'utf8',stdio:['ignore',capture?'pipe':'inherit','inherit']});
  if(result.error)throw result.error;
  if(result.status!==0)throw new Error(`${command} ${args[0]} failed in ${root}.`);
  return result.stdout?.trim();
}

// Keep the previous preview intact if the build or the XML documentation checks fail.
const content=resolve('content',name);
const work=mkdtempSync(resolve('content',`.${name}-`));
const next=join(work,'next'),previous=join(work,'previous');
try{
  cpSync(join(root,source.guide),next,{recursive:true});
  if(source.versionProject){
    const version=run('dotnet',['msbuild',source.versionProject,'-nologo','-getProperty:Version','-p:Configuration=Release'],true);
    const commit=run('git',['rev-parse','HEAD'],true);
    if(!/^\d+\.\d+\.\d+$/.test(version)||!/^[a-f0-9]{40}$/.test(commit))throw new Error('Invalid library release metadata.');
    if(process.env.LIBRARY_VERSION&&process.env.LIBRARY_VERSION!==version)throw new Error(`Expected ${process.env.LIBRARY_VERSION}, got ${version}.`);
    writeFileSync(join(next,'release.json'),JSON.stringify({version,commit})+'\n');
  }
  if(source.reference){
    run('dotnet',['run','-c','Release','--no-cache','--file',source.reference,'--',join(next,'reference')]);
    if(!existsSync(join(next,'reference/index.md')))throw new Error('Missing API reference index.');
  }
  if(existsSync(content))renameSync(content,previous);
  try{renameSync(next,content);}
  catch(error){if(existsSync(previous))renameSync(previous,content);throw error;}
  rmSync(previous,{recursive:true,force:true});
}finally{
  if(!existsSync(previous))rmSync(work,{recursive:true,force:true});
}
