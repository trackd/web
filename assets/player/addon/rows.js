// Rebuild inert snapshot rows. Preserve the producer's UTF-16 grapheme lengths
// and terminal cell advances instead of asking the browser to guess their width.
import {powerlineShape} from './powerline.js';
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
export function glyphPlacement(available,left,right,before=0,after=0){
  const width=left+right;
  if(![available,left,right,before,after].every(Number.isFinite)||available<=0||width<=0||before<0||after<0)return;
  const scale=Math.min(1,(available+before+after)/width);
  const centered=(available-width*scale)/2+left*scale;
  return {scale,offset:Math.max(-before+left*scale,Math.min(centered,available+after-right*scale))};
}
export function glyphWhitespace(cells,index){
  const space=cell=>cell&&/^[ \u00a0\u2000-\u200a\u202f\u205f\u3000]+$/u.test(cell.text)?cell.columns/2:0;
  return {before:space(cells[index-1]),after:space(cells[index+1])};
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
    const available=Number.parseFloat(cellStyle.width),unit=available/(Number(ink.parentElement.dataset.columns)||1);
    const placement=glyphPlacement(available,metric.left,metric.right,unit*Number(ink.dataset.spaceBefore||0),unit*Number(ink.dataset.spaceAfter||0));
    if(!placement)continue;
    ink.style.transform=`translateX(${placement.offset}px) scale(${placement.scale})`;
  }
}

export function recordedRow(html, {backgrounds=true,vectorPowerline=false}={}) {
  if(typeof html!=='string'||html.length>262144)throw new Error('Invalid recording row.');
  const parsed=document.createElement('template');
  parsed.innerHTML=html;
  const result=document.createDocumentFragment();
  const allCells=[];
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
          cell.dataset.columns=String(value.columns);
          if(vectorPowerline&&powerlineShape(value.text))cell.dataset.rewindVector='';
          if(/[^\x00-\x7f]/.test(value.text)){
            const ink=document.createElement('span');ink.className='rewind-glyph-ink';
            ink.textContent=value.text;cell.append(ink);
          }else cell.textContent=value.text;
          span.append(cell);
          allCells.push({...value,cell});
        }
      }else copy(child,span,depth+1);
      parent.append(span);
    }
  }
  copy(parsed.content,result,0);
  let column=0;
  for(const run of result.querySelectorAll('.rewind-run')){
    run.style.position='absolute';run.style.left=`${column}ch`;
    let offset=0;
    for(const cell of run.children){
      cell.style.position='absolute';cell.style.left=`${offset}ch`;
      offset+=Number(cell.dataset.columns)||0;
    }
    column+=Number.parseFloat(run.style.width);
  }
  for(let index=0;index<allCells.length;index++){
    const ink=allCells[index].cell.firstElementChild;
    if(!ink?.classList.contains('rewind-glyph-ink'))continue;
    const space=glyphWhitespace(allCells,index);
    ink.dataset.spaceBefore=String(space.before);ink.dataset.spaceAfter=String(space.after);
  }
  return result;
}

function recordedPaint(html){
  const source=recordedRow(html),ns='http://www.w3.org/2000/svg';
  const fill=document.createElementNS(ns,'svg'),ink=document.createElementNS(ns,'svg');
  for(const svg of [fill,ink]){
    svg.classList.add('rewind-row-background');svg.setAttribute('preserveAspectRatio','none');
    svg.setAttribute('aria-hidden','true');
  }
  ink.classList.add('rewind-row-foreground');
  let column=0;
  for(const run of source.querySelectorAll('.rewind-run')){
    const width=Number.parseFloat(run.style.width);
    const rect=document.createElementNS(ns,'rect');
    for(const [name,value] of Object.entries({x:column*10,y:0,width:width*10,height:20,fill:run.style.backgroundColor||'transparent','shape-rendering':'crispEdges'}))rect.setAttribute(name,String(value));
    fill.append(rect);
    let offset=column;
    for(const cell of run.children){
      const shape=powerlineShape(cell.textContent),columns=Number(cell.dataset.columns)||0;
      if(shape){
        const path=document.createElementNS(ns,'path');
        for(const [name,value] of Object.entries({d:shape.path,fill:run.style.color,transform:`translate(${offset*10} 0) scale(${columns} 1)`,'fill-rule':shape.fillRule||'nonzero'}))path.setAttribute(name,value);
        ink.append(path);
      }
      offset+=columns;
    }
    column+=width;
  }
  for(const svg of [fill,ink])svg.setAttribute('viewBox',`0 0 ${column*10} 20`);
  return {fill,ink};
}

export function replaceStatusRow(root,html){
  const fill=document.createElement('div'),ink=document.createElement('div');
  const paint=recordedPaint(html);
  fill.className='rewind-status-fill';ink.className='rewind-status-ink';
  fill.setAttribute('aria-hidden','true');fill.append(paint.fill);
  ink.append(paint.ink,recordedRow(html,{backgrounds:false,vectorPowerline:true}));
  root.replaceChildren(fill,ink);fitRecordedGlyphs(ink);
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
      background.style.backgroundColor=frame.background;
      for(let index=0;index<rows.length;index++){
        const id=frame.rows[index];
        if(id===ids[index])continue;
        const paint=recordedPaint(recording.rowPool[id]);
        rows[index].ink.replaceChildren(paint.ink,recordedRow(recording.rowPool[id],{backgrounds:false,vectorPowerline:true}));
        rows[index].fill.replaceChildren(paint.fill);
        fitRecordedGlyphs(rows[index].ink);
        ids[index]=id;
      }
      cursor.hidden=preview||!frame.cursorVisible;
      // Rewind frames already store zero-based display coordinates.
      cursor.style.left=`calc(var(--pad-x) + ${Math.max(0,frame.column)}ch)`;
      cursor.style.top=`calc(var(--pad-y) + ${Math.max(0,frame.row)} * var(--term-line-height))`;
    },
    dispose(){geometry.disconnect();background.remove();text.remove();cursor.remove();term.classList.remove('rewind-recorded-surface');}
  };
}
