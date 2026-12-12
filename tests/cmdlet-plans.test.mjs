import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {resolve,dirname} from 'node:path';
import {site,root} from '../src/lib/catalog.mjs';
const json=path=>JSON.parse(readFileSync(path,'utf8'));

test('EveryGalleryModuleHasItsOwnPlanAndEveryCommandHasAnExplainedPlaybook',()=>{
  const index=json(resolve(root,'recording-plan.json'));
  assert.equal(index.modulePlans.length,site.modules.length);
  for(const path of index.modulePlans){
    const file=resolve(root,path),plan=json(file);
    assert.equal(plan.modules.length,1);
    const entry=plan.modules[0],module=site.modules.find(module=>(module.documentationId??module.slug)===entry.slug);
    assert.ok(module);
    assert.deepEqual(entry.cmdlets.map(item=>item.name).sort(),module.commands.map(item=>item.help.name).sort());
    const suite=json(resolve(dirname(file),entry.manifestPath));
    for(const cmdlet of entry.cmdlets){
      assert.equal(cmdlet.playbookPath,cmdlet.name+'.json');
      const book=json(resolve(dirname(file),cmdlet.playbookPath));
      for(const path of book.inputPaths??[])assert.ok(typeof path==='string'&&path.trim().length,'Declare specific nonempty fixture paths for '+cmdlet.name);
      const info=json(resolve(dirname(file),cmdlet.informationPath));
      assert.equal(info.command,cmdlet.name);
      assert.ok(info.useCase.length>25&&info.whatToNotice.length>40,'Explain the use case and expected behavior for '+cmdlet.name);
      const primary=suite.examples.find(example=>example.cast===suite.primary[cmdlet.name]);
      assert.ok(primary&&primary.playbook===cmdlet.playbookPath,'Primary example must use the dedicated playbook for '+cmdlet.name);
      assert.ok(book.module||book.scriptPath);
      if(book.module)assert.deepEqual(book.commands,[cmdlet.name]);
    }
  }
});

test('GitAndGitHubExamplesUsePowerShellReadOnly',()=>{
  const folder=resolve(root,'examples/Fullscreen');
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
