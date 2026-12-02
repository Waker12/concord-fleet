/* Placeholder synth SFX with variation. Every call picks a variant and detunes it a little, so
   repeated fire never sounds identical. A short convolution reverb gives a sense of space.
   In Godot these become several OGG takes per sound on an AudioStreamRandomizer. */
"use strict";
let AC=null,master,verb,nb;
function audio(){
  if(!AC){try{AC=new (window.AudioContext||window.webkitAudioContext)();}catch(e){return null;}
    const comp=AC.createDynamicsCompressor();comp.threshold.value=-16;comp.ratio.value=6;comp.attack.value=.003;comp.release.value=.25;
    master=AC.createGain();master.gain.value=.5;master.connect(comp);comp.connect(AC.destination);
    const conv=AC.createConvolver(),len=AC.sampleRate*1.8,ir=AC.createBuffer(2,len,AC.sampleRate);
    for(let c=0;c<2;c++){const d=ir.getChannelData(c);for(let i=0;i<len;i++)d[i]=(Math.random()*2-1)*Math.pow(1-i/len,2.6)*(i<AC.sampleRate*.01?i/(AC.sampleRate*.01):1);}
    conv.buffer=ir;verb=AC.createGain();verb.gain.value=.3;verb.connect(conv);conv.connect(comp);
    nb=AC.createBuffer(1,AC.sampleRate*2,AC.sampleRate);const d=nb.getChannelData(0);for(let i=0;i<d.length;i++)d[i]=Math.random()*2-1;}
  if(AC.state==='suspended')AC.resume();return AC;
}
const vary=(v,p=.08)=>v*(1+(Math.random()*2-1)*p);
const pick=a=>a[Math.random()*a.length|0];
function route(node,wet){node.connect(master);if(wet>0){const s=AC.createGain();s.gain.value=wet;node.connect(s);s.connect(verb);}}
function envG(t,vol,dur,att=.004){const g=AC.createGain();g.gain.setValueAtTime(.0001,t);g.gain.exponentialRampToValueAtTime(Math.max(vol,.0002),t+att);g.gain.exponentialRampToValueAtTime(.0001,t+dur);return g;}
function filt(type,f0,f1,dur,q,t){const f=AC.createBiquadFilter();f.type=type;const start=vary(f0,.1),end=vary(f1,.1);f.frequency.setValueAtTime(start,t);if(f1!==f0)f.frequency.exponentialRampToValueAtTime(Math.max(20,end),t+dur);f.Q.value=q||1;return f;}
/* oscillator voice: o = {t0, lp, hp, q, wet, att, vib:[rate,depth]} */
function osc(type,f0,f1,dur,vol,o={}){if(!AC)return;const t=AC.currentTime+(o.t0||0),v=AC.createOscillator(),g=envG(t,vol,dur,o.att);
  v.type=type;v.frequency.setValueAtTime(f0,t);v.frequency.exponentialRampToValueAtTime(Math.max(f1,1),t+dur);
  if(o.vib){const l=AC.createOscillator(),lg=AC.createGain();l.frequency.value=o.vib[0];lg.gain.value=o.vib[1];l.connect(lg);lg.connect(v.frequency);l.start(t);l.stop(t+dur+.05);}
  let n=v;if(o.lp){const f=filt('lowpass',o.lp,o.lp2||o.lp,dur,o.q,t);n.connect(f);n=f;}if(o.hp){const f=filt('highpass',o.hp,o.hp,dur,1,t);n.connect(f);n=f;}
  n.connect(g);route(g,o.wet??.2);v.start(t);v.stop(t+dur+.05);}
/* noise voice */
function nz(dur,vol,o={}){if(!AC)return;const t=AC.currentTime+(o.t0||0),s=AC.createBufferSource(),g=envG(t,vol,dur,o.att),f=filt(o.type||'lowpass',o.f0||2000,o.f1||o.f0||2000,dur,o.q,t);
  s.buffer=nb;s.connect(f);f.connect(g);route(g,o.wet??.2);s.start(t,Math.random()*1.5);s.stop(t+dur+.05);}
