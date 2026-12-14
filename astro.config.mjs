import {cpSync,existsSync} from 'node:fs';
import {join,resolve} from 'node:path';
import {defineConfig} from 'astro/config';
import {stageAssets, site} from './src/lib/catalog.mjs';
import {stageSharing} from './src/lib/stage-sharing.mjs';
import {restorePlayerAssets,loadPlayerPackage} from './src/lib/player-assets.mjs';

restorePlayerAssets();
const player=await loadPlayerPackage();

export default defineConfig({
  output: 'static',
  site: process.env.DOCS_SITE_URL ?? site.url ?? 'https://x64.se',
  base: process.env.DOCS_BASE_PATH ?? site.basePath ?? '/',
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
          cpSync(published,'./.generated/public/fullscreen/designer',{recursive:true});
        }
        await stageSharing(process.cwd(),site);
      }
    }
  }]
});
