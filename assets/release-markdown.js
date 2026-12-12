export const allowed = new Set('p div span h1 h2 h3 h4 h5 h6 ul ol li blockquote pre code strong em b i del s a br hr table thead tbody tfoot tr th td img details summary kbd samp sup sub input'.split(' '));
export const blocked = new Set('script style iframe object embed svg math form button select textarea link meta base'.split(' '));

export function releaseContentUrl(value, base, image = false) {
  try {
    const url = new URL(value, base);
    return (image ? url.protocol === 'https:' : ['https:', 'http:', 'mailto:'].includes(url.protocol)) && !url.username && !url.password ? url.href : null;
  } catch { return null; }
}

// Copy into fresh elements rather than attaching the supplied HTML. Only the
// attributes needed by release Markdown can cross this boundary.
export function copyReleaseContent(source, base, doc = document) {
  if (source.nodeType === 3) return doc.createTextNode(source.textContent);
  const fragment = doc.createDocumentFragment();
  if (source.nodeType !== 1 || blocked.has(source.localName)) return fragment;
  const tag = source.localName;
  if (tag === 'input' && source.getAttribute('type') !== 'checkbox') return fragment;
  const target = allowed.has(tag) ? doc.createElement(tag === 'h1' ? 'h2' : tag) : fragment;
  if (tag === 'a') {
    const href = releaseContentUrl(source.getAttribute('href') || '', base);
    if (href) target.setAttribute('href', href);
    target.setAttribute('rel', 'noopener noreferrer');
  }
  if (tag === 'img') {
    const src = releaseContentUrl(source.getAttribute('src') || '', base, true);
    if (!src) return doc.createTextNode(source.getAttribute('alt') || '');
    target.setAttribute('src', src);
    target.setAttribute('alt', source.getAttribute('alt') || '');
    target.setAttribute('loading', 'lazy');
  }
  if (tag === 'input') {
    target.setAttribute('type', 'checkbox');
    target.setAttribute('disabled', '');
    if (source.hasAttribute('checked')) target.setAttribute('checked', '');
  }
  if (tag === 'ol' && /^\d{1,6}$/.test(source.getAttribute('start') || '')) target.setAttribute('start', source.getAttribute('start'));
  if (tag === 'code' || tag === 'span') {
    const classes = (source.getAttribute('class') || '').split(/\s+/).filter(name => /^(?:pl-[a-z0-9-]+|language-[a-z0-9-]+)$/.test(name));
    if (classes.length) target.setAttribute('class', classes.join(' '));
  }
  for (const child of source.childNodes) target.append(copyReleaseContent(child, base, doc));
  return target;
}

export function renderReleaseNotes(release, doc = document) {
  const notes = doc.createElement('div');
  notes.className = 'release-markdown';
  if (!release.html) {
    const paragraph = doc.createElement('p');
    paragraph.textContent = release.text || release.body || 'No release notes were provided.';
    notes.append(paragraph);
    return notes;
  }
  const template = doc.createElement('template');
  template.innerHTML = release.html;
  for (const child of template.content.childNodes) notes.append(copyReleaseContent(child, release.url, doc));
  return notes;
}