/* FM ping: inharmonic metallic ring */
function fm(fc,ratio,index,dur,vol,o={}){if(!AC)return;const t=AC.currentTime+(o.t0||0),c=AC.createOscillator(),m=AC.createOscillator(),mg=AC.createGain(),g=envG(t,vol,dur,o.att||.002);
  c.frequency.setValueAtTime(fc,t);if(o.f1)c.frequency.exponentialRampToValueAtTime(o.f1,t+dur);m.frequency.setValueAtTime(fc*ratio,t);mg.gain.setValueAtTime(fc*index,t);mg.gain.exponentialRampToValueAtTime(fc*.01,t+dur);
  m.connect(mg);mg.connect(c.frequency);c.connect(g);route(g,o.wet??.35);c.start(t);m.start(t);c.stop(t+dur+.05);m.stop(t+dur+.05);}
function sustain(dur,o){if(!AC)return null;const t=AC.currentTime,g=AC.createGain();g.gain.setValueAtTime(.0001,t);g.gain.exponentialRampToValueAtTime(o.vol,t+(o.att||.06));g.gain.setValueAtTime(o.vol,t+dur);g.gain.exponentialRampToValueAtTime(.0001,t+dur+(o.rel||.2));route(g,o.wet??.25);return {t,g};}
const crackle=(n,dur,vol,t0=0,f=3000)=>{for(let i=0;i<n;i++)nz(.025,vol*Math.random(),{t0:t0+Math.random()*dur,type:'bandpass',f0:vary(f,.4),q:3,wet:.3});};

const VOICE_GATE=new Map();
function allowVoice(name,minGap=.012,maxActive=6,dur=.28){
  if(!AC)return true;
  const now=AC.currentTime,old=VOICE_GATE.get(name)||{last:-10,ends:[]};
  old.ends=old.ends.filter(t=>t>now);
  if(now-old.last<minGap||old.ends.length>=maxActive){VOICE_GATE.set(name,old);return false;}
  old.last=now;old.ends.push(now+Math.max(.04,dur));VOICE_GATE.set(name,old);return true;
}
const VOICE_DURATION={beam:1.9,mine:2.35,spinal:2.2,warpIn:2.1,horn:2.2,deathL:2.0,klaxon:1.1,cloak:.55,decloak:.45};

