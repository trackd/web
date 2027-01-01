import {site} from '../lib/catalog.mjs';
import {releasePages} from '../lib/release-pages.mjs';
import {releasePagePath} from '../lib/releases-api.mjs';
import {libraryIndex} from '../lib/library.mjs';

export async function GET({site: origin}) {
  const base=(process.env.DOCS_BASE_PATH??site.basePath??'').replace(/\/$/,'');
  const paths=['/','/about/','/notes/',...site.posts.filter(post=>!post.draft).map(post=>`/notes/${post.slug}/`)];
  if(process.env.FULLSCREEN_DESIGNER_DIST) paths.push('/fullscreen/designer/');
  paths.push(...libraryIndex().map(page=>page.path));
  for(const module of [...site.modules,...site.snapshots]) {
    paths.push(`${module.path}/`);
    if(module.isLatest)paths.push(`/${module.slug}/releases/`);
    for(const command of module.commands) paths.push(`${module.path}/cmdlets/${command.help.name.toLowerCase()}/`);
  }
  paths.push(...(await releasePages()).map(({module,release})=>releasePagePath(module,release.tag)));
  const escape=value=>value.replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/"/g,'&quot;');
  const urls=[...new Set(paths)].map(path=>`<url><loc>${escape(new URL(base+path,origin??site.url).href)}</loc></url>`).join('');
  return new Response(`<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">${urls}</urlset>`,{headers:{'Content-Type':'application/xml'}});
}
