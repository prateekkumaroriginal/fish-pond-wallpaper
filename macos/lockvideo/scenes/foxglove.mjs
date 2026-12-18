// Foxglove: a fox and two cubs in a highland meadow. The scene steps itself with advance(dt) and draws
// with render(); its own loop is cancelled.
//
// Its light runs a 380 s day: in 90 s it would change too much for the loop's ends to meet. The sun is
// held at one moment of that day (FOXGLOVE_SUN, seconds into the cycle, default a warm late afternoon)
// while everything else (the foxes, hare, birds, grass, petals) keeps the scene's own clock.
const SUN = Number(process.env.FOXGLOVE_SUN || 110);
export default {
  sources: ['~/PRATEEK/projects/notes/foxglove.html', 'repo:macos/foxglove.html'],
  patches: [
    // The page caps the drawing buffer at about 2.1 million pixels; let it reach 3840x2160.
    ['sqrt(2112000/(w*h))', 'sqrt(8294400/(w*h))'],
    // lights() reads the day from t; read it from the held moment instead.
    ['const orbit=(t/CYCLE+.135)*TAU', `const orbit=(${SUN}/CYCLE+.135)*TAU`],
  ],
  adapter: `window.lockVideo = {
  setup(warm) { cancelAnimationFrame(raf); window.step(warm); return canvas.width + 'x' + canvas.height; },
  frame() { advance(1 / 60); render(); },
};`,
};
