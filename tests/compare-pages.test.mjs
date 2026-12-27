import assert from 'node:assert/strict';
import test from 'node:test';
import {parse} from 'ultrahtml';
import {querySelector,querySelectorAll} from 'ultrahtml/selector';
import {splitComparison} from '../src/lib/compare-pages.mjs';
import {linkHeadings} from '../src/lib/headings.mjs';

test('comparison keeps the selected help and preserves links to the other versions',()=>{
  const column=active=>`<section data-compare-side>${['1.0','2.0'].flatMap(version=>['Get-A','Get-B'].map(command=>
    `<article class="compare-help" data-command="${command}" data-version="${version}" ${version===active&&command==='Get-A'?'':'hidden'}>
      <h2>${command}</h2><h3>Syntax</h3><pre>${command} ${version}</pre></article>`)).join('')}</section>`;
  const original=linkHeadings(`<html><body><main data-heading-links="true">${column('2.0')}${column('1.0')}</main></body></html>`);
  const {html,fragments}=splitComparison(original);
  const page=parse(html);
  const visible=querySelectorAll(page,'.compare-help');
  assert.deepEqual(visible.map(panel=>panel.attributes['data-version']),['2.0','1.0']);
  assert.ok(!html.includes('Get-B 1.0'));
  const targets=JSON.parse(querySelector(page,'#compare-targets').children[0].value);
  const originalPanels=querySelectorAll(parse(original),'.compare-help');
  for(const [name,version,side,ids] of targets) {
    const restored=parse(fragments.get(name)[side][version]);
    const expected=originalPanels.slice(side*4,side*4+4).find(panel=>
      panel.attributes['data-command']===name&&panel.attributes['data-version']===version);
    assert.deepEqual(ids,querySelectorAll(expected,'[id]').map(node=>node.attributes.id));
    assert.deepEqual(ids,querySelectorAll(restored,'[id]').map(node=>node.attributes.id));
    assert.equal(querySelector(restored,'.compare-help').attributes.hidden,undefined);
  }
  assert.equal(targets.length,6);
});
