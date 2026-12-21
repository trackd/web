import test from 'node:test';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync,readdirSync} from 'node:fs';
import {resolve} from 'node:path';
import {site,root} from '../src/lib/catalog.mjs';
const json=path=>JSON.parse(readFileSync(path,'utf8'));

test('CuratedRecordingsKeepNativeOutputAndFullNavigation',()=>{
  for(const module of site.modules){
    const folder=resolve(root,'input',module.documentationId??module.slug,'examples');
    const books=readdirSync(folder).filter(name=>name.endsWith('.json')).map(name=>({name,book:json(resolve(folder,name))})).filter(entry=>entry.book.documentation);
    const names=module.commands.map(command=>command.help.name);
    for(const command of module.commands)assert.ok(books.some(({name,book})=>(book.documentation.id??name.slice(0,-5))===command.primary?.id),'Publish one primary per command');
    for(const name of names){
      const book=json(resolve(folder,name+'.json'));
      const code=book.steps.map(step=>[].concat(step.command??[]).join('\n')).join('\n');
      assert.doesNotMatch(code,/\b(?:Select-Object|ConvertTo-Json|Format-Table|Format-List)\b/,name+' must retain native output');
      assert.doesNotMatch(code,/-Minimal\b/i,name+' must retain full navigation');
    }
  }
  const monitor=json(resolve(root,'input/fullscreen/examples/Show-SystemMonitor.json'));
  const tabs=monitor.steps[0].interactions.filter(action=>action.action==='SendText').map(action=>action.text);
  for(const tab of ['1','2','3','4','5','6','7'])assert.ok(tabs.includes(tab),`The monitor tour must include tab ${tab}`);
  assert.match(monitor.steps[0].command,/-View Dashboard/);
  assert.match(monitor.steps[0].command,/-ChartRenderer Sixel/);
  assert.match(monitor.steps[0].command,/-SampleInterval 1000/);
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
  const added=process.env.RECORDING_BASE_COMMIT
    ? new Set(execFileSync('git',['diff','--name-only','--diff-filter=A',process.env.RECORDING_BASE_COMMIT,'HEAD','--','input/'],{cwd:root,encoding:'utf8'}).trim().split(/\r?\n/))
    : new Set();
  for(const module of site.modules){
    for(const name of module.showcaseCommands??[]){
      if(module.commands.some(command=>command.help.name===name))continue;
      const path=`input/${module.documentationId??module.slug}/examples/${name}.json`;
      assert.ok(added.has(path),`${module.slug}/${name} needs published help or a new primary playbook`);
      const book=json(resolve(root,path));
      assert.ok(book.documentation&&book.documentation.primary!==false&&book.steps?.length);
    }
    for(const command of module.commands)for(const parameter of command.help.parameters)assert.ok(parameter.type?.trim(),`${module.slug}/${command.help.name}/${parameter.name}`);
  }
});
