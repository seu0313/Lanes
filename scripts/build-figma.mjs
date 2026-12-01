import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { build } from 'esbuild';

const id = process.env.FIGMA_PLUGIN_ID ?? '1903478162609078126';
if (!/^\d+$/.test(id)) throw new Error('FIGMA_PLUGIN_ID must be the numeric ID from the Figma development manifest.');
const dist = 'dist/figma';
await mkdir(dist, { recursive: true });
const [ui, template] = await Promise.all([
  build({ entryPoints: ['figma/ui.ts'], bundle: true, format: 'iife', write: false, target: 'es2020' }),
  readFile('figma/ui.html', 'utf8'),
  build({ entryPoints: ['figma/main.ts'], bundle: true, format: 'iife', outfile: dist + '/main.js', target: 'es2020' }),
]);

const manifest = {
  name: 'Motion Studio Importer', id, api: '1.0.0', editorType: ['figma'],
  main: 'main.js', ui: 'ui.html', documentAccess: 'dynamic-page',
  networkAccess: { allowedDomains: ['none'] },
};
await Promise.all([
  writeFile(dist + '/manifest.json', JSON.stringify(manifest, null, 2) + '\n'),
  writeFile(dist + '/ui.html', template.replace('<!-- script -->',
    () => '<script>' + ui.outputFiles[0].text.replaceAll('</script', '<\\/script') + '</script>')),
]);
console.log('Figma importer built in ' + dist);
