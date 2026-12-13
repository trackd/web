import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {site,root} from '../src/lib/catalog.mjs';
const json=path=>JSON.parse(readFileSync(path,'utf8'));

test('CuratedRecordingsKeepNativeOutputAndFullNavigation',()=>{
  for(const module of site.modules){
    const folder=resolve(root,'input',module.documentationId??module.slug,'examples'),catalog=json(resolve(folder,'rewind.docs.json'));
    const names=Object.keys(catalog.primary);
    assert.equal(catalog.examples.length,names.length,'Publish one primary per command');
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
  assert.ok(!json(resolve(root,'input/fullscreen/examples/rewind.docs.json')).examples.some(example=>example.kind==='seeded-ui-replay'&&example.commands.includes('Show-SystemMonitor')));
});

test('PublishedHelpRetainsParameterTypesAndFeaturedCommandsExist',()=>{
  for(const module of site.modules){
    for(const name of module.showcaseCommands??[])assert.ok(module.commands.some(command=>command.help.name===name));
    for(const command of module.commands)for(const parameter of command.help.parameters)assert.ok(parameter.type?.trim(),`${module.slug}/${command.help.name}/${parameter.name}`);
  }
});
