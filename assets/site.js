const themeButton=document.querySelector('[data-theme-toggle]');
const systemTheme=matchMedia('(prefers-color-scheme: light)');
let explicitTheme=false;
try{explicitTheme=['dark','light'].includes(localStorage.getItem('trackd-theme'));}catch{}
function updateThemeButton(){const light=document.documentElement.dataset.theme==='light';if(themeButton){const label=`Switch to ${light?'dark':'light'} mode`;themeButton.setAttribute('aria-label',label);themeButton.setAttribute('title',label);}}
updateThemeButton();
themeButton?.addEventListener('click',()=>{document.documentElement.dataset.theme=document.documentElement.dataset.theme==='light'?'dark':'light';explicitTheme=true;try{localStorage.setItem('trackd-theme',document.documentElement.dataset.theme);}catch{}updateThemeButton();});
systemTheme.addEventListener('change',event=>{if(!explicitTheme){document.documentElement.dataset.theme=event.matches?'light':'dark';updateThemeButton();}});
document.querySelector('[data-version-select]')?.addEventListener('change',event=>{window.location.assign(event.target.value);});
function revealHeadingTarget(){
  let id;try{id=decodeURIComponent(location.hash.slice(1));}catch{return;}
  if(!id)return;
  const target=document.getElementById(id);if(!target)return;
  const panel=target.closest('.compare-help');
  if(panel){const command=document.querySelector('[data-compare-command]'),version=panel.closest('[data-compare-side]')?.querySelector('[data-compare-version]');if(command&&version){command.value=panel.dataset.command;version.value=panel.dataset.version;command.dispatchEvent(new Event('change'));}}
  for(let parent=target.parentElement;parent;parent=parent.parentElement)if(parent.tagName==='DETAILS')parent.open=true;
  requestAnimationFrame(()=>target.scrollIntoView({block:'start'}));
}
window.addEventListener('hashchange',revealHeadingTarget);
revealHeadingTarget();
const filter=document.querySelector('[data-search]');
filter?.addEventListener('input',()=>{let visible=0;for(const link of document.querySelectorAll('[data-command-link]')){link.hidden=!link.textContent.toLowerCase().includes(filter.value.toLowerCase());if(!link.hidden)visible++;}const empty=document.querySelector('[data-search-empty]');if(empty)empty.hidden=visible>0;});
for(const button of document.querySelectorAll('[data-copy]'))button.addEventListener('click',async()=>{await navigator.clipboard.writeText(button.closest('.example').querySelector('pre').textContent);button.textContent='Copied';setTimeout(()=>button.textContent='Copy',1500);});
const moduleFilter=document.querySelector('[data-module-filter]');
moduleFilter?.addEventListener('input',()=>{
  const query=moduleFilter.value.trim().toLocaleLowerCase();
  let count=0;
  for(const card of document.querySelectorAll('[data-module-card]')){
    card.hidden=!card.textContent.toLocaleLowerCase().includes(query);
    if(!card.hidden)count++;
  }
  document.querySelector('[data-module-count]').textContent=count?`${count} module${count===1?'':'s'}`:'No matching modules. Try another name or use case.';
});
