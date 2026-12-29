// The scenes built from the wallpaper lab (macos/<scene>.html, made by `make lab`) share one adapter: the
// page's own loop never runs, and lockVideo steps the scene with the pointer away.
//
//   hour      the light, held still (LAB_HOUR overrides it)
//   start     seconds the scene runs before the first frame: a moment that looks much like the one 90 s
//             later, found with scout.mjs, so the loop's cross-fade joins two similar pictures
//   open      seconds into the loop at which the video begins: a livelier moment than the quiet one it is joined at
//   blind     skip the drawing during most of a long run-up (the animals live on the CPU; the last 20 s are drawn,
//             for the water and smoke that live on the GPU)
//   quality   how many times the page's own pixel budget to draw
//   patches   the scene's own
//
// Slow waves on the clock (sin(t*.17) and the like, which sway the camera, wind and wandering animals) are
// rounded to whole turns per loop, so they end where they began.
const W = 2 * Math.PI / 90;
const whole = html => html.replace(/\b(sin|cos)\(t\*(\d*\.\d+|\d+)(?=[+\-)*])/g, (all, wave, rate) =>
  rate < .03 ? all : `${wave}(t*${(Math.max(1, Math.round(rate / W)) * W).toFixed(6)}`);
export default (name, { hour, start = 30, open = 0, blind = false, quality = 3.6, patches = [] }) => ({
  sources: [`repo:macos/${name}.html`],
  start,
  open,
  rewrite: whole,
  patches: [
    ['const QUALITY=1;', `const QUALITY=${process.env.LAB_QUALITY || quality};`],
    ['/* read by the menu\'s status line */', `
window.lockVideo = {
  async setup(warm) {
    cancelAnimationFrame(raf); raf=0; loop.paused=true; sky.mode='still'; sky.hour=${process.env.LAB_HOUR || hour};
    const proto=WebGL2RenderingContext.prototype, calls=['drawArrays','drawElements','drawArraysInstanced','drawElementsInstanced'], kept=calls.map(k => proto[k]);
    const draw=on => calls.forEach((k,i) => { proto[k]=on ? kept[i] : () => {}; });
    for (let i=1;i<=warm*60;i++) {
      const dark=${blind} && i>20*60 && i<(warm-20)*60;
      draw(!dark); step(1/60);
      if (i%(dark ? 200 : 20)===0) await new Promise(done => setTimeout(done,dark ? 0 : this.rest));
    }
    draw(true);
    const canvas=desktop.querySelector('.water');
    return canvas.width+'x'+canvas.height;
  },
  rest: 30,
  frame() { step(1/60); },
};`],
    ...patches,
  ],
  adapter: '',
});
