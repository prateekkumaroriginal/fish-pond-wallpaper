// node scout.mjs <prepared .html> <out dir> [from] [to] [step]
// Looks for a good place to start a lab scene's loop. Runs the scene small and fast, keeps a thumbnail every
// half second, and compares each 3 s stretch with the one 90 s later: those two are what make.sh cross-fades.
// Prints the best starts ("start" in scenes/<scene>.mjs) and writes sheet.jpg, one picture every <step> s.
import puppeteer from 'puppeteer-core';
import { mkdirSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { CHROME_LAUNCH, VIRTUAL_CLOCK } from './render.mjs';
const [file, out, from = '20', to = '300', every = '6'] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
const browser = await puppeteer.launch(CHROME_LAUNCH), page = await browser.newPage();
await page.setViewport({ width: 1920, height: 1080, deviceScaleFactor: .25 });
page.on('pageerror', e => console.log('PAGE EXCEPTION:', e.message));
page.on('console', m => m.type() === 'error' && console.log('console.error:', m.text()));
await page.evaluateOnNewDocument(VIRTUAL_CLOCK);
await page.goto('file://' + resolve(file), { waitUntil: 'load' });
await new Promise(r => setTimeout(r, 1000));
await page.evaluate(`lockVideo.rest=4; lockVideo.setup(${from})`);
const result = await page.evaluate(async (from, to, every) => {
  const w = 192, h = 108, c = document.createElement('canvas'); c.width = w; c.height = h;
  const g = c.getContext('2d', { willReadFrequently: true }), shots = [], water = document.querySelector('.water');
  const cols = 8, tw = 384, th = 216, cells = Math.floor((to - from) / every), sheet = document.createElement('canvas');
  sheet.width = cols * tw; sheet.height = Math.ceil(cells / cols) * th; const s = sheet.getContext('2d'); s.font = '20px sans-serif';
  for (let i = 0; i < (to - from) * 2; i++) {
    lockVideo.frame(); g.drawImage(water, 0, 0, w, h);
    if (i % (every * 2) === 0) { const k = i / every / 2, x = k % cols * tw, y = Math.floor(k / cols) * th; s.drawImage(water, x, y, tw, th); s.fillStyle = '#fff'; s.fillText(from + i / 2, x + 6, y + 22); }
    shots.push(g.getImageData(0, 0, w, h).data);
    for (let k = 1; k < 30; k++) lockVideo.frame();
    await new Promise(r => setTimeout(r, 4));
  }
  const gap = (a, b) => { let sum = 0; for (let i = 0; i < a.length; i++) if (i % 4 < 3) sum += (a[i] - b[i]) ** 2; return Math.sqrt(sum / (w * h * 3)); };
  const starts = [];
  for (let i = 0; i + 186 < shots.length; i++) { let sum = 0; for (let k = 0; k <= 6; k++) sum += gap(shots[i + k], shots[i + 180 + k]) / 7; starts.push([from + i / 2, +sum.toFixed(2)]); }
  return { starts, sheet: sheet.toDataURL('image/jpeg', .88) };
}, +from, +to, +every);
writeFileSync(out + '/sheet.jpg', Buffer.from(result.sheet.split(',')[1], 'base64'));
writeFileSync(out + '/starts.json', JSON.stringify(result.starts));
const sorted = [...result.starts].sort((a, b) => a[1] - b[1]), best = [];
for (const s of sorted) if (best.length < 6 && best.every(b => Math.abs(b[0] - s[0]) > 4)) best.push(s);
console.log(file, 'best', best.map(b => b.join(':')).join(' '), ' median', sorted[sorted.length >> 1][1]);
await browser.close();
