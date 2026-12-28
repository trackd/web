import {site} from '../lib/catalog.mjs';
import {catalogSearchIndex} from '../lib/site-search.mjs';

export function GET() {
  const base=(process.env.DOCS_BASE_PATH??site.basePath??'').replace(/\/$/,'');
  return new Response(JSON.stringify(catalogSearchIndex(site,base,{designer:Boolean(process.env.FULLSCREEN_DESIGNER_DIST)})),{headers:{'Content-Type':'application/json; charset=utf-8'}});
}
