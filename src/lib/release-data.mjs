import {createHash} from 'node:crypto';
import {fetchReleases} from '../../assets/releases-api.js';

export function releaseCacheSignature(records) {
  const values=records.map(({module,release})=>({module:module.slug,tag:release.tag,name:release.name,body:release.body,url:release.url,published:release.published,prerelease:release.prerelease})).sort((a,b)=>(a.module+'/'+a.tag).localeCompare(b.module+'/'+b.tag));
  return createHash('sha256').update(JSON.stringify(values)).digest('hex');
}
export async function collectReleases(modules,request=fetch) {
  return (await Promise.all(modules.map(async module=>{
    const records=[];
    for(let page=1;page<=100;page++) {
      const {releases,hasMore}=await fetchReleases(module.repository,page,request);
      records.push(...releases.filter(release=>release.published).map(release=>({module,release})));
      if(!hasMore)return records;
    }
    throw new Error('Release pagination exceeded the limit: '+module.name);
  }))).flat();
}
