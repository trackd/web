import {createHash} from 'node:crypto';
import {mkdirSync,mkdtempSync,readFileSync,renameSync,rmSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import sharp from 'sharp';

const digest=value=>createHash('sha256').update(value).digest('hex');
export const fileHash=path=>digest(readFileSync(path));

export function previewFingerprint(directory,fonts=[],emoji) {
  const lock=JSON.parse(readFileSync(join(directory,'input/runtime.lock.json'),'utf8'));
  const recorder=lock.previewRecorder??lock.recorder;
  const archive=fileHash(join(directory,recorder.path));
  if(archive!==recorder.sha256.toLowerCase())throw Error('Recorder integrity failed.');
  const exporter=fileHash(join(directory,'tools/Export-RecordingPreviews.ps1'));
  const renderer=fileHash(new URL('./recording-previews.mjs',import.meta.url));
  return digest(JSON.stringify([archive,exporter,renderer,[fonts].flat().map(fileHash),emoji&&fileHash(emoji),sharp.versions,process.platform,process.arch]));
}

export function previewKey(fingerprint,sha256,preview) {
  return digest(JSON.stringify([fingerprint,sha256,preview]));
}

function files({animated,complete,webp}) {
  return ['poster.png',...(animated?[webp?'preview.webp':'preview.gif']:[]),...(complete?['playback.gif']:[]),...(webp?['playback.webp']:[])];
}

export function cachedPreview(cache,key) {
  const directory=join(cache,key);
  try {
    const manifest=JSON.parse(readFileSync(join(directory,'manifest.json'),'utf8'));
    if(manifest.key!==key||typeof manifest.animated!=='boolean'||typeof manifest.complete!=='boolean'||typeof manifest.webp!=='boolean'||manifest.webp&&!manifest.complete)return;
    for(const name of files(manifest)) {
      if(fileHash(join(directory,name))!==manifest.hashes[name])return;
    }
    return {directory,animated:manifest.animated,complete:manifest.complete,webp:manifest.webp};
  } catch {
    // A missing, interrupted or damaged entry is a cache miss.
    return;
  }
}

export function savePreview(cache,key,preview) {
  mkdirSync(cache,{recursive:true});
  const temporary=mkdtempSync(join(cache,'.writing-'));
  try {
    const hashes={};
    for(const name of files(preview)) {
      const contents=readFileSync(join(preview.directory,name));
      hashes[name]=digest(contents);
      writeFileSync(join(temporary,name),contents);
    }
    const {animated,complete,webp=false}=preview;
    writeFileSync(join(temporary,'manifest.json'),JSON.stringify({key,animated,complete,webp,hashes}));
    const target=join(cache,key);
    if(cachedPreview(cache,key))return;
    rmSync(target,{recursive:true,force:true});
    renameSync(temporary,target);
  } finally {
    rmSync(temporary,{recursive:true,force:true});
  }
}
