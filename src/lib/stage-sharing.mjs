import {existsSync,mkdirSync,readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {join} from 'node:path';
import sharp from 'sharp';
import {primaryRecordings,recordingPath,sharingUrls} from './sharing.mjs';
import {stageRecordingPreviews} from './recording-previews.mjs';
import {stagePreviewExperiment} from './stage-preview-experiment.mjs';
function escapeXml(text){return String(text).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');}
export function embedPayload(site,module,recording,animated=false) {
  const urls=sharingUrls(site,module,recording);
  return {version:'1.0',type:'rich',provider_name:site.title,provider_url:new URL('/',urls.page).href,title:`${module.name}: ${recording.title??recording.id}`,width:960,height:600,thumbnail_url:animated ? urls.gif : urls.poster,thumbnail_width:1200,thumbnail_height:630,html:`<iframe src="${urls.embed}" title="${escapeXml(module.name)} terminal recording" width="960" height="600" loading="lazy" allowfullscreen></iframe>`};
}
export async function stageSharing(directory,catalog) {
  const publicRoot=join(directory,'.generated/public');
  mkdirSync(publicRoot,{recursive:true});
  await stagePreviewExperiment(publicRoot);
  await stageRecordingPreviews(directory,catalog);
  const logo=join(directory,'content/brand/logo.png');
  await sharp(logo).resize(320,320).webp({quality:90}).toFile(join(publicRoot,'mascot.webp'));
  const iconImages=await Promise.all([16,32].map(size=>sharp(logo).resize(size,size).png().toBuffer()));
  const iconHeader=Buffer.alloc(6+16*iconImages.length);
  iconHeader.writeUInt16LE(1,2);iconHeader.writeUInt16LE(iconImages.length,4);
  let iconOffset=iconHeader.length;
  for(let index=0;index<iconImages.length;index++){
    const offset=6+index*16,size=[16,32][index];
    iconHeader[offset]=size;iconHeader[offset+1]=size;
    iconHeader.writeUInt16LE(1,offset+4);iconHeader.writeUInt16LE(32,offset+6);
    iconHeader.writeUInt32LE(iconImages[index].length,offset+8);iconHeader.writeUInt32LE(iconOffset,offset+12);
    iconOffset+=iconImages[index].length;
    writeFileSync(join(publicRoot,`favicon-${size}.png`),iconImages[index]);
  }
  writeFileSync(join(publicRoot,'favicon.ico'),Buffer.concat([iconHeader,...iconImages]));
  await sharp(logo).resize(180,180).png().toFile(join(publicRoot,'apple-touch-icon.png'));
  const stills=new Map();
  for(const module of [...catalog.modules,...catalog.snapshots])for(const recording of primaryRecordings(module)){
    const target=join(directory,'.generated/public',recordingPath(module,recording).slice(1));
    mkdirSync(target,{recursive:true});
    const animated=existsSync(join(target,'preview.gif'));
    writeFileSync(join(target,'oembed.json'),JSON.stringify(embedPayload(catalog,module,recording,animated)));
    const poster=join(target,'poster.png');
    if(existsSync(poster)){
      // The current and versioned pages often share the same first frame.
      const source=readFileSync(poster);
      const key=createHash('sha256').update(source).digest('hex');
      if(!stills.has(key))stills.set(key,await sharp(source).resize({width:960}).webp({quality:85,effort:3}).toBuffer());
      writeFileSync(join(target,'player.webp'),stills.get(key));
      continue;
    }
    const title=recording.title??recording.id;
    const lines=title.match(/.{1,40}(?:\s|$)|.{1,40}/g)?.slice(0,3)??[title];
    const svg=`<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="630"><rect width="1200" height="630" fill="#0c1118"/><rect x="40" y="40" width="1120" height="550" rx="20" fill="#131e29" stroke="#2b3c4e"/><text x="85" y="110" font-family="sans-serif" font-size="24" fill="#70e1c4">${escapeXml(module.name)} · v${escapeXml(module.version)}</text><text x="85" y="215" font-family="sans-serif" font-size="42" font-weight="bold" fill="#e7edf5">${lines.map((line,i)=>`<tspan x="85" dy="${i?58:0}">${escapeXml(line.trim())}</tspan>`).join('')}</text><circle cx="120" cy="470" r="37" fill="#70e1c4"/><path d="M111 451l27 19-27 19z" fill="#08241f"/><text x="185" y="481" font-family="sans-serif" font-size="28" fill="#e7edf5">Terminal recording</text><text x="85" y="555" font-family="sans-serif" font-size="20" fill="#a8b8cb">${escapeXml(catalog.title)} · Open to watch the example</text></svg>`;
    await sharp(Buffer.from(svg)).png().toFile(join(target,'poster.png'));
  }
}
