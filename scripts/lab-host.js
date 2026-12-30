
/* ---------- The wallpaper's own part ---------- */
/* Stands in for the wallpaper lab's page (ui.js in the notes repo): one scene fills the desktop, and the
   app drives it through the bridge pond.html answers (pondPointer, pondLeave, pondPause, pondFps,
   pondVolume, pondSettings, pondAction). The window takes no mouse events, so the app forwards the pointer. */

/* How much sharper than the lab's own pixel budget to draw. The lock-screen render raises it. */
const QUALITY=1;
const clockHour=() => { const now=new Date(); return now.getHours()+now.getMinutes()/60; };
const fit=(canvas,density) => { canvas.width=max(2,round(desktop.clientWidth*density)); canvas.height=max(2,round(desktop.clientHeight*density)); };
const desktop=document.getElementById('desktop'), motion=matchMedia('(prefers-reduced-motion: reduce)');
const loop={paused:false,fpsCap:60,painted:0}, sky={mode:'still',hour:10.4}, pond={fed:0,school:[]};
const clamped=(value,low,high,other) => clamp(Number.isFinite(value) ? value : other,low,high);
let raf=0, last=0, frameRate=0, errors=0, scale=null;

/* Takes the place of the lab's Governor, which takes a 30 fps cap for a slow machine. This one measures
   against the cap. Like the lab's it lowers the resolution only after two slow spells in a row, never below
   half, and puts it back when even half made no difference (something else was slowing the machine). It tries a
   step back up after a quiet minute; each time that turns out too much it waits longer before the next try. */
function Governor(E,megapixels,changed) {
  const most=megapixels*QUALITY, least=most*.5;
  let budget=most, sum=0, count=0, slow=0, quiet=0, wait=60, hold=0, before=0, from=most, rose=false;
  const set=value => { budget=value; slow=quiet=0; changed(); };
  scale={get budget() { return budget; },reset() { sum=count=slow=before=0; },frame(gap) {
    if (gap>250) { sum=count=0; return; }
    sum+=gap;
    if (++count<150) return;
    const mean=sum/count, seconds=sum/1000, target=1000/min(loop.fpsCap,60);
    sum=count=0; hold=max(0,hold-seconds);
    if (before) {
      if (mean<before*.86) before=0;
      else if (budget>least) { set(max(least,budget*.78)); return; }     /* one step may be too little to show */
      else { before=0; hold=120; set(from); return; }
    }
    if (mean>target*1.32) {
      quiet=0;
      if (++slow<2 || hold || budget<=least) return;
      if (rose) wait=min(wait*2,1800);
      rose=false; before=mean; from=budget; set(max(least,budget*.78));
    } else {
      slow=0; quiet+=seconds;
      if (rose && quiet>20) { rose=false; wait=60; }
      if (budget<most && quiet>wait) { rose=true; set(min(most,budget/.78)); }
    }
  }};
  return {get k() { return min(E.D,sqrt(budget*1e6/max(1,E.W*E.H))); },tick() {}};
}

/* The scenes play straight into the audio context's destination; this puts the volume setting before it. */
let level=1, master=null;
const Context=window.AudioContext || window.webkitAudioContext;
window.AudioContext=class extends Context {
  constructor(...options) { super(...options); master=this.createGain(); master.gain.value=level*level; master.connect(super.destination); }
  get destination() { return master || super.destination; }
};

const S=SCENES[0], P={x:0,y:0,in:false,down:false,vx:0,vy:0,moved:false,still:0,sp:0,t0:0}, timers=[];
const E={get W() { return desktop.clientWidth; },get H() { return desktop.clientHeight; },get D() { return min(devicePixelRatio||1,2); },
  hour:sky.hour,ptr:P,stage:desktop,snd:Sound(),
  canvas() { const c=document.createElement('canvas'); c.className='water'; desktop.append(c); return c; },
  later(seconds,run) { timers.push([seconds,run]); }};
let scene=null, time=0, wide=0, high=0, priorX=0, priorY=0, startX=0, startY=0, far=0, sound=false;

