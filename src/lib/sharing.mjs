import {existsSync} from 'node:fs';
import {join} from 'node:path';

export function primaryRecordings(module) {
  return module.commands.flatMap(command=>command.primary?[command.primary]:[]);
}
function recordingCommand(module,recording){
  const command=module.commands.find(command=>recording.command
    ?command.help.name===recording.command
    :[command.primary,...command.additional].some(item=>item?.id===recording.id));
  if(!command)throw Error('Recording has no command page: '+recording.id);
  return command;
}
export function recordingPath(module,recording){
  const command=recordingCommand(module,recording);
  return `${module.path}/cmdlets/${command.help.name.toLowerCase()}`;
}
export function recordingAnchor(recording){return `recording-${recording.id.toLowerCase().replace(/[^a-z0-9._-]/g,'-')}`;}
export function recordingSharePath(module,recording){
  const path=recordingPath(module,recording)+'/';
  const command=recordingCommand(module,recording);
  return command.primary?.id===recording.id?path:`${path}#${recordingAnchor(recording)}`;
}
export function sharingUrls(site,module,recording) {
  const origin=process.env.DOCS_SITE_URL??site.url??'https://x64.se';
  const base=(process.env.DOCS_BASE_PATH??site.basePath??'').replace(/\/$/,'');
  const page=new URL(base+recordingPath(module,recording)+'/',origin).href;
  return {page,embed:page+'embed/',webp:page+'preview.webp',gif:page+'preview.gif',poster:page+'poster.png',oembed:page+'oembed.json'};
}

export function sharingImage(urls,directory) {
  if(existsSync(join(directory,'preview.webp')))return {url:urls.webp,type:'image/webp'};
  if(existsSync(join(directory,'preview.gif')))return {url:urls.gif,type:'image/gif'};
  return {url:urls.poster,type:'image/png'};
}
