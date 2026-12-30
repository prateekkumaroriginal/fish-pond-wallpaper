import lab from '../lab.mjs';
// One avalanche every 90 s, at 70, 160, 250 ...: left to chance, it could be running where the loop is joined.
export default lab('volcano', { hour: 17.5, start: 210, patches: [
  ['pfNext=rnd(110,190)', 'pfNext+=90'],
] });