/* A wallpaper is left running for days: if the GPU drops the page or the scene fails, start it again. */
function startAgain(reason) {
  if (reason) console.error(reason);
  cancelAnimationFrame(raf); raf=0; scene=null; errors++;
  setTimeout(() => location.reload(),4000);
}
function step(dt) {
  const ease=min(1,dt*18);
  P.vx+=((P.x-priorX)/dt-P.vx)*ease; P.vy+=((P.y-priorY)/dt-P.vy)*ease; P.sp=hypot(P.vx,P.vy);
  P.still=P.sp<40 ? P.still+dt : 0; priorX=P.x; priorY=P.y;
  if (sky.mode==='clock') sky.hour=clockHour();
  else if (sky.mode==='lapse') sky.hour=(sky.hour+dt*24/150)%24;
  E.hour=sky.hour; time+=dt;
  for (let i=timers.length;i--;) { timers[i][0]-=dt; if (timers[i][0]<=0) timers.splice(i,1)[0][1](); }
  scene.frame(time,dt); P.moved=false;
}
function queue() {
  if (!raf && scene && !loop.paused && !document.hidden && !motion.matches) raf=requestAnimationFrame(paint);
}
function paint(now) {
  raf=0;
  if (!scene || loop.paused) return;
  if (loop.fpsCap<60 && now-loop.painted<1000/loop.fpsCap-4) { queue(); return; }
  loop.painted=now;
  const gap=now-last; last=now;
  if (gap>0 && gap<250) frameRate+=(1000/gap-frameRate)*(frameRate ? .05 : 1);
  try { if (gap>0) { step(clamp(gap/1000,.001,.08)); scale?.frame(gap); } } catch (error) { startAgain(error); return; }
  queue();
}
/* One frame outside the loop, for a change made while it stands still. */
const still=() => { if (scene && !raf) try { E.hour=sky.hour; scene.frame(time,1e-4); } catch (error) { startAgain(error); } };
function resize() {
  const w=desktop.clientWidth, h=desktop.clientHeight;
  if (!scene || w<2 || h<2) return;
  wide=w; high=h; scene.resize(); still();
}
function watchDensity() {
  matchMedia(`(resolution: ${devicePixelRatio}dppx)`).addEventListener('change',() => { resize(); watchDensity(); },{once:true});
}
function hush() {
  E.snd.live=!loop.paused; E.snd.fade();
  if (!AC) return;
  if (sound && !loop.paused) AC.resume(); else setTimeout(() => { if (!sound || loop.paused) AC.suspend(); },900);
}

window.pondPointer=(x,y,down) => {
  P.x=x; P.y=y;
  if (!P.in) { priorX=x; priorY=y; }
  P.in=P.moved=true;
  if (P.down) far=max(far,hypot(x-startX,y-startY));
  if (!scene) return;
  if (down && !P.down) {
    P.down=true; P.still=0; P.t0=time; startX=x; startY=y; far=0; scene.down?.(x,y);
  } else if (!down && P.down) {
    P.down=false; scene.up?.(x,y,far);
    if (far<8 && time-P.t0<.35) scene.click?.(x,y);
  }
};
window.pondLeave=() => { if (P.down) { P.down=false; scene?.up?.(P.x,P.y,far); } P.in=false; };
window.pondPause=value => {
  const paused=Boolean(value);
  if (paused===loop.paused) return;
  loop.paused=paused; hush();
  if (paused) { cancelAnimationFrame(raf); raf=0; } else { last=performance.now(); queue(); }
};
window.pondFps=value => {
  const cap=clamped(Number(value),10,120,60);
  if (cap!==loop.fpsCap) { loop.fpsCap=cap; scale?.reset(); }     /* frames at the old rate say nothing about the new one */
};
window.pondVolume=value => { level=clamped(value,0,1,1); if (master) master.gain.setTargetAtTime(level*level,AC.currentTime,.15); };
window.pondSettings=(follow,lapse,hour,rain,on) => {
  sky.mode=lapse ? 'lapse' : follow ? 'clock' : 'still';
  if (sky.mode==='still') sky.hour=clamped(hour,0,23.95,10.4); else if (sky.mode==='clock') sky.hour=clockHour();
  if (Boolean(on)!==sound) { sound=Boolean(on); E.snd.set(sound,S.bed); hush(); }
  if (loop.paused || motion.matches) still();
};
window.pondAction=() => {};
window.pond=pond; window.sky=sky;     /* read by the menu's status line */
window.pondReport=() => ({gl:renderer,rate:round(frameRate),paused:loop.paused,fps:loop.fpsCap,hour:+sky.hour.toFixed(1),
  budget:scale && +scale.budget.toFixed(2),t:+time.toFixed(1),errors,sound:AC?.state});

let renderer='';
try {
  scene=S.make(E); resize();
  const canvas=desktop.querySelector('.water'), gl=canvas.getContext('webgl2'), info=gl.getExtension('WEBGL_debug_renderer_info');
  renderer=String(gl.getParameter(info ? info.UNMASKED_RENDERER_WEBGL : gl.RENDERER));
  canvas.addEventListener('webglcontextlost',event => { event.preventDefault(); startAgain('the GPU context was lost'); });
  canvas.dataset.ready='true';
  new ResizeObserver(() => { if (desktop.clientWidth!==wide || desktop.clientHeight!==high) resize(); }).observe(desktop);
  document.addEventListener('visibilitychange',() => { last=performance.now(); queue(); });
  motion.addEventListener('change',queue);
  watchDensity(); last=performance.now(); queue();
} catch (error) {
  console.error(error); scene=null; errors++;
  if (!desktop.querySelector('.water')) E.canvas();
  desktop.dataset.fallback='true';
}
