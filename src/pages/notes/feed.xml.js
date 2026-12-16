import {site} from '../../lib/catalog.mjs';
import {releasePages} from '../../lib/release-pages.mjs';
import {notesFeed} from '../../lib/release-render.mjs';
export async function GET({site:origin}) {
  const base=(process.env.DOCS_BASE_PATH??site.basePath??'').replace(/\/$/,'');
  return new Response(notesFeed(site,await releasePages(),origin??site.url,base),{headers:{'Content-Type':'application/rss+xml'}});
}
