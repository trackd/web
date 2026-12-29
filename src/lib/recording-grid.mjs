import {createReadStream} from 'node:fs';
import {join} from 'node:path';
import {createZstdDecompress} from 'node:zlib';

const grids=new Map();

// Read the first cast line only. A Rewind bundle has a 16-byte prefix
// before the cast. The rest can contain many megabytes of images.
async function readGrid(path,bundle) {
  const file=createReadStream(path);
  const stream=path.endsWith('.zst') ? createZstdDecompress() : file;
  if(stream!==file) {
    file.on('error',error=>stream.destroy(error));
    file.pipe(stream);
  }
  const offset=bundle?16:0;
  const chunks=[];
  let length=0;
  try {
    for await(const chunk of stream) {
      const end=chunk.indexOf(10,Math.max(0,offset-length));
      const part=end<0?chunk:chunk.subarray(0,end);
      length+=part.length;
      if(length>1024*1024)return;
      chunks.push(part);
      if(end<0)continue;
      const header=JSON.parse(Buffer.concat(chunks).toString('utf8',offset));
      const columns=header.term?.cols??header.width;
      const rows=header.term?.rows??header.height;
      if(Number.isInteger(columns)&&columns>0&&Number.isInteger(rows)&&rows>0)return {columns,rows};
      return;
    }
  } finally {
    file.destroy();
    stream.destroy();
  }
}

export function recordingGrid(module,metadata) {
  const path=join(module.packageRoot,'recordings',metadata.cast);
  if(!grids.has(path))grids.set(path,readGrid(path,Boolean(metadata.bundle)||/\.rewind(?:\.zst)?$/.test(metadata.cast)));
  return grids.get(path);
}
