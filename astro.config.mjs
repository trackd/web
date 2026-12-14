import {cpSync,existsSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {join,resolve} from 'node:path';
import {defineConfig} from 'astro/config';
import {stageAssets, site} from './src/lib/catalog.mjs';
import {stageSharing} from './src/lib/stage-sharing.mjs';
import {restorePlayerAssets,loadPlayerPackage} from './src/lib/player-assets.mjs';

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
          if(!existsSync(join(published,'index.html'))||!existsSync(join(published,'_framework','blazor.webassembly.js'))) {
            throw new Error('FULLSCREEN_DESIGNER_DIST must point to the published Fullscreen Designer wwwroot.');
          }
          const target='./.generated/public/fullscreen/designer';
          cpSync(published,target,{recursive:true});
          const index=join(target,'index.html');
          const canonical=new URL(base.replace(/\/$/,'')+'/fullscreen/designer/',origin).href;
          const html=readFileSync(index,'utf8').replace(/\s*<meta name="robots" content="noindex">/,'');
          writeFileSync(index,html.replace('</head>',`  <link rel="canonical" href="${canonical}">\n</head>`));
          // Compressed copies of the original standalone page contain the old metadata.
          for(const suffix of ['.br','.gz']) rmSync(index+suffix,{force:true});
        }
        await stageSharing(process.cwd(),site);
      }
    }
  }]
});
