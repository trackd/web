import {releasePages,releaseCacheSignature} from '../lib/release-pages.mjs';
export async function GET() {
  return new Response(JSON.stringify({signature:releaseCacheSignature(await releasePages()),checkedAt:new Date().toISOString()}),{headers:{'Content-Type':'application/json'}});
}
