import {test} from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync,mkdirSync,writeFileSync,readFileSync,existsSync,cpSync,rmSync} from 'node:fs';
import {join,dirname} from 'node:path';
import {createHash} from 'node:crypto';
import {loadCatalog,stageAssets,within} from '../src/lib/catalog.mjs';
function fixture(t) {
  mkdirSync('.local',{recursive:true});
  const root=mkdtempSync('.local/package-consumer-');
  t.after(()=>rmSync(root,{recursive:true,force:true}));
  const write=(path,data)=>{const target=join(root,path);mkdirSync(dirname(target),{recursive:true});writeFileSync(target,typeof data==='string'?data:JSON.stringify(data));};
  const modules=[{slug:'Alpha',name:'Alpha'},{slug:'OtherTools',name:'Other tools'}];
  for(const module of modules)write('input/'+module.slug+'/module.json',module);
  write('site.json',{basePath:'/nested/docs'});write('assets/site.css','body{}');
  for(const module of modules) {
    const base='output/modules/'+module.slug+'/1.0',entries=[];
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

test('authored example copy updates current pages without changing the recording package',t=>{
  const {root,write}=fixture(t);
  const before=loadCatalog(root).modules.find(module=>module.slug==='OtherTools');
  write('input/OtherTools/examples/Get-OtherTools.example.json',{command:'Get-OtherTools',title:'Read the report',useCase:'Inspect the report fields.',whatToNotice:'The original recording remains unchanged.'});
  const after=loadCatalog(root).modules.find(module=>module.slug==='OtherTools');
  assert.equal(after.commands[0].primary.title,'Read the report');
  assert.equal(after.commands[0].primary.information.useCase,'Inspect the report fields.');
  assert.deepEqual(after.packageIndex,before.packageIndex);
  assert.deepEqual(after.commands[0].primary.meta,before.commands[0].primary.meta);
});
test('IndependentModulesAndNestedPlaybooks',t=>{
  const {root}=fixture(t),catalog=loadCatalog(root);
  assert.equal(catalog.modules.length,2);assert.equal(catalog.modules[0].commands[0].primary,null);
  const example=catalog.modules[1].commands[0].primary;
  assert.equal(example.source,'Captured source snapshot');assert.equal(example.hooks[0].source,'Captured setup snapshot');
});

test('shared captured scripts resolve through the package index',t=>{
  const {root,write}=fixture(t);
  const base='output/modules/OtherTools/1.0';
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
test('PortablePackagesIgnoreUnrelatedSourcesAndRejectTamperedSnapshots',t=>{
  const {root,write}=fixture(t);
  write('input/OtherTools/examples/demo.ps1','Changed unrelated authoring checkout');
  assert.equal(loadCatalog(root).modules[1].commands[0].primary.source,'Captured source snapshot');
  write('output/modules/OtherTools/1.0/examples/sample/scripts/demo.ps1','tampered');
  assert.throws(()=>loadCatalog(root),/integrity/);
});
test('RejectEscapingPathsDuplicateModulesAndMissingRecordings',t=>{
  const {root,write}=fixture(t);assert.throws(()=>within(root,'../secret'),/escapes/);
  write('output/modules/OtherTools/1.0/recordings/demo.cast','damaged');assert.throws(()=>loadCatalog(root),/integrity/);
  write('input/OtherTools/module.json',{slug:'Alpha',documentationId:'OtherTools'});assert.throws(()=>loadCatalog(root),/duplicate/);
});
test('StageOnlyIndexedPackageFilesAndDropStaleAssets',t=>{
  const {root,write}=fixture(t);write('output/modules/Alpha/1.0/.signals/private.json',{secret:true});write('.generated/public/old-module/secret.txt','stale');
  stageAssets(root);
  assert.equal(readFileSync(join(root,'.generated/public/documentation/OtherTools/recordings/demo.cast'),'utf8'),'raw recording');
  const playback=loadCatalog(root).modules.find(module=>module.slug==='OtherTools').commands[0].primary;
  assert.notEqual(playback.metadataPath,'rewind-docs.json');
  const manifest=JSON.parse(readFileSync(join(root,'.generated/public/documentation/OtherTools',playback.metadataPath),'utf8'));
  assert.deepEqual(manifest,{cast:'demo.cast'});
  assert.equal(playback.detailsMetadataPath,'recordings/demo.json');
  assert.equal(existsSync(join(root,'.generated/public/documentation/Alpha/.signals')),false);assert.equal(existsSync(join(root,'.generated/public/old-module')),false);
});

test('LatestVersionUsesNumericOrderAndArchivesKeepIndependentHelp',t=>{
  const {root,write}=fixture(t);
  cpSync(join(root,'output/modules/Alpha/1.0'),join(root,'output/modules/Alpha/1.10'),{recursive:true});
  const base='output/modules/Alpha/1.10';
  const index=JSON.parse(readFileSync(join(root,base,'rewind-docs.json'),'utf8'));
  const help={name:'Get-Alpha',synopsis:'New help for version ten'};
  const bytes=Buffer.from(JSON.stringify(help));
  write(base+'/help/Get-Alpha.json',help);
  index.module.version='1.10';index.files[0].sha256=createHash('sha256').update(bytes).digest('hex');index.files[0].bytes=bytes.length;
  write(base+'/rewind-docs.json',index);
  cpSync(join(root,base),join(root,'output/modules/Alpha/1.9'),{recursive:true});
  write('output/modules/Alpha/1.9/rewind-docs.json',{...index,module:{...index.module,version:'1.9'}});
  for(const version of ['1.10-rc.2','1.10-rc.10']){
    cpSync(join(root,base),join(root,'output/modules/Alpha/'+version),{recursive:true});
    write('output/modules/Alpha/'+version+'/rewind-docs.json',{...index,module:{...index.module,version}});
  }
  const catalog=loadCatalog(root);
  assert.equal(catalog.modules[0].version,'1.10');
  assert.deepEqual(catalog.modules[0].versions.map(item=>item.version),['1.10','1.10-rc.10','1.10-rc.2','1.9','1.0']);
  assert.equal(catalog.modules[0].path,'/Alpha');
  assert.equal(catalog.snapshots.find(item=>item.version==='1.0'&&item.slug==='Alpha').commands[0].help.synopsis,'Alpha');
  assert.equal(catalog.modules[0].commands[0].help.synopsis,'New help for version ten');
  stageAssets(root,catalog);
  assert.equal(JSON.parse(readFileSync(join(root,'.generated/public/documentation/Alpha/versions/1.0/help/Get-Alpha.json'),'utf8')).synopsis,'Alpha');
  assert.equal(JSON.parse(readFileSync(join(root,'.generated/public/documentation/Alpha/help/Get-Alpha.json'),'utf8')).synopsis,'New help for version ten');
});

test('RejectMislabeledVersionsAndTamperedArchives',t=>{
  const {root,write}=fixture(t);
  cpSync(join(root,'output/modules/Alpha/1.0'),join(root,'output/modules/Alpha/1.1'),{recursive:true});
  assert.throws(()=>loadCatalog(root),/version differs/);
  const index=JSON.parse(readFileSync(join(root,'output/modules/Alpha/1.1/rewind-docs.json'),'utf8'));
  index.module.version='1.1';write('output/modules/Alpha/1.1/rewind-docs.json',index);
  write('output/modules/Alpha/1.0/help/Get-Alpha.json','tampered');
  assert.throws(()=>loadCatalog(root),/integrity/);
});


test('Version 3 derives media, source and player from the indexed recording',t=>{
  const {root,write}=fixture(t);
  const base='output/modules/OtherTools/1.0';
  const file='recordings/demo.cast.zst';
  const source=JSON.stringify({steps:[{command:'Get-OtherTools'}]});
  const digest=value=>createHash('sha256').update(value).digest('hex');
  const hash=digest(source);
  write(base+'/'+file,'example');
  const index={format:'rewind-docs',version:3,id:'OtherTools',module:{module:'OtherTools',version:'1.0'},
    files:[{path:file,role:'media',sha256:digest('example')}],sources:{[hash]:source},
    commands:[{name:'Get-OtherTools',help:{synopsis:'Example'},examples:['sample'],primary:'sample'}],
    recordings:[{id:'sample',playbook:'demo.json',inputs:{'demo.json':hash},commands:['unrelated'],sourceState:'legacy-current',
      metadata:{cast:'demo.cast.zst',bundle:'unknown.zst',player:'addon',sha256:'ignored',sourceCode:'Unrelated extension',
        moduleVersion:'9.0',exitCode:1,outputFiles:[],vendor:{display:'wide'}}}]};
  write(base+'/rewind-docs.json',index);
  const recording=loadCatalog(root).modules[1].commands[0].primary;
  assert.equal(recording.source,'Get-OtherTools');
  assert.equal(recording.meta.player,'official');
  assert.equal(recording.meta.bundle,undefined);
  assert.equal(recording.meta.sha256,digest('example'));
  assert.equal(recording.meta.kind,'cmdlet');
  assert.equal(recording.meta.dataSource,'unspecified');
  assert.deepEqual(recording.meta.presentationFeatures,[]);
  assert.equal(recording.meta.captureCast,'sample.cast');
  assert.deepEqual(recording.commands,['Get-OtherTools']);
  assert.equal(recording.sourceState,'captured');
  assert.equal(recording.meta.moduleVersion,'1.0');
  assert.equal(recording.meta.exitCode,0);
  assert.deepEqual(recording.meta.outputFiles,[{path:'demo.cast.zst',sha256:digest('example')}]);
  assert.deepEqual(recording.meta.vendor,{display:'wide'});
  assert.equal(recording.detailsMetadataPath,'recordings/demo.cast.zst.details.json');
  index.commands.push({name:'Get-Also',help:{synopsis:'Another command'},examples:['sample'],primary:'sample'});
  write(base+'/rewind-docs.json',index);
  const updated=loadCatalog(root);
  assert.deepEqual(updated.modules[1].commands[0].primary.commands,['Get-OtherTools','Get-Also']);
  stageAssets(root,updated);
  const publicRoot=join(root,'.generated/public/documentation/OtherTools');
  const read=path=>JSON.parse(readFileSync(join(publicRoot,path),'utf8'));
  const details=read(recording.detailsMetadataPath);
  assert.deepEqual(details.commands,['Get-OtherTools','Get-Also']);
  assert.deepEqual(details.media,{cast:'demo.cast.zst',sha256:digest('example'),player:'official'});
  assert.deepEqual(details.inputs,{'demo.json':hash});
  assert.equal(details.sources,undefined);
  assert.equal(details.recordings,undefined);
  assert.deepEqual(read(recording.metadataPath),{cast:'demo.cast.zst',sha256:digest('example')});
  assert.equal(recording.playbackManifest,readFileSync(join(publicRoot,recording.metadataPath),'utf8'));
  assert.deepEqual(read('rewind-docs.json'),index);
  assert.deepEqual(read('versions/1.0/'+recording.detailsMetadataPath),details);
});

test('V3 source selection and canonical paths match Rewind',t=>{
  const {root,write}=fixture(t);
  const base='output/modules/OtherTools/1.0';
  const book=JSON.stringify({module:'OtherTools',steps:[{scriptPath:'../scripts/demo.ps1'}]});
  const script='Get-OtherTools -Name Example';
  const digest=value=>createHash('sha256').update(value).digest('hex');
  const media='recordings/demo.cast.zst';
  write(base+'/'+media,'example');
  const index={format:'rewind-docs',version:3,id:'OtherTools',module:{module:'OtherTools',version:'1.0'},
    files:[{path:media,role:'media',bytes:7,sha256:digest('example')}],
    sources:{[digest(book)]:book,[digest(script)]:script},
    commands:[{name:'Get-OtherTools',help:{},examples:['sample'],primary:'sample'}],
    recordings:[{id:'sample',playbook:'books/demo.json',inputs:{'books/demo.json':digest(book),'scripts/demo.ps1':digest(script)},
      metadata:{cast:'demo.cast.zst',captureSha256:digest('raw'),fingerprint:digest('capture')}}]};
  write(base+'/rewind-docs.json',index);
  const source=()=>loadCatalog(root).modules[1].commands[0].primary.source;
  assert.equal(source(),script);
  const recording=index.recordings[0];
  const setBook=value=>{
    const json=JSON.stringify(value);
    index.sources[digest(json)]=json;
    recording.inputs[recording.playbook]=digest(json);
    write(base+'/rewind-docs.json',index);
  };
  setBook({module:'OtherTools',steps:[{command:'First'},{scriptPath:'..\\scripts\\demo.ps1'},{command:['Last','Line']}]});
  assert.equal(source(),'First\n\n'+script+'\n\nLast\nLine');
  setBook({scriptPath:'../scripts/demo.ps1',steps:[{action:'SendText',command:'Vendor extension'}]});
  assert.equal(source(),script);
  setBook({scriptPath:'../scripts/DEMO.ps1'});
  assert.equal(source(),script);
  setBook({ScriptPath:'../scripts/demo.ps1',steps:[{command:'Fallback'}]});
  assert.equal(source(),script);
  setBook({Module:'OtherTools',Steps:[{Command:'First'},{ScriptPath:'../scripts/demo.ps1'},{COMMAND:['Last','Line']}]});
  assert.equal(source(),'First\n\n'+script+'\n\nLast\nLine');
  setBook({ScriptPath:'../scripts/missing.ps1',scriptPath:'../scripts/demo.ps1'});
  assert.equal(source(),script);
  for(const path of ['books/../other.ps1','scripts/DEMO.ps1','scripts/demo.ps1/child','scripts\\other.ps1',
    'D:seed.txt','seed.txt.','seed.txt ','device/NUL.txt','COM1/data.txt','LPT².log']){
    recording.inputs[path]=digest(script);
    write(base+'/rewind-docs.json',index);
    assert.throws(source,/package path/i);
    delete recording.inputs[path];
  }
  recording.metadata.captureCast='NUL.cast';
  write(base+'/rewind-docs.json',index);
  assert.throws(source,/package path/i);
  delete recording.metadata.captureCast;
  recording.id='CON';
  write(base+'/rewind-docs.json',index);
  assert.throws(source,/package path/i);
  recording.id='sample';
  index.files[0].path='recordings/./demo.cast.zst';
  write(base+'/rewind-docs.json',index);
  assert.throws(source,/package path/i);
});
