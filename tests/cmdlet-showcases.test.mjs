import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {site,root} from '../src/lib/catalog.mjs';
const json=path=>JSON.parse(readFileSync(path,'utf8'));

test('CuratedShowcasesKeepEveryCommandAndItsExplainedPlaybook',()=>{
  for(const module of site.modules){
    const folder=resolve(root,'input',module.documentationId??module.slug,'examples');
    const names=module.commands.map(item=>item.help.name);
    for(const name of names){
      const book=json(resolve(folder,name+'.json'));
      for(const path of book.inputPaths??[])assert.ok(typeof path==='string'&&path.trim().length,'Declare specific nonempty fixture paths for '+name);
      const info=book.documentation;
      assert.ok(info.useCase.length>25&&info.whatToNotice.length>40,'Explain the use case and expected behavior for '+name);
      const primary=module.commands.find(command=>command.help.name===name).primary;
      assert.ok(primary&&primary.playbook===name+'.json','Primary example must use the dedicated playbook for '+name);
      assert.ok(book.steps?.some(step=>Object.hasOwn(step,'command'))||book.scriptPath);
      if(book.commands)assert.deepEqual(book.commands,[name]);
    }
  }
});

test('GitAndGitHubExamplesUsePowerShellReadOnly',()=>{
  const folder=resolve(root,'input/fullscreen/examples');
  const provenance=json(resolve(folder,'PowerShell.repository.json'));
  assert.equal(provenance.repository,'https://github.com/PowerShell/PowerShell');
  assert.match(provenance.commit,/^[a-f0-9]{40}$/);
  const module=site.modules.find(module=>module.slug==='fullscreen');
  const examples=name=>{const command=module.commands.find(command=>command.help.name===name);return [command.primary,...command.additional];};
  for(const entry of examples('Show-GitHubManager')){
    const book=json(resolve(folder,entry.playbook));
    const code=book.steps.map(step=>step.command??'').join('\n');
    assert.match(code,/-Repository PowerShell\/PowerShell/);
    assert.match(code,/-ReadOnly/);
  }
  for(const entry of examples('Show-GitManager')){
    const book=json(resolve(folder,entry.playbook));
    assert.match(book.steps.map(step=>step.command??'').join('\n'),/-ReadOnly/);
    assert.ok(book.inputPaths.includes('PowerShell.repository.json'));
  }
});
