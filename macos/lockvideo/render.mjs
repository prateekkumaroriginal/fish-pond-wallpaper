// node render.mjs <prepared .html> <out.mov> <seconds> [warmup seconds]
// Renders a page made by prepare.mjs to a 3840x2160, 60 fps intermediate: headless Chrome on Metal, a
// 1920x1080 viewport at device scale 2, one JPEG screenshot per frame piped to ffmpeg.
//
// The page's own clock never runs. Before any of its scripts, performance.now, Date and
// requestAnimationFrame are replaced by a virtual clock that only moves when lockTick(ms) is called, and
// Math.random is seeded, so a render depends on nothing but the page. The scene's adapter (injected by
// prepare.mjs) exposes window.lockVideo = {setup(warmup) -> "WxH", frame()}: setup warms the scene up and
// reports the drawing buffer size, frame advances exactly 1/60 s and draws.
import puppeteer from 'puppeteer-core';
import { spawn } from 'node:child_process';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const direct = resolve(process.argv[1]) === fileURLToPath(import.meta.url);      // scout.mjs borrows the clock
const [file, out, secs, warm = '30'] = process.argv.slice(2);
if (direct && (!file || !out || !secs)) { console.error('usage: node render.mjs <page.html> <out.mov> <seconds> [warmup]'); process.exit(2); }
const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';

export const VIRTUAL_CLOCK = `(() => {
  let now = 0, id = 0;
  const queue = new Map(), RealDate = Date, EPOCH = 1781960400000;   // a fixed date; no scene reads it for light
  Object.defineProperty(performance, 'now', { value: () => now, configurable: true });
  class VirtualDate extends RealDate {
    constructor(...a) { if (a.length) super(...a); else super(EPOCH + now); }
    static now() { return EPOCH + now; }
  }
  window.Date = VirtualDate;
  window.requestAnimationFrame = callback => { queue.set(++id, callback); return id; };
  window.cancelAnimationFrame = handle => { queue.delete(handle); };
  window.lockTick = ms => {
    now += ms;
    const due = [...queue.values()]; queue.clear();
    for (const callback of due) callback(now);
  };
  let seed = 0x2f6b1a3d;                                                // mulberry32
  Math.random = () => { seed = (seed + 0x6d2b79f5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
})();`;

export const CHROME_LAUNCH = {
  executablePath: CHROME, headless: true, protocolTimeout: 3_600_000,
  args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist', '--hide-scrollbars', '--mute-audio',
    '--disable-background-timer-throttling', '--disable-renderer-backgrounding'],
};
const HOLD = 30;            // frames held back from ffmpeg, so frames drawn just before a lost GPU context can be dropped
const RETRIES = 12;         // GPU contexts lost in a row (a context is lost when the Mac runs short of memory) before giving up

// A fresh browser with the scene warmed up and stepped through `skip` frames, ready to draw frame `skip`.
// Everything runs on the virtual clock and the seeded random numbers, so this is the same state as before.
async function open(skip) {
  const browser = await puppeteer.launch(CHROME_LAUNCH);
  const page = await browser.newPage();
  await page.setViewport({ width: 1920, height: 1080, deviceScaleFactor: 2 });
  page.on('pageerror', e => { console.log('PAGE EXCEPTION:', e.message); });
  let warnings = 0;
  page.on('console', m => {
    if (m.type() === 'error' || (m.type() === 'warn' && warnings++ < 3)) console.log('console.' + m.type() + ':', m.text());
  });
  await page.evaluateOnNewDocument(VIRTUAL_CLOCK);
  await page.evaluateOnNewDocument(`addEventListener('webglcontextlost', () => { window.lockLost = true; }, true);`);
  await page.goto('file://' + resolve(file), { waitUntil: 'load' });
  await new Promise(r => setTimeout(r, 1500));                         // images decode, layout settles
  const size = await page.evaluate(`lockVideo.setup(${Number(warm)})`);
  console.log('canvas', size);
  if (size !== '3840x2160') { await browser.close(); throw new Error(`canvas is ${size}, not 3840x2160`); }
  // In small batches with a pause, so the GPU's queue never piles up (a long queue can lose the context again).
  for (let i = 0; i < skip; i += 10) {
    await page.evaluate(`for (let k = 0; k < ${Math.min(10, skip - i)}; k++) lockVideo.frame()`);
    await new Promise(r => setTimeout(r, 30));
  }
  if (skip) console.log('replayed', skip, 'frames');
  return { browser, page };
}

async function render() {
let failed = false, session = null;
try {
  const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', '60', '-c:v', 'mjpeg', '-i', '-',
    '-c:v', 'hevc_videotoolbox', '-q:v', '80', '-tag:v', 'hvc1', '-pix_fmt', 'yuv420p', out], { stdio: ['pipe', 'inherit', 'inherit'] });
  const write = async buf => { if (!ff.stdin.write(buf)) await new Promise(r => ff.stdin.once('drain', r)); };
  const n = Math.round(Number(secs) * 60), t0 = Date.now(), held = [];
  let written = 0, retries = 0;
  session = await open(0);
  for (let i = 0; i < n;) {
    let lost = false, buf;
    try {
      lost = await session.page.evaluate('lockVideo.frame(); window.lockLost === true');
      if (!lost) buf = await session.page.screenshot({ type: 'jpeg', quality: 97 });
    } catch (error) { console.log('frame', i, 'failed:', error.message); lost = true; }
    if (lost) {
      if (++retries > RETRIES) throw new Error('the GPU context was lost too often');
      const wait = Math.min(120, 15 * retries);
      console.log('lost the GPU context at frame', i, '- dropping', held.length, 'held frames, waiting', wait, 's, then starting over from frame', written);
      held.length = 0; i = written;
      await session.browser.close().catch(() => {});
      await new Promise(r => setTimeout(r, wait * 1000));             // give the memory a chance to come back
      session = await open(written);
      continue;
    }
    held.push(buf); i++;
    if (i % 300 === 0) retries = 0;
    if (held.length > HOLD) { await write(held.shift()); written++; }
    if (i % 300 === 0) console.log(i, '/', n, ((Date.now() - t0) / 1000).toFixed(0) + 's');
  }
  if (await session.page.evaluate('window.lockLost === true')) throw new Error('the GPU context was lost at the very end');
  for (const buf of held) { await write(buf); written++; }
  ff.stdin.end();
  const code = await new Promise(r => ff.on('close', r));
  if (code !== 0) throw new Error('ffmpeg exited ' + code);
  console.log('done', written, 'frames in', ((Date.now() - t0) / 1000).toFixed(0) + 's');
} catch (error) {
  console.error(error.message); failed = true;
} finally {
  await session?.browser.close().catch(() => {});
}
process.exit(failed ? 1 : 0);
}
if (direct) await render();
