import lab from '../lab.mjs';
const START = 84;
export default lab('lake', { hour: 9, start: START, open: 26, patches: [
  // One hunt and one avalanche per loop, so the bank is empty, between two herds, at both of its ends.
  ['nextHunt=rnd(95,160)', 'nextHunt=90'],
  ['nextAv=rnd(80,130)', 'nextAv=90'],
  // The clouds drift and never repeat. Over the loop's second half their shapes are blended into the ones it began
  // with, inside the noise they are made from: they slowly re-form instead of showing double in the cross-fade.
  ['float den(vec3 p){vec3 q=p*.085+vec3(T*.016,0.,T*.004);', `
 vec2 cloudN(vec3 p,float T){vec3 q=p*.085+vec3(T*.016,0.,T*.004);return vec2(n3(q*vec3(.8,1.1,.8))*.60+n3(q*2.1+5.)*.32,n3(q*5.1+vec3(0,T*.03,0))*.40+n3(q*11.3)*.27+n3(q*24.)*.18+n3(q*53.)*.11);}
 float den(vec3 p){float turn=smoothstep(40.,90.,T-${START}.);vec2 cn=cloudN(p,T);if(turn>0.)cn=mix(cn,cloudN(p,T-90.),turn);`],
  ['float b=n3(q*vec3(.8,1.1,.8))*.60+n3(q*2.1+5.)*.32;', 'float b=cn.x;'],
  ['float er=n3(q*5.1+vec3(0,T*.03,0))*.40+n3(q*11.3)*.27+n3(q*24.)*.18+n3(q*53.)*.11;', 'float er=cn.y;'],
] });
