function versionParts(url) {
  const match=url.match(/\/versions\/([^/]+)(?=\/)/i);
  if(!match||!/^\d+(?:\.\d+){1,3}(?:-[0-9A-Za-z]+(?:[.-][0-9A-Za-z]+)*)?$/.test(match[1]))return {key:url,version:null};
  const [core,...suffix]=match[1].split('-');
  return {key:url.replace(match[0],''),version:{core:core.split('.').map(value=>BigInt(value)),pre:suffix.join('-')}};
}
function compareVersions(left,right) {
  if(!left||!right)return left? -1:right?1:0;
  for(let i=0;i<Math.max(left.core.length,right.core.length);i++){
    const a=left.core[i]??0n,b=right.core[i]??0n;
    if(a!==b)return a>b?1:-1;
  }
  if(!left.pre||!right.pre)return left.pre?-1:right.pre?1:0;
  const a=left.pre.split('.'),b=right.pre.split('.');
  for(let i=0;i<Math.max(a.length,b.length);i++){
    if(a[i]===undefined)return -1;if(b[i]===undefined)return 1;
    if(a[i]===b[i])continue;
    const an=/^\d+$/.test(a[i]),bn=/^\d+$/.test(b[i]);
    if(an&&bn)return BigInt(a[i])>BigInt(b[i])?1:-1;
    if(an!==bn)return an?-1:1;
    return a[i]>b[i]?1:-1;
  }
  return 0;
}

export function searchEntries(entries,query) {
  query=query.trim().toLocaleLowerCase();
  if(!query)return [];
  const terms=query.split(/\s+/),groups=new Map();
  for(const entry of entries){
    const title=entry.title.toLocaleLowerCase(),body=entry.body.toLocaleLowerCase();
    if(!terms.every(term=>title.includes(term)||body.includes(term)||entry.url.toLocaleLowerCase().includes(term)))continue;
    const {key,version}=versionParts(entry.url);
    const match={entry,version,score:(title===query?100:0)+(title.startsWith(query)?30:0)+(title.includes(query)?10:0)};
    const existing=groups.get(key);
    if(!existing||compareVersions(version,existing.version)>0)groups.set(key,match);
  }
  return [...groups.values()].sort((a,b)=>b.score-a.score||a.entry.title.localeCompare(b.entry.title));
}
