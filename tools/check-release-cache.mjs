import {appendFileSync} from 'node:fs';
import {site} from '../src/lib/catalog.mjs';
import {releasePages,releaseCacheSignature} from '../src/lib/release-pages.mjs';

const signature=releaseCacheSignature(await releasePages());
const url=new URL((site.basePath??'/').replace(/\/$/,'')+'/release-cache.json',site.url);
const response=await fetch(url,{cache:'no-store',signal:AbortSignal.timeout(15000)});
if(!response.ok&&response.status!==404)throw new Error('Could not compare the published release cache.');
const previous=response.ok?await response.json():null;
const changed=signature!==previous?.signature;
if(process.env.GITHUB_OUTPUT)appendFileSync(process.env.GITHUB_OUTPUT,`changed=${changed}\n`);
console.log(changed?'Release notes changed; publish a fresh cache.':'Release notes are unchanged; skip the site build.');
