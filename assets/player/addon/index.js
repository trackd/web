import {attachTerminalGlyphs} from './terminal-glyphs.js';

const verification=new URL(document.URL).searchParams.has('verify')?await import('../../verification.js'):null;
for(const root of document.querySelectorAll('[data-official-player]')) {
  const player=AsciinemaPlayer.create(root.dataset.cast,root,{
    preload:true,speed:1,idleTimeLimit:Infinity,adaptivePalette:false
  });
  player.addEventListener('error',error=>{root.textContent='Recording could not be loaded: '+error.message;});
  let glyphs;
  player.addEventListener('ready',async()=>{
    const duration=await player.getDuration();
    await player.seek(Math.min(1,duration/2));
    glyphs=attachTerminalGlyphs(player);
    if(verification)verification.verify(player,root,'official');
  });
  window.addEventListener('pagehide',event=>{if(!event.persisted){glyphs?.dispose();player.dispose();}});
}
if(document.querySelector('[data-rewind-addon]')) {
  if(verification)document.addEventListener('rewind-ready',event=>verification.verify(event.detail.player,event.target,'addon'));
  await import('./player.js');
}
