function escapeAttribute(text){return text.replaceAll('&','&amp;').replaceAll('"','&quot;').replaceAll('<','&lt;').replaceAll('>','&gt;');}
function headingText(html){return html.replace(/<[^>]*>/g,'').replace(/&amp;/g,'&').replace(/&lt;/g,'<').replace(/&gt;/g,'>').replace(/&quot;/g,'"').replace(/&#39;|&apos;/g,"'").trim();}
export function linkHeadings(html) {
  const ids=new Set([...html.matchAll(/\bid="([^"]+)"/g)].map(match=>match[1]));
  return html.replace(/(<main\b[^>]*>)([\s\S]*?)(<\/main>)/g,(_,open,content,close)=>open+content.replace(/<h([1-6])\b([^>]*)>([\s\S]*?)<\/h\1>/g,(heading,level,attributes,body,offset)=>{
    if(body.includes('heading-anchor'))return heading;
    const text=headingText(body);
    let id=attributes.match(/\bid="([^"]+)"/)?.[1];
    if(!id){const stem=text.normalize('NFKD').toLowerCase().replace(/[^\p{L}\p{N}]+/gu,'-').replace(/^-|-$/g,'')||'section';id=stem;let suffix=2;while(ids.has(id))id=`${stem}-${suffix++}`;ids.add(id);attributes+=` id="${escapeAttribute(id)}"`;}
    // Keep fragment targets stable, but offer permalinks only for article sections.
    // A page title already has the page URL; navigation/card headings are links themselves.
    const before=content.slice(0,offset);
    const inLink=before.lastIndexOf('<a ')>before.lastIndexOf('</a>');
    const linkable=/\bdata-heading-links(?:="true")?(?=\s|>)/.test(open)&&level!=='1'&&!inLink&&!/<a\b/i.test(body);
    const anchor=linkable?`<a class="heading-anchor" href="#${escapeAttribute(encodeURIComponent(id))}" aria-label="Link to ${escapeAttribute(text)}" title="Link to this section">#</a>`:'';
    return `<h${level}${attributes}>${body}${anchor}</h${level}>`;
  })+close);
}
