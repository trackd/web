import {test} from 'node:test';
import assert from 'node:assert/strict';
import {helpBlocks,inlineHelp} from '../src/lib/help-text.mjs';

test('PreserveAuthoredParagraphsAndUnwrapProseLines',()=>{
  assert.deepEqual(helpBlocks(['First wrapped\r\nline.\r\n\r\nSecond paragraph.','Third paragraph.']),[
    {kind:'paragraph',text:'First wrapped line.'},{kind:'paragraph',text:'Second paragraph.'},{kind:'paragraph',text:'Third paragraph.'}
  ]);
});
test('RenderNavigationListsWithoutRewritingItems',()=>{
  assert.deepEqual(helpBlocks('Navigation:\n\n- Up/Down: move.\n- q: quit.\n  This stops playback.\n\nMore help.'),[
    {kind:'paragraph',text:'Navigation:'},{kind:'list',items:['Up/Down: move.','q: quit. This stops playback.']},{kind:'paragraph',text:'More help.'}
  ]);
});
test('InlineCodeRemainsTextAndOtherMarkupIsNotInterpreted',()=>{
  assert.deepEqual(inlineHelp('Use `Get-Thing` <script>alert(1)</script>.'),[
    {code:false,text:'Use '},{code:true,text:'Get-Thing'},{code:false,text:' <script>alert(1)</script>.'}
  ]);
  assert.deepEqual(inlineHelp('An unmatched ` stays literal.'),[{code:false,text:'An unmatched ` stays literal.'}]);
  assert.deepEqual(helpBlocks(null),[]);
});
