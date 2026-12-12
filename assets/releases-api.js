export function releaseEndpoint(repository, page = 1) {
  const url = new URL(repository);
  if (url.origin !== 'https://github.com' || !/^\/[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+\/?$/.test(url.pathname) ||
      url.search || url.hash || url.username || url.password || !Number.isSafeInteger(page) || page < 1) {
    throw new Error('Invalid GitHub repository or release page.');
  }
  return `https://api.github.com/repos${url.pathname.replace(/\/$/, '')}/releases?per_page=30&page=${page}`;
}

export function releasePagePath(module, tag) {
  if (!/^[A-Za-z0-9][A-Za-z0-9_-]*$/.test(module.slug) || typeof tag !== 'string' || !tag) throw new Error('Invalid release page.');
  if (tag === 'read' || module.releaseTags && !module.releaseTags.includes(tag)) {
    return `/${module.slug}/releases/read/?tag=${encodeURIComponent(tag)}`;
  }
  return `/${module.slug}/releases/${tag.split('/').map(part=>encodeURIComponent(part)).join('/')}/`;
}

export function releaseFromApi(item, repository) {
  const url = new URL(item.html_url);
  const repositoryPath = new URL(repository).pathname.replace(/\/$/, '').toLowerCase();
  if (url.origin !== 'https://github.com' || !url.pathname.toLowerCase().startsWith(repositoryPath + '/releases/tag/')) {
    throw new Error('GitHub returned an unexpected release link.');
  }
  return {
    name: String(item.name || item.tag_name), tag: String(item.tag_name),
    body: String(item.body || ''), url: url.href,
    html: typeof item.body_html === 'string' ? item.body_html : '',
    text: typeof item.body_text === 'string' ? item.body_text : String(item.body || ''),
    published: /^\d{4}-\d{2}-\d{2}T/.test(item.published_at) ? item.published_at : null,
    prerelease: Boolean(item.prerelease)
  };
}

export async function fetchReleases(repository, page = 1, request = fetch) {
  const response = await request(releaseEndpoint(repository, page), {
    cache: 'no-store',
    credentials: 'omit',
    headers: {Accept: 'application/vnd.github.full+json'},
    signal: AbortSignal.timeout(15000)
  });
  if (!response.ok) {
    throw new Error(response.status === 403 || response.status === 429
      ? 'GitHub is limiting requests. Try again later or read the releases on GitHub.'
      : 'Could not load releases from GitHub. Try again or use the GitHub link above.');
  }
  const items = await response.json();
  if (!Array.isArray(items)) throw new Error('GitHub returned an unexpected release response.');
  const releases = items.filter(item => !item.draft).map(item => releaseFromApi(item,repository));
  return {releases, hasMore: /;\s*rel="next"/.test(response.headers.get('Link') || '')};
}

export async function fetchRelease(repository, tag, request = fetch) {
  if (typeof tag !== 'string' || !tag.trim()) throw new Error('Choose a release tag.');
  const endpoint = releaseEndpoint(repository).split('?')[0] + '/tags/' + encodeURIComponent(tag);
  const response = await request(endpoint, {
    cache: 'no-store', credentials: 'omit', headers: {Accept: 'application/vnd.github.full+json'}, signal: AbortSignal.timeout(15000)
  });
  if (!response.ok) throw new Error(response.status === 404 ? 'This release was not found on GitHub.' : 'Could not load this release. Try again or use the GitHub link.');
  return releaseFromApi(await response.json(),repository);
}
