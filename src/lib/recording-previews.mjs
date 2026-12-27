import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {copyFileSync,mkdirSync,mkdtempSync,readFileSync,rmSync} from 'node:fs';
import {dirname,join} from 'node:path';
import sharp from 'sharp';
import {primaryRecordings,recordingPath} from './sharing.mjs';

const width=1200, height=630;
const background='#0c1118';

export function previewFrames(delays,position) {
  let elapsed=0;
  const starts=delays.map(delay=>{
    const start=elapsed;
    elapsed+=delay;
    return start;
  });
  const frameAt=time=>Math.max(0,starts.findLastIndex(start=>start<=time));
  // Prefer the first settled screen. A recording without a long hold
  // uses its longest visible frame, with ties going to the first.
  let first=position==null?delays.findIndex((delay,i)=>i>0&&delay>=1500):frameAt(position*1000);
  if(first<0)first=delays.indexOf(Math.max(...delays));
  const frames=[first];
  // Compress long holds in the card only. The playback GIF retains the
  // recording clock, including pauses.
  let clipTime=0;
  let nextSample=500;
  for(let index=first+1;index<delays.length&&clipTime<6000;index++){
    clipTime+=Math.min(delays[index-1],1500);
    if(clipTime<nextSample||clipTime>=6000)continue;
    nextSample=clipTime+500;
    frames.push(index);
  }
  // A single result often occupies the final frame. Show the command
  // that led to it before the loop returns to the completed output.
  if(frames.length===1&&first>0)frames.push(first-1);
  return frames;
}

// Use a single viewport for the whole clip. Keep the terminal's own
// background, and leave room for the original glyphs at card size.
function viewport(frames,columns,rows) {
  let left=columns, right=0, top=rows, bottom=0;
  for(const pixels of frames){
    const base=(columns*rows-1)*3;
    for(let i=0;i<pixels.length;i+=3){
      if(pixels[i]===pixels[base]&&pixels[i+1]===pixels[base+1]&&pixels[i+2]===pixels[base+2])continue;
      const x=(i/3)%columns, y=Math.floor(i/3/columns);
      left=Math.min(left,x);right=Math.max(right,x+1);
      top=Math.min(top,y);bottom=Math.max(bottom,y+1);
    }
  }
  if(right<=left||bottom<=top)throw Error('Empty recording preview');
  const cropWidth=Math.min(columns,Math.max(right-left+32,Math.ceil(width/2.5)));
  const cropHeight=Math.min(rows,Math.max(bottom-top+32,Math.ceil(height/2.5)));
  return {left:Math.max(0,Math.min(columns-cropWidth,Math.floor((left+right-cropWidth)/2))),
    top:Math.max(0,Math.min(rows-cropHeight,Math.floor((top+bottom-cropHeight)/2))),
    width:cropWidth,height:cropHeight};
}

export async function makePreview(source,destination,position) {
  const bytes=readFileSync(source);
  const {delay,pages,width:columns,height:rows}=await sharp(bytes).metadata();
  if(!pages||delay?.length!==pages)throw Error('Missing GIF frame timing');
  const indices=previewFrames(delay,position);
  const samples=[];
  for(const page of indices){
    samples.push(await sharp(bytes,{page}).flatten({background}).removeAlpha().raw().toBuffer());
  }
  if(samples.length===2&&indices[1]<indices[0]){
    const prior=samples[1];
    if(!prior.some((channel,index)=>channel!==prior[index%3]))samples.pop();
  }
  const crop=viewport(samples,columns,rows);
  const frames=[];
  for(const pixels of samples){
    frames.push(await sharp(pixels,{raw:{width:columns,height:rows,channels:3}})
      .extract(crop).resize(width,height,{fit:'contain',background}).raw().toBuffer());
  }
  const gif=join(destination,'preview.gif');
  const animation=sharp(Buffer.concat(frames),{raw:{width,height:frames.length*height,channels:3,pageHeight:height}});
  await animation.gif({loop:0,delay:frames.map((_,i)=>i===0?1500:500),effort:3}).toFile(gif);
  // Decode the actual first frame so even palette reduction is identical.
  await sharp(readFileSync(gif),{page:0}).png().toFile(join(destination,'poster.png'));
  return (await sharp(gif).metadata()).pages>1;
}

export function previewPath(directory,module,recording) {
  return join(directory,'.generated/public',recordingPath(module,recording).slice(1));
}

export function playbackGif(module,recording) {
  return module.assetPath+'/recordings/'+recording.meta.cast+'.gif';
}

export async function stageRecordingPreviews(directory,catalog) {
  const publicRoot=join(directory,'.generated/public');
  const temporary=join(directory,'.local');
  mkdirSync(temporary,{recursive:true});
  const run=mkdtempSync(join(temporary,'recording-previews-'));
  const jobs=new Map();
  try {
    for(const module of [...catalog.modules,...catalog.snapshots]){
      for(const recording of primaryRecordings(module)){
        const preview=recording.information?.preview;
        const key=createHash('sha256').update(JSON.stringify([recording.meta.sha256,preview])).digest('hex');
        if(!jobs.has(key)){
          jobs.set(key,{key,preview,sha256:recording.meta.sha256,
            source:join(module.packageRoot,'recordings',recording.meta.cast),
            destination:join(run,key+'.gif'),targets:[]});
        }
        jobs.get(key).targets.push({module,recording});
      }
    }
    const plan=[...jobs.values()].map(({targets,...item})=>item);
    const processResult=spawnSync(process.platform==='win32'?'pwsh.exe':'pwsh',[
      '-NoProfile','-NonInteractive','-File',join(directory,'tools/Export-RecordingPreviews.ps1'),
      ...(catalog.terminal?.gifFontPath?['-GifFontPath',join(directory,catalog.terminal.gifFontPath)]:[])
    ],{input:JSON.stringify(plan),encoding:'utf8',maxBuffer:8*1024*1024});
    if(processResult.error)throw processResult.error;
    if(processResult.status!==0)throw Error('Preview export failed: '+processResult.stderr);
    const results=JSON.parse(processResult.stdout);
    for(const result of results){
      const job=jobs.get(result.key);
      const {module,recording}=job.targets[0];
      if(result.error){
        console.warn('Using static preview for '+recording.id+': '+result.error);
        continue;
      }
      const card=join(run,job.key);
      mkdirSync(card);
      let animated;
      try {
        animated=await makePreview(job.destination,card,result.position);
      } catch(error) {
        console.warn('Using static preview for '+recording.id+': '+error.message);
        continue;
      }
      const complete=!result.warnings.some(warning=>/budget exceeded|incomplete-frame|Unsupported\/malformed/.test(warning));
      if(!complete)console.warn('Keeping the original player for '+recording.id+' because GIF export reported incomplete frames.');
      for(const target of job.targets){
        const page=previewPath(directory,target.module,target.recording);
        mkdirSync(page,{recursive:true});
        copyFileSync(join(card,'poster.png'),join(page,'poster.png'));
        if(animated)copyFileSync(join(card,'preview.gif'),join(page,'preview.gif'));
        if(complete){
          const path=join(publicRoot,playbackGif(target.module,target.recording).slice(1));
          mkdirSync(dirname(path),{recursive:true});
          copyFileSync(job.destination,path);
        }
      }
    }
  } finally {
    rmSync(run,{recursive:true,force:true,maxRetries:4});
  }
}
