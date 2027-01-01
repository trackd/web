import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,readdirSync} from 'node:fs';
import {resolve} from 'node:path';
import {site,root} from '../src/lib/catalog.mjs';
const json=path=>JSON.parse(readFileSync(path,'utf8'));

function checkPrimary(folder,name){
  const book=json(resolve(folder,name+'.json'));
  const code=book.steps.map(step=>[].concat(step.command??[]).join('\n')).join('\n');
  assert.doesNotMatch(code,/\b(?:Select-Object|ConvertTo-Json|Format-Table|Format-List)\b/,name+' must retain native output');
  assert.doesNotMatch(code,/-Minimal\b/i,name+' must retain full navigation');
}

test('Diagramma recordings demonstrate the documented cmdlet without the standalone CLI',()=>{
  const input=resolve(root,'input/Diagramma');
  const registration=json(resolve(input,'module.json'));
  assert.equal(registration.firstVersion,'0.1.0');
  assert.equal(new Set(registration.showcaseCommands).size,12);
  const folder=resolve(input,'examples');
  for(const name of registration.showcaseCommands)checkPrimary(folder,name);
  for(const file of readdirSync(folder).filter(name=>name.endsWith('.json'))){
    const book=json(resolve(folder,file));
    const cmdlet=file.split('.')[0];
    const code=book.steps.flatMap(step=>step.command).join('\n');
    assert.ok(registration.showcaseCommands.includes(cmdlet),file);
    assert.match(code,new RegExp('\\b'+cmdlet+'\\b','i'),file);
    assert.doesNotMatch(code,/\bdiagramma(?:\.exe)?\s+|\bDiagramma\.Cli\b/i,file);
  }
});

test('CuratedRecordingsKeepNativeOutputAndFullNavigation',()=>{
  for(const module of site.modules){
    const folder=resolve(root,'input',module.documentationId??module.slug,'examples');
    const books=readdirSync(folder).filter(name=>name.endsWith('.json')).map(name=>({name,book:json(resolve(folder,name))})).filter(entry=>entry.book.documentation);
    const names=module.commands.map(command=>command.help.name);
    for(const command of module.commands)assert.ok(books.some(({name,book})=>(book.documentation.id??name.slice(0,-5))===command.primary?.id),'Publish one primary per command');
    for(const name of names)checkPrimary(folder,name);
  }
  const monitor=json(resolve(root,'input/fullscreen/examples/Show-SystemMonitor.json'));
  const tabs=monitor.steps[0].interactions.filter(action=>action.action==='SendText').map(action=>action.text);
  for(const tab of ['1','2','3','4','5','6','7'])assert.ok(tabs.includes(tab),`The monitor tour must include tab ${tab}`);
  assert.equal(monitor.steps[0].command,'Show-SystemMonitor -View Dashboard');
  assert.ok(monitor.steps[0].interactions.some(action=>action.action==='Marker'&&action.text===monitor.documentation.preview.marker));
  assert.ok(monitor.steps[0].interactions.filter(action=>action.action==='Delay').reduce((total,action)=>total+action.milliseconds,0)>=40000);
  assert.notEqual(monitor.documentation.kind,'seeded-ui-replay');
});

test('HomepageMonitorIsShortAndSeparateFromTheFullDocsTour',()=>{
  const module=site.modules.find(module=>module.slug==='fullscreen');
  const command=module.commands.find(command=>command.help.name==='Show-SystemMonitor');
  const preview=command.additional.find(recording=>recording.id===module.homepageRecording);
  assert.ok(preview,'The homepage uses its own recording');
  assert.equal(command.primary.id,'Show-SystemMonitor.showcase');
  assert.ok(preview.meta.duration<=20);
  assert.ok(readFileSync(resolve(module.packageRoot,'recordings',preview.meta.cast)).length<200000);
  const book=json(resolve(root,'input/fullscreen/examples/Show-SystemMonitor.homepage.json'));
  const tabs=book.steps[0].interactions.filter(action=>action.action==='SendText').map(action=>action.text);
  assert.deepEqual(tabs,['1','3','5','q']);
});

test('PublishedHelpRetainsParameterTypesAndFeaturedCommandsExist',()=>{
  const sourcePreview=process.env.DOCS_SOURCE_PREVIEW==='true';
  for(const module of site.modules){
    for(const name of module.showcaseCommands??[]){
      if(module.commands.some(command=>command.help.name===name))continue;
      const path=`input/${module.documentationId??module.slug}/examples/${name}.json`;
      assert.ok(sourcePreview,`${module.slug}/${name} needs published help`);
      const book=json(resolve(root,path));
      assert.ok(book.documentation&&book.documentation.primary!==false&&book.steps?.length);
    }
    for(const command of module.commands)for(const parameter of command.help.parameters)assert.ok(parameter.type?.trim(),`${module.slug}/${command.help.name}/${parameter.name}`);
  }
});
