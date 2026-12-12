import {releaseUpdates} from './updates-data.js';

for (const root of document.querySelectorAll('[data-updates]')) {
  const list=root.querySelector('[data-update-list]');
  const status=root.querySelector('[data-update-status]');
  const refresh=root.querySelector('[data-update-refresh]');
  const posts=[...list.children];
  async function load() {
    refresh.disabled=true;
    status.textContent='Checking GitHub releases…';
    try {
      const {items,unavailable}=await releaseUpdates(JSON.parse(root.dataset.modules));
      const entries=items.map(item=>{
        const article=document.createElement('article');
        article.className='card release-update';
        article.dataset.date=item.date;
        const date=document.createElement('time');
        date.dateTime=item.date;
        date.textContent=item.date.slice(0,10)+' · '+item.kind;
        const title=document.createElement('h2');
        const link=document.createElement('a');
        link.href=new URL(list.dataset.base+item.path,document.baseURI).href;
        link.textContent=item.title;
        title.append(link);
        const summary=document.createElement('p');
        summary.textContent=item.summary;
        article.append(date,title,summary);
        return article;
      });
      list.replaceChildren(...[...posts,...entries].sort((a,b)=>Date.parse(b.dataset.date)-Date.parse(a.dataset.date)));
      status.textContent=unavailable.length?`Could not check ${unavailable.join(', ')}. Their release pages are linked below.`:items.length?'Release notes are loaded from GitHub.':'No published releases found.';
    } catch { status.textContent='Could not check releases. Try again or use the module release links below.'; }
    finally { refresh.disabled=false; }
  }
  refresh.addEventListener('click',load);
  load();
}
