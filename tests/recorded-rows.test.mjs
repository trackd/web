import test from 'node:test';
import assert from 'node:assert/strict';
import {recordedCells,glyphPlacement,glyphWhitespace} from '../assets/player/addon/rows.js';
import {powerlineShape} from '../assets/player/addon/powerline.js';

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

test('IconsBorrowBlankPaddingBeforeAnyUniformScaling',()=>{
  const cells=[{text:' ',columns:1},{text:'\uf07c',columns:1},{text:'\u2009',columns:1},{text:'a',columns:1}];
  assert.deepEqual(glyphWhitespace(cells,1),{before:.5,after:.5});
  assert.deepEqual(glyphWhitespace(cells,2),{before:0,after:0});
  const fitted=glyphPlacement(6,1,7,3,3);
  assert.equal(fitted.scale,1,'Available padding keeps the icon at its natural proportions');
  assert.ok(-1+fitted.offset>=-3);
  assert.ok(7+fitted.offset<=9);
  assert.equal(glyphPlacement(6,1,7).scale,.75,'Constrained icons use a uniform scale');
});

test('PowerlineCapsAndCutoutsHaveFontIndependentGeometry',()=>{
  for(const glyph of ['\ue0b0','\ue0b2','\ue0b4','\ue0b6','\ue0d6','\ue0d7'])assert.ok(powerlineShape(glyph)?.path);
  assert.equal(powerlineShape('\ue0d7').fillRule,'evenodd');
  assert.equal(powerlineShape('a'),undefined);
});
