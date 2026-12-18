import {mkdirSync} from 'node:fs';
import {join} from 'node:path';
import sharp from 'sharp';

export async function stagePreviewExperiment(publicRoot) {
  const target=join(publicRoot,'preview-test');
  mkdirSync(target,{recursive:true});
  const width=800, height=420;
  const frames=await Promise.all(Array.from({length:16},async(_,index)=>{
    const cpu=Math.round(48+30*Math.sin(index*Math.PI/8));
    const memory=Math.round(62+8*Math.cos(index*Math.PI/8));
    const svg=`<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}">
      <rect width="800" height="420" fill="#0c1118"/>
      <rect x="26" y="26" width="748" height="368" rx="12" fill="#131e29" stroke="#344759"/>
      <g font-family="monospace" fill="#e7edf5" font-size="24">
        <text x="52" y="76" fill="#70e1c4">PowerShell · Fullscreen</text>
        <text x="52" y="123">PS &gt; Show-SystemMonitor</text>
        <text x="52" y="199">CPU</text><text x="655" y="199">${cpu}%</text>
        <text x="52" y="261">RAM</text><text x="655" y="261">${memory}%</text>
        <text x="52" y="347" fill="#a8b8cb">Animated preview test · ${String(index+1).padStart(2,'0')}/16</text>
      </g>
      <rect x="148" y="177" width="480" height="26" rx="4" fill="#293b4a"/>
      <rect x="148" y="177" width="${480*cpu/100}" height="26" rx="4" fill="#70e1c4"/>
      <rect x="148" y="239" width="480" height="26" rx="4" fill="#293b4a"/>
      <rect x="148" y="239" width="${480*memory/100}" height="26" rx="4" fill="#91b9f4"/>
    </svg>`;
    return sharp(Buffer.from(svg)).removeAlpha().raw().toBuffer();
  }));
  const animation=sharp(Buffer.concat(frames),{raw:{width,height:height*frames.length,channels:3,pageHeight:height}});
  const delay=Array(frames.length).fill(250);
  await Promise.all([
    animation.clone().gif({delay,loop:0}).toFile(join(target,'preview.gif')),
    animation.clone().webp({delay,loop:0,lossless:true}).toFile(join(target,'preview.webp'))
  ]);
}
