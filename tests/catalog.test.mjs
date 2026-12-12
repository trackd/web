import {test} from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync,mkdirSync,writeFileSync,readFileSync,existsSync,cpSync} from 'node:fs';
import {join,dirname} from 'node:path';
import {createHash} from 'node:crypto';
import {loadCatalog,stageAssets,within} from '../src/lib/catalog.mjs';
function fixture() {
  mkdirSync('.local',{recursive:true});
  const root=mkdtempSync('.local/package-consumer-');
  const write=(path,data)=>{const target=join(root,path);mkdirSync(dirname(target),{recursive:true});writeFileSync(target,typeof data==='string'?data:JSON.stringify(data));};
  const modules=[{slug:'Alpha',name:'Alpha'},{slug:'OtherTools',name:'Other tools'}].map(module=>({...module,documentationPath:'documentation/'+module.slug}));
  write('site.json',{modules,basePath:'/nested/docs'});write('assets/site.css','body{}');
  for(const module of modules) {
    const base='documentation/'+module.slug,entries=[];
    function resource(path,value,role) {
      write(base+'/'+path,value);const bytes=readFileSync(join(root,base,path));
      entries.push({path,role,bytes:bytes.length,sha256:createHash('sha256').update(bytes).digest('hex')});
    }
    const command='Get-'+module.slug;
    resource('help/'+command+'.json',{name:command,synopsis:module.name},'help');
    const recordings=[];
    if(module.slug==='OtherTools') {
      resource('recordings/demo.cast','raw recording','media');
      resource('recordings/demo.json',{cast:'demo.cast',player:'official',sourceCode:'Captured source snapshot',sourceHooks:[{name:'setup.ps1',source:'Captured setup snapshot'}]},'provenance');
      resource('examples/sample/books/book.json',{scriptPath:'../scripts/demo.ps1'},'source');
      resource('examples/sample/scripts/demo.ps1',"throw 'Do not execute during site build'",'source');
      recordings.push({id:'sample',commands:[command],metadata:'recordings/demo.json',sourceRoot:'examples/sample',sourceState:'captured',playbook:'books/book.json'});
    }
    write(base+'/rewind-docs.json',{format:'rewind-docs',version:1,id:module.slug,module:{module:module.slug,version:'1.0'},files:entries,commands:[{name:command,help:'help/'+command+'.json',primary:recordings[0]?.id,examples:recordings.map(record=>record.id)}],recordings});
  }
  return {root,write};
}

test('authored example copy updates current pages without changing the recording package',()=>{
  const {root,write}=fixture();
  const before=loadCatalog(root).modules.find(module=>module.slug==='OtherTools');
  write('examples/OtherTools/Get-OtherTools.example.json',{command:'Get-OtherTools',title:'Read the report',useCase:'Inspect the report fields.',whatToNotice:'The original recording remains unchanged.'});
  const after=loadCatalog(root).modules.find(module=>module.slug==='OtherTools');
  assert.equal(after.commands[0].primary.title,'Read the report');
  assert.equal(after.commands[0].primary.information.useCase,'Inspect the report fields.');
  assert.deepEqual(after.packageIndex,before.packageIndex);
  assert.deepEqual(after.commands[0].primary.meta,before.commands[0].primary.meta);
});
test('IndependentModulesAndNestedPlaybooks',()=>{
  const {root}=fixture(),catalog=loadCatalog(root);
  assert.equal(catalog.modules.length,2);assert.equal(catalog.modules[0].commands[0].primary,null);
  const example=catalog.modules[1].commands[0].primary;
  assert.equal(example.source,'Captured source snapshot');assert.equal(example.hooks[0].source,'Captured setup snapshot');
});

