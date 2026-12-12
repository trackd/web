// Interpret only existing paragraph/list boundaries; never rewrite help wording.
export function helpBlocks(value) {
  return [value].flat().filter(Boolean).flatMap(text=>{
    const blocks=[];
    let paragraph=[],list=null;
    const flush=()=>{if(paragraph.length){blocks.push({kind:'paragraph',text:paragraph.join(' ')});paragraph=[];}list=null;};
    for(const line of String(text).replace(/\r\n?/g,'\n').split('\n')){
      if(!line.trim()){flush();continue;}
      const item=line.match(/^\s*[-*]\s+(.+)$/);
      if(item){if(paragraph.length)flush();if(!list){list={kind:'list',items:[]};blocks.push(list);}list.items.push(item[1]);}
      else if(list&&/^\s{2,}\S/.test(line)){list.items[list.items.length-1]+=' '+line.trim();}
      else{list=null;paragraph.push(line.trim());}
    }
    flush();return blocks;
  });
}
export function inlineHelp(text) {
  return String(text).split(/(`[^`\n]+`)/g).filter(Boolean).map(part=>part.startsWith('`')&&part.endsWith('`')?{code:true,text:part.slice(1,-1)}:{code:false,text:part});
}
