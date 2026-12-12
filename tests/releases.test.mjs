import {test} from 'node:test';
import assert from 'node:assert/strict';
import {fetchReleases, fetchRelease, releaseEndpoint, releasePagePath} from '../assets/releases-api.js';

test('release requests use current public GitHub data without a stored cache or credentials', async () => {
  let count = 0;
  const request = async (url, options) => {
    assert.equal(url, 'https://api.github.com/repos/trackd/TextMate/releases?per_page=30&page=1');
    assert.equal(options.cache, 'no-store');
    assert.equal(options.credentials, 'omit');
    assert.equal(options.headers.Accept, 'application/vnd.github.full+json');
    assert.equal(options.headers.Authorization, undefined);
    return new Response(JSON.stringify([{name: `Edited ${++count}`, tag_name: 'v1', body: 'Notes', html_url: 'https://github.com/trackd/TextMate/releases/tag/v1', published_at: '2026-12-12T12:00:00Z'}]), {headers: {Link: '<https://api.github.com/repos/trackd/TextMate/releases?page=2>; rel="next"'}});
  };
  assert.equal((await fetchReleases('https://github.com/trackd/TextMate', 1, request)).releases[0].name, 'Edited 1');
  const edited = await fetchReleases('https://github.com/trackd/TextMate', 1, request);
  assert.equal(edited.releases[0].name, 'Edited 2');
  assert.equal(edited.hasMore, true);
});

test('release links use dedicated pages with a reader fallback for unbuilt tags',()=>{
  assert.equal(releasePagePath({slug:'fullscreen'},'v0.5.0'),'/fullscreen/releases/v0.5.0/');
  assert.equal(releasePagePath({slug:'fullscreen',releaseTags:['v0.5.0']},'v0.6.0'),'/fullscreen/releases/read/?tag=v0.6.0');
  assert.equal(releasePagePath({slug:'TextMate'},'feature/v1'),'/TextMate/releases/feature/v1/');
  assert.throws(()=>releasePagePath({slug:'../outside'},'v1'),/Invalid release page/);
});

test('a dedicated release page loads the current tag directly and handles missing releases',async()=>{
  const result=await fetchRelease('https://github.com/trackd/TextMate','feature/v1',async(url,options)=>{
    assert.equal(url,'https://api.github.com/repos/trackd/TextMate/releases/tags/feature%2Fv1');
    assert.equal(options.cache,'no-store');
    assert.equal(options.headers.Accept,'application/vnd.github.full+json');
    return new Response(JSON.stringify({tag_name:'feature/v1',html_url:'https://github.com/trackd/TextMate/releases/tag/feature/v1',body_html:'<h2>Edited notes</h2>'}));
  });
  assert.equal(result.html,'<h2>Edited notes</h2>');
  await assert.rejects(fetchRelease('https://github.com/trackd/TextMate','missing',async()=>new Response('{}',{status:404})),/not found/);
  await assert.rejects(fetchRelease('https://github.com/trackd/TextMate',''),/Choose a release tag/);
});

test('release pagination, empty repositories, prereleases and missing notes are supported', async () => {
  assert.match(releaseEndpoint('https://github.com/trackd/fullscreen/', 2), /page=2$/);
  assert.deepEqual(await fetchReleases('https://github.com/trackd/fullscreen', 1, async () => new Response('[]')), {releases: [], hasMore: false});
  const result = await fetchReleases('https://github.com/trackd/fullscreen', 1, async () => new Response(JSON.stringify([
    {draft: true}, {tag_name: 'v2-rc1', body: null, prerelease: true, html_url: 'https://github.com/trackd/fullscreen/releases/tag/v2-rc1'}
  ])));
  assert.equal(result.releases.length, 1);
  assert.equal(result.releases[0].prerelease, true);
  assert.equal(result.releases[0].body, '');
});

test('release failures are actionable and returned links stay on the configured repository', async () => {
  await assert.rejects(fetchReleases('https://github.com/trackd/TextMate', 1, async () => new Response('{}', {status: 403})), /limiting requests/);
  await assert.rejects(fetchReleases('https://github.com/trackd/TextMate', 1, async () => new Response('{}')), /unexpected release response/);
  await assert.rejects(fetchReleases('https://github.com/trackd/TextMate', 1, async () => new Response('[{"html_url":"javascript:alert(1)"}]')), /unexpected release link/);
  assert.throws(() => releaseEndpoint('https://example.com/trackd/TextMate'), /Invalid/);
});
