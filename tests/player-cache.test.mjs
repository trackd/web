import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import {loadFreshPlayer} from '../assets/player/addon/cache-bootstrap.js';

const config = {worker: '/docs/player-cache-worker.js', scope: '/docs/', entry: 'https://example.com/docs/assets/player/addon/index.js', style: '/docs/assets/player/addon/player.css', files: ['/docs/assets/player/addon/images.js', '/docs/assets/player/addon/player.css']};
function browser(t, serviceWorker) {
  const saved = new Map(['navigator','document','fetch'].map(key => [key, Object.getOwnPropertyDescriptor(globalThis,key)]));
  t.after(() => { for (const [key, descriptor] of saved) { if (descriptor) Object.defineProperty(globalThis,key,descriptor); else delete globalThis[key]; } });
  const appended = [];
  Object.defineProperty(globalThis, 'navigator', {value: serviceWorker ? {serviceWorker} : {}, configurable:true});
  globalThis.document = {createElement: tag => ({tag}), head: {append(element) { appended.push(element); element.onload(); }}};
  return appended;
}
test('player startup waits for cache control and keeps public asset URLs static', async t => {
  let ready;
  const appended = browser(t, {controller: {}, ready: new Promise(resolve => { ready = resolve; }), register: async (url, options) => {
    assert.equal(url, config.worker);
    assert.deepEqual(options, {scope: '/docs/', updateViaCache: 'none'});
  }});
  globalThis.fetch = () => { throw Error('A controlled page should use the worker for asset requests.'); };
  const loading = loadFreshPlayer(config);
  await Promise.resolve();
  assert.equal(appended.length, 0, 'No CSS or module may load before worker activation');
  ready();
  await loading;
  assert.deepEqual(appended.map(element => element.tag), ['link','script']);
  assert.equal(appended[0].href, config.style);
  assert.equal(appended[1].src, config.entry);
});
test('restricted browsers refresh the whole dependency cache before loading the entry', async t => {
  const appended = browser(t);
  const fetched = [];
  globalThis.fetch = async (url, options) => {
    assert.equal(appended.length, 0);
    assert.equal(options.cache, 'reload');
    fetched.push(url);
    return new Response('fresh source');
  };
  await loadFreshPlayer(config);
  assert.deepEqual(fetched, config.files);
  assert.equal(appended[1].src, config.entry);
});
test('worker revalidates nested addon imports, fonts, recordings and normal navigation', async () => {
  const listeners = new Map(), requests = [];
  vm.runInNewContext(readFileSync(new URL('../assets/player/addon/cache-worker.js', import.meta.url), 'utf8'), {
    URL, self: {registration: {scope: 'https://example.com/docs/'}, addEventListener: (name, handler) => listeners.set(name,handler)},
    fetch: async (request, options) => { requests.push([request.url,options.cache]); }
  });
  for (const path of ['assets/player/addon/images.js','assets/player/addon/fonts/fonts.css','assets/player/addon/fonts/font.ttf','documentation/fullscreen/demo.rewind','fullscreen/']) {
    let result;
    listeners.get('fetch')({request: {url:'https://example.com/docs/'+path,method:'GET',mode:path.endsWith('/')?'navigate':'cors'}, respondWith: promise => { result=promise; }});
    await result;
  }
  assert.equal(requests.length,5);
  assert.ok(requests.every(([,cache])=>cache==='no-cache'));
  listeners.get('fetch')({request: {url:'https://example.com/docs/assets/player/3.19.0/asciinema-player.min.js',method:'GET',mode:'cors'}, respondWith:()=>assert.fail('Version-pinned vendor assets need no forced revalidation')});
  listeners.get('fetch')({request: {url:'https://external.example/file',method:'GET',mode:'cors'}, respondWith:()=>assert.fail('Do not intercept external resources')});
});
