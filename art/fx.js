/* Effects engine. Every effect is short and readable: lines and dots, additive glow, no bloom.
   Godot: Line2D for bolts/beams/rails, GPUParticles2D for sparks/smoke/debris, AnimatedSprite2D
   or shader for flashes and shield ripples. */
"use strict";
(()=>{
const {WC,rnd,bake}=window.R2;
const V=v=>typeof v==='function'?v():v;
class FX{
  constructor(){this.t=0;this.q=[];this.bolts=[];this.beams=[];this.parts=[];this.flashes=[];this.missiles=[];this.charges=[];this.chunks=[];this.shake=0;this.loud=false;this.reduce=matchMedia('(prefers-reduced-motion: reduce)').matches;}
  at(dt,fn){this.q.push({at:this.t+dt,fn});}
  snd(n,...a){if(!this.loud||!window.SFX||!window.SFX[n])return;this._l=this._l||{};const gap=this.sndGap||0;if(gap&&this.t-(this._l[n]??-9)<gap)return;this._l[n]=this.t;window.SFX[n](...a);}
  kick(v){if(!this.reduce)this.shake=Math.max(this.shake,v);}
  clear(){this.waves=[];this.specials=[];['q','bolts','beams','parts','flashes','missiles','charges','chunks'].forEach(k=>this[k].length=0);}
  /* ---- primitives ---- */
  spark(x,y,n,col,sp=180,life=.32){for(let i=0;i<n;i++){const a=rnd(0,6.28),v=rnd(sp*.3,sp);this.parts.push({k:'spark',x,y,vx:Math.cos(a)*v,vy:Math.sin(a)*v,life:rnd(life*.5,life),max:life,col});}}
  smoke(x,y,n,r=5,life=.8){for(let i=0;i<n;i++)this.parts.push({k:'smoke',x:x+rnd(-r,r),y:y+rnd(-r,r),vx:rnd(-14,14),vy:rnd(-14,14),life:rnd(life*.6,life),max:life,r:rnd(r*.6,r)});}
  fireSmoke(x,y,n=1,r=7,life=1.15,hot=true){
    for(let i=0;i<n;i++){
      this.parts.push({k:'firesmoke',x:x+rnd(-3,3),y:y+rnd(-3,3),vx:rnd(-14,14),vy:rnd(-14,14),life:rnd(life*.7,life),max:life,r:rnd(r*.75,r),hot});
    }
  }
  flash(x,y,r,col,life=.08){this.flashes.push({k:'dot',x,y,r,col,life,max:life});}
  ring(x,y,r0,r1,col,life=.4,w=1.6){this.flashes.push({k:'ring',x,y,r0,r1,col,life,max:life,w});}
  shieldHit(e,a,cal='m'){const C={s:[.35,1.2,.22],m:[.52,1.8,.24],l:[.62,2.4,.32]}[cal]||[.52,1.8,.24];this.flashes.push({k:'shield',e,a,span:C[0],lw:C[1],life:C[2],max:C[2],big:cal==='l'});}
  impact(x,y,cal='m'){if(cal==='s'){this.flash(x,y,3,'#ffe6c0',.08);this.spark(x,y,3,'#ffd9a0',90,.25);return;}
    if(cal==='m'){this.flash(x,y,6,'#fff0d0',.12);this.spark(x,y,5,'#ffc888',120,.32);this.snd('hitM');return;}
    this.flash(x,y,10,'#ffd9a8',.16);this.flash(x,y,4,'#ffffff',.06);this.spark(x,y,8,'#ffb060',160,.45);this.smoke(x,y,1,4,.8);this.ring(x,y,2,13,'rgba(255,200,140,1)',.25,1);this.snd('hitL');
    for(let i=0;i<2;i++){const a=rnd(0,6.28),v=rnd(30,80);this.chunks.push({k:'bit',x,y,vx:Math.cos(a)*v,vy:Math.sin(a)*v,r:rnd(0,6),vr:rnd(-8,8),sz:rnd(1.2,2.4),life:rnd(.5,.9),max:.9});}}
  text(x,y,str,col){this.parts.push({k:'text',x,y,vx:0,vy:-16,life:1.3,max:1.3,str,col});}
  /* ---- weapons ---- */
  bolt(from,to,o={}){const f=V(from),t=V(to),dx=t[0]-f[0],dy=t[1]-f[1],d=Math.hypot(dx,dy)||1,sp=o.sp||300;
    this.bolts.push({x:f[0],y:f[1],vx:dx/d*sp,vy:dy/d*sp,life:d/sp,col:o.col||WC.laser,len:o.len||10,w:o.w||1.8,ball:o.ball,onHit:o.onHit,tx:t[0],ty:t[1],ref:o.ref});
    if(o.muzzle!==false)this.flash(f[0],f[1],(o.mr||3.5)*.7,o.col||WC.laser,.05);}
  rail(from,to,o={}){const col=o.col||'#e6f7ff';this.charges.push({get:()=>V(from),life:.42,max:.42,col,r:o.r||5});this.snd('railCharge');
    this.at(.42,()=>{const f=V(from),t=V(to),a=Math.atan2(t[1]-f[1],t[0]-f[0]);this.beams.push({k:'rail',f,t:[t[0]+Math.cos(a)*(o.over||26),t[1]+Math.sin(a)*(o.over||26)],life:.32,max:.32,col:WC.kinetic,w:o.w||3.2});
      this.flash(f[0],f[1],8,'#ffffff',.08);if(o.onHit)o.onHit(t);else this.hullHit(t[0],t[1]);this.kick(o.kick||3);this.snd('railFire');});}
  hullHit(x,y,cal='m'){this.impact(x,y,cal);}
  flak(from,to,o={}){const f=V(from),t=V(to),p=[t[0]+rnd(-18,18),t[1]+rnd(-12,14)];this.bolt(f,p,{col:'#ffe2b0',sp:180,ball:1,mr:5,onHit:q=>{this.puff(q[0],q[1]);if(o.onHit)o.onHit(q);}});this.snd('flakFire');}
  puff(x,y){this.flashes.push({k:'puff',x,y,r:15,life:.7,max:.7});this.spark(x,y,4,'#ffd28a',100,.4);this.snd('flakBurst');}
  missile(from,vel,goal,o={}){const f=V(from);this.missiles.push({team:o.team,x:f[0],y:f[1],vx:vel[0],vy:vel[1],goal,sp:o.sp||110,turn:o.turn||2.4,own:o.own!==false,life:o.life||4,trail:0,col:o.col||WC.missile,onHit:o.onHit,hitR:o.hitR||12,dead:false});
    this.flash(f[0],f[1],5,WC.missile,.08);this.snd('launch');}
  beam(from,to,dur,o={}){this.beams.push({k:o.kind||'beam',fget:from,tget:to,life:dur,max:dur,col:o.col||WC.beam,w:o.w||2.6,tick:0,onTick:o.onTick});if(o.kind==='heal')this.snd('heal');else if(o.kind==='mine')this.snd('mine',dur);else this.snd('beam',dur);}
  spinal(from,to,o={}){const lance=!!o.lance,col=lance?WC.lance:WC.spinal,dur=lance?.5:.9;
    this.charges.push({get:()=>V(from),life:dur,max:dur,col,r:o.r||(lance?10:14),grow:1});this.snd(lance?'lance':'spinal');
    this.at(dur,()=>{const f=V(from),t=V(to),a=Math.atan2(t[1]-f[1],t[0]-f[0]);this.beams.push({k:'spinal',f,t:[f[0]+Math.cos(a)*2000,f[1]+Math.sin(a)*2000],life:lance?.32:.42,max:lance?.32:.42,col,w:o.w||(lance?5:8)});
      this.flash(f[0],f[1],16,col,.15);this.kick(lance?6:9);if(o.onHit)o.onHit(t,a);else this.boom(t[0],t[1],'m');});}
  /* ---- explosions ---- */
  boom(x,y,size='s'){
    const S={s:[8,5,.4,0],m:[16,11,.65,4],l:[26,18,.8,8]}[size];
    this.flashes.push({k:'boom',x,y,r:S[0],life:S[2],max:S[2]});this.ring(x,y,S[0]*.4,S[0]*2.2,'rgba(255,200,140,1)',S[2]*1.1);
    this.spark(x,y,S[1],'#ffb060',S[0]*11,.45);this.smoke(x,y,size==='s'?1:4,S[0]*.4,.9);this.kick(S[3]);
    if(size!=='s')for(let i=0;i<(size==='l'?10:5);i++){const a=rnd(0,6.28),v=rnd(30,110);this.chunks.push({k:'bit',x,y,vx:Math.cos(a)*v,vy:Math.sin(a)*v,r:rnd(0,6),vr:rnd(-8,8),sz:rnd(1.5,3.5),life:rnd(.6,1.2),max:1.2});}
    this.snd(size==='s'?'deathS':size==='m'?'deathM':'boom');
  }
  /* capital death: chain blasts, then the baked hull snaps in two and drifts apart */
  breakShip(d,team,x,y,s,rot){
    const b=R2.bounds(d),L=(b.bot-b.top)*s;
    [0,.16,.3,.46].forEach((t,i)=>this.at(t,()=>{const off=(rnd(-.35,.35))*L,px=x+Math.sin(-rot)*off*0+rnd(-b.hw*s*.6,b.hw*s*.6),py=y+off;this.flash(px,py,9,'#ffd7a0',.25);this.spark(px,py,10,'#ffb060',200);this.smoke(px,py,2,4);this.kick(2.5);}));
    this.snd('deathL');
    {const bk=bake(d,team,s*R2.DPR*(R2.res||1)),bb=R2.bounds(d),kk=s/bk.sb;this.chunks.push({k:'frag',whole:1,keep:1,img:bk.cv,ix:(-bb.hw-bk.pad)*s,iy:(bb.top-bk.pad)*s,iw:bk.w*kk,ih:bk.h*kk,poly:null,pv:[0,0],cy0:0,x,y,vx:0,vy:0,r:rot,vr:rnd(-.04,.04),life:.72,max:.72,emit:2,glow:1});}
    this.at(.7,()=>{const L2=L;this.flashes.push({k:'boom',x,y,r:L2*.42,life:.8,max:.8});this.ring(x,y,L2*.15,L2*1.1,'rgba(255,220,170,1)',.8,2.4);this.ring(x,y,L2*.1,L2*.7,'rgba(140,220,255,1)',.55,1.4);
      const fr=this.fragment(d,team,x,y,s,rot,[0,0],{n:4,speed:18,spin:.35,life:3});this.spark(x,y,22,'#ffc070',300,.6);this.smoke(x,y,6,L2*.12,1.5);this.kick(10);
      fr.forEach((c,i)=>this.at(rnd(.4,1.2),()=>{if(c.life>0){this.flash(c.x,c.y,10,'#ffd7a0',.25);this.spark(c.x,c.y,8,'#ffb060',140,.45);this.snd('pop');}}));
      for(let i=0;i<12;i++){const a=rnd(0,6.28),v=rnd(30,120);this.chunks.push({k:'bit',x,y,vx:Math.cos(a)*v,vy:Math.sin(a)*v,r:rnd(0,6),vr:rnd(-8,8),sz:rnd(2,5),life:rnd(.9,1.8),max:1.8});}
    });
  }
  shieldBreak(e){const n=18;for(let i=0;i<n;i++){const a=i/n*6.28+rnd(-.1,.1),x=e.x+Math.cos(a)*e.rx,y=e.y+Math.sin(a)*e.ry;this.parts.push({k:'shard',x,y,vx:Math.cos(a)*rnd(60,140),vy:Math.sin(a)*rnd(60,140),a:a+1.57,life:rnd(.35,.6),max:.6,len:rnd(4,8)});}
    this.flashes.push({k:'shieldpop',e,life:.3,max:.3});this.snd('shieldBreak');}
  launch(x,y,team){this.flash(x,y,9,R2.TEAMS[team].e,.18);this.ring(x,y,3,18,R2.TEAMS[team].e,.3,1.2);this.spark(x,y,6,R2.TEAMS[team].l,120);this.snd('launchShip');}


  /* ---- turret charge cycle: glow builds on the barrels, then fire, then recoil ---- */
  charge(e,i,dur,fire){e.ts=e.ts||[];const st=e.ts[i]=e.ts[i]||{};if(st.busy)return false;st.busy=1;const t0=this.t;
    const step=()=>{if(!e.alive&&e.alive!==undefined){st.c=0;st.busy=0;return;}st.c=Math.min(1,(this.t-t0)/dur);if(st.c<1)this.at(0,step);else{st.c=0;st.busy=0;st.r=1;st.f=1;fire();}};step();return true;}
  railShot(f,t,o={}){const a=Math.atan2(t[1]-f[1],t[0]-f[0]),over=o.over||26;this.beams.push({k:'rail',f,t:[t[0]+Math.cos(a)*over,t[1]+Math.sin(a)*over],life:.34,max:.34,col:'#ff7a2e',core:'#ffd2a8',w:o.w||3.2});
    this.flash(f[0],f[1],o.w?10:7,'#ffc08a',.1);this.spark(f[0],f[1],4,'#ffb070',90,.25);this.kick(o.kick||2);this.snd('railFire');}
  slug(f,t,o={}){this.bolts.push(Object.assign(this._mk(f,t,o.sp||220),{col:o.col||'#ff7a2e',len:o.len||14,w:o.w||2.4,head:1,onHit:o.onHit}));this.flash(f[0],f[1],(o.mr||4.5)*.7,o.col||'#ffe6b8',.07);
    this.spark(f[0],f[1],2,o.col||'#ffe6b8',50,.2);}
  hammerShot(f,t,o={}){this.bolts.push(Object.assign(this._mk(f,t,o.sp||150),{kind:'hammer',col:o.col||'#ffb04a',len:34,w:6,onHit:o.onHit}));this.flash(f[0],f[1],18,'#ffd08a',.22);this.ring(f[0],f[1],6,40,'rgba(255,200,120,1)',.5,2);this.spark(f[0],f[1],10,'#ffc070',160,.5);}
  lightning(pts,col,life=.35){this.flashes.push({k:'lightning',pts,col,life,max:life});pts.forEach(p=>this.flash(p[0],p[1],5,col,.15));}
  shell(f,t,o={}){const b=Object.assign(this._mk(f,t,o.sp||150),{kind:'shell',col:'#ffb070',len:0,w:3,onHit:o.onHit});b.max=b.life;b.h=Math.min(60,Math.hypot(t[0]-f[0],t[1]-f[1])*.22);this.bolts.push(b);this.flash(f[0],f[1],9,'#ffd08a',.16);this.smoke(f[0],f[1],2,3,.8);}
  zap(f,t,col,w=1.4){this.beams.push({k:'rail',f,t,life:.13,max:.13,col,w,core:'#ffffff'});this.flash(f[0],f[1],3,col,.06);}
  plasma(f,t,o={}){this.bolts.push(Object.assign(this._mk(f,t,o.sp||230),{kind:'plasma',col:o.col||'#6ee7ff',w:o.w||2.6,len:0,onHit:o.onHit,hist:[],ph:rnd(0,6)}));this.flash(f[0],f[1],5,o.col||'#6ee7ff',.08);}
  stream(f,t,n,col,onEach){for(let i=0;i<n;i++)this.at(i*.055,()=>{const ff=typeof f==='function'?f():f,tt=typeof t==='function'?t():t;this.bolt(ff,[tt[0]+rnd(-5,5),tt[1]+rnd(-5,5)],{col,sp:420,len:5,w:.9,muzzle:i===0,mr:2.6,onHit:p=>{this.spark(p[0],p[1],1,'#ffd9a0',80,.2);if(onEach)onEach(p);}});});}
  lance(fget,aget,len,dur,o={}){this.beams.push({k:'lance',fget,aget,len,life:dur,max:dur,w:o.w||9,col:o.col||'#8fb0ff',tick:0,onTick:o.onTick});this.kick(3);this.snd('beam',dur);}
  _mk(f,t,sp){const dx=t[0]-f[0],dy=t[1]-f[1],d=Math.hypot(dx,dy)||1;return {x:f[0],y:f[1],vx:dx/d*sp,vy:dy/d*sp,life:d/sp,tx:t[0],ty:t[1]};}
  refit(x,y,r,team){this.ring(x,y,r*.4,r*1.6,'rgba(127,227,255,1)',.7,1.6);this.flashes.push({k:'scan',x,y,r,life:.8,max:.8});for(let i=0;i<10;i++)this.parts.push({k:'spark',x:x+rnd(-r,r),y:y+rnd(-r,r),vx:0,vy:-rnd(20,50),life:.7,max:.7,col:'#9ff0ff'});this.snd('refit');}
  bubble(e,dur){this.flashes.push({k:'bubble',e,life:dur,max:dur});this.snd('dome');}
  /* ---- deaths: the baked hull is cut into wedges that tumble apart, burning ---- */
  fragment(d,team,x,y,s,rot,vel=[0,0],o={}){
    const bk=bake(d,team,s*R2.DPR*(R2.res||1)),b=R2.bounds(d),k=s/bk.sb,iw=bk.w*k,ih=bk.h*k,ix=(-b.hw-bk.pad)*s,iy=(b.top-bk.pad)*s;
    const n=o.n||3,a0=rnd(0,6.28),R=Math.max(iw,ih),cy0=((b.top+b.bot)/2)*s,hw=b.hw*s,hh=(b.bot-b.top)/2*s,spd=o.speed||40,out=[];
    for(let i=0;i<n;i++){const s0=a0+i*6.283/n+rnd(-.25,.25),s1=a0+(i+1)*6.283/n+rnd(-.25,.25),m=(s0+s1)/2;
      const poly=[[0,cy0],[Math.cos(s0)*R,cy0+Math.sin(s0)*R],[Math.cos(m)*R*1.3,cy0+Math.sin(m)*R*1.3],[Math.cos(s1)*R,cy0+Math.sin(s1)*R]];
      const pv=[Math.cos(m)*hw*.45,cy0+Math.sin(m)*hh*.45],c=Math.cos(rot),sn=Math.sin(rot),wx=x+pv[0]*c-pv[1]*sn,wy=y+pv[0]*sn+pv[1]*c,dx=Math.cos(m)*c-Math.sin(m)*sn,dy=Math.cos(m)*sn+Math.sin(m)*c,v=rnd(spd*.6,spd);
      const ch={k:'frag',img:bk.cv,ix,iy,iw,ih,poly,pv,cy0,x:wx,y:wy,vx:vel[0]*.6+dx*v,vy:vel[1]*.6+dy*v,r:rot,vr:rnd(-1,1)*(o.spin||1.6),life:o.life||rnd(1.6,2.4),max:o.life||2.4,emit:o.emit??1,glow:Math.min(hw,hh)*.9};
      this.chunks.push(ch);out.push(ch);}
    return out;}
  deathSmall(d,team,x,y,s,rot,vel=[0,0]){
    const spin={k:'frag',img:null,whole:1,d,team,s,x,y,vx:vel[0]*.8,vy:vel[1]*.8,r:rot,vr:rnd(7,11)*(Math.random()<.5?-1:1),life:.45,max:.45,emit:2};
    const bk=bake(d,team,s*R2.DPR*(R2.res||1)),b=R2.bounds(d),k=s/bk.sb;Object.assign(spin,{img:bk.cv,ix:(-b.hw-bk.pad)*s,iy:(b.top-bk.pad)*s,iw:bk.w*k,ih:bk.h*k,poly:null,pv:[0,0],glow:b.hw*s});
    this.chunks.push(spin);this.flash(x,y,5,'#ffd7a0',.12);this.spark(x,y,5,'#ffb060',120,.4);this.snd('hitHull');
    this.at(.42,()=>{const px=spin.x,py=spin.y;this.flash(px,py,10,'#fff0c8',.22);this.flashes.push({k:'boom',x:px,y:py,r:9,life:.45,max:.45});this.ring(px,py,3,22,'rgba(255,210,150,1)',.4,1.2);
      this.fragment(d,team,px,py,s,spin.r,[spin.vx,spin.vy],{n:2,speed:55,spin:5,life:.9,emit:.5});this.spark(px,py,9,'#ffc070',150,.5);this.smoke(px,py,2,3,.9);this.kick(1.5);this.snd('deathS');});}
  deathMedium(d,team,x,y,s,rot,vel=[0,0]){
    this.flash(x,y,14,'#fff4dc',.25);this.flashes.push({k:'boom',x,y,r:14,life:.6,max:.6});this.ring(x,y,6,46,'rgba(255,210,150,1)',.6,1.8);this.ring(x,y,4,30,'rgba(140,220,255,1)',.45,1);
    const fr=this.fragment(d,team,x,y,s,rot,vel,{n:3,speed:34,spin:1.8});this.spark(x,y,12,'#ffb060',170,.55);this.smoke(x,y,3,6,1.1);this.kick(4);this.snd('deathM');
    fr.slice(0,2).forEach((c,i)=>this.at(rnd(.3,.7)+i*.2,()=>{if(c.life>0){this.flash(c.x,c.y,7,'#ffd7a0',.2);this.spark(c.x,c.y,6,'#ffb060',120,.4);this.snd('pop');}}));
    for(let i=0;i<4;i++){const a=rnd(0,6.28),v=rnd(30,90);this.chunks.push({k:'bit',x,y,vx:Math.cos(a)*v,vy:Math.sin(a)*v,r:rnd(0,6),vr:rnd(-8,8),sz:rnd(1.5,3),life:rnd(.7,1.3),max:1.3});}}
  /* ---- hyperspace arrival: streaks converge from behind, a tunnel flare, then the flash ---- */
  warpIn(x,y,rot,len,col='#8fb8ff',dur=2){const bx=-Math.sin(rot),by=Math.cos(rot),px=-by,py=bx,n=Math.round(10+len/6);
    for(let i=0;i<n;i++){const o=rnd(-len*.35,len*.35),d0=rnd(260,560),st=rnd(0,dur*.45);this.at(st,()=>this.flashes.push({k:'streak',sx:x+bx*d0+px*o,sy:y+by*d0+py*o,ex:x+px*o*.3,ey:y+py*o*.3,life:dur-st,max:dur-st,col}));}
    this.flashes.push({k:'rift',x,y,rot,len,life:dur+.25,max:dur+.25,col});this.flashes.push({k:'tunnel',x,y,rot,len,life:dur,max:dur,col});this.snd('warpIn',dur);
    this.at(dur,()=>{this.flash(x,y,len*.35+8,'#ffffff',.18);this.flash(x,y,len*.6+12,col,.4);this.ring(x,y,len*.2,len*1.3+30,col,.7,2);this.ring(x,y,len*.1,len*.8,'rgba(255,255,255,1)',.4,1);this.kick(Math.min(6,len/22));this.snd('warpBoom');});}
  /* ---- Heimdall wave cannon: a slow, luminous helical pulse that pierces ---- */
  wave(f,ang,o={}){this.waves=this.waves||[];this.waves.push({x:f[0],y:f[1],vx:Math.cos(ang)*(o.sp||220),vy:Math.sin(ang)*(o.sp||220),life:o.life||1.6,max:o.life||1.6,ph:0,w:o.w||7,onTick:o.onTick,hist:[],c1:o.c1||'170,190,255',c2:o.c2||'230,238,255',n:o.trail||18});this.flash(f[0],f[1],12+(o.w||7),`rgb(${o.c1||'170,190,255'})`,.22);this.kick(o.kick||1);this.snd(o.snd||'waveFire');}
  /* Tyrant mass driver: a dense white-gold slug that leaves shock rings along its path */
  driver(f,ang,o={}){this.specials=this.specials||[];this.specials.push({k:'driver',x:f[0],y:f[1],vx:Math.cos(ang)*(o.sp||260),vy:Math.sin(ang)*(o.sp||260),life:o.life||1.8,max:o.life||1.8,dist:0,onTick:o.onTick,hist:[]});this.flash(f[0],f[1],22,'#ffe6b0',.25);this.ring(f[0],f[1],6,60,'rgba(255,220,150,1)',.6,2.4);this.kick(4);this.snd('hammerFire');}
  /* Dominion ion storm: a slow ball of lightning that arcs to nearby targets, then bursts */
  storm(f,ang,o={}){this.specials=this.specials||[];this.specials.push({k:'storm',x:f[0],y:f[1],vx:Math.cos(ang)*(o.sp||90),vy:Math.sin(ang)*(o.sp||90),life:o.life||3.4,max:o.life||3.4,zap:0,onTick:o.onTick,onEnd:o.onEnd});this.flash(f[0],f[1],20,'#8fb0ff',.3);this.kick(2);this.snd('ion');}
  nova(x,y,R,o={}){this.novas=this.novas||[];this.novas.push({x,y,R,r:4,life:o.life||1.1,max:o.life||1.1,c1:o.c1||'127,227,255',hit:new Set(),onRing:o.onRing});this.flash(x,y,24,`rgb(${o.c1||'127,227,255'})`,.3);this.kick(2);this.snd('waveFire');}
  /* electric arcs for ion-stunned hulls */
  arc(g,x1,y1,x2,y2,col){const n=6;g.beginPath();g.moveTo(x1,y1);for(let i=1;i<n;i++){const k=i/n;g.lineTo(x1+(x2-x1)*k+rnd(-3,3),y1+(y2-y1)*k+rnd(-3,3));}g.lineTo(x2,y2);g.strokeStyle=col;g.lineWidth=1.1;g.stroke();}
  /* ---- simulation ---- */
  update(dt){
    this.t+=dt;
    for(let i=this.q.length-1;i>=0;i--)if(this.q[i].at<=this.t){const f=this.q[i].fn;this.q.splice(i,1);f();}
    for(let i=this.bolts.length-1;i>=0;i--){const b=this.bolts[i];b.x+=b.vx*dt;b.y+=b.vy*dt;b.life-=dt;if(b.kind==='plasma'){b.ph+=dt*22;b.hist.unshift([b.x,b.y]);if(b.hist.length>7)b.hist.pop();}if(b.kind==='hammer'){const sp=Math.hypot(b.vx,b.vy)||1;for(let e=0;e<2;e++)this.parts.push({k:'spark',x:b.x-b.vx/sp*rnd(4,14)+rnd(-3,3),y:b.y-b.vy/sp*rnd(4,14)+rnd(-3,3),vx:-b.vx*.25+rnd(-40,40),vy:-b.vy*.25+rnd(-40,40),life:rnd(.2,.45),max:.45,col:Math.random()<.5?'#ffb04a':'#ffe2b0'});}if(b.life<=0){this.bolts.splice(i,1);if(b.onHit)b.onHit([b.tx,b.ty],b);}}
    for(let i=this.missiles.length-1;i>=0;i--){const m=this.missiles[i];m.life-=dt;if(m.dead){this.missiles.splice(i,1);continue;}
      const g=V(m.goal);const dx=g[0]-m.x,dy=g[1]-m.y,d=Math.hypot(dx,dy)||1;const k=Math.min(1,m.turn*dt);
      m.vx+=(dx/d*m.sp-m.vx)*k;m.vy+=(dy/d*m.sp-m.vy)*k;m.x+=m.vx*dt;m.y+=m.vy*dt;
      m.trail-=dt;if(m.trail<=0){m.trail=.03;(m.pts=m.pts||[]).push([m.x,m.y]);if(m.pts.length>14)m.pts.shift();}
      if(d<m.hitR||m.life<=0){this.missiles.splice(i,1);if(m.onHit)m.onHit([m.x,m.y],m);else this.boom(m.x,m.y,'s');}}
    for(let i=this.beams.length-1;i>=0;i--){const b=this.beams[i];b.life-=dt;if(b.life<=0){this.beams.splice(i,1);continue;}
      if(b.k==='lance'){b.tick-=dt;if(b.tick<=0){b.tick=.06;const f=V(b.fget),a=V(b.aget);for(let i=0;i<3;i++){const d=rnd(20,b.len);this.spark(f[0]+Math.cos(a)*d,f[1]+Math.sin(a)*d,1,'#cfe0ff',90,.3);}if(b.onTick)b.onTick(f,a,b);}continue;}
      if(b.fget){b.tick-=dt;if(b.tick<=0){b.tick=.06;const f=V(b.fget),t=V(b.tget);
        if(b.k==='beam')this.spark(t[0],t[1],2,b.col,140);
        if(b.k==='heal')this.parts.push({k:'plus',x:t[0]+rnd(-10,10),y:t[1]+rnd(-8,8),vx:0,vy:-28,life:.6,max:.6});
        if(b.k==='mine'){const a=rnd(0,6.28);this.parts.push({k:'chunk',x:t[0]+Math.cos(a)*10,y:t[1]+Math.sin(a)*8,tx:f[0],ty:f[1],life:.55,max:.55});}
        if(b.onTick)b.onTick(f,t);}}}
    for(let i=this.parts.length-1;i>=0;i--){const p=this.parts[i];p.life-=dt;if(p.life<=0){this.parts.splice(i,1);continue;}
      if(p.k==='chunk'){const k=1-p.life/p.max;p.cx=p.x+(p.tx-p.x)*k*k;p.cy=p.y+(p.ty-p.y)*k*k;}else{p.x+=p.vx*dt;p.y+=p.vy*dt;if(p.k==='spark'||p.k==='shard'){p.vx*=Math.pow(.05,dt);p.vy*=Math.pow(.05,dt);}}}
    for(let i=this.chunks.length-1;i>=0;i--){const c=this.chunks[i];c.life-=dt;if(c.life<=0){this.chunks.splice(i,1);continue;}c.x+=c.vx*dt;c.y+=c.vy*dt;c.r+=c.vr*dt;if(c.k==='bit'){c.vx*=Math.pow(.3,dt);c.vy*=Math.pow(.3,dt);}
      if(c.k==='frag'&&c.emit&&Math.random()<dt*10*c.emit){const kk=c.life/c.max;if(Math.random()<.6)this.parts.push({k:'smoke',x:c.x,y:c.y,vx:rnd(-6,6),vy:rnd(-6,6),life:.8,max:.8,r:rnd(1.5,3)*(c.whole?1:1.4)});if(kk>.3)this.spark(c.x,c.y,1,'#ff9a50',40,.35);}
      if(c.k==='frag'){c.vx*=Math.pow(.6,dt);c.vy*=Math.pow(.6,dt);c.vr*=Math.pow(.8,dt);}
      if(c.k==='hull'&&Math.random()<dt*9){this.spark(c.x,c.y,1,'#ffb060',60,.4);if(Math.random()<.3)this.smoke(c.x,c.y,1,3,.9);}}
    for(let i=this.flashes.length-1;i>=0;i--){this.flashes[i].life-=dt;if(this.flashes[i].life<=0)this.flashes.splice(i,1);}
    for(let i=this.charges.length-1;i>=0;i--){const ch=this.charges[i];ch.life-=dt;if(ch.grow&&Math.random()<.7){const p=V(ch.get),a=rnd(0,6.28),r=ch.r*3;this.parts.push({k:'spark',x:p[0]+Math.cos(a)*r,y:p[1]+Math.sin(a)*r,vx:-Math.cos(a)*r*4,vy:-Math.sin(a)*r*4,life:.2,max:.2,col:ch.col});}if(ch.life<=0)this.charges.splice(i,1);}
    (this.waves||[]).forEach(w=>{w.life-=dt;w.ph+=dt*16;w.x+=w.vx*dt;w.y+=w.vy*dt;w.hist.unshift([w.x,w.y]);if(w.hist.length>w.n)w.hist.pop();if(w.onTick)w.onTick(w);if(Math.random()<.5)this.spark(w.x,w.y,1,`rgb(${w.c1})`,60,.3);});if(this.waves)this.waves=this.waves.filter(w=>w.life>0);
    (this.specials||[]).forEach(p=>{p.life-=dt;const ox=p.x,oy=p.y;p.x+=p.vx*dt;p.y+=p.vy*dt;
      if(p.k==='driver'){p.dist+=Math.hypot(p.x-ox,p.y-oy);if(p.dist>34){p.dist=0;this.ring(p.x,p.y,3,22,'rgba(255,215,150,1)',.45,1.3);}p.hist.unshift([p.x,p.y]);if(p.hist.length>10)p.hist.pop();if(Math.random()<.8)this.spark(p.x,p.y,1,'#ffd890',90,.35);}
      if(p.k==='storm'&&Math.random()<.4)this.spark(p.x+rnd(-8,8),p.y+rnd(-8,8),1,'#9fbcff',70,.3);
      if(p.onTick)p.onTick(p,dt);if(p.life<=0&&p.onEnd)p.onEnd(p);});if(this.specials)this.specials=this.specials.filter(p=>p.life>0);
    (this.novas||[]).forEach(n=>{n.life-=dt;const k=1-n.life/n.max;n.r=4+(n.R-4)*(1-(1-k)*(1-k));if(n.onRing)n.onRing(n);});if(this.novas)this.novas=this.novas.filter(n=>n.life>0);
    this.shake*=Math.pow(.0009,dt);
  }
  shakeOffset(){return this.shake>.1?[rnd(-this.shake,this.shake),rnd(-this.shake,this.shake)]:[0,0];}
  glowLine(g,a,b,col,w,alpha,core){w*=.72;g.globalAlpha=alpha*.16;g.strokeStyle=col;g.lineWidth=w*2.4;g.lineCap='round';g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();g.globalAlpha=alpha*.85;g.lineWidth=w;g.stroke();g.strokeStyle=core||'#ffffff';g.globalAlpha=alpha*.7;g.lineWidth=Math.max(.6,w*.3);g.stroke();g.globalAlpha=1;}
  /* Layer 1: under ships (smoke, hull halves). Layer 2: over ships (everything bright). */
  drawUnder(g){
    this.parts.forEach(p=>{
      if(p.k!=='smoke'&&p.k!=='trail')return;
      const k=p.life/p.max,r=p.r*(1+(1-k)*(p.k==='trail'?1.5:1.2));
      if(p.k==='trail'){
        g.fillStyle=`rgba(190,198,208,${k*.32})`;g.beginPath();g.arc(p.x,p.y,r,0,7);g.fill();
      } else {
        g.fillStyle=`rgba(118,128,146,${k*.36})`;g.beginPath();g.arc(p.x,p.y,r,0,7);g.fill();
        if(k>.38){
          const heat=(k-.38)/.62;g.save();g.globalCompositeOperation='lighter';
          g.fillStyle=`rgba(255,130,48,${heat*.32})`;g.beginPath();g.arc(p.x-r*.08,p.y-r*.08,r*.46,0,7);g.fill();
          g.fillStyle=`rgba(255,205,132,${heat*.16})`;g.beginPath();g.arc(p.x-r*.12,p.y-r*.12,r*.2,0,7);g.fill();g.restore();
        }
      }
    });
    this.chunks.forEach(c=>{if(c.k!=='hull')return;const k=c.life/c.max;g.save();g.globalAlpha=Math.min(1,k*1.6);g.translate(c.x,c.y);g.rotate(c.r);g.drawImage(c.img,c.sx,c.sy,c.sw,c.sh,-c.dw/2,-c.dh/2,c.dw,c.dh);
      g.globalCompositeOperation='lighter';const ey=c.edge==='bot'?c.dh/2:-c.dh/2;const gr=g.createLinearGradient(0,ey,0,ey-(c.edge==='bot'?8:-8));gr.addColorStop(0,`rgba(255,150,60,${k})`);gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.fillRect(-c.dw*.45,Math.min(ey,ey-(c.edge==='bot'?8:-8)),c.dw*.9,8);g.restore();});
    this.chunks.forEach(c=>{if(c.k!=='frag')return;const k=c.life/c.max;g.save();g.translate(c.x,c.y);g.rotate(c.r);g.globalAlpha=c.keep?1:Math.min(1,k*2.2);
      g.translate(-c.pv[0],-c.pv[1]);if(c.poly){g.beginPath();c.poly.forEach((q,i)=>i?g.lineTo(q[0],q[1]):g.moveTo(q[0],q[1]));g.closePath();g.clip();}
      g.drawImage(c.img,c.ix,c.iy,c.iw,c.ih);g.globalAlpha=Math.min(1,k*2.2)*(1-k)*.6;g.fillStyle='#120a06';g.fillRect(c.ix,c.iy,c.iw,c.ih);
      g.globalCompositeOperation='lighter';g.globalAlpha=Math.min(1,k*1.5)*(c.whole?.5:.85);const gx=c.whole?0:0,gy=c.cy0||0,gr=g.createRadialGradient(gx,gy,0,gx,gy,c.glow);gr.addColorStop(0,'rgba(255,170,80,.9)');gr.addColorStop(.4,'rgba(255,90,30,.35)');gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.fillRect(gx-c.glow,gy-c.glow,c.glow*2,c.glow*2);g.restore();});
    this.chunks.forEach(c=>{if(c.k!=='bit')return;const k=c.life/c.max;g.save();g.translate(c.x,c.y);g.rotate(c.r);g.globalAlpha=Math.min(1,k*2);g.fillStyle='#6d7887';g.fillRect(-c.sz/2,-c.sz/3,c.sz,c.sz*.66);g.fillStyle=`rgba(255,140,60,${k})`;g.fillRect(-c.sz/2,-c.sz/3,c.sz*.35,c.sz*.66);g.restore();});
  }
  drawOver(g){
    this.parts.forEach(p=>{
      if(p.k!=='firesmoke')return;
      const k=p.life/p.max,rad=p.r*(1+(1-k)*1.5);
      g.globalCompositeOperation='source-over';
      g.fillStyle=`rgba(118,128,146,${k*.36})`;g.beginPath();g.arc(p.x,p.y,rad,0,7);g.fill();
      if(p.hot&&k>.38){
        g.globalCompositeOperation='lighter';
        const heat=(k-.38)/.62;
        g.fillStyle=`rgba(255,130,48,${heat*.55})`;g.beginPath();g.arc(p.x,p.y,rad*.58,0,7);g.fill();
      }
    });
    g.globalCompositeOperation='lighter';
    this.missiles.forEach(m=>{if(m.pts&&m.pts.length>1){const c=m.own?'255,150,70':'255,110,70';g.lineCap='round';for(let i=Math.max(1,m.pts.length-8);i<m.pts.length;i++){const k=(i-m.pts.length+9)/9;g.strokeStyle=`rgba(${c},${k*.32})`;g.lineWidth=.5+k*.6;g.beginPath();g.moveTo(m.pts[i-1][0],m.pts[i-1][1]);g.lineTo(m.pts[i][0],m.pts[i][1]);g.stroke();}const l=m.pts[m.pts.length-1];g.strokeStyle=`rgba(${c},.45)`;g.lineWidth=1;g.beginPath();g.moveTo(l[0],l[1]);g.lineTo(m.x,m.y);g.stroke();}
      const a=Math.atan2(m.vy,m.vx);g.save();g.translate(m.x,m.y);g.rotate(a);g.fillStyle='#c9d2dc';g.fillRect(-4,-.9,6,1.8);g.fillStyle=m.own?m.col:'#ff6a4a';g.fillRect(1.6,-.9,1.4,1.8);g.globalAlpha=.55;g.fillStyle=m.own?m.col:'#ff6a4a';g.beginPath();g.arc(-4.8,0,1.4,0,7);g.fill();g.restore();});
    this.bolts.forEach(b=>{const sp=Math.hypot(b.vx,b.vy);if(b.kind==='plasma'){const nx=-b.vy/sp,ny=b.vx/sp;b.hist.forEach((h,i)=>{const f=1-i/b.hist.length,o=Math.sin(b.ph-i*.9)*2.2*f;g.globalAlpha=.45*f;g.fillStyle=b.col;g.beginPath();g.arc(h[0]+nx*o,h[1]+ny*o,b.w*f*.9,0,7);g.fill();});g.globalAlpha=1;
        const gr=g.createRadialGradient(b.x,b.y,0,b.x,b.y,b.w*2.2);gr.addColorStop(0,'rgba(255,255,255,.95)');gr.addColorStop(.4,b.col);gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.beginPath();g.arc(b.x,b.y,b.w*2.2,0,7);g.fill();return;}
      if(b.kind==='shell'){const q=1-b.life/b.max,lift=Math.sin(q*Math.PI)*b.h,sz=2.2+Math.sin(q*Math.PI)*1.6;g.fillStyle='rgba(0,0,0,.35)';g.beginPath();g.arc(b.x,b.y,1.8,0,7);g.fill();
        const hx=b.x,hy=b.y-lift;const gr=g.createRadialGradient(hx,hy,0,hx,hy,sz*2.4);gr.addColorStop(0,'rgba(255,240,210,1)');gr.addColorStop(.4,'rgba(255,170,90,.8)');gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.beginPath();g.arc(hx,hy,sz*2.4,0,7);g.fill();return;}
      if(b.kind==='hammer'){const a=Math.atan2(b.vy,b.vx),t=this.t,pr=1+Math.sin(t*38)*.12;this.glowLine(g,[b.x-b.vx/sp*b.len,b.y-b.vy/sp*b.len],[b.x,b.y],b.col,b.w*.8,.8,'#ffe6c0');
        const R=10*pr,gr=g.createRadialGradient(b.x,b.y,0,b.x,b.y,R*1.8);gr.addColorStop(0,'rgba(255,255,240,1)');gr.addColorStop(.3,'rgba(255,200,110,.9)');gr.addColorStop(.7,'rgba(255,120,40,.35)');gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.beginPath();g.arc(b.x,b.y,R*1.8,0,7);g.fill();
        g.save();g.translate(b.x,b.y);g.rotate(a);g.strokeStyle='rgba(255,190,110,.75)';g.lineWidth=1.3;[0,2.1,4.2].forEach(ph=>{g.beginPath();g.ellipse(-2,0,4,R*Math.abs(Math.sin(t*14+ph))+1,0,0,7);g.stroke();});g.restore();return;}if(b.ball){g.fillStyle=b.col;g.beginPath();g.arc(b.x,b.y,1.6,0,7);g.fill();g.globalAlpha=.18;g.beginPath();g.arc(b.x,b.y,3.6,0,7);g.fill();g.globalAlpha=1;}else{this.glowLine(g,[b.x-b.vx/sp*b.len,b.y-b.vy/sp*b.len],[b.x,b.y],b.col,b.w,1);if(b.head){const gr=g.createRadialGradient(b.x,b.y,0,b.x,b.y,b.w*1.25);gr.addColorStop(0,b.head&&b.col==='#ff7a2e'?'rgba(255,214,170,.95)':'rgba(255,255,255,.95)');gr.addColorStop(.4,b.col);gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.beginPath();g.arc(b.x,b.y,b.w*1.25,0,7);g.fill();}}});
    this.beams.forEach(b=>{const k=b.life/b.max;
      if(b.k==='rail')this.glowLine(g,b.f,b.t,b.col,b.w*k+.5,k,b.core);
      else if(b.k==='lance'){const f=V(b.fget),a=V(b.aget),e=[f[0]+Math.cos(a)*b.len,f[1]+Math.sin(a)*b.len],fade=Math.min(1,b.life*4,(b.max-b.life)*8),fl=.85+Math.sin(this.t*70)*.1+Math.random()*.08,W=b.w*fl;
        g.lineCap='round';g.globalAlpha=.16*fade;g.strokeStyle=b.col;g.lineWidth=W*2.6;g.beginPath();g.moveTo(f[0],f[1]);g.lineTo(e[0],e[1]);g.stroke();g.globalAlpha=.75*fade;g.lineWidth=W;g.stroke();g.globalAlpha=.95*fade;g.strokeStyle='#f4f8ff';g.lineWidth=W*.38;g.stroke();
        const gr=g.createRadialGradient(f[0],f[1],0,f[0],f[1],W*2.4);gr.addColorStop(0,`rgba(255,255,255,${fade})`);gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.globalAlpha=1;g.beginPath();g.arc(f[0],f[1],W*2.4,0,7);g.fill();g.globalAlpha=1;}
      else if(b.k==='spinal')this.glowLine(g,b.f,b.t,b.col,b.w*(.4+k*.6),Math.min(1,k*1.6));
      else{const f=V(b.fget),t0=V(b.tget),j=b.k==='heal'?0:1.6,t=[t0[0]+rnd(-j,j),t0[1]+rnd(-j,j)],fade=Math.min(1,b.life*6,(b.max-b.life)*12);this.glowLine(g,f,t,b.col,b.w*(.85+Math.sin(this.t*60)*.15),fade);g.fillStyle=b.col;g.globalAlpha=.5*fade;g.beginPath();g.arc(t[0],t[1],3.5+Math.random()*3,0,7);g.fill();g.globalAlpha=1;}});
    this.charges.forEach(ch=>{const p=V(ch.get),k=1-ch.life/ch.max,r=ch.r*(ch.grow?.3+k*.9:1-k*.3);const gr=g.createRadialGradient(p[0],p[1],0,p[0],p[1],r*2);gr.addColorStop(0,'#ffffff');gr.addColorStop(.3,ch.col);gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.beginPath();g.arc(p[0],p[1],r*2,0,7);g.fill();});
    this.flashes.forEach(f=>{const k=f.life/f.max;
      if(f.k==='dot'){g.fillStyle=f.col;g.globalAlpha=k;g.beginPath();g.arc(f.x,f.y,f.r*(.6+k*.4),0,7);g.fill();g.globalAlpha=1;}
      else if(f.k==='ring'){g.strokeStyle=f.col;g.globalAlpha=k*.7;g.lineWidth=f.w;g.beginPath();g.arc(f.x,f.y,f.r1-(f.r1-f.r0)*k,0,7);g.stroke();g.globalAlpha=1;}
      else if(f.k==='shield'){const e=V(f.e),sp=Math.min(.52,f.span||.45,18/Math.max(10,e.rx)),lw=f.lw||1.4;g.strokeStyle=WC.shield;g.globalAlpha=k*.55;g.lineWidth=lw;g.beginPath();g.ellipse(e.x,e.y,e.rx,e.ry,0,f.a-sp,f.a+sp);g.stroke();g.globalAlpha=k*.12;g.lineWidth=lw*2.6;g.stroke();if(f.big){g.globalAlpha=k*.04;g.lineWidth=1;g.beginPath();g.ellipse(e.x,e.y,e.rx,e.ry,0,0,7);g.stroke();}g.globalAlpha=1;}
      else if(f.k==='streak'){const q=1-k,hx=f.sx+(f.ex-f.sx)*Math.min(1,q*q*1.6),hy=f.sy+(f.ey-f.sy)*Math.min(1,q*q*1.6),tl=60*k+10,dx=f.ex-f.sx,dy=f.ey-f.sy,dl=Math.hypot(dx,dy)||1;this.glowLine(g,[hx-dx/dl*tl,hy-dy/dl*tl],[hx,hy],f.col,1.2,Math.min(1,k*2));}
      else if(f.k==='tunnel'){const q=1-k,a=Math.sin(Math.min(1,q/.75)*Math.PI);g.save();g.translate(f.x,f.y);g.rotate(f.rot);const L=f.len*(.6+q*.8),Wd=f.len*.18*a+2;const gr=g.createRadialGradient(0,0,0,0,0,L);gr.addColorStop(0,`rgba(220,235,255,${a*.6})`);gr.addColorStop(.5,`rgba(143,184,255,${a*.25})`);gr.addColorStop(1,'rgba(0,0,0,0)');g.scale(Wd/L,1);g.fillStyle=gr;g.beginPath();g.arc(0,0,L,0,7);g.fill();g.restore();}
      else if(f.k==='lightning'){g.save();g.globalAlpha=Math.min(1,k*2);for(let j=1;j<f.pts.length;j++){const a=f.pts[j-1],b=f.pts[j];[2.4,1].forEach((lw,ii)=>{g.lineWidth=lw;g.strokeStyle=ii?'#e8f0ff':f.col;g.beginPath();g.moveTo(a[0],a[1]);for(let n=1;n<8;n++){const t=n/8;g.lineTo(a[0]+(b[0]-a[0])*t+rnd(-5,5),a[1]+(b[1]-a[1])*t+rnd(-5,5));}g.lineTo(b[0],b[1]);g.stroke();});}g.restore();}
      else if(f.k==='rift'){const q=1-k,open=Math.min(1,q*1.6),a=Math.min(1,k*5)*open;g.save();g.translate(f.x,f.y);g.rotate(f.rot);const L=f.len*(.4+open*.9);g.globalAlpha=a*.85;g.fillStyle=f.col;g.fillRect(-.6-open*1.2,-L/2,1.2+open*2.4,L);g.globalAlpha=a;g.fillStyle='#ffffff';g.fillRect(-.4,-L/2*.9,.8,L*.9);for(let i=0;i<5;i++){const yy=(Math.random()-.5)*L;g.globalAlpha=a*.6;g.fillRect(-open*rnd(3,10),yy,open*rnd(6,20),.6);}g.restore();}
      else if(f.k==='scan'){const yy=f.y+f.r-(1-k)*f.r*2;g.fillStyle=`rgba(127,227,255,${k*.8})`;g.fillRect(f.x-f.r,yy-.75,f.r*2,1.5);g.fillStyle=`rgba(127,227,255,${k*.12})`;g.fillRect(f.x-f.r,yy,f.r*2,f.r*.6);}
      else if(f.k==='bubble'){const e=V(f.e);if(e.alive===0)return;const a=Math.min(1,f.life*2,(f.max-f.life)*5);g.strokeStyle=WC.shield;g.globalAlpha=a*(.45+Math.sin(this.t*9)*.1);g.lineWidth=1.4;g.beginPath();g.ellipse(e.x,e.y,e.rx+3,e.ry+3,0,0,7);g.stroke();g.globalAlpha=a*.08;g.fillStyle=WC.shield;g.fill();
        g.globalAlpha=a*.25;for(let j=0;j<6;j++){const an=j*1.047+this.t*.6;g.beginPath();g.moveTo(e.x+Math.cos(an)*(e.rx+3),e.y+Math.sin(an)*(e.ry+3));g.lineTo(e.x+Math.cos(an+1.047)*(e.rx+3),e.y+Math.sin(an+1.047)*(e.ry+3));g.stroke();}g.globalAlpha=1;}
      else if(f.k==='shieldpop'){const e=V(f.e);g.strokeStyle=WC.shield;g.globalAlpha=k;g.lineWidth=2.5*k+.5;g.beginPath();g.ellipse(e.x,e.y,e.rx*(1.25-k*.25),e.ry*(1.25-k*.25),0,0,7);g.stroke();g.globalAlpha=1;}
      else if(f.k==='boom'){const r=f.r*(1.15-k*.6);g.fillStyle=`rgba(255,${160+k*80|0},90,${k*.85})`;g.beginPath();g.arc(f.x,f.y,r,0,7);g.fill();g.fillStyle=`rgba(255,255,230,${Math.max(0,k-.5)*2})`;g.beginPath();g.arc(f.x,f.y,r*.5,0,7);g.fill();}
    });
    g.globalCompositeOperation='source-over';
    this.flashes.forEach(f=>{if(f.k!=='puff')return;const k=f.life/f.max;g.fillStyle=`rgba(165,170,182,${k*.5})`;g.beginPath();g.arc(f.x,f.y,f.r*(1.1-k*.6),0,7);g.fill();g.globalCompositeOperation='lighter';g.fillStyle=`rgba(255,210,140,${Math.max(0,k-.6)*2})`;g.beginPath();g.arc(f.x,f.y,f.r*.5,0,7);g.fill();g.globalCompositeOperation='source-over';});
    g.globalCompositeOperation='lighter';
    this.parts.forEach(p=>{const k=p.life/p.max;
      if(p.k==='spark'){g.strokeStyle=p.col;g.globalAlpha=k;g.lineWidth=1.3;g.beginPath();g.moveTo(p.x,p.y);g.lineTo(p.x-p.vx*.035,p.y-p.vy*.035);g.stroke();}
      else if(p.k==='shard'){g.strokeStyle=WC.shield;g.globalAlpha=k;g.lineWidth=1.4;g.beginPath();g.moveTo(p.x-Math.cos(p.a)*p.len/2,p.y-Math.sin(p.a)*p.len/2);g.lineTo(p.x+Math.cos(p.a)*p.len/2,p.y+Math.sin(p.a)*p.len/2);g.stroke();}
      else if(p.k==='plus'){g.fillStyle=WC.heal;g.globalAlpha=k;g.fillRect(p.x-3,p.y-.8,6,1.6);g.fillRect(p.x-.8,p.y-3,1.6,6);}
      else if(p.k==='chunk'){g.fillStyle=WC.ore;g.globalAlpha=k;g.fillRect(p.cx-1.4,p.cy-1.4,2.8,2.8);}
    });
    (this.waves||[]).forEach(w=>{const k=Math.min(1,w.life/w.max*3),sp=Math.hypot(w.vx,w.vy)||1,nx=-w.vy/sp,ny=w.vx/sp;
      for(let j=1;j<w.hist.length;j++){const a=w.hist[j-1],b=w.hist[j],f=1-j/w.hist.length;[1,-1].forEach(sg=>{const o1=Math.sin(w.ph-(j-1)*.7)*w.w*f*sg,o2=Math.sin(w.ph-j*.7)*w.w*f*sg;g.strokeStyle=`rgba(${w.c1},${f*.7*k})`;g.lineWidth=1.6*f+.4;g.beginPath();g.moveTo(a[0]+nx*o1,a[1]+ny*o1);g.lineTo(b[0]+nx*o2,b[1]+ny*o2);g.stroke();});
        g.strokeStyle=`rgba(${w.c2},${f*.5*k})`;g.lineWidth=3*f;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();}
      const gr=g.createRadialGradient(w.x,w.y,0,w.x,w.y,w.w*2);gr.addColorStop(0,`rgba(255,255,255,${k})`);gr.addColorStop(.4,`rgba(${w.c1},${.7*k})`);gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.beginPath();g.arc(w.x,w.y,w.w*2,0,7);g.fill();});
    (this.specials||[]).forEach(p=>{const k=Math.min(1,p.life*3);
      if(p.k==='driver'){for(let i=1;i<p.hist.length;i++){const a=p.hist[i-1],b=p.hist[i],f=1-i/p.hist.length;g.strokeStyle=`rgba(255,200,120,${f*.6*k})`;g.lineWidth=5*f+1;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();}
        const an=Math.atan2(p.vy,p.vx);g.save();g.translate(p.x,p.y);g.rotate(an);const gr=g.createRadialGradient(0,0,0,0,0,16);gr.addColorStop(0,`rgba(255,250,230,${k})`);gr.addColorStop(.35,`rgba(255,200,110,${.7*k})`);gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.beginPath();g.ellipse(0,0,16,9,0,0,7);g.fill();g.fillStyle=`rgba(255,255,245,${k})`;g.beginPath();g.ellipse(0,0,6,2.4,0,0,7);g.fill();g.restore();}
      else if(p.k==='storm'){const pu=1+Math.sin(this.t*30)*.15,R=12*pu;const gr=g.createRadialGradient(p.x,p.y,0,p.x,p.y,R*2.2);gr.addColorStop(0,`rgba(235,242,255,${k})`);gr.addColorStop(.3,`rgba(120,160,255,${.75*k})`);gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.beginPath();g.arc(p.x,p.y,R*2.2,0,7);g.fill();
        g.strokeStyle=`rgba(190,210,255,${.8*k})`;g.lineWidth=1;for(let i=0;i<5;i++){const a=rnd(0,6.28);g.beginPath();g.moveTo(p.x+Math.cos(a)*4,p.y+Math.sin(a)*4);let x=p.x,y=p.y;for(let j=1;j<5;j++){x=p.x+Math.cos(a+rnd(-.4,.4))*R*j*.45;y=p.y+Math.sin(a+rnd(-.4,.4))*R*j*.45;g.lineTo(x,y);}g.stroke();}}});
    (this.novas||[]).forEach(n=>{const k=n.life/n.max;[1,-1].forEach(sg=>{g.strokeStyle=`rgba(${n.c1},${.6*k})`;g.lineWidth=1.6;g.beginPath();for(let i=0;i<=64;i++){const a=i/64*6.283,rr=n.r+Math.sin(a*9+this.t*14*sg)*5*k;i?g.lineTo(n.x+Math.cos(a)*rr,n.y+Math.sin(a)*rr):g.moveTo(n.x+Math.cos(a)*rr,n.y+Math.sin(a)*rr);}g.stroke();});g.strokeStyle=`rgba(255,255,255,${.5*k})`;g.lineWidth=3*k;g.beginPath();g.arc(n.x,n.y,n.r,0,7);g.stroke();});
    g.globalAlpha=1;g.globalCompositeOperation='source-over';
    this.parts.forEach(p=>{if(p.k!=='text')return;const k=p.life/p.max;g.globalAlpha=Math.min(1,k*2);g.font='600 9px "IBM Plex Mono", monospace';g.textAlign='center';g.fillStyle='rgba(0,0,0,.6)';g.fillText(p.str,p.x+.6,p.y+.6);g.fillStyle=p.col;g.fillText(p.str,p.x,p.y);});g.globalAlpha=1;
  }
}
window.FX=FX;
})();
