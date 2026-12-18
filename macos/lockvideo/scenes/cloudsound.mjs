// Cloudsound: whales and terns among floating islands. The scene steps itself with advance(dt) and draws
// with render(); its own loop is cancelled.
export default {
  sources: ['repo:macos/cloudsound.html', '~/PRATEEK/projects/notes/cloudsound.html'],
  patches: [
    // The page caps the drawing buffer at about 2.2 million pixels; let it reach 3840x2160.
    ['sqrt(2180000/(w*h))', 'sqrt(8294400/(w*h))'],
  ],
  adapter: `window.lockVideo = {
  setup(warm) { cancelAnimationFrame(raf); window.step(warm); return canvas.width + 'x' + canvas.height; },
  frame() { advance(1 / 60); render(); },
};`,
};
