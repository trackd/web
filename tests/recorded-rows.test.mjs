import test from 'node:test';
import assert from 'node:assert/strict';
import {recordedCells,glyphPlacement} from '../assets/player/addon/rows.js';

test('RecordedCellWidthsPreserveNerdIconsCombiningClustersAndWideEmoji',()=>{
  assert.deepEqual(recordedCells('A\udb80\udf42e\u0301\u2600\ufe0f','1:1,2:1,2:1,2:2',50),[
    {text:'A',columns:1},{text:'\udb80\udf42',columns:1},{text:'e\u0301',columns:1},{text:'\u2600\ufe0f',columns:2}
  ]);
});

test('RecordedCellWidthsRejectIncompleteOrUnboundedGeometry',()=>{
  for(const [text,map,width] of [
    ['abc','1:1,1:1',30],['abc','1:1,1:1,1:1',20],['a','2:1',10],
    ['a','1:0',10],['a','1:3',30],['a','0:1',10],['a','1:1',Infinity],
    ['a','1:1',4001],['a','1:1,',10]
  ])assert.throws(()=>recordedCells(text,map,width));
});

test('FullGlyphInkFitsItsRecordedAdvanceIncludingLeftOverhang',()=>{
  for(const [available,left,right] of [[8,1,13],[10,-2,14],[9.6,0,9.6],[20,1,12],[8,1.5,15]]){
    const {scale,offset}=glyphPlacement(available,left,right);
    assert.ok(scale>0&&scale<=1);
    assert.ok(-left*scale+offset>=-1e-9,'Left ink remains visible');
    assert.ok(right*scale+offset<=available+1e-9,'Right ink remains visible');
  }
  assert.equal(glyphPlacement(8,0,0),undefined,'Spaces require no ink fitting');
});
