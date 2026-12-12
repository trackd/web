import {defineConfig} from 'astro/config';
import {stageAssets, site} from './src/lib/catalog.mjs';
import {stageSharing} from './src/lib/stage-sharing.mjs';

export default defineConfig({
  output: 'static',
  site: process.env.DOCS_SITE_URL ?? site.url ?? 'https://x64.se',
  base: process.env.DOCS_BASE_PATH ?? site.basePath ?? '/',
  outDir: process.env.DOCS_OUTPUT ?? './dist',
  publicDir: './.generated/public',
  integrations: [{name:'documentation-inputs',hooks:{'astro:config:setup':async()=>{stageAssets();await stageSharing(process.cwd(),site);}}}]
});
