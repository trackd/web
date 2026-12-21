import {createHighlighter} from 'shiki';

const languages=['powershell','csharp','json','jsonc','shellscript','shellsession','yaml','xml','html','javascript','typescript','css','markdown','ini','toml','diff','python','sql','dockerfile','batch'];
const highlighter=await createHighlighter({themes:['github-light','github-dark'],langs:languages});
const loadedLanguages=new Set(highlighter.getLoadedLanguages());

export function codeLanguage(value) {
  const name=String(value??'').toLowerCase();
  if(name==='html-basic')return 'html';
  if(name==='shell-session')return 'shellsession';
  return loadedLanguages.has(name)?name:'text';
}

export function highlightCode(value,language='powershell') {
  return highlighter.codeToHtml(String(value??''),{
    lang:codeLanguage(language),
    themes:{light:'github-light',dark:'github-dark'},
    defaultColor:false
  });
}
