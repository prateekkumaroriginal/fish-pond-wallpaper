import lab from '../lab.mjs';
export default lab('dragon', { hour: 21, start: 117, patches: [
  // The dragon's own route and the wave along its body, in whole turns per loop: it ends in the pose it began in.
  ['const a=t*.40,', 'const a=t*6*Math.PI/45,'],
  ['sin(a*1.7+.8)', 'sin(a*10/6+.8)'],
  ['ph+=dt*(1.6+V.len(hv)*.55)', 'ph+=dt*40*Math.PI/45'],
] });
