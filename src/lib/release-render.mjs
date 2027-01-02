import {releasePagePath} from './releases-api.mjs';
import {newestUpdates,releaseSummary} from './update-feed.mjs';
import {cachedReleaseHtml} from './release-html.mjs';

export const escape=value=>String(value??'').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
export function releaseTitle(module,release) {
  if(!release)return module.name+' release';
  const name=release.name.trim();
  const project=new RegExp('(?<![\\p{L}\\p{N}_])'+RegExp.escape(module.name)+'(?![\\p{L}\\p{N}_])','iu');
  return project.test(name)?name:module.name+' '+name;
}
export function releaseArticle(module,release,base='') {
  return `<p><a href="${escape(base)}/notes/">← All notes</a> · <a href="${escape(base)}/${module.slug}/releases/">All ${escape(module.name)} releases</a></p>
<p class="eyebrow" data-release-date>${escape(release?.published?.slice(0,10))}${release?.prerelease?' · Prerelease':''}</p>
<h1 data-release-title>${escape(releaseTitle(module,release))}</h1>
${release?'':'<p data-release-status role="status">Loading saved release notes…</p>'}
<div data-release-body class="release-markdown">${release?cachedReleaseHtml(release):''}</div>
<p><a data-release-source href="${escape(release?.url??module.repository+'/releases')}">Release on GitHub</a></p>`;
}
export function releaseList(module,releases,base='') {
  return releases.map(release=>`<article class="release"><time datetime="${escape(release.published)}">${escape(release.published.slice(0,10))}${release.prerelease?' · Prerelease':''}</time><h2><a href="${escape(base+releasePagePath(module,release.tag))}">${escape(release.name)}</a></h2><p>${escape(releaseSummary(release))}</p><a class="release-link" href="${escape(base+releasePagePath(module,release.tag))}">Read release notes →</a></article>`).join('')+(releases.length?'':'<p>No public releases have been published yet.</p>');
}
export function updates(site,records) {
  return newestUpdates([
    ...site.posts.filter(post=>!post.draft).map(post=>({...post,date:post.date+'T00:00:00Z',url:`/notes/${post.slug}/`,kind:'Note'})),
    ...records.map(({module,release})=>({title:releaseTitle(module,release),date:release.published,url:releasePagePath(module,release.tag),guid:release.url,kind:release.prerelease?'Prerelease':'Release',summary:releaseSummary(release)}))
  ]);
}
export function noteCards(site,records,base='') {
  const items=updates(site,records);
  return items.map(item=>`<article class="card"><time datetime="${escape(item.date)}">${escape(item.date.slice(0,10))} · ${item.kind}</time><h2><a href="${escape(base+item.url)}">${escape(item.title)}</a></h2><p>${escape(item.summary)}</p></article>`).join('')+(items.length?'':'<p>No updates yet.</p>');
}
export function notesFeed(site,records,origin,base='') {
  const url=path=>new URL(base+path,origin).href;
  const items=updates(site,records).slice(0,100).map(item=>`<item><title>${escape(item.title)}</title><link>${escape(url(item.url))}</link><guid>${escape(item.guid??url(item.url))}</guid><pubDate>${new Date(item.date).toUTCString()}</pubDate><description>${escape(item.summary)}</description></item>`).join('');
  return `<?xml version="1.0" encoding="UTF-8"?><rss version="2.0"><channel><title>${escape(site.title)} notes</title><link>${escape(url('/notes/'))}</link><description>${escape(site.description)}</description><language>en</language>${items}</channel></rss>`;
}
