export const allowed = new Set('p div span h1 h2 h3 h4 h5 h6 ul ol li blockquote pre code strong em b i del s a br hr table thead tbody tfoot tr th td img details summary kbd samp sup sub input'.split(' '));
export const blocked = new Set('script style iframe object embed svg math form button select textarea link meta base'.split(' '));

export function releaseContentUrl(value, base, image = false) {
  try {
    const url = new URL(value, base);
    return (image ? url.protocol === 'https:' : ['https:', 'http:', 'mailto:'].includes(url.protocol)) && !url.username && !url.password ? url.href : null;
  } catch { return null; }
}
