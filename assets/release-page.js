import {renderReleaseNotes} from './release-markdown.js';

for(const root of document.querySelectorAll('[data-release-page]')) {
  const tag=new URL(document.URL).searchParams.get('tag');
  const status=root.querySelector('[data-release-status]');
  async function load() {
    try {
      const response=await fetch(root.dataset.releaseCache,{cache:'no-cache'});
      if(!response.ok)throw new Error('Could not load saved releases. Use the module release list or GitHub link.');
      const release=(await response.json()).releases.find(release=>release.tag===tag);
      if(!release)throw new Error('This release is not in the published notes yet. Check GitHub or try again after the next refresh.');
      const title=`${root.dataset.moduleName} ${release.name}`;
      root.querySelector('[data-release-title]').textContent=title;
      document.title=title+' · trackd';
      root.querySelector('[data-release-date]').textContent=(release.published?.slice(0,10)||'')+(release.prerelease?' · Prerelease':'');
      root.querySelector('[data-release-source]').href=release.url;
      root.querySelector('[data-release-body]').replaceChildren(renderReleaseNotes(release));
      status.textContent='';
    } catch(error) { status.textContent=error.message; }
  }
  load();
}
