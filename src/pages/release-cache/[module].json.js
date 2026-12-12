import {site} from '../../lib/catalog.mjs';
import {releasePages} from '../../lib/release-pages.mjs';
import {cachedReleaseHtml} from '../../lib/release-html.mjs';
export function getStaticPaths(){return site.modules.map(module=>({params:{module:module.slug},props:{module}}));}
export async function GET({props:{module}}) {
  const releases=(await releasePages()).filter(record=>record.module.slug===module.slug).map(({release})=>({...release,html:cachedReleaseHtml(release)}));
  return new Response(JSON.stringify({releases}),{headers:{'Content-Type':'application/json'}});
}
