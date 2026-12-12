import {attachTerminalGlyphs} from './terminal-glyphs.js';
import {recordingMetadata,verifyRecording} from './metadata.js';

const verification=new URL(document.URL).searchParams.has('verify')?await import('./verification.js'):null;
for(const root of document.querySelectorAll('[data-official-player],[data-rewind-addon]')) {
  try {
    const current=await recordingMetadata(root);
    if(!current)continue;
    const source=new URL(current.bundle??current.cast,new URL(root.dataset.metadata,document.baseURI)).href;
    if(current.player==='addon') {
      if(!root.hasAttribute('data-rewind-addon')) {
        root.removeAttribute('data-official-player');root.dataset.rewindAddon='';
        const host=document.createElement('div'),health=document.createElement('p'),shell=document.createElement('p');
        host.dataset.playerHost='';host.className='recording';health.dataset.health='';shell.dataset.shellDetails='';
        root.replaceChildren(host,health,shell);
      }
      root.dataset.bundle=source;
    } else {
      if(root.hasAttribute('data-rewind-addon')){root.removeAttribute('data-rewind-addon');root.dataset.officialPlayer='';root.replaceChildren();root.classList.add('recording');}
      root.dataset.cast=source;
    }
  } catch(error) { root.textContent=error.message;root.removeAttribute('data-official-player');root.removeAttribute('data-rewind-addon'); }
}
for(const root of document.querySelectorAll('[data-official-player]')) {
  try {
  const metadata=await recordingMetadata(root);
  const response=await fetch(root.dataset.cast,{cache:'no-cache'});
  if(!response.ok)throw new Error('Could not revalidate recording.');
  const bytes=new Uint8Array(await response.arrayBuffer());
  if(bytes.length>128*1024*1024)throw new Error('Recording exceeds the browser input limit.');
  await verifyRecording(bytes,metadata?.sha256);
  const castUrl=URL.createObjectURL(new Blob([bytes],{type:'application/x-asciicast'}));
  await document.fonts.load('16px "CaskaydiaCove Nerd Font Mono"','\ue0b0\uf07b\udb80\udf42');
  const player=AsciinemaPlayer.create(castUrl,root,{
    preload:true,speed:1,idleTimeLimit:Infinity,adaptivePalette:false,
    ...(root.hasAttribute('data-preview')?{cursorMode:'hidden',autoPlay:!matchMedia('(prefers-reduced-motion: reduce)').matches,startAt:Number(root.dataset.startAt)||0}:{})
  });
  player.addEventListener('error',error=>{root.textContent='Recording could not be loaded: '+error.message;});
  let glyphs;
  player.addEventListener('ready',async()=>{
    const duration=await player.getDuration();
    await player.seek(Math.min(1,duration/2));
    glyphs=attachTerminalGlyphs(player);
    if(verification)verification.verify(player,root,'official');
  });
  window.addEventListener('pagehide',event=>{if(!event.persisted){glyphs?.dispose();player.dispose();URL.revokeObjectURL(castUrl);}});
  } catch(error) { root.textContent=error.message; }
}
if(document.querySelector('[data-rewind-addon]')) {
  if(verification)document.addEventListener('rewind-ready',event=>verification.verify(event.detail.player,event.target,'addon'));
  await import('./player.js');
}
