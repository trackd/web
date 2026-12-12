import {fetchReleases,releasePagePath} from './releases-api.js';

export function newestUpdates(items) {
  return [...items].sort((a,b)=>Date.parse(b.date)-Date.parse(a.date)||a.url.localeCompare(b.url));
}
export function releaseSummary(release) {
  const headings=new Set(release.body.split(/\r?\n/).filter(line=>/^#{1,6}\s/.test(line)).map(line=>line.replace(/^#{1,6}\s+|\s+#+$/g,'').trim()));
  return release.text.split(/\r?\n/).map(line=>line.trim()).find(line=>line&&!line.startsWith('#')&&!headings.has(line))?.slice(0,240) ?? 'Release notes on GitHub.';
}
export async function releaseUpdates(modules, request = fetch) {
  const results = await Promise.allSettled(modules.map(async module => {
    const {releases} = await fetchReleases(module.repository, 1, request);
    return releases.filter(release=>release.published).map(release=>({
      kind: release.prerelease ? 'Prerelease' : 'Release',
      title: `${module.name} ${release.name}`,
      date: release.published, url: release.url,
      path: module.slug?releasePagePath(module,release.tag):null,
      body: release.body,
      html: release.html, text: release.text,
      summary: releaseSummary(release)
    }));
  }));
  return {
    items: newestUpdates(results.flatMap(result=>result.status==='fulfilled'?result.value:[])),
    unavailable: results.flatMap((result,index)=>result.status==='rejected'?[modules[index].name]:[])
  };
}
