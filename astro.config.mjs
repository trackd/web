import {cpSync,existsSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {defineConfig} from 'astro/config';
import {stageAssets, site} from './src/lib/catalog.mjs';
import {stageSharing} from './src/lib/stage-sharing.mjs';
import {restorePlayerAssets,loadPlayerPackage} from './src/lib/player-assets.mjs';
import {prepareReleaseRefresh} from './src/lib/release-refresh.mjs';
import {stageComparisons} from './src/lib/compare-pages.mjs';
import {writeSearchIndex} from './src/lib/site-search.mjs';

restorePlayerAssets();
const player=await loadPlayerPackage();
const origin=process.env.DOCS_SITE_URL ?? site.url ?? 'https://x64.se';
const base=process.env.DOCS_BASE_PATH ?? site.basePath ?? '/';

export default defineConfig({
  output: 'static',
  site: origin,
  base,
  outDir: process.env.DOCS_OUTPUT ?? './output/site',
  publicDir: './.generated/public',
  integrations: [{
    name:'documentation-inputs',
    hooks:{
      'astro:config:setup':async()=>{
        stageAssets(process.cwd(),site,player);
        const designer=process.env.FULLSCREEN_DESIGNER_DIST;
        if(designer) {
          const published=resolve(designer);
          if(!['index.html','app.mjs','browser/Designer.wasm'].every(file=>existsSync(join(published,file)))) {
            throw new Error('FULLSCREEN_DESIGNER_DIST must point to the published fullscreen Designer wwwroot.');
          }
          const target='./.generated/public/fullscreen/designer';
          cpSync(published,target,{recursive:true});
          cpSync(resolve("src/assets/fullscreen-designer.png"),join(target,"designer-logo.png"));
          const index=join(target,'index.html');
          const canonical=new URL(base.replace(/\/$/,'')+'/fullscreen/designer/',origin).href;
          const html=readFileSync(index,'utf8');
          const assets=base.replace(/\/$/,'')+'/assets';
          writeFileSync(join(target,'app.html'),html.replace('</head>',[
            `  <link rel="canonical" href="${canonical}">`,
            `  <link rel="stylesheet" href="${assets}/designer-embed.css">`,
            `  <script src="${assets}/designer-embed.js"></script>`,
            '</head>'
          ].join('\n')));
          // Astro owns the public index. Keep the WASM bundle beside the embedded app.
          for(const suffix of ['','.br','.gz']) rmSync(index+suffix,{force:true});
        }
        await stageSharing(process.cwd(),site);
      },
      'astro:build:done':({dir})=>{
        const output=fileURLToPath(dir);
        stageComparisons(output,site.modules);
        prepareReleaseRefresh(output);
        writeSearchIndex(output,base);
      }
    }
  }]
});
