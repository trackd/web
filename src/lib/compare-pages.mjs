import {readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {parse,renderSync} from 'ultrahtml';
import {querySelectorAll} from 'ultrahtml/selector';

// Split after heading links have been assigned so existing fragments keep
// their original command, version and column, even on a fresh page load.
export function splitComparison(html) {
  const page=parse(html);
  const fragments=new Map();
  const targets=[];
  for(const [side,column] of querySelectorAll(page,'[data-compare-side]').entries()) {
    column.children=column.children.filter(panel=>{
      if(panel.name!=='article'||panel.attributes.class!=='compare-help')return true;
      const {['data-version']:version,['data-command']:command}=panel.attributes;
      if(!Object.hasOwn(panel.attributes,'hidden'))return true;
      delete panel.attributes.hidden;
      if(!fragments.has(command))fragments.set(command,[{},{}]);
      fragments.get(command)[side][version]=renderSync(panel);
      const ids=querySelectorAll(panel,'[id]').map(node=>node.attributes.id);
      targets.push([command,version,side,ids]);
      return false;
    });
  }
  const index=JSON.stringify(targets).replaceAll('<','\\u003c');
  const output=renderSync(page).replace('</body>',`<script type="application/json" id="compare-targets">${index}</script></body>`);
  return {html:output,fragments};
}

export function stageComparisons(root,modules) {
  for(const module of modules) {
    const directory=join(root,module.slug,'compare');
    const path=join(directory,'index.html');
    const {html,fragments}=splitComparison(readFileSync(path,'utf8'));
    for(const [command,panels] of fragments) {
      writeFileSync(join(directory,encodeURIComponent(command.toLowerCase())+'.json'),JSON.stringify(panels));
    }
    writeFileSync(path,html);
  }
}
