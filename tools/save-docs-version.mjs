import {readFileSync,writeFileSync,mkdirSync,cpSync,existsSync} from 'node:fs';
import {join,dirname,relative} from 'node:path';
import {createHash} from 'node:crypto';
import {loadCatalog,within} from '../src/lib/catalog.mjs';

// Archive before replacing a module's current portable documentation package.
const slug=process.argv[2];
if(!slug)throw Error('Usage: node tools/save-docs-version.mjs <module-slug>');
const root=process.cwd(),catalog=loadCatalog(root),configPath=join(root,'site.json');
const config=JSON.parse(readFileSync(configPath,'utf8'));
const module=config.modules.find(item=>item.slug===slug);
if(!module)throw Error('Unknown module: '+slug);
const source=within(root,module.documentationPath);
const snapshot=catalog.snapshots.find(item=>item.packageRoot===source);
if(!snapshot)throw Error('Current package must be uniquely represented in catalog');
const archive=within(root,`documentation-versions/${slug}/${snapshot.version}`);
if(existsSync(archive)){
  const archived=readFileSync(join(archive,'rewind-docs.json'),'utf8');
  if(archived!==readFileSync(join(source,'rewind-docs.json'),'utf8'))throw Error('Refusing to overwrite an existing version');
}else{
  mkdirSync(dirname(archive),{recursive:true});
  mkdirSync(archive);
  for(const file of snapshot.packageIndex.files){const target=within(archive,file.path);mkdirSync(dirname(target),{recursive:true});cpSync(within(source,file.path),target,{force:false,errorOnExist:true});}
  // Write the index last. An interrupted archive is never registered as a version.
  cpSync(join(source,'rewind-docs.json'),join(archive,'rewind-docs.json'),{force:false,errorOnExist:true});
}
module.documentationVersions=[...new Set([...(module.documentationVersions??[]),relative(root,archive).replaceAll('\\','/')])];
for(const file of snapshot.packageIndex.files){if(createHash('sha256').update(readFileSync(within(archive,file.path))).digest('hex')!==file.sha256)throw Error('Archived resource integrity failed: '+file.path);}
// Archive contents were validated through loadCatalog and copied without edits.
writeFileSync(configPath,JSON.stringify(config,null,2)+'\n');
loadCatalog(root);
console.log(`Saved ${slug} v${snapshot.version}: ${relative(root,archive)}`);