test('shared captured scripts resolve through the package index',()=>{
  const {root,write}=fixture();
  const base='documentation/OtherTools';
  const index=JSON.parse(readFileSync(join(root,base,'rewind-docs.json'),'utf8'));
  const metadata=JSON.parse(readFileSync(join(root,base,'recordings/demo.json'),'utf8'));
  delete metadata.sourceCode;
  const resource='examples/_shared/1/scripts/demo.ps1',source='Get-SharedCapturedItem';
  write(base+'/'+resource,source);
  index.files.push({path:resource,role:'source',bytes:Buffer.byteLength(source),sha256:createHash('sha256').update(source).digest('hex')});
  index.recordings[0].metadata=metadata;
  index.recordings[0].sharedInputs=[{path:'scripts/demo.ps1',resource}];
  write(base+'/rewind-docs.json',index);
  assert.equal(loadCatalog(root).modules[1].commands[0].primary.source,source);
});
test('PortablePackagesIgnoreUnrelatedSourcesAndRejectTamperedSnapshots',()=>{
  const {root,write}=fixture();
  write('examples/OtherTools/demo.ps1','Changed unrelated authoring checkout');
  assert.equal(loadCatalog(root).modules[1].commands[0].primary.source,'Captured source snapshot');
  write('documentation/OtherTools/examples/sample/scripts/demo.ps1','tampered');
  assert.throws(()=>loadCatalog(root),/integrity/);
});
test('RejectEscapingPathsDuplicateModulesAndMissingRecordings',()=>{
  const {root,write}=fixture();assert.throws(()=>within(root,'../secret'),/escapes/);
  write('documentation/OtherTools/recordings/demo.cast','damaged');assert.throws(()=>loadCatalog(root),/integrity/);
  write('site.json',{modules:[{slug:'Alpha',documentationPath:'documentation/Alpha'},{slug:'alpha'}]});assert.throws(()=>loadCatalog(root),/duplicate/);
});
test('StageOnlyIndexedPackageFilesAndDropStaleAssets',()=>{
  const {root,write}=fixture();write('documentation/Alpha/.signals/private.json',{secret:true});write('.generated/public/old-module/secret.txt','stale');
  stageAssets(root);
  assert.equal(readFileSync(join(root,'.generated/public/documentation/OtherTools/recordings/demo.cast'),'utf8'),'raw recording');
  assert.equal(existsSync(join(root,'.generated/public/documentation/Alpha/.signals')),false);assert.equal(existsSync(join(root,'.generated/public/old-module')),false);
});

test('LatestVersionUsesNumericOrderAndArchivesKeepIndependentHelp',()=>{
  const {root,write}=fixture();
  cpSync(join(root,'documentation/Alpha'),join(root,'archives/Alpha/1.0'),{recursive:true});
  const index=JSON.parse(readFileSync(join(root,'documentation/Alpha/rewind-docs.json'),'utf8'));
  const help={name:'Get-Alpha',synopsis:'New help for version ten'};
  const bytes=Buffer.from(JSON.stringify(help));
  write('documentation/Alpha/help/Get-Alpha.json',help);
  index.module.version='1.10';index.files[0].sha256=createHash('sha256').update(bytes).digest('hex');index.files[0].bytes=bytes.length;
  write('documentation/Alpha/rewind-docs.json',index);
  cpSync(join(root,'documentation/Alpha'),join(root,'archives/Alpha/1.9'),{recursive:true});
  const older={...index,module:{...index.module,version:'1.9'}};
  write('archives/Alpha/1.9/rewind-docs.json',older);
  write('site.json',{modules:[{slug:'Alpha',documentationPath:'archives/Alpha/1.0',documentationVersions:['archives/Alpha/1.9','documentation/Alpha']}]});
  const catalog=loadCatalog(root);
  assert.equal(catalog.modules[0].version,'1.10');
  assert.deepEqual(catalog.modules[0].versions.map(item=>item.version),['1.10','1.9','1.0']);
  assert.equal(catalog.modules[0].path,'/Alpha');
  assert.equal(catalog.snapshots.find(item=>item.version==='1.0').commands[0].help.synopsis,'Alpha');
  assert.equal(catalog.modules[0].commands[0].help.synopsis,'New help for version ten');
  stageAssets(root,catalog);
  assert.equal(JSON.parse(readFileSync(join(root,'.generated/public/documentation/Alpha/versions/1.0/help/Get-Alpha.json'),'utf8')).synopsis,'Alpha');
  assert.equal(JSON.parse(readFileSync(join(root,'.generated/public/documentation/Alpha/help/Get-Alpha.json'),'utf8')).synopsis,'New help for version ten');
});

test('RejectConflictingVersionsAndTamperedArchives',()=>{
  const {root,write}=fixture();
  cpSync(join(root,'documentation/Alpha'),join(root,'archives/Alpha/1.0'),{recursive:true});
  write('site.json',{modules:[{slug:'Alpha',documentationPath:'documentation/Alpha',documentationVersions:['archives/Alpha/1.0']}]});
  assert.equal(loadCatalog(root).snapshots.length,1);
  const index=JSON.parse(readFileSync(join(root,'archives/Alpha/1.0/rewind-docs.json'),'utf8'));
  index.commands=[];write('archives/Alpha/1.0/rewind-docs.json',index);
  assert.throws(()=>loadCatalog(root),/Conflicting documentation/);
  write('archives/Alpha/1.0/help/Get-Alpha.json','tampered');
  assert.throws(()=>loadCatalog(root),/integrity/);
});
