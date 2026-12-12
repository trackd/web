import {site} from './catalog.mjs';
import {fetchReleases} from '../../assets/releases-api.js';
import {createHash} from 'node:crypto';

let pending;
export function releaseCacheSignature(records) {
  const values=records.map(({module,release})=>({module:module.slug,tag:release.tag,name:release.name,body:release.body,url:release.url,published:release.published,prerelease:release.prerelease})).sort((a,b)=>(a.module+'/'+a.tag).localeCompare(b.module+'/'+b.tag));
  return createHash('sha256').update(JSON.stringify(values)).digest('hex');
}
export function releasePages() {
  return pending ??= Promise.all(site.modules.map(async module=>{
    const records=[];
    const request=(endpoint,options)=>fetch(endpoint,{...options,headers:{...options.headers,...(process.env.GH_TOKEN?{Authorization:`Bearer ${process.env.GH_TOKEN}`}:{})}});
    for(let page=1;page<=100;page++) {
      const {releases,hasMore}=await fetchReleases(module.repository,page,request);
      records.push(...releases.filter(release=>release.published).map(release=>({module,release})));
      if(!hasMore)return records;
    }
    throw new Error('Release pagination exceeded the build limit: '+module.name);
  })).then(groups=>groups.flat());
}
