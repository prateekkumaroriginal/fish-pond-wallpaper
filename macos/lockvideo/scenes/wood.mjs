import lab from '../lab.mjs';
export default lab('wood', { hour: 20, start: 111, patches: [
  // With the pointer away the lantern wanders; bring it back to the same place every loop.
  ['ux=.5+.30*sin(wander*.17+.6)+.08*sin(wander*.41);uy=.50+.10*sin(wander*.23+1)+.03*sin(wander*.7)',
   'const w=Math.PI/45;ux=.5+.30*sin(wander*2*w+.6)+.08*sin(wander*6*w);uy=.50+.10*sin(wander*3*w+1)+.03*sin(wander*10*w)'],
  // Four of the small lanterns on the stream set off per loop, evenly, each a copy of the one four before it.
  ['ev.boat=rnd(14,26)', 'ev.boat+=22.5'],
  ['boats.push({x,z,a:rnd(TAU),t:0,p:rnd(TAU)})', 'const turn=(boat.n=(boat.n||0)+1)%4*TAU/4;boats.push({x,z,a:turn,t:0,p:turn})'],
  ['if(abs(l-q.t*.55)<.15&&q.t<2){o.x', 'if(false){o.x'],      // ripples do not nudge them
] });