const SFX={
  /* small lasers: three different voices */
  pew(){pick([
    ()=>{osc('square',vary(1700),vary(420),.08,.05,{lp:3800});},
    ()=>{osc('sawtooth',vary(2100),vary(600),.07,.045,{lp:4200});nz(.02,.04,{type:'highpass',f0:5000});},
    ()=>{fm(vary(1300),1.41,3,.08,.045,{f1:500,wet:.15});},
  ])();},
  laser(){pick([
    ()=>{osc('sawtooth',vary(1500),vary(300),.16,.07,{lp:3000,q:4});osc('sine',vary(3000),vary(900),.05,.03);},
    ()=>{fm(vary(900),1.5,6,.18,.07,{f1:vary(260)});nz(.03,.05,{type:'highpass',f0:4000});},
    ()=>{osc('triangle',vary(2000),vary(480),.14,.09,{vib:[38,90]});osc('square',vary(1000),vary(300),.06,.025,{lp:2000});},
  ])();},
  /* railgun: capacitor whine, then a sharp crack with a metallic zing and a long tail. Not a drum. */
  railCharge(dur=.42){const d=Math.max(.15,dur);osc('sine',vary(240),vary(2400),d,.035,{vib:[24,40],wet:.1});osc('triangle',vary(480),vary(4800),d,.012,{wet:.1});nz(d,.018,{type:'bandpass',f0:2000,f1:7000,q:6,att:d*.8,wet:.05});},
  railFire(){const zf=vary(pick([3800,4400,5200]),.06);
    nz(.045,.55,{type:'highpass',f0:7000,f1:2500,wet:.1});
    nz(.5,.16,{type:'bandpass',f0:zf,f1:zf*.6,q:22,wet:.5});
    fm(vary(pick([1600,1900,2300])),2.76,7,.55,.06,{wet:.55});
    osc('sine',vary(260),60,.12,.12,{wet:.1});
    nz(.8,.08,{type:'lowpass',f0:1800,f1:200,wet:.7,t0:.02});crackle(4,.25,.08,.03,6000);},
  /* heavy battery: a pitch-dropping "pew-thoom" with grit; laser variant is brighter */
  batteryCharge(dur=.5,laser){osc(laser?'sawtooth':'triangle',vary(320),vary(laser?1600:900),dur,.03,{lp:2600,vib:[18,30],wet:.15});nz(dur,.015,{type:'bandpass',f0:800,f1:3000,q:4,att:dur*.9,wet:.05});},
  batteryFire(laser,w=1){if(w>1.15&&!laser){const p=vary(1,.06)/(.75+w*.25),L=.35+w*.22;osc('sawtooth',480*p,70*p,L,.1+w*.02,{lp:1400/w,q:7,wet:.4});osc('square',230*p,45*p,L*.8,.07,{lp:700});nz(.12+w*.04,.28,{type:'bandpass',f0:2200/w,f1:350,q:2,wet:.3});osc('sine',78*p/w*1.3,22,L+.25,.32+w*.12,{wet:.15});nz(.18,.25*w/2,{type:'lowpass',f0:500,f1:60,t0:.01});nz(.5+w*.3,.07+w*.03,{type:'lowpass',f0:1200,f1:80,wet:.75,t0:.03});return;}
    const p=vary(1,.1);
    if(laser){osc('sawtooth',900*p,180*p,.3,.1,{lp:3200,q:7,wet:.35});osc('square',1800*p,400*p,.12,.04,{lp:4000});osc('sine',120*p,40,.3,.25,{wet:.1});}
    else{osc('sawtooth',560*p,95*p,.3,.12,{lp:1800,q:8,wet:.35});osc('square',280*p,60*p,.24,.08,{lp:900});nz(.14,.3,{type:'bandpass',f0:2600,f1:500,q:2,wet:.3});osc('sine',90*p,30,.42,.38,{wet:.1});}
    nz(.6,.07,{type:'lowpass',f0:1400,f1:150,wet:.7,t0:.03});},
  flakFire(){pick([()=>osc('sine',vary(170),55,.1,.22),()=>{osc('sine',vary(140),50,.12,.2);nz(.04,.1,{type:'bandpass',f0:1200,q:2});}])();},
  flakBurst(){nz(.26,.32,{type:'lowpass',f0:vary(1300),f1:160,wet:.35});osc('sine',vary(120),40,.2,.22);crackle(5,.25,.12,.02,vary(2500,.3));},
  pd(){osc('square',vary(2900,.15),vary(1900,.15),.02,.022,{lp:6000,wet:.05});},
  launch(){pick([
    ()=>{nz(.42,.2,{type:'bandpass',f0:vary(500),f1:vary(3400),q:2.5,wet:.3});osc('sawtooth',vary(90),vary(160),.4,.05,{lp:500});},
    ()=>{nz(.5,.18,{type:'bandpass',f0:vary(380),f1:vary(2600),q:3.5,wet:.35});nz(.08,.12,{type:'highpass',f0:3000});},
  ])();},
  boom(){const v=pick([0,1,2]);nz(vary(.65),.55,{type:'lowpass',f0:vary([1500,1100,2000][v]),f1:110,wet:.45});osc('sine',vary([80,65,95][v]),26,.5,.45,{wet:.1});crackle(6,.5,.1,.05,2200);},
  pop(){nz(.1,.18,{type:'highpass',f0:vary(3200),f1:1300,wet:.3});osc('sine',vary(300),80,.08,.06);},
  zap(){pick([()=>nz(.06,.06,{type:'bandpass',f0:vary(4200),f1:2400,q:5,wet:.2}),()=>fm(vary(2600),3.1,2,.06,.025,{wet:.2})])();},
  hitHull(){nz(.08,.18,{type:'bandpass',f0:vary(1800),f1:600,q:3});fm(vary(900),2.3,4,.15,.03);},
  /* prism beam: power-up chirp, resonant swept body, shimmer, crackle, then a falling release */
  beam(dur=1.8){if(!AC)return;const S=sustain(dur,{vol:.11,att:.08,rel:.25,wet:.35});const t=S.t;
    osc('sine',vary(280),vary(1500),.2,.07,{wet:.3});
    const bp=AC.createBiquadFilter();bp.type='bandpass';bp.Q.value=7;bp.frequency.setValueAtTime(600,t);bp.frequency.exponentialRampToValueAtTime(2200,t+dur);
    const wah=AC.createOscillator(),wg=AC.createGain();wah.frequency.value=vary(5.5);wg.gain.value=380;wah.connect(wg);wg.connect(bp.frequency);
    const base=vary(104,.05);[[base,'sawtooth'],[base*1.502,'sawtooth'],[base*2.003,'square'],[base*.5,'sine']].forEach(([f,ty],i)=>{const o=AC.createOscillator();o.type=ty;o.frequency.setValueAtTime(f,t);o.frequency.linearRampToValueAtTime(f*1.18,t+dur);
      const g=AC.createGain();g.gain.value=[.5,.35,.15,.9][i];o.connect(g);g.connect(i===3?S.g:bp);o.start(t);o.stop(t+dur+.3);});bp.connect(S.g);
    const sh=AC.createOscillator(),sg=AC.createGain(),fl=AC.createOscillator(),flg=AC.createGain();sh.frequency.value=vary(2900);fl.frequency.value=31;flg.gain.value=140;fl.connect(flg);flg.connect(sh.frequency);sg.gain.value=.05;sh.connect(sg);sg.connect(S.g);
    wah.start(t);sh.start(t);fl.start(t);[wah,sh,fl].forEach(o=>o.stop(t+dur+.3));crackle(Math.round(dur*14),dur,.06,.1,5000);
    osc('sine',vary(1400),180,.3,.05,{t0:dur,wet:.4});},
  heal(){const notes=[523,587,659,784,880,1047];const a=pick(notes);osc('sine',a,a,.5,.07,{wet:.5});osc('sine',a*1.5,a*1.5,.45,.04,{t0:.09,wet:.5});osc('triangle',a*2,a*2,.4,.025,{t0:.18,wet:.6});},
  mine(dur=2.2){if(!AC)return;const S=sustain(dur,{vol:.06,wet:.15}),t=S.t;[55,82.4].forEach(f=>{const o=AC.createOscillator();o.type='sawtooth';o.frequency.value=vary(f,.03);const lp=AC.createBiquadFilter();lp.type='lowpass';lp.frequency.value=420;o.connect(lp);lp.connect(S.g);o.start(t);o.stop(t+dur+.3);});crackle(Math.round(dur*10),dur,.08,.1,1600);},
  drone(){pick([()=>osc('square',vary(2400),vary(1000),.05,.025,{lp:4500}),()=>fm(vary(2000),1.5,2,.05,.02)])();},
  clunk(){osc('square',vary(200),80,.08,.08,{lp:700});nz(.08,.1,{type:'lowpass',f0:1200,f1:300});fm(vary(700),2.1,2,.2,.02);},
  shieldBreak(){for(let i=0;i<7;i++)fm(vary(3000,.4),2.9,2,.25,.03,{t0:i*.025,wet:.5});nz(.35,.2,{type:'highpass',f0:5000,f1:1200,wet:.4});osc('sine',260,80,.3,.12);},
  deathS(){nz(.14,.35,{type:'bandpass',f0:vary(1800),f1:300,q:2,wet:.3});osc('sine',vary(200),50,.2,.16);for(let i=0;i<4;i++)fm(vary(2200,.5),2.3,3,.12,.02,{t0:.05+Math.random()*.3,wet:.5});},
  deathM(){SFX.boom();nz(.3,.2,{type:'bandpass',f0:vary(900),f1:200,q:2,t0:.02});for(let i=0;i<5;i++)fm(vary(1800,.5),2.7,3,.15,.02,{t0:.1+Math.random()*.5,wet:.6});},
  deathL(){[0,.18,.34,.5].forEach((t,i)=>{nz(.3,.3,{t0:t,type:'lowpass',f0:1800,f1:200,wet:.4});osc('sine',120-i*12,40,.3,.25,{t0:t});});
    nz(1.8,.7,{t0:.75,type:'lowpass',f0:1200,f1:45,wet:.6});osc('sine',58,18,1.6,.7,{t0:.75});nz(.5,.25,{t0:.75,type:'highpass',f0:2500,f1:600});crackle(10,1.2,.12,.9,1800);},
  launchShip(){nz(.5,.18,{type:'bandpass',f0:vary(260),f1:vary(1600),q:1.6,wet:.4});osc('sine',vary(80),vary(170),.35,.15);fm(vary(500),1.5,2,.3,.03,{wet:.4});},
  build(){osc('square',660,660,.04,.035,{lp:2000});osc('square',990,990,.05,.035,{t0:.07,lp:2000});},
  refit(){[0,1,2,3].forEach(i=>osc('sine',440*Math.pow(1.26,i),440*Math.pow(1.26,i),.25,.05,{t0:i*.07,wet:.6}));nz(.7,.04,{type:'bandpass',f0:3000,f1:6000,q:4,wet:.5});},
  tap(){osc('sine',vary(880,.03),660,.05,.05,{wet:.1});},
  spinal(){osc('sine',55,720,.9,.12,{vib:[12,20],wet:.2});nz(.9,.05,{type:'bandpass',f0:200,f1:3200,q:3,att:.6});
    nz(.2,.8,{t0:.9,type:'highpass',f0:2500,f1:700,wet:.3});fm(1200,2.76,9,.8,.08,{t0:.9,wet:.6});osc('sawtooth',130,28,.6,.3,{t0:.9,lp:700});osc('sine',52,20,1.2,.6,{t0:.9});nz(1.2,.4,{t0:.95,type:'lowpass',f0:900,f1:60,wet:.6});},
  presence(level){if(!AC)return;if(!SFX._pr){const g=AC.createGain();g.gain.value=0;const lp=AC.createBiquadFilter();lp.type='lowpass';lp.frequency.value=180;[36.7,55,73.6].forEach((f,i)=>{const o=AC.createOscillator();o.type=i?'sawtooth':'sine';o.frequency.value=f;const l=AC.createOscillator(),lg=AC.createGain();l.frequency.value=.13+i*.07;lg.gain.value=.6;l.connect(lg);lg.connect(o.frequency);o.connect(lp);o.start();l.start();});lp.connect(g);route(g,.5);SFX._pr=g;}
    SFX._pr.gain.setTargetAtTime(Math.min(.09,level*.06),AC.currentTime,.6);},
  hitM(){nz(.09,.2,{type:'bandpass',f0:vary(1400),f1:500,q:2,wet:.25});osc('sine',vary(180),60,.1,.12);fm(vary(1100,.2),2.3,3,.12,.02,{wet:.3});},
  hitL(){nz(.22,.35,{type:'lowpass',f0:vary(1800),f1:150,wet:.4});osc('sine',vary(95),32,.3,.32);fm(vary(700,.2),2.7,5,.35,.04,{wet:.5});crackle(4,.2,.08,.03,2500);},
  warpIn(d=2){nz(d,.16,{type:'bandpass',f0:120,f1:4200,q:3,att:d*.85,wet:.6});osc('sine',60,900,d,.09,{att:d*.8,wet:.5,vib:[5,6]});osc('sawtooth',35,180,d,.06,{lp:500,lp2:1400,att:d*.8});osc('triangle',220,880,d,.02,{att:d*.9,vib:[9,14],wet:.7});},
  warpBoom(){nz(.12,.6,{type:'highpass',f0:3000,f1:800,wet:.3});osc('sine',vary(70),24,.9,.6,{wet:.3});nz(.9,.35,{type:'lowpass',f0:1400,f1:60,wet:.7});fm(vary(900),1.5,4,.6,.05,{wet:.7});},
  waveCharge(d=1.6){[1,1.25,1.5,2].forEach((m,i)=>osc('triangle',180*m,520*m,d,.03,{t0:i*.08,vib:[7+i*3,8],wet:.4}));nz(d,.03,{type:'bandpass',f0:800,f1:5000,q:6,att:d*.9,wet:.3});},
  waveFire(){osc('sawtooth',vary(420),70,.5,.2,{lp:2200,lp2:300,q:5,wet:.5});nz(.3,.3,{type:'lowpass',f0:3000,f1:200,wet:.5});[1,1.5,2].forEach(m=>osc('sine',520*m,260*m,.7,.04,{wet:.7}));},
  plasma(){fm(vary(320),1.33,6,.35,.08,{f1:vary(900),wet:.4});nz(.2,.15,{type:'bandpass',f0:900,f1:300,q:3,wet:.4});},
  ion(){for(let i=0;i<5;i++)nz(.03,.12,{t0:i*.04+Math.random()*.02,type:'highpass',f0:vary(5000),f1:2000,wet:.3});osc('square',vary(1200),vary(300),.25,.04,{vib:[40,200],lp:3000});},
  hammerCharge(d=2.4){osc('sawtooth',40,160,d,.12,{lp:300,lp2:900,q:6,att:d*.7,wet:.4});osc('sine',80,320,d,.08,{att:d*.8,vib:[6,10]});nz(d,.06,{type:'bandpass',f0:150,f1:1800,q:4,att:d*.9,wet:.4});},
  hammerFire(){nz(.2,.9,{type:'highpass',f0:2500,f1:500,wet:.3});osc('sine',60,18,1.6,.85,{wet:.3});osc('sawtooth',140,30,.9,.35,{lp:800});nz(1.6,.5,{type:'lowpass',f0:1200,f1:40,wet:.8});fm(700,2.76,8,1,.08,{wet:.8});},
  cloak(){osc('sine',1400,300,.5,.04,{vib:[18,60],wet:.6});nz(.4,.05,{type:'bandpass',f0:5000,f1:800,q:5,wet:.6});},
  decloak(){osc('sine',300,1400,.4,.05,{vib:[18,60],wet:.6});nz(.35,.05,{type:'bandpass',f0:800,f1:5000,q:5,wet:.6});},
  klaxon(){[0,.42,.84].forEach(t=>{osc('square',620,620,.18,.05,{t0:t,lp:1800,wet:.4});osc('square',465,465,.18,.05,{t0:t+.2,lp:1800,wet:.4});});},
  horn(foe){const b=foe?55:65.4;[1,1.5,2,1.007].forEach((m,i)=>osc('sawtooth',b*m*.92,b*m,1.8,[.16,.1,.06,.12][i],{t0:.05,lp:300,lp2:1400,q:3,att:.25,wet:.55}));osc('sine',b/2,b/2*.9,1.9,.35,{t0:.05,att:.2,wet:.2});nz(1.6,.12,{t0:.05,type:'lowpass',f0:400,f1:120,att:.3,wet:.6});},
  dome(){osc('triangle',vary(130),vary(200),.6,.08,{vib:[6,6],wet:.6});fm(vary(1200),1.5,1.5,.5,.02,{wet:.6});},
};
// aliases kept for older callers. Gate event calls by name so one weapon volley cannot flood the mix.
SFX.flak=SFX.flakBurst;
for(const name of Object.keys(SFX)){
  if(name==='presence')continue;
  const original=SFX[name];
  if(typeof original!=='function')continue;
  SFX[name]=function(...args){
    const duration=VOICE_DURATION[name]||.28;
    const cap=['boom','deathL','warpBoom','hammerFire'].includes(name)?3:6;
    if(!allowVoice(name,.012,cap,duration))return;
    return original.apply(this,args);
  };
}
window.SFX=SFX;window.audio=audio;
