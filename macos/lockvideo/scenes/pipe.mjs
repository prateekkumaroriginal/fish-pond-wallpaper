import lab from '../lab.mjs';
export default lab('pipe', { hour: 20.5, start: 114, open: 71, patches: [
  // Four stories a loop: each lasts a third longer, so a round of them (68 s) takes 90 s.
  ['DUR={voyage:17,whale:15,horses:14,castle:16,', 'DUR={voyage:22.8,whale:20.2,horses:18.9,castle:21.6,'],
] });
