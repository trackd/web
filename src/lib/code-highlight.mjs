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

// Release refreshes can run against an older published stylesheet.
export function highlightCode(value,language='powershell',{compact=false,copy=false}={}) {
  return highlighter.codeToHtml(String(value??''),{
    lang:codeLanguage(language),
    transformers:copy?[{pre(node){node.properties['data-copy-example']='';}}]:[],
    themes:compact?{l:'github-light',d:'github-dark'}:{light:'github-light',dark:'github-dark'},
    cssVariablePrefix:compact?'--s-':'--shiki-',
    mergeSameStyleTokens:true,
    defaultColor:false
  });
}
