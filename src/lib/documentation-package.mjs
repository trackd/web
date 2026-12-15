import {readFileSync} from 'node:fs';
import {resolve,relative,isAbsolute} from 'node:path';
import {createHash} from 'node:crypto';

export function readDocumentationPackage(root) {
  function disk(path) {
    const target=resolve(root,path),part=relative(root,target);
    if(isAbsolute(part)||part==='..'||part.startsWith('../')||part.startsWith('..\\'))throw Error('Package resource escapes its root');
    return readFileSync(target);
  }
  const index=JSON.parse(disk('rewind-docs.json').toString('utf8').replace(/^\uFEFF/,''));
  const texts=new Map();
  const bytes=path=>texts.has(path)?Buffer.from(texts.get(path),'utf8'):disk(path);
  if(index.version!==3)return {index,bytes,texts};
  const sources=index.sources;
  function source(hash) {
    if(!/^[a-f0-9]{64}$/.test(hash)||!Object.hasOwn(sources,hash))throw Error('Invalid captured source reference');
    const value=sources[hash];
    const content=typeof value==='string'?Buffer.from(value,'utf8'):disk(value.file);
    if(createHash('sha256').update(content).digest('hex')!==hash)throw Error('Captured source integrity failed');
    return content;
  }
  // Validate each canonical source once, not once per reference.
  const sourceBytes=new Map(Object.keys(sources).map(hash=>[hash,source(hash)]));
  function virtual(path,content,role) {
    texts.set(path,content.toString('utf8'));
    index.files.push({path,role,bytes:content.length,sha256:createHash('sha256').update(content).digest('hex')});
  }
  const media=new Map(index.files.map(file=>[file.path,file]));
  index.module.commands=index.commands.map(command=>command.name);
  virtual('help/source.json',Buffer.from(JSON.stringify(index.module)), 'help');
  for(const command of index.commands) {
    const path='help/'+command.name+'.json';
    virtual(path,Buffer.from(JSON.stringify({...command.help,name:command.name})), 'help');
    command.help=path;
  }
  for(const recording of index.recordings) {
    recording.sourceRoot='examples/'+recording.id;
    recording.commands=index.commands.filter(command=>command.examples.includes(recording.id)).map(command=>command.name);
    recording.sharedInputs=[];
    for(const [path,hash] of Object.entries(recording.inputs)) {
      if(!sourceBytes.has(hash))throw Error('Missing captured source');
      const target=recording.sourceRoot+'/'+path;
      if(typeof sources[hash]==='string'&&path===recording.playbook)virtual(target,sourceBytes.get(hash),'source');
      else {
        const resource=typeof sources[hash]==='string'?'examples/_shared/'+hash:sources[hash].file;
        if(typeof sources[hash]==='string'&&!texts.has(resource))virtual(resource,sourceBytes.get(hash),'source');
        if(resource!==target)recording.sharedInputs.push({path,resource});
      }
    }
    const meta=recording.metadata;
    meta.captureCast??=recording.id+'.cast';
    meta.imageCount??=0;
    meta.kind??='cmdlet';
    meta.sha256=media.get('recordings/'+meta.cast)?.sha256;
    if(!meta.sha256)throw Error('Recording media is not indexed');
    meta.player=meta.cast.endsWith('.rewind.zst')?'addon':'official';
    if(meta.player==='addon')meta.bundle=meta.cast;
    meta.outputFiles=[{path:meta.cast,sha256:meta.sha256}];
    meta.exitCode=0;
    meta.moduleVersion=index.module.version;
    meta.inputFingerprint={sha256:meta.fingerprint,files:Object.entries(recording.inputs).map(([path,hash])=>({role:'example',path,sha256:hash,bytes:sourceBytes.get(hash).length}))};
    if(recording.code)meta.sourceCode=sourceBytes.get(recording.code)?.toString('utf8');
    meta.sourceHooks=(recording.hooks??[]).map(hook=>({name:hook.name,source:sourceBytes.get(hook.source)?.toString('utf8')}));
  }
  index.version=2;
  delete index.sources;
  return {index,bytes,texts};
}
