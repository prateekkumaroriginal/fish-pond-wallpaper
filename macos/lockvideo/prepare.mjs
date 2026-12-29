// node prepare.mjs <scene> <out.html>
// Writes a patched copy of a scene's page for render.mjs. The page itself is never changed. Each patch in
// scenes/<scene>.mjs must match exactly once, so a page that has moved on fails loudly instead of rendering
// the wrong thing. Every page also gets CSS that hides the pointer and stops CSS transitions (they run on
// the wall clock), and the scene's adapter, which defines window.lockVideo for render.mjs.
// SOURCE=<path> renders another copy of the page.
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const [name, out] = process.argv.slice(2);
if (!name || !out) { console.error('usage: node prepare.mjs <scene> <out.html>'); process.exit(2); }
const here = dirname(fileURLToPath(import.meta.url)), repo = join(here, '..', '..');
const scene = (await import(join(here, 'scenes', name + '.mjs'))).default;
const source = process.env.SOURCE || scene.sources.map(p => p.replace(/^~/, process.env.HOME).replace(/^repo:/, repo + '/')).find(existsSync);
if (!source) { console.error('no source page found for', name, 'in', scene.sources.join(', ')); process.exit(1); }
let html = readFileSync(source, 'utf8');
for (const [find, replace] of scene.patches) {
  const count = html.split(find).length - 1;
  if (count !== 1) { console.error(`patch matched ${count} times in ${source}:\n  ${find.slice(0, 120)}`); process.exit(1); }
  html = html.replace(find, () => replace);
}
if (scene.rewrite) html = scene.rewrite(html);
const css = `<style>*,*::before,*::after{transition:none!important;animation:none!important;cursor:none!important}
canvas{opacity:1!important}${scene.css || ''}</style>`;
const close = (text, tag, insert) => { const i = text.lastIndexOf(tag); if (i < 0) throw new Error('no ' + tag); return text.slice(0, i) + insert + text.slice(i); };
html = close(html, '</head>', css + '\n');
html = close(html, '</body>', `<script>\n${scene.adapter}\n</script>\n`);
writeFileSync(out, html);
console.log('prepared', name, 'from', source);
