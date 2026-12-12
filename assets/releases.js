import {fetchReleases,releasePagePath} from './releases-api.js';
import {releaseSummary} from './updates-data.js';

function renderRelease(release,module) {
  const article = document.createElement('article');
  article.className = 'release';
  const tag = document.createElement('span');
  tag.className = 'pill';
  tag.textContent = release.tag + (release.prerelease ? ' · Prerelease' : '');
  article.append(tag);
  if (release.published) {
    const date = document.createElement('time');
    date.dateTime = release.published;
    date.textContent = ' ' + release.published.slice(0, 10);
    article.append(date);
  }
  const title = document.createElement('h2');
  const page = document.createElement('a');
  page.href = module.base + releasePagePath(module,release.tag);
  page.textContent = release.name;
  title.append(page);
  const notes = document.createElement('p');
  notes.textContent = releaseSummary(release);
  const link = document.createElement('a');
  link.href = release.url;
  link.textContent = 'Release on GitHub';
  article.append(title, notes, link);
  return article;
}

for (const section of document.querySelectorAll('[data-releases]')) {
  const status = section.querySelector('[data-release-status]');
  const list = section.querySelector('[data-release-list]');
  const refresh = section.querySelector('[data-release-refresh]');
  const more = section.querySelector('[data-release-more]');
  const module={slug:section.dataset.moduleSlug,base:section.dataset.base,releaseTags:JSON.parse(section.dataset.releaseTags)};
  let page = 0;
  let pending = false;
  async function load(reset = false) {
    if (pending) return;
    pending = true;
    refresh.disabled = more.disabled = true;
    status.textContent = 'Loading releases from GitHub…';
    section.setAttribute('aria-busy', 'true');
    try {
      const next = reset ? 1 : page + 1;
      const result = await fetchReleases(section.dataset.repository, next);
      const articles = result.releases.map(release=>renderRelease(release,module));
      if (reset) list.replaceChildren(...articles);
      else list.append(...articles);
      page = next;
      more.hidden = !result.hasMore;
      status.textContent = list.childElementCount ? 'Release notes loaded from GitHub.' : 'No public releases have been published yet.';
    } catch (error) {
      status.textContent = error.name === 'TimeoutError'
        ? 'GitHub took too long to respond. Try again or use the GitHub link above.'
        : error.message;
    } finally {
      pending = false;
      refresh.hidden = false;
      refresh.disabled = more.disabled = false;
      section.removeAttribute('aria-busy');
    }
  }
  refresh.addEventListener('click', () => load(true));
  more.addEventListener('click', () => load());
  load(true);
}
