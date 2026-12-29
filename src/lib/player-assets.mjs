import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {join,resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {spawnSync} from 'node:child_process';

export function playerPaths(directory=process.cwd()) {
  const bytes=readFileSync(join(directory,'player-assets.lock.json'));
  const lock=JSON.parse(bytes.toString('utf8').replace(/^\uFEFF/,''));
  const key=createHash('sha256').update(bytes).digest('hex');
  return {root:resolve(directory,'.local/player',key),assetRevision:key,officialVersion:lock.officialPlayerVersion,addonVersion:lock.addon.version};
}
export function restorePlayerAssets(directory=process.cwd()) {
  const result=spawnSync(process.platform==='win32'?'pwsh.exe':'pwsh',[
    '-NoProfile','-File',join(directory,'tools/Restore-PlayerAssets.ps1'),'-ContentRoot',directory
  ],{encoding:'utf8'});
  if(result.error)throw result.error;
  if(result.status!==0)throw Error('Player asset restore failed: '+result.stderr+result.stdout);
  return playerPaths(directory);
}
export async function loadPlayerPackage(directory=process.cwd()) {
  const paths=playerPaths(directory);
  const url=pathToFileURL(join(paths.root,'addon/rewind-addon.min.js')).href;
  return {...paths,...await import(/* @vite-ignore */ url)};
}
