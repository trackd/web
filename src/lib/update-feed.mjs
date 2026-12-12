export function newestUpdates(items) {
  return [...items].sort((a,b)=>Date.parse(b.date)-Date.parse(a.date)||a.url.localeCompare(b.url));
}
export function releaseSummary(release) {
  const headings=new Set(release.body.split(/\r?\n/).filter(line=>/^#{1,6}\s/.test(line)).map(line=>line.replace(/^#{1,6}\s+|\s+#+$/g,'').trim()));
  return release.text.split(/\r?\n/).map(line=>line.trim()).find(line=>line&&!line.startsWith('#')&&!headings.has(line))?.slice(0,240) ?? 'Release notes on GitHub.';
}
