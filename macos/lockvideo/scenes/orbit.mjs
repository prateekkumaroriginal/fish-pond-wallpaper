// Orbit: the Void Strike ringed planet. Every moving part of the scene is a function of one time t, so the
// copy rendered here is made exactly periodic over the loop (90 s): each rate is rounded to a whole number of
// turns per loop, and the two things that drift without ever repeating (the cloud bands and the ring's
// clumps) are blended from one turn of the loop into the next over the last 30 s, inside the shader. The
// loop's 3 s video cross-fade then joins two identical frames, so the planet, its moons and rocks never
// show twice.
//
// The sun is held at the game's own fixed sun (19:18), no comets are sent, the belt has its first-day
// fragment count, and the pointer stays at rest. The page's tick() is not used: lockVideo drives the camera
// and draws directly, at t = frame / 60.
const W = '(2*Math.PI/90)';
export default {
  sources: ['repo:macos/orbit.html'],
  patches: [
    // The page caps the drawing buffer at 3024x1964 worth of pixels; let it reach 3840x2160.
    ['maxPixels:3024*1964', 'maxPixels:3840*2160'],
    // Camera: whole turns per loop (2, 3 or 4), each close to the page's own rate.
    ['yawRate:.147', `yawRate:2*${W}`],
    ['tiltRate:.24', `tiltRate:3*${W}`],
    ['rollRate:.2', `rollRate:3*${W}`],
    ['distanceRate:.201', `distanceRate:3*${W}`],
    ['horizontalRate:.19', `horizontalRate:3*${W}`],
    ['verticalRate:.27', `verticalRate:4*${W}`],
    // The planet, sky and rings are one full-screen pass, heavy at 4K: draw it in strips, each sent to the
    // GPU on its own, so no single piece of GPU work runs long enough for macOS to cut it short (which loses
    // the WebGL context). The picture is the same.
    ['if (pass===planet) { gl.depthFunc(gl.ALWAYS); gl.drawArrays(gl.TRIANGLES,0,3); }',
     'if (pass===planet) { gl.depthFunc(gl.ALWAYS); gl.enable(gl.SCISSOR_TEST); const strip=Math.ceil(height/8); for (let y=0;y<height;y+=strip) { gl.scissor(0,y,width,strip); gl.drawArrays(gl.TRIANGLES,0,3); gl.flush(); } gl.disable(gl.SCISSOR_TEST); }'],
    // Shaders share LIGHTING: give them the loop.
    ['const float MOON_SPEED = 0.091;', 'const float MOON_SPEED = 0.091;\nconst float LOOP_T = 90.;\nconst float LOOP_W = 6.28318530718 / LOOP_T;\nconst float LOOP_BLEND = 30.;'],
    // Rocks and dust: one turn per loop round the planet (the page's rates are 0.07 to 0.1 rad/s), and
    // tumbling at 5 and 10 turns per loop (the page's 0.37 and 0.68 rad/s).
    ['float a=orbit.x+t*RING_SPEED*pow(2.45/orbit.y,1.5);', 'float a=orbit.x+t*LOOP_W*max(1.,floor(RING_SPEED*pow(2.45/orbit.y,1.5)/LOOP_W+.5));'],
    ['mat2 A=spin(orbit.x*27.+t*.37),B=spin(t*.68+orbit.z*76.);', 'mat2 A=spin(orbit.x*27.+t*5.*LOOP_W),B=spin(t*10.*LOOP_W+orbit.z*76.);'],
    // Clouds: the page's flow at its own speed, on a clock that runs 0..90 s and is blended into the next
    // turn over the last 30 s, so the cloud field at 90 s is the one at 0 s.
    ['// Cloud colour in rgb, cloud-top height in a.\nvec4 weatherAt', 'float ct;\n// Cloud colour in rgb, cloud-top height in a.\nvec4 weatherAt'],
    ['.06*sin(lat*19.+t*.27)', '.06*sin(lat*19.+ct*.27)'],
    ['vec4 weather(vec3 p) {', 'vec4 weatherOnce(vec3 p) {'],
    ['- t*CLOUD_SPEED + PI', '- ct*CLOUD_SPEED + PI'],
    ['vec3 moonSurface(vec3 normal', `vec4 weather(vec3 p) {
  float u = mod(t, LOOP_T), w = smoothstep(LOOP_T - LOOP_BLEND, LOOP_T, u);
  ct = u;
  vec4 here = weatherOnce(p);
  if (w > 0.) { ct = u - LOOP_T; here = mix(here, weatherOnce(p), w); }
  return here;
}

vec3 moonSurface(vec3 normal`],
    // Moons: one and three turns per loop (the page's 0.091 and 0.218 rad/s).
    ['float a = j==0 ? t*MOON_SPEED-.45 : t*MOON_SPEED*2.4+2.69;', 'float a = j==0 ? t*LOOP_W-.45 : t*LOOP_W*3.+2.69;'],
    // The ring's clumps shear at every radius; blended into the next turn like the clouds.
    ['float clump = noiseAt(vec2(atan(ringPoint.x,ringPoint.z)*227.-t*19./pow(r,1.5),r*426.));',
     `float ringU = mod(t, LOOP_T), ringA = atan(ringPoint.x,ringPoint.z)*227., shear = 19./pow(r,1.5);
    float clump = mix(noiseAt(vec2(ringA-ringU*shear,r*426.)), noiseAt(vec2(ringA-(ringU-LOOP_T)*shear,r*426.)), smoothstep(LOOP_T-LOOP_BLEND, LOOP_T, ringU));`],
    // The sun's glint round the limb: three breaths per loop (the page's 0.22 rad/s).
    ['sin(t*.22)', 'sin(t*3.*LOOP_W)'],
  ],
  css: '#desktop{background:#01040a}',
  adapter: `window.lockVideo = {
  n: 0,
  setup(warm) {
    loop.paused = true; cancelAnimationFrame(frame); frame = 0;
    sky.mode = 'still'; sky.hour = state.kept = 19.3; state.sun = sunAt(19.3); world.days = 0;
    resize();
    this.n = Math.round(warm * 60);
    for (let i = 0; i <= this.n; i++) { setView(i / 60, 0, 0); exposureNow(1 / 60); }   // let the eye adapt
    glCanvas.dataset.ready = 'true';
    return glCanvas.width + 'x' + glCanvas.height;
  },
  frame() {
    const t = ++this.n / 60;
    world.time = state.elapsed = t;
    setView(t, 0, 0);
    state.draw(state.view, state.sun, fragmentCount(), exposureNow(1 / 60));
  },
};`,
};
