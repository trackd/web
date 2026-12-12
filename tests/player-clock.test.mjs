import test from 'node:test';
import assert from 'node:assert/strict';
import {attachImages} from '../assets/player/addon/images.js';

test('OverlayResumesAfterAnInternalSeekAndTracksOutputWithoutAPaintTick',()=>{
  const saved={document:globalThis.document,requestAnimationFrame:globalThis.requestAnimationFrame,cancelAnimationFrame:globalThis.cancelAnimationFrame};
  const pending=new Map(),events=new Map(),seen=[];
  let sequence=0,time=0,controller;
  const element=()=>({style:{},classList:{add(){}},cloneNode:element,appendChild(){},insertBefore(){},querySelector(){return null;},replaceChildren(){},remove(){}});
  globalThis.document={createElement:element};
  globalThis.requestAnimationFrame=callback=>{pending.set(++sequence,callback);return sequence;};
  globalThis.cancelAnimationFrame=id=>pending.delete(id);
  const emit=(name,value)=>{for(const handler of events.get(name)??[])handler(value);};
  const paint=()=>{const callbacks=[...pending.values()];pending.clear();for(const callback of callbacks)callback();};
  try{
    const term=element();
    const player={el:{querySelector:()=>term},getCurrentTime:()=>time,addEventListener(name,handler){if(!events.has(name))events.set(name,[]);events.get(name).push(handler);}};
    controller=attachImages(player,{columns:80,rows:24,assets:{},frames:[0,1,2,3].map(time=>({time,images:[]}))},'https://example.invalid/',frame=>seen.push(frame.time));
    paint();
    emit('playing');time=1;paint();
    emit('pause');emit('seeked');paint();
    // asciinema resumes internal resize seeks with timing, without playing.
    time=2;emit('timing',{time,rate:1});paint();
    assert.ok(pending.size>0,'The animation loop resumes from the clock rate');
    // Output must update the overlay even before the next browser paint tick.
    time=3;emit('output','terminal output');
    assert.deepEqual(seen,[0,1,2,3]);
  }finally{
    controller?.dispose();
    for(const [name,value] of Object.entries(saved)){if(value===undefined)delete globalThis[name];else globalThis[name]=value;}
  }
});
