import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,readdirSync} from 'node:fs';
import {join} from 'node:path';
import {createHash} from 'node:crypto';
import {zstdDecompressSync} from 'node:zlib';
import {site} from '../src/lib/catalog.mjs';
import {recordingGrid} from '../src/lib/recording-grid.mjs';

test('normalized module output has one JSON owner and no public debug inventories',()=>{
  for(const module of site.modules) {
    const index=JSON.parse(readFileSync(join(module.packageRoot,'rewind-docs.json'),'utf8'));
    assert.equal(index.version,3);
    assert.deepEqual(readdirSync(module.packageRoot,{recursive:true}).filter(path=>path.endsWith('.json')),['rewind-docs.json']);
    for(const entry of index.recordings) {
      for(const field of ['inputFingerprint','sourceCode','sourceHooks','captureMetrics','moduleVersion','player','sha256','outputFiles'])assert.equal(entry.metadata[field],undefined,field+' was duplicated in published metadata');
      assert.equal(entry.commands,undefined,'Command associations have one owner');
      for(const reference of Object.values(entry.inputs))assert.ok(Object.hasOwn(index.sources,reference));
    }
  }
});

test('captured dependencies share one resource per logical path and exact version',()=>{
  for(const module of site.modules) {
    const resources=new Map(module.packageIndex.files.map(file=>[file.path,file]));
    const versions=new Map();
    for(const entry of module.packageIndex.recordings) {
      for(const [path,hash] of Object.entries(entry.inputs)) {
        const source=module.packageIndex.sources[hash];
        const actual=typeof source==='string'?createHash('sha256').update(source).digest('hex'):resources.get(source.file)?.sha256;
        assert.equal(actual,hash,path+' lost its captured bytes');
        if(typeof source==='string'||path===entry.playbook||path.endsWith('.example.json'))continue;
        const key=path+'\0'+hash;
        if(versions.has(key))assert.equal(source.file,versions.get(key),'Duplicated captured dependency: '+path);
        versions.set(key,source.file);
      }
    }
  }
});

test('every published example has one compressed recording with unchanged cast bytes and timing',async()=>{
  for(const module of site.modules) {
    const index=module.packageIndex;
    assert.equal(index.version,3);
    for(const command of module.commands) {
      for(const example of [command.primary,...command.additional].filter(Boolean)) {
        if(example.meta.player==='addon')assert.equal(example.meta.bundle,example.meta.cast);
      }
    }
    const files=readdirSync(join(module.packageRoot,'recordings')).sort();
    assert.deepEqual(files,index.recordings.map(entry=>entry.metadata.cast).sort());
    for(const entry of index.recordings) {
      const meta=entry.metadata;
      assert.match(meta.cast,/\.(cast|rewind)\.zst$/);
      assert.equal(meta.presentation?.sourceCast,undefined);
      const decoded=zstdDecompressSync(readFileSync(join(module.packageRoot,'recordings',meta.cast)),{maxOutputLength:128*1024*1024});
      let cast=decoded;
      if(meta.cast.endsWith('.rewind.zst')) {
        assert.equal(decoded.subarray(0,8).toString(),'REWIND1\n');
        const length=Number(decoded.readBigInt64LE(8));
        assert.ok(length>0&&length<=decoded.length-16);
        cast=decoded.subarray(16,16+length);
      }
      assert.equal(createHash('sha256').update(cast).digest('hex'),meta.captureSha256);
      const [header,...events]=cast.toString('utf8').trimEnd().split('\n').map(line=>JSON.parse(line));
      assert.ok([2,3].includes(header.version));
      assert.deepEqual(await recordingGrid(module,meta),{
        columns:header.term?.cols??header.width, rows:header.term?.rows??header.height
      });
      let elapsed=0;
      for(const event of events) {
        assert.ok(event[0]>=0);
        elapsed=header.version===3?elapsed+event[0]:event[0];
      }
      assert.ok(Math.abs(elapsed-meta.duration)<0.00001,meta.cast+' duration changed');
    }
  }
});
