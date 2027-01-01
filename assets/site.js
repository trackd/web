import {searchEntries} from './search-query.mjs';

for(const block of document.querySelectorAll('pre[data-copy-example]')){
  const code=block.querySelector('code');
  if(!code?.textContent.trim())continue;
  const wrapper=document.createElement('div');
  wrapper.className='code-example';
  const button=document.createElement('button');
  button.type='button';
  button.className='copy-code';
  button.title='Copy to clipboard';
  button.setAttribute('aria-label',button.title);
  button.innerHTML='<svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"><rect x="8" y="8" width="13" height="13" rx="2"/><path d="M15 5V4a1 1 0 0 0-1-1H5a2 2 0 0 0-2 2v9a1 1 0 0 0 1 1h1"/></svg>';
  const status=document.createElement('span');
  status.className='copy-status';
  status.setAttribute('role','status');
  block.replaceWith(wrapper);
  wrapper.append(block,button,status);
  let reset;
  button.addEventListener('click',async()=>{
    clearTimeout(reset);
    try{
      await navigator.clipboard.writeText(code.textContent);
      status.textContent='Copied';
    }catch{
      window.getSelection()?.selectAllChildren(code);
      status.textContent='Code selected. Copy manually.';
    }
    reset=setTimeout(()=>{status.textContent='';},2500);
  });
}

const themeButton=document.querySelector('[data-theme-toggle]');
const systemTheme=matchMedia('(prefers-color-scheme: light)');
let explicitTheme=false;
try{explicitTheme=['dark','light'].includes(localStorage.getItem('trackd-theme'));}catch{}
function updateThemeButton(){const light=document.documentElement.dataset.theme==='light';if(themeButton){const label=`Switch to ${light?'dark':'light'} mode`;themeButton.setAttribute('aria-label',label);themeButton.setAttribute('title',label);}}
updateThemeButton();
themeButton?.addEventListener('click',()=>{document.documentElement.dataset.theme=document.documentElement.dataset.theme==='light'?'dark':'light';explicitTheme=true;try{localStorage.setItem('trackd-theme',document.documentElement.dataset.theme);}catch{}updateThemeButton();});
systemTheme.addEventListener('change',event=>{if(!explicitTheme){document.documentElement.dataset.theme=event.matches?'light':'dark';updateThemeButton();}});
const moduleNavigation=document.querySelector('[data-module-navigation]');
if(moduleNavigation){
  const narrow=matchMedia('(max-width: 760px)');
  const updateModuleNavigation=()=>{moduleNavigation.open=!narrow.matches;};
  updateModuleNavigation();
  narrow.addEventListener('change',updateModuleNavigation);
}
const mobileNavigation=document.querySelector('[data-mobile-navigation]');
if(mobileNavigation){
  document.addEventListener('click',event=>{if(mobileNavigation.open&&!mobileNavigation.contains(event.target))mobileNavigation.open=false;});
  mobileNavigation.addEventListener('keydown',event=>{if(event.key==='Escape'){mobileNavigation.open=false;mobileNavigation.querySelector('summary').focus();}});
}
document.querySelector('[data-version-select]')?.addEventListener('change',event=>{window.location.assign(event.target.value);});
function revealHeadingTarget(){
  let id;try{id=decodeURIComponent(location.hash.slice(1));}catch{return;}
  if(!id)return;
  const target=document.getElementById(id);if(!target)return;
  if(target.closest('.compare-help'))return;
  for(let parent=target.parentElement;parent;parent=parent.parentElement)if(parent.tagName==='DETAILS')parent.open=true;
  requestAnimationFrame(()=>target.scrollIntoView({block:'start'}));
}
window.addEventListener('hashchange',revealHeadingTarget);
revealHeadingTarget();
const filter=document.querySelector('[data-search]');
filter?.addEventListener('input',()=>{let visible=0;for(const link of document.querySelectorAll('[data-command-link]')){link.hidden=!link.textContent.toLowerCase().includes(filter.value.toLowerCase());if(!link.hidden)visible++;}for(const group of document.querySelectorAll('[data-command-group]')){const found=group.querySelector('[data-command-link]:not([hidden])');group.hidden=!found;group.open=filter.value?Boolean(found):'open' in group.dataset;}const empty=document.querySelector('[data-search-empty]');if(empty)empty.hidden=visible>0;});
const siteSearch=document.querySelector('[data-site-search]');
if(siteSearch){
  const input=siteSearch.querySelector('input');
  const status=siteSearch.querySelector('.site-search-status');
  const emptyMascot=siteSearch.querySelector('.site-search-empty-mascot');
  const results=siteSearch.querySelector('.site-search-results');
  let indexPromise,request=0;
  const loadIndex=()=>indexPromise??=fetch(siteSearch.dataset.indexUrl).then(response=>{
    if(!response.ok)throw new Error('Search index unavailable');
    return response.json();
  }).catch(error=>{indexPromise=undefined;throw error;});
  siteSearch.addEventListener('toggle',()=>{if(siteSearch.open)input.focus();});
  document.addEventListener('click',event=>{if(siteSearch.open&&!siteSearch.contains(event.target))siteSearch.open=false;});
  siteSearch.addEventListener('keydown',event=>{
    if(event.key==='Escape'){siteSearch.open=false;siteSearch.querySelector('summary').focus();}
    if(event.key==='Enter'&&event.target===input){const first=results.querySelector('a');if(first){event.preventDefault();first.click();}}
  });
  input.addEventListener('input',async()=>{
    const current=++request,query=input.value.trim().toLocaleLowerCase();
    results.replaceChildren();
    emptyMascot.hidden=true;
    if(!query){status.textContent='Type to search.';return;}
    status.textContent='Searching…';
    try{
      const entries=await loadIndex();
      if(current!==request)return;
      const terms=query.split(/\s+/);
      const matches=searchEntries(entries,query);
      status.textContent=matches.length?`${matches.length} result${matches.length===1?'':'s'}${matches.length>20?' (showing 20)':''}.`:'No matching pages.';
      emptyMascot.hidden=matches.length>0;
      for(const {entry} of matches.slice(0,20)){
        const item=document.createElement('li'),link=document.createElement('a'),title=document.createElement('strong'),path=document.createElement('small'),excerpt=document.createElement('span');
        const position=entry.body.toLocaleLowerCase().indexOf(terms[0]);
        const start=Math.max(0,position-65);
        title.textContent=entry.title;path.textContent=entry.url;excerpt.textContent=(start?'…':'')+entry.body.slice(start,start+150)+(entry.body.length>start+150?'…':'');
        link.href=entry.url;link.append(title,path,excerpt);item.append(link);results.append(item);
      }
    }catch{if(current===request)status.textContent='Search is unavailable. Try again.';}
  });
}
