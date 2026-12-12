import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,readdirSync} from 'node:fs';
import {join} from 'node:path';
import {createHash} from 'node:crypto';
import {zstdDecompressSync} from 'node:zlib';
import {site} from '../src/lib/catalog.mjs';

test('every published example has one compressed recording with unchanged cast bytes and timing',()=>{
  for(const module of site.modules) {
    const index=module.packageIndex;
    assert.equal(index.version,2);
    const files=readdirSync(join(module.packageRoot,'recordings')).sort();
    assert.deepEqual(files,index.recordings.map(entry=>entry.metadata.cast).sort());
    for(const entry of index.recordings) {
      const meta=entry.metadata;
      assert.match(meta.cast,meta.player==='addon'?/\.rewind\.zst$/:/\.cast\.zst$/);
      assert.equal(meta.presentation?.sourceCast,undefined);
      const decoded=zstdDecompressSync(readFileSync(join(module.packageRoot,'recordings',meta.cast)),{maxOutputLength:128*1024*1024});
      let cast=decoded;
      if(meta.player==='addon') {
        assert.equal(decoded.subarray(0,8).toString(),'REWIND1\n');
        const length=Number(decoded.readBigInt64LE(8));
        assert.ok(length>0&&length<=decoded.length-16);
        cast=decoded.subarray(16,16+length);
      }
      assert.equal(createHash('sha256').update(cast).digest('hex'),meta.captureSha256);
      const [header,...events]=cast.toString('utf8').trimEnd().split('\n').map(line=>JSON.parse(line));
      assert.ok([2,3].includes(header.version));
      let elapsed=0;
      for(const event of events) {
        assert.ok(event[0]>=0);
        elapsed=header.version===3?elapsed+event[0]:event[0];
      }
      assert.ok(Math.abs(elapsed-meta.duration)<0.00001,meta.cast+' duration changed');
    }
  }
});
