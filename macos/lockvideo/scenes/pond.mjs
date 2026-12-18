// Pond: the koi pond. It runs its own requestAnimationFrame loop on performance.now, so it is left to
// run and render.mjs's virtual clock is stepped exactly 1/60 s a frame.
//
// The sky stands still at one hour (POND_HOUR, default a bright afternoon) instead of following the clock,
// with no rain and no sound, and the passing-cloud dimming (a slow wave on the clock) is held off so the
// light at the loop's end is the light at its start. The taskbar, hint and windows are hidden.
const HOUR = Number(process.env.POND_HOUR || 14.5);
export default {
  sources: ['repo:extension/renderer/pond.html'],
  patches: [
    // The page draws at most 1.5x and 2560 pixels wide, and bakes the pond bed at most 2304 wide; draw at 2x.
    ['render=Math.min(dpr,1.5,2560/width)', 'render=dpr'],
    ['Math.min(width*render,2304)', 'Math.min(width*render,3840)'],
    ['sky.cloud=motion.matches ? 0 : smooth(.62,.86,drift);', 'sky.cloud=0;'],
  ],
  css: '#taskbars,#hint,#window,.hint,.window,.taskbar,.art{display:none!important}',
  adapter: `window.lockVideo = {
  async setup(warm) {
    sky.mode = 'still'; sky.hour = kept = ${HOUR}; sky.rain = false; sky.wet = 0;
    // Wait for the layout and the shaders, which compile in the background. The clock does not move while
    // waiting, so the scene is the same however long that takes (render.mjs relies on that to resume).
    for (let i = 0; i < 1500 && !(width && pondSetup()); i++) await new Promise(r => setTimeout(r, 20));
    if (!pondGL.programs) return 'no WebGL programs' + (pondGL.failed ? ' (failed)' : '');
    for (let i = 0; i < warm * 60; i++) { lockTick(1000 / 60); if (i % 10 === 9) await new Promise(r => setTimeout(r, 30)); }
    return pondGL.canvas.width + 'x' + pondGL.canvas.height;
  },
  frame() { lockTick(1000 / 60); },
};`,
};
