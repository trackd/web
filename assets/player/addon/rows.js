// Rebuild inert snapshot rows. Preserve the producer's UTF-16 grapheme lengths
// and terminal cell advances instead of asking the browser to guess their width.
export function recordedCells(text,map,width){
  if(typeof text!=='string'||typeof map!=='string'||text.length>262144||map.length>262144||!Number.isFinite(width)||width<=0||width>4000)throw new Error('Invalid recorded cell run.');
  const cells=[];
  let offset=0,advance=0;
  for(const entry of map.split(',')){
    const match=/^(\d+):([12])$/.exec(entry);
    if(!match)throw new Error('Invalid recorded cell.');
    const length=Number(match[1]),columns=Number(match[2]);
    if(length<1||length>258||offset+length>text.length)throw new Error('Invalid recorded grapheme.');
    cells.push({text:text.slice(offset,offset+length),columns});
    offset+=length;advance+=columns;
  }
  if(offset!==text.length||advance*10!==width)throw new Error('Incomplete recorded cell geometry.');
  return cells;
}

let glyphContext;
const glyphMeasurements=new Map();
export function glyphPlacement(available,left,right){
  const width=left+right;
  if(![available,left,right].every(Number.isFinite)||available<=0||width<=0)return;
  const scale=Math.min(1,available/width);
  return {scale,offset:(available-width*scale)/2+left*scale};
}
export function fitRecordedGlyphs(root){
  const inks=root.querySelectorAll('.rewind-glyph-ink');
  if(!inks.length)return;
  glyphContext??=document.createElement('canvas').getContext('2d');
  if(!glyphContext)return;
  for(const ink of inks){
    const style=getComputedStyle(ink),cellStyle=getComputedStyle(ink.parentElement);
    const font=`${style.fontStyle} ${style.fontWeight} ${style.fontSize} ${style.fontFamily}`;
    const key=font+'\n'+ink.textContent;
    let metric=glyphMeasurements.get(key);
    if(!metric){
      glyphContext.font=font;
      const measured=glyphContext.measureText(ink.textContent);
      metric={left:measured.actualBoundingBoxLeft??0,right:measured.actualBoundingBoxRight??measured.width};
      if(glyphMeasurements.size>=4096)glyphMeasurements.clear();
      glyphMeasurements.set(key,metric);
    }
    const placement=glyphPlacement(Number.parseFloat(cellStyle.width),metric.left,metric.right);
    if(!placement)continue;
    ink.style.transform=`translateX(${placement.offset}px) scaleX(${placement.scale})`;
  }
}

export function recordedRow(html, {backgrounds=true}={}) {
  if(typeof html!=='string'||html.length>262144)throw new Error('Invalid recording row.');
  const parsed=document.createElement('template');
  parsed.innerHTML=html;
  const result=document.createDocumentFragment();
  function copy(source,parent,depth){
    if(depth>16)throw new Error('Recording row nesting exceeds limit.');
    for(const child of source.childNodes){
      if(child.nodeType===3){parent.append(document.createTextNode(child.data));continue;}
      if(child.nodeType!==1||!['SPAN','A'].includes(child.tagName))continue;
      const span=document.createElement('span');
      for(const name of ['color','background-color','font-weight','font-style','text-decoration']){
        if(!backgrounds&&name==='background-color')continue;
        const value=child.style.getPropertyValue(name);
        if(value&&!/url\(|var\(|expression|[<>]/i.test(value))span.style.setProperty(name,value);
      }
      const width=Number.parseFloat(child.style.width);
      if(child.tagName==='SPAN'&&Number.isFinite(width)&&width>0&&width<=4000){
        span.className='rewind-run';span.style.width=`${width/10}ch`;
      }
      const cells=child.getAttribute('data-cells');
      if(cells!==null){
        for(const value of recordedCells(child.textContent,cells,width)){
          const cell=document.createElement('span');
          cell.className='rewind-cell';cell.style.width=`${value.columns}ch`;
          if(/[^\x00-\x7f]/.test(value.text)){
            const ink=document.createElement('span');ink.className='rewind-glyph-ink';
            ink.textContent=value.text;cell.append(ink);
          }else cell.textContent=value.text;
          span.append(cell);
        }
      }else copy(child,span,depth+1);
      parent.append(span);
    }
  }
  copy(parsed.content,result,0);
  return result;
}

export function attachRecordedRows(player,recording,{preview=false}={}){
  const term=player.el.querySelector('.ap-term');
  const background=document.createElement('div'),text=document.createElement('div');
  background.className='rewind-recorded-background';text.className='rewind-recorded-text';
  background.setAttribute('aria-hidden','true');
  const cursor=document.createElement('div');cursor.className='rewind-recorded-cursor';
  cursor.setAttribute('aria-hidden','true');
  const rows=[],ids=[];
  for(let index=0;index<recording.rows;index++){
    const ink=document.createElement('div'),fill=document.createElement('div');
    ink.className=fill.className='rewind-recorded-row';
    ink.style.top=fill.style.top=`${100*index/recording.rows}%`;
    text.append(ink);background.append(fill);rows.push({ink,fill});
  }
  term.classList.add('rewind-recorded-surface');
  term.prepend(background);term.append(text,cursor);
  const geometry=new ResizeObserver(()=>fitRecordedGlyphs(text));
  geometry.observe(term);
  return {
    render(frame){
      if(!frame)return;
      for(let index=0;index<rows.length;index++){
        const id=frame.rows[index];
        if(id===ids[index])continue;
        rows[index].ink.replaceChildren(recordedRow(recording.rowPool[id],{backgrounds:false}));
        rows[index].fill.replaceChildren(recordedRow(recording.rowPool[id]));
        fitRecordedGlyphs(rows[index].ink);
        ids[index]=id;
      }
      cursor.hidden=preview||!frame.cursorVisible;
      cursor.style.left=`calc(var(--pad-x) + ${Math.max(0,frame.column-1)}ch)`;
      cursor.style.top=`calc(var(--pad-y) + ${Math.max(0,frame.row-1)} * var(--term-line-height))`;
    },
    dispose(){geometry.disconnect();background.remove();text.remove();cursor.remove();term.classList.remove('rewind-recorded-surface');}
  };
}
