import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {site,root} from '../src/lib/catalog.mjs';
const json=path=>JSON.parse(readFileSync(path,'utf8'));

test('CuratedShowcasesKeepEveryCommandAndItsExplainedPlaybook',()=>{
  for(const module of site.modules){
    // A curated showcase is examples/<identity>/rewind.docs.json; its primary map names every exported command.
    const folder=resolve(root,'input',module.documentationId??module.slug,'examples'),suite=json(resolve(folder,'rewind.docs.json'));
    const names=Object.keys(suite.primary);
    assert.deepEqual(names.sort(),module.commands.map(item=>item.help.name).sort());
    for(const name of names){
      const book=json(resolve(folder,name+'.json'));
      for(const path of book.inputPaths??[])assert.ok(typeof path==='string'&&path.trim().length,'Declare specific nonempty fixture paths for '+name);
      const info=json(resolve(folder,name+'.example.json'));
      assert.equal(info.command,name);
      assert.ok(info.useCase.length>25&&info.whatToNotice.length>40,'Explain the use case and expected behavior for '+name);
      const primary=suite.examples.find(example=>example.cast===suite.primary[name]);
      assert.ok(primary&&primary.playbook===name+'.json','Primary example must use the dedicated playbook for '+name);
      assert.ok(book.module||book.scriptPath);
      if(book.module)assert.deepEqual(book.commands,[name]);
    }
  }
});

test('GitAndGitHubExamplesUsePowerShellReadOnly',()=>{
  const folder=resolve(root,'input/Fullscreen/examples');
  const provenance=json(resolve(folder,'PowerShell.repository.json'));
  assert.equal(provenance.repository,'https://github.com/PowerShell/PowerShell');
  assert.match(provenance.commit,/^[a-f0-9]{40}$/);
  const suite=json(resolve(folder,'rewind.docs.json'));
  for(const entry of suite.examples.filter(item=>item.commands.includes('Show-GitHubManager'))){
    const book=json(resolve(folder,entry.playbook));
    const code=book.steps.map(step=>step.command??'').join('\n');
    assert.match(code,/-Repository PowerShell\/PowerShell/);
    assert.match(code,/-ReadOnly/);
  }
  for(const entry of suite.examples.filter(item=>item.commands.includes('Show-GitManager'))){
    const book=json(resolve(folder,entry.playbook));
    assert.match(book.steps.map(step=>step.command??'').join('\n'),/-ReadOnly/);
    assert.ok(book.inputPaths.includes('PowerShell.repository.json'));
  }
});
