import {test} from 'node:test';
import assert from 'node:assert/strict';
import {linkHeadings} from '../src/lib/headings.mjs';
test('HeadingLinksKeepExistingIdsAndResolveDuplicateTitles',()=>{
  const html=linkHeadings('<main data-heading-links="true"><h1 id="overview">Hello</h1><h2>Examples</h2><h2>Examples</h2><h3>A &amp; B</h3></main>');
  assert.match(html,/<h1 id="overview">Hello<\/h1>/);assert.doesNotMatch(html,/href="#overview"/);assert.match(html,/href="#examples"/);assert.match(html,/id="examples-2"/);assert.match(html,/id="a-b"/);
  assert.equal(linkHeadings(html),html);
});
test('HeadingLinksAvoidNestedAnchorsAndLeaveNavigationAlone',()=>{
  const html=linkHeadings('<aside><h3>Commands</h3></aside><main data-heading-links="true"><a href="/module/"><h3>Module</h3></a><h3><a href="/other/">Other</a></h3><h2>More</h2></main>');
  assert.match(html,/<aside><h3>Commands<\/h3><\/aside>/);assert.match(html,/<h3 id="module">Module<\/h3>/);assert.equal((html.match(/heading-anchor/g)??[]).length,1);
});
test('LandingAndModuleHeadingsKeepTargetsWithoutPermalinkControls',()=>{
  const html=linkHeadings('<main id="main"><h1>Module title</h1><h2 id="examples">Explore the commands</h2><h3><a href="/command/">Command</a></h3></main>');
  assert.doesNotMatch(html,/heading-anchor/);
  assert.match(html,/id="examples"/);
});
