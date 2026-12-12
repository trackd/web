import {site} from '../lib/catalog.mjs';

export function GET({site: origin}) {
  const base=(process.env.DOCS_BASE_PATH??site.basePath??'').replace(/\/$/,'');
  const sitemap=new URL(base+'/sitemap.xml',origin??site.url).href;
  return new Response(`User-agent: *\nAllow: /\nSitemap: ${sitemap}\n`,{headers:{'Content-Type':'text/plain'}});
}
