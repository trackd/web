import {fetchRelease} from './releases-api.js';
import {renderReleaseNotes} from './release-markdown.js';

for(const root of document.querySelectorAll('[data-release-page]')) {
  const tag=root.dataset.tag||new URL(document.URL).searchParams.get('tag');
  const status=root.querySelector('[data-release-status]');
  const refresh=root.querySelector('[data-release-refresh]');
  async function load() {
    refresh.disabled=true;
    status.textContent='Loading release notes from GitHub…';
    try {
      const release=await fetchRelease(root.dataset.repository,tag);
      const title=`${root.dataset.moduleName} ${release.name}`;
      root.querySelector('[data-release-title]').textContent=title;
      document.title=title+' · trackd';
      root.querySelector('[data-release-date]').textContent=(release.published?.slice(0,10)||'')+(release.prerelease?' · Prerelease':'');
      root.querySelector('[data-release-source]').href=release.url;
      root.querySelector('[data-release-body]').replaceChildren(renderReleaseNotes(release));
      status.textContent='';
    } catch(error) { status.textContent=error.message; }
    finally { refresh.disabled=false; }
  }
  refresh.addEventListener('click',load);
  load();
}
