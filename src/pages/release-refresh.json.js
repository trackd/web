import {site} from '../lib/catalog.mjs';
import {releasePages} from '../lib/release-pages.mjs';
import {releaseCacheSignature} from '../lib/release-data.mjs';
import {releasePagePath} from '../lib/releases-api.mjs';
export async function GET() {
  const records=await releasePages();
  const base=(process.env.DOCS_BASE_PATH??site.basePath??'').replace(/\/$/,'');
  const manifest={
    version:2,sourceCommit:process.env.GITHUB_SHA??'',origin:process.env.DOCS_SITE_URL??site.url,base,
    title:site.title,description:site.description,
    modules:site.modules.map(({slug,name,repository})=>({slug,name,repository})),
    posts:site.posts.filter(post=>!post.draft).map(({slug,title,date,summary})=>({slug,title,date,summary})),
    lists:[...site.modules,...site.snapshots].map(module=>({slug:module.slug,path:module.path.replace(/^\//,'')+'/releases/index.html'})),
    releasePaths:records.map(({module,release})=>releasePagePath(module,release.tag).replace(/^\//,'')+'index.html'),
    signature:releaseCacheSignature(records),checkedAt:new Date().toISOString()
  };
  return new Response(JSON.stringify(manifest),{headers:{'Content-Type':'application/json'}});
}
