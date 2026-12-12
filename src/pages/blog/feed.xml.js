import {site} from '../../lib/catalog.mjs';
import {releaseUpdates,newestUpdates} from '../../../assets/updates-data.js';

export async function GET({site: origin}) {
  const base=(process.env.DOCS_BASE_PATH??site.basePath??'').replace(/\/$/,'');
  const url=path=>new URL(base+path,origin??site.url).href;
  const escape=value=>String(value).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;');
  const request=(endpoint,options)=>fetch(endpoint,{...options,headers:{...options.headers,...(process.env.GH_TOKEN?{Authorization:`Bearer ${process.env.GH_TOKEN}`}:{})}});
  const releases=await releaseUpdates(site.modules,request);
  if(releases.unavailable.length)console.warn('RSS could not check GitHub releases for: '+releases.unavailable.join(', '));
  const posts=site.posts.filter(post=>!post.draft).map(post=>({...post,date:post.date+'T00:00:00Z',url:url(`/blog/${post.slug}/`)}));
  const items=newestUpdates([...posts,...releases.items]).slice(0,100).map(item=>`<item><title>${escape(item.title)}</title><link>${escape(item.url)}</link><guid>${escape(item.url)}</guid><pubDate>${new Date(item.date).toUTCString()}</pubDate><description>${escape(item.summary)}</description></item>`).join('');
  return new Response(`<?xml version="1.0" encoding="UTF-8"?><rss version="2.0"><channel><title>${escape(site.title)} blog</title><link>${escape(url('/blog/'))}</link><description>${escape(site.description)}</description><language>en</language>${items}</channel></rss>`,{headers:{'Content-Type':'application/rss+xml'}});
}
