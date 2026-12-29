import lab from '../lab.mjs';
export default lab('planet', { hour: 10, start: 60, patches: [
  // The planet turns once in 114 s and its moons in 140 and 74 s; turn each exactly once per loop.
  ['om=V.mix(om,[0,.055,0],1-exp(-dt*.9))', 'om=V.mix(om,[0,Math.PI/45,0],1-exp(-dt*.9))'],
  ['s:.165,v:.045,', 's:.165,v:Math.PI/45,'],
  ['s:.062,v:-.085,', 's:.062,v:-Math.PI/45,'],
] });
