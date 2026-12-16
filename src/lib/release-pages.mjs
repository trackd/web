import {site} from './catalog.mjs';
import {collectReleases} from './release-data.mjs';
export {releaseCacheSignature} from './release-data.mjs';

let pending;
export function releasePages() {
  const request=(endpoint,options)=>fetch(endpoint,{...options,headers:{...options.headers,...(process.env.GH_TOKEN?{Authorization:`Bearer ${process.env.GH_TOKEN}`}:{})}});
  return pending ??= collectReleases(site.modules,request);
}
