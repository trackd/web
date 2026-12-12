import {site} from '../../lib/catalog.mjs';

export function GET({site: origin}) {
  const base=(process.env.DOCS_BASE_PATH??site.basePath??'').replace(/\/$/,'');
  const url=path=>new URL(base+path,origin??site.url).href;
  const escape=value=>String(value).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;');
  const items=site.posts.filter(post=>!post.draft).map(post=>`<item><title>${escape(post.title)}</title><link>${escape(url(`/blog/${post.slug}/`))}</link><guid>${escape(url(`/blog/${post.slug}/`))}</guid><pubDate>${new Date(post.date+'T00:00:00Z').toUTCString()}</pubDate><description>${escape(post.summary)}</description></item>`).join('');
  return new Response(`<?xml version="1.0" encoding="UTF-8"?><rss version="2.0"><channel><title>${escape(site.title)} blog</title><link>${escape(url('/blog/'))}</link><description>${escape(site.description)}</description><language>en</language>${items}</channel></rss>`,{headers:{'Content-Type':'application/rss+xml'}});
}
