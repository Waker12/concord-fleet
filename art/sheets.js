/* Art bible page: ship sheet, station tiles, effects board, map kit, build + research sheets, main loop. */
"use strict";
(()=>{
const {SHIPS,STATIONS,UPGRADES,UPG,variant}=window.CF;
const SH=Object.fromEntries(SHIPS.map(s=>[s.id,s])),ST=Object.fromEntries(STATIONS.map(s=>[s.id,s]));
const {drawShip,drawRock,bakeNebula,bounds,TEAMS,WC,rnd,TL,DPR,hash,tickTurrets}=window.R2;
const {U,COST,WARP}=window.GAMEDATA;
let TEAM='blue',UPGRADED=false;const opp=()=>TEAMS[TEAM].o;
const UPG_OF=Object.fromEntries(UPGRADES.filter(u=>u.ship).map(u=>[u.ship,u.id]));
const look=d=>UPGRADED&&UPG_OF[d.id]?variant(d,[UPG_OF[d.id]]):d;

/* ---------- shared entity helpers ---------- */
const ent=(d,x,y,s,rot=0)=>({d,x,y,s,rot,angs:(d.turrets||[]).map(()=>rot-Math.PI/2),pdcd:(d.turrets||[]).map(()=>0),ts:(d.turrets||[]).map(()=>({})),alive:1});
const L2W=(e,lx,ly)=>{const c=Math.cos(e.rot),s=Math.sin(e.rot);return [e.x+(lx*c-ly*s)*e.s,e.y+(lx*s+ly*c)*e.s];};
const tPos=(e,i)=>{const t=e.d.turrets[i];return L2W(e,t.x,t.y);};
const muzzle=(e,i,side=0)=>{const t=e.d.turrets[i],p=tPos(e,i),a=e.angs[i],len=(TL[t.type]||{len:1}).len*t.r*e.s,off=side*t.r*.36*e.s;return [p[0]+Math.cos(a)*len-Math.sin(a)*off,p[1]+Math.sin(a)*len+Math.cos(a)*off];};
const ell=e=>{const b=bounds(e.d);return {x:e.x,y:e.y,rx:b.hw*e.s*1.25+3,ry:(b.bot-b.top)/2*e.s*1.02+3};};
const edge=(e,f)=>{const q=ell(e),a=Math.atan2(f[1]-q.y,f[0]-q.x);return [q.x+Math.cos(a)*q.rx,q.y+Math.sin(a)*q.ry];};
function aim(e,pt,dt,filter){(e.d.turrets||[]).forEach((t,i)=>{if(filter&&!filter(t))return;if(t.type==='dish'){e.angs[i]+=dt*1.3;return;}const p=tPos(e,i),want=Math.atan2(pt[1]-p[1],pt[0]-p[0]),df=Math.atan2(Math.sin(want-e.angs[i]),Math.cos(want-e.angs[i])),r=(TL[t.type]||{rate:2}).rate*dt;e.angs[i]+=Math.max(-r,Math.min(r,df));});}
function pd(e,fx,dt,team){(e.d.turrets||[]).forEach((t,i)=>{if(t.type!=='pd')return;const p=tPos(e,i);let best=null,bd=140;fx.missiles.forEach(m=>{if(m.team===team||m.dead)return;const d=Math.hypot(m.x-p[0],m.y-p[1]);if(d<bd){bd=d;best=m;}});
  if(!best)return;const want=Math.atan2(best.y-p[1],best.x-p[0]);const df=Math.atan2(Math.sin(want-e.angs[i]),Math.cos(want-e.angs[i]));e.angs[i]+=Math.max(-10*dt,Math.min(10*dt,df));e.pdcd[i]-=dt;
  if(e.pdcd[i]<=0&&Math.abs(df)<.4){e.pdcd[i]=.1;fx.bolt(muzzle(e,i),[best.x+best.vx*.1,best.y+best.vy*.1],{col:WC.pd,sp:700,len:5,w:1.1,muzzle:false,onHit:()=>{if(!best.dead&&Math.random()<.22){best.dead=true;fx.flash(best.x,best.y,6,'#ffd27a',.16);fx.spark(best.x,best.y,5,'#ffc861',110,.4);fx.snd('pop');}}});fx.snd('pd');}});}
const fit=(d,w,h,fh=.62,fw=.74,cap=5)=>{const b=bounds(d);return Math.min(h*fh/(b.bot-b.top),w*fw/(2*b.hw),cap);};
const sizeOf=d=>({builder:1.1,prospector:.7,concordia:.8}[d.id]||(U[d.id]&&U[d.id].sc)||.5);
function battery(t,e,i,to,laser,onHit){t.fx.snd('batteryCharge',.5,laser);t.fx.charge(e,i,laser?.42:.55,()=>{[-1,1].forEach((side,k)=>t.fx.at(k*.13,()=>{e.ts[i].b=k;e.ts[i].r=1;e.ts[i].f=1;const f=muzzle(e,i,side),p=typeof to==='function'?to():to;
  t.fx.slug(f,p,{col:laser==='ion'?WC.ion:laser?WC.laser:'#ff7a2e',sp:laser?240:200,w:laser?2.2:2.4,len:laser?16:12,onHit:()=>{if(onHit)onHit(p);else t.fx.impact(p[0],p[1],laser?'m':'l');}});t.fx.snd('batteryFire',laser);t.fx.kick(.5);}));});}

/* ---------- tile framework ---------- */
const tiles=[];
function makeTile(host,o){
  const el=document.createElement('figure');el.className='tile';el.tabIndex=0;
  el.innerHTML=`<canvas style="height:${o.h||200}px"></canvas><figcaption><div class="cap-top"><b>${o.name}</b>${o.tag?`<span class="tag">${o.tag}</span>`:''}</div>${o.sub?`<p class="sub">${o.sub}</p>`:''}${o.spec?`<p class="spec">${o.spec}</p>`:''}</figcaption>`;
  host.appendChild(el);const cv=el.querySelector('canvas');
  const t={el,cv,g:cv.getContext('2d'),fx:new FX(),T:rnd(0,3),st:{},o,visible:true,seed:hash(o.name)%97};
  t.size=()=>{t.w=cv.clientWidth;t.h=cv.clientHeight;cv.width=Math.round(t.w*DPR);cv.height=Math.round(t.h*DPR);if(o.setup)o.setup(t);};
  const tap=()=>{t.fx.loud=!!audio();if(o.tap)o.tap(t);else if(o.fire)o.fire(t);t.loudUntil=t.T+4;};
  el.addEventListener('click',tap);el.addEventListener('keydown',e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();tap();}});
  tiles.push(t);return t;
}
function tickTile(t,dt){
  if(!t.w)t.size();
  t.T+=dt;if(t.loudUntil&&t.T>t.loudUntil)t.fx.loud=false;
  const o=t.o;if(o.period){t.next=t.next??.8;if(t.T>=t.next){t.next=t.T+o.period;if(o.fire)o.fire(t);}}
  if(o.step)o.step(t,dt);t.fx.update(dt);
  const g=t.g;R2.res=1;g.setTransform(DPR,0,0,DPR,0,0);
  g.drawImage(bakeNebula(Math.round(t.w),Math.round(t.h),t.seed+3).cv,0,0,t.w,t.h);
  const so=t.fx.shakeOffset();g.save();g.translate(so[0],so[1]);
  if(o.under)o.under(t,g);t.fx.drawUnder(g);if(o.draw)o.draw(t,g);t.fx.drawOver(g);if(o.over)o.over(t,g);
  g.restore();
}
const ds=(g,e,team,T,o={})=>drawShip(g,e.d,team,e.x,e.y,e.s,e.rot,e.angs,T,Object.assign({ts:e.ts,bank:e.bank},o));

/* ---------- 1. ship sheet: idle flight, tap to destroy ---------- */
const shipGrid=document.getElementById('ship-sheet');
const BIG=new Set(['bastion','hive','tyrant','halo','concordia','minotaur','dominion','leviathan','paladin','heimdall']);
SHIPS.forEach(d=>{
  const b=bounds(d),L=Math.round((b.bot-b.top)*sizeOf(d)),tierN={T1:'Tier 1',T2:'Tier 2',T3:'Tier 3',EXP:'Experimental',CMD:'Flagship'}[d.tier];
  const t=makeTile(shipGrid,{name:d.name,tag:tierN,h:d.tier==='EXP'||d.tier==='CMD'?250:210,sub:d.look,spec:`${d.cls} · ~${L} px tall in game · bake @3x`,
    setup(t){t.st.s=fit(d,t.w,t.h,d.inst?.5:.64);t.st.e=ent(look(d),t.w/2,t.h*.52,t.st.s);t.st.dead=t.st.dead||0;},
    tap(t){const e=t.st.e;if(t.st.dead)return;t.st.dead=1;t.st.back=t.T+(BIG.has(d.id)?3.8:2.4);const v=[Math.sin(e.rot)*30,-30];
      if(BIG.has(d.id))t.fx.breakShip(e.d,TEAM,e.x,e.y,e.s,e.rot);else if(d.inst)d.inst.forEach((p,i)=>t.fx.at(i*.12,()=>t.fx.deathSmall(e.d,TEAM,e.x+p[0]*e.s,e.y+p[1]*e.s,e.s,e.rot,[rnd(-40,40),-40])));
      else if(d.tier==='T1'&&d.id==='prospector')t.fx.deathSmall(e.d,TEAM,e.x,e.y,e.s,e.rot,v);else t.fx.deathMedium(e.d,TEAM,e.x,e.y,e.s,e.rot,v);},
    step(t,dt){const e=t.st.e;if(e.d!==look(d)){const n=look(d);e.d=n;e.angs=(n.turrets||[]).map((_,i)=>e.angs[i]??-1.57);e.ts=(n.turrets||[]).map((_,i)=>e.ts[i]||{});}
      e.x=t.w/2+Math.sin(t.T*.45)*t.w*.05;e.rot=Math.cos(t.T*.45)*.1;e.bank=-Math.sin(t.T*.45)*.6;e.y=t.h*.52+Math.sin(t.T*.9)*2;tickTurrets(e,dt);
      aim(e,[t.w/2+Math.sin(t.T*.6)*t.w*.45,e.y-t.h*.5],dt);
      if(t.st.dead&&t.T>t.st.back){t.st.dead=0;t.st.warp=t.T;t.fx.launch(e.x,e.y,TEAM);t.fx.ring(e.x,e.y,4,40,TEAMS[TEAM].e,.4,1.5);}},
    draw(t,g){if(t.st.dead)return;const e=t.st.e,wk=t.st.warp!=null?Math.min(1,(t.T-t.st.warp)/.35):1,sc=e.s*(wk<1?.7+.3*wk+Math.sin(wk*Math.PI)*.08:1);
      (d.inst||[[0,0]]).forEach((p,i)=>drawShip(g,e.d,TEAM,e.x+p[0]*sc+Math.sin(t.T*1.3+i*2)*1.4,e.y+p[1]*sc,sc,e.rot,e.angs,t.T+i,{alpha:wk,ts:e.ts,bank:e.bank,thrust:.8+Math.sin(t.T*.45)*.2}));}});
});

/* ---------- 2. stations ---------- */
const stGrid=document.getElementById('station-sheet');
function dockTile(id,ship,ratio,cycle,extra){
  const d=ST[id];
  makeTile(stGrid,{name:d.name,tag:d.unlock==='EXP'?'Experimental':d.unlock==='T1'?'Tier 1':'Tier '+d.unlock[1],h:240,sub:d.desc,spec:`Cost ${d.cost} · builds ${d.builds.map(b=>SH[b].name).join(', ')}`,
    setup(t){t.st.s=fit(d,t.w,t.h,.62,.6,4);t.st.e=ent(d,t.w/2,t.h*.58,t.st.s);t.st.c0=t.st.c0??t.T;},
    step(t,dt){const e=t.st.e;if(d.spin)e.rot=t.T*d.spin;const k=(t.T-t.st.c0)/cycle;
      if(k>=1&&!t.st.launching&&ship){t.st.launching={t0:t.T};const p=L2W(e,d.bay[0],d.bay[1]);t.fx.launch(p[0],p[1],TEAM);}
      if(t.st.launching&&t.T-t.st.launching.t0>2.6){t.st.launching=null;t.st.c0=t.T;}
      if(!t.st.launching&&id==='capyard'&&Math.random()<dt*7){const p=L2W(e,rnd(-12,12),rnd(-36,26));t.fx.spark(p[0],p[1],3,'#ffe6b0',90,.3);t.fx.flash(p[0],p[1],3,'#fff4d6',.08);}
      if(extra&&extra.step)extra.step(t,dt);},
    draw(t,g){const e=t.st.e;ds(g,e,TEAM,t.T);if(!ship)return;
      const sd=look(SH[ship]),ss=e.s*ratio,bay=d.bay;
      if(t.st.launching){const u=t.T-t.st.launching.t0,dy=-(u*u*90+u*14),p=L2W({...e,rot:0},bay[0],bay[1]);drawShip(g,sd,TEAM,p[0],p[1]+dy,ss,0,null,t.T,{thrust:1.6});}
      else{const k=Math.min(1,(t.T-t.st.c0)/cycle),p=L2W({...e,rot:0},bay[0],bay[1]);
        if(extra&&extra.ghost)extra.ghost(t,g,p,k);
        R2.drawAssembly(g,sd,TEAM,p[0],p[1],ss,0,Math.min(1,k/.9),t.T);
        g.strokeStyle=TEAMS[TEAM].e;g.globalAlpha=.8;g.lineWidth=2;g.beginPath();g.arc(t.w-22,22,10,-Math.PI/2,-Math.PI/2+k*Math.PI*2);g.stroke();g.globalAlpha=.25;g.beginPath();g.arc(t.w-22,22,10,0,7);g.stroke();g.globalAlpha=1;}}});
}
dockTile('lightdock','lancer',.5,4.2);
dockTile('heavydock','hornet',.74,5.2);
dockTile('capyard','bastion',.74,6.5);
dockTile('gantry','tyrant',.5,12,{ghost(t,g,p){const e=t.st.e,k2=(t.T%9)/9;g.globalCompositeOperation='lighter';
  [0,1,2,3].forEach(i=>{const a=e.rot+i*Math.PI/2+Math.PI/4,r=30*e.s,px=e.x+Math.sin(a)*r,py=e.y-Math.cos(a)*r,tx=p[0]+rnd(-14,14)*e.s*.4,ty=p[1]+(k2-.5)*120*e.s*.5+rnd(-4,4);t.fx.glowLine(g,[px,py],[tx,ty],WC.spinal,1.2,.55);});
  g.globalCompositeOperation='source-over';},step(t,dt){if(Math.random()<dt*5){const e=t.st.e;t.fx.spark(e.x+rnd(-10,10),e.y+rnd(-30,30),2,WC.spinal,80,.3);}}});
// research lab
(()=>{const d=ST.lab;makeTile(stGrid,{name:d.name,tag:'Tier 1',h:240,sub:d.desc,spec:`Cost ${d.cost} · one project at a time per lab`,
  setup(t){t.st.s=fit(d,t.w,t.h,.62,.56,4);t.st.e=ent(d,t.w/2,t.h*.56,t.st.s);t.st.k=t.st.k||0;},
  step(t,dt){const e=t.st.e;e.angs[0]+=dt*1.3;t.st.k+=dt/6;if(t.st.k>=1){t.st.k=0;t.fx.refit(e.x,e.y,e.s*20,TEAM);}
    if(Math.random()<dt*4){const a=rnd(0,6.28),r=e.s*rnd(22,40);t.fx.parts.push({k:'chunk',x:e.x+Math.cos(a)*r,y:e.y+Math.sin(a)*r,tx:e.x,ty:e.y,life:.8,max:.8});}},
  draw(t,g){const e=t.st.e;ds(g,e,TEAM,t.T);const pulse=.5+Math.sin(t.T*2.2)*.5;g.globalCompositeOperation='lighter';const r=e.s*9*(1+pulse*.15),gr=g.createRadialGradient(e.x,e.y,0,e.x,e.y,r);gr.addColorStop(0,`rgba(127,227,255,${.18+pulse*.2})`);gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.fillRect(e.x-r,e.y-r,r*2,r*2);g.globalCompositeOperation='source-over';
    g.strokeStyle=WC.shield;g.lineWidth=2.4;g.beginPath();g.arc(e.x,e.y,e.s*30,-Math.PI/2,-Math.PI/2+t.st.k*Math.PI*2);g.stroke();}});})();
// mining dock
(()=>{const d=ST.miningdock;makeTile(stGrid,{name:d.name,tag:'Tier 1',h:240,sub:d.desc,spec:`Cost ${d.cost} · holds 3 Prospectors`,
  setup(t){t.st.s=fit(d,t.w,t.h,.58,.56,4);t.st.e=ent(d,t.w/2,t.h*.55,t.st.s);},
  draw(t,g){const e=t.st.e;ds(g,e,TEAM,t.T);
    d.pads.forEach((p,i)=>{const cyc=(t.T*.11+i/3)%1,pad=L2W(e,p[0],p[1]),out=[pad[0]+(pad[0]-e.x)*2.4,pad[1]+(pad[1]-e.y)*2.4-20];let x,y,a,alt;
      if(cyc<.3){const k=cyc/.3,q=1-(1-k)*(1-k);x=out[0]+(pad[0]-out[0])*q;y=out[1]+(pad[1]-out[1])*q;alt=1-q;a=Math.atan2(pad[0]-out[0],-(pad[1]-out[1]));}
      else if(cyc<.6){x=pad[0];y=pad[1];alt=0;a=Math.atan2(pad[0]-out[0],-(pad[1]-out[1]));if(Math.random()<.2){const sil=L2W(e,i%2?6:-6,2);t.fx.parts.push({k:'chunk',x,y,tx:sil[0],ty:sil[1],life:.5,max:.5});}}
      else{const k=(cyc-.6)/.4,q=k*k;x=pad[0]+(out[0]-pad[0])*q;y=pad[1]+(out[1]-pad[1])*q;alt=q;a=Math.atan2(out[0]-pad[0],-(out[1]-pad[1]));}
      drawShip(g,SH.prospector,TEAM,x,y,e.s*.5,a,null,t.T+i,{shadowOff:[2+alt*10,4+alt*14],thrust:cyc>.3&&cyc<.6?.2:1});});}});})();
// defense platform with heavy battery
(()=>{const d=ST.defense;makeTile(stGrid,{name:d.name,tag:'Tier 1',h:240,sub:d.desc,spec:`Cost ${d.cost} · twin battery 34 dmg per slug · 2× PD`,
  setup(t){t.st.s=fit(d,t.w,t.h,.36,.4,3.2);t.st.e=ent(d,t.w/2,t.h*.66,t.st.s);t.st.foe=t.st.foe||{x:-20,y:40,alive:1,vx:36};t.st.cd=t.st.cd??1.5;t.st.mcd=t.st.mcd??1;},
  step(t,dt){const e=t.st.e,f=t.st.foe;tickTurrets(e,dt);f.x+=f.vx*dt;f.y=t.h*.22+Math.sin(f.x*.03)*10;if(f.x>t.w+30){f.x=-30;f.alive=1;}
    aim(e,[f.x,f.y],dt,tt=>tt.type!=='pd');pd(e,t.fx,dt,'me');t.st.cd-=dt;t.st.mcd-=dt;
    if(t.st.cd<=0&&f.alive&&f.x>t.w*.15&&f.x<t.w*.7){t.st.cd=4;battery(t,e,0,()=>[f.x+f.vx*.5,f.y],false,p=>{t.fx.hullHit(p[0],p[1]);if(f.alive&&Math.abs(p[0]-f.x)<20){f.alive=0;t.fx.deathMedium(SH.lancer,opp(),f.x,f.y,1.1,Math.PI/2,[f.vx,0]);}});}
    if(t.st.mcd<=0){t.st.mcd=2.4;const s=[rnd(t.w*.2,t.w*.8),-6];t.fx.missile(s,[rnd(-60,60),60],()=>[e.x,e.y],{team:'foe',sp:100,turn:2,hitR:14,onHit:p=>t.fx.boom(p[0],p[1],'s')});}},
  draw(t,g){const e=t.st.e,f=t.st.foe;if(f.alive)drawShip(g,SH.lancer,opp(),f.x,f.y,1.1,Math.PI/2,null,t.T);ds(g,e,TEAM,t.T);}});})();
(()=>{const d=ST.relay;makeTile(stGrid,{name:d.name,tag:'Tier 2',h:240,sub:d.desc,spec:`Cost ${d.cost} · warps Heimdall, Wraith, Minotaur, Dominion`,
  setup(t){t.st.s=fit(d,t.w,t.h,.6,.56,4);t.st.e=ent(d,t.w/2,t.h*.55,t.st.s);},
  draw(t,g){const e=t.st.e;ds(g,e,TEAM,t.T);g.save();g.globalCompositeOperation='lighter';g.strokeStyle=WC.warp;g.lineWidth=1.6;for(let i=0;i<3;i++){g.globalAlpha=.55;g.beginPath();g.arc(e.x,e.y,e.s*(5+i*2.6),t.T*(1.5+i*.6)+i*2,t.T*(1.5+i*.6)+i*2+2.2);g.stroke();}g.restore();}});})();
(()=>{const d=ST.outpost;makeTile(stGrid,{name:d.name,tag:'Expansion',h:240,sub:d.desc+' A Constructor flies out from your flagship to build it, and can be shot down on the way.',spec:`Cost ${d.cost} · +3 cr/s · PD · cloak sensor`,
  setup(t){t.st.s=fit(d,t.w,t.h,.42,.4,4);t.st.e=ent(d,t.w*.62,t.h*.42,t.st.s);t.st.k=t.st.k||0;},
  step(t,dt){t.st.k=(t.st.k+dt/7)%1;},
  draw(t,g){const e=t.st.e,k=t.st.k,bp=[t.w*.28,t.h*.72];if(k<.75)R2.drawAssembly(g,e.d,TEAM,e.x,e.y,e.s,0,k/.75,t.T);else ds(g,e,TEAM,t.T);
    drawShip(g,SH.builder,TEAM,bp[0],bp[1],2,Math.atan2(e.x-bp[0],-(e.y-bp[1])),null,t.T,{thrust:.2});if(k<.75){g.save();g.globalCompositeOperation='lighter';const q=[bp[0]+ (e.x-bp[0])*.18,bp[1]+(e.y-bp[1])*.18];t.fx.glowLine(g,q,[e.x+rnd(-8,8),e.y+rnd(-8,8)],'#ffd28a',1.2,.6);g.restore();if(Math.random()<.3)t.fx.spark(e.x+rnd(-10,10),e.y+rnd(-10,10),1,'#ffe2b0',60,.25);}}});})();
makeTile(stGrid,{name:'Placing a structure',tag:'State',h:240,sub:'Structures go anywhere inside your field of control. The ghost turns green when there is space and red with a reason when there is not. Outposts grow the field.',spec:'Field: 360 px around the flagship, 190 px per Outpost',
  draw(t,g){const x=t.w/2,y=t.h*.52,a=.4+Math.sin(t.T*3)*.15,r=38;g.strokeStyle=`rgba(79,179,255,${a})`;g.lineWidth=2;g.setLineDash([6,6]);g.beginPath();for(let j=0;j<6;j++){const an=j*Math.PI/3+Math.PI/6;g[j?'lineTo':'moveTo'](x+Math.cos(an)*r,y+Math.sin(an)*r);}g.closePath();g.stroke();g.setLineDash([]);
    g.fillStyle=`rgba(79,179,255,${a+.25})`;g.fillRect(x-11,y-1.5,22,3);g.fillRect(x-1.5,y-11,3,22);const k=(t.T%2)/2;g.strokeStyle=`rgba(79,179,255,${(1-k)*.4})`;g.lineWidth=1.5;g.beginPath();g.arc(x,y,r+k*24,0,7);g.stroke();
    g.fillStyle='#8393a8';g.font='500 12px "IBM Plex Mono", monospace';g.textAlign='center';g.fillText('READY TO BUILD',x,y+r+26);}});

/* ---------- 3. effects board ---------- */
const fxGrid=document.getElementById('fx-sheet');
function duel(o){return makeTile(fxGrid,{h:210,...o,setup(t){t.st.tg=ent(SH[o.target],t.w/2,t.h*.24,o.ts||1.2,Math.PI);t.st.sh=ent(o.look?o.look():SH[o.shooter],t.w/2,t.h*.76,o.ss||1.3,0);t.st.shield=1;if(o.init)o.init(t);},
  step(t,dt){const s=t.st.sh,tg=t.st.tg;tickTurrets(s,dt);tickTurrets(tg,dt);tg.x=t.w/2+Math.sin(t.T*.4)*t.w*(o.sway??.1);aim(s,[tg.x,tg.y],dt,tt=>tt.type!=='pd');pd(tg,t.fx,dt,'red');pd(s,t.fx,dt,'blue');if(o.st)o.st(t,dt);},
  draw(t,g){const s=t.st.sh,tg=t.st.tg;if(tg.alive!==0)ds(g,tg,o.allyTarget?TEAM:opp(),t.T);if(o.drawExtra)o.drawExtra(t,g);(s.d.inst||[[0,0]]).forEach((p,i)=>drawShip(g,s.d,TEAM,s.x+p[0]*s.s,s.y+p[1]*s.s,s.s,0,s.angs,t.T+i,{ts:s.ts}));}});}
const shieldHitAt=(t,f)=>{const a=Math.atan2(f[1]-t.st.tg.y,f[0]-t.st.tg.x);t.fx.shieldHit(()=>ell(t.st.tg),a);};
duel({name:'Pulse lasers',tag:'Laser',target:'lancer',shooter:'wasp',ts:1.3,ss:2.6,period:2.6,sub:'Short cyan bolts. On a shielded target they ripple along the shield edge. Each shot picks one of three laser voices.',spec:'Bolt 8 px, 260 px/s · small ripple 0.28 s',
  fire(t){const s=t.st.sh;[[0,0]].forEach((p,i)=>{for(let k=0;k<4;k++)t.fx.at(k*.14,()=>{const f=[s.x+(k%2?2.5:-2.5)*s.s,s.y-5*s.s],to=edge(t.st.tg,f);t.fx.bolt(f,to,{col:WC.pulse,sp:260,len:8,w:1.5,onHit:()=>{t.fx.shieldHit(()=>ell(t.st.tg),Math.atan2(f[1]-t.st.tg.y,f[0]-t.st.tg.x),'s');t.fx.snd('zap');}});t.fx.snd('pew');});});}});
duel({name:'AP cannon',tag:'Kinetic',target:'bastion',shooter:'lancer',ts:.95,ss:1.5,period:4.6,sub:'The Lancer\'s single heavy cannon. The turret settles, a short charge, then one burnt-orange armor-piercing round that hits like a truck.',spec:'One round · 240 px/s · ignores armor',
  fire(t){const s=t.st.sh;t.fx.snd('batteryCharge',.5,false);t.fx.charge(s,0,.5,()=>{const f=muzzle(s,0),to=[t.st.tg.x+rnd(-6,6),t.st.tg.y+rnd(-10,10)];t.fx.slug(f,to,{col:'#ff7a2e',sp:240,w:2.8,len:14,mr:6,onHit:()=>t.fx.impact(to[0],to[1],'l')});t.fx.snd('batteryFire',false);});}});
duel({name:'Heavy battery',tag:'Capital',target:'hornet',shooter:'bastion',ts:1.2,ss:1.05,period:5,sub:'The Bastion\'s four kinetic batteries ripple-fire. A faint glow as they charge, then slugs leave one barrel after the other with recoil. Heavy hits land with a bigger flash, debris and a small shock ring.',spec:'4 batteries · 200 px/s · heavy impacts',
  fire(t){const s=t.st.sh;[0,1,2,3].forEach((i,k)=>t.fx.at(k*.45,()=>battery(t,s,i,()=>[t.st.tg.x+rnd(-5,5),t.st.tg.y+rnd(-8,8)],false)));}});
duel({name:'Turbolaser refit',tag:'Research',target:'aegis',shooter:'bastion',look:()=>variant(SH.bastion,['bastion_turbo']),ts:1.4,ss:1.05,period:3.8,sub:'After the Turbolaser Refit, the Bastion\'s small lasers become heavy batteries that fire thick cyan bolts.',spec:'Charge 0.42 s · twin bolts · laser damage',
  fire(t){const s=t.st.sh;[4,5].forEach((i,k)=>t.fx.at(k*.5,()=>battery(t,s,i,()=>edge(t.st.tg,tPos(s,i)),true,p=>{shieldHitAt(t,p);t.fx.spark(p[0],p[1],3,WC.shield,90);})));}});
duel({name:'Missiles vs point defense',tag:'Missile',target:'aegis',shooter:'hornet',ts:1.4,ss:1.1,period:4.6,sub:'Six curving missiles with smoke trails. The Aegis point-defense guns stream amber tracers and pick most of them off.',spec:'95 px/s · burst 0.5 s · PD 8 shots/s',
  fire(t){const s=t.st.sh;s.d.salvo[0].pts.forEach((p,i)=>t.fx.at(i*.16,()=>{const f=L2W(s,p[0],p[1]);t.fx.missile(f,[Math.sign(p[0])*rnd(50,80),rnd(-20,5)],()=>[t.st.tg.x,t.st.tg.y],{team:'blue',sp:95,turn:2,hitR:12,onHit:q=>t.fx.boom(q[0],q[1],'s')});}));}});
duel({name:'Prism beam',tag:'Beam',target:'aegis',shooter:'prism',ts:1.4,ss:1.15,period:4.8,sub:'The crystal turret turns and glows, then holds a magenta beam. The shield ripples until it shatters, then the beam bites the hull.',spec:'Charge 0.4 s · beam 1.8 s · layered resonant hum',
  fire(t){const s=t.st.sh;t.fx.charge(s,0,.4,()=>{const from=()=>muzzle(s,0);t.st.shield=1;let broke=0;t.fx.beam(from,()=>t.st.shield>0?edge(t.st.tg,from()):[t.st.tg.x,t.st.tg.y],1.8,{col:WC.beam,onTick:(f,to)=>{if(t.st.shield>0){t.st.shield-=.06;shieldHitAt(t,f);}else{if(!broke){broke=1;t.fx.shieldBreak(ell(t.st.tg));}if(Math.random()<.5)t.fx.spark(to[0],to[1],2,'#ffd9a0',120);}}});});}});
duel({name:'Repair beam',tag:'Support',target:'lancer',shooter:'mender',allyTarget:1,ts:1.5,ss:1.3,period:3.4,sway:.05,sub:'A soft green beam to the most damaged ally, with a random chime from a pentatonic set. Plus marks rise off the hull.',spec:'Beam 2 s · allies only',
  init(t){t.st.tg.rot=0;},st(t,dt){t.st.tg.y=t.h*.28;t.st.tg.x=t.w*.62;if(Math.random()<dt*5)t.fx.smoke(t.st.tg.x+rnd(-4,4),t.st.tg.y+rnd(0,8),1,3,.8);aim(t.st.sh,[t.st.tg.x,t.st.tg.y],dt);},
  fire(t){const s=t.st.sh;t.fx.beam(()=>muzzle(s,0),()=>[t.st.tg.x,t.st.tg.y],2,{kind:'heal',col:WC.heal,w:2});}});
duel({name:'Drone strike',tag:'Carrier',target:'bastion',shooter:'hive',ts:.8,ss:.85,period:7,sub:'Drones punch out through the ray shields on the Hive\'s flank hangars, circle the target, fire, then fly home.',spec:'6 drones · orbit 3.4 s · rebuilt free',
  init(t){t.st.dr=[];},
  fire(t){const s=t.st.sh;s.d.salvo[0].pts.forEach((p,i)=>t.fx.at(i*.22,()=>{const f=L2W(s,p[0],p[1]);t.fx.flash(f[0],f[1],5,WC.shield,.25);t.st.dr.push({x:f[0],y:f[1],vx:Math.sign(p[0])*70,vy:-10,st:'out',t:0,oa:rnd(0,6),cd:.3,hp:p});t.fx.snd('clunk');}));},
  st(t,dt){const tg=t.st.tg,s=t.st.sh;t.st.dr=t.st.dr.filter(d=>{d.t+=dt;let goal;if(d.st==='out'){goal=[tg.x,tg.y];if(Math.hypot(tg.x-d.x,tg.y-d.y)<55){d.st='orb';d.t=0;}}else if(d.st==='orb'){d.oa+=dt*1.6;goal=[tg.x+Math.cos(d.oa)*48,tg.y+Math.sin(d.oa)*30];d.cd-=dt;if(d.cd<=0){d.cd=.6;const to=edge(tg,[d.x,d.y]);t.fx.bolt([d.x,d.y],to,{col:WC.pulse,sp:420,len:6,w:1.2,muzzle:false,onHit:()=>shieldHitAt(t,[d.x,d.y])});t.fx.snd('drone');}if(d.t>3.4)d.st='back';}else{goal=L2W(s,d.hp[0],d.hp[1]);if(Math.hypot(goal[0]-d.x,goal[1]-d.y)<8){t.fx.flash(goal[0],goal[1],4,WC.shield,.2);return false;}}
    const dx=goal[0]-d.x,dy=goal[1]-d.y,dd=Math.hypot(dx,dy)||1,sp=140;d.vx+=(dx/dd*sp-d.vx)*Math.min(1,4*dt);d.vy+=(dy/dd*sp-d.vy)*Math.min(1,4*dt);d.x+=d.vx*dt;d.y+=d.vy*dt;return true;});},
  drawExtra(t,g){t.st.dr.forEach(d=>{const a=Math.atan2(d.vy,d.vx);g.save();g.translate(d.x,d.y);g.rotate(a+Math.PI/2);g.globalCompositeOperation='lighter';g.fillStyle=TEAMS[TEAM].e;g.beginPath();g.arc(0,4,2,0,7);g.fill();g.globalCompositeOperation='source-over';g.fillStyle='#b9c3cf';g.beginPath();g.moveTo(0,-5);g.lineTo(3.6,3.2);g.lineTo(0,1.6);g.lineTo(-3.6,3.2);g.closePath();g.fill();g.fillStyle=TEAMS[TEAM].t;g.fillRect(-.8,-1.8,1.6,3);g.restore();});}});
// interceptor death: wasps strafe across, one is hit and spins out
makeTile(fxGrid,{name:'Interceptor destroyed',tag:'Death',h:210,period:3.2,sub:'A hit fighter spins out trailing smoke, then pops into two burning pieces and a shower of sparks, with debris pings.',spec:'Spin-out 0.42 s · pop · 2 fragments, 0.9 s',
  setup(t){t.st.w=t.st.w||[];},
  fire(t){const y=rnd(t.h*.35,t.h*.6),dir=Math.random()<.5?1:-1;t.st.w.push({x:dir>0?-20:t.w+20,y,vx:dir*90,rot:dir*Math.PI/2,t0:t.T,alive:1,hitAt:t.T+rnd(1,1.6)});},
  step(t,dt){t.st.w=t.st.w.filter(w=>{if(!w.alive)return false;w.x+=w.vx*dt;w.y+=Math.sin(t.T*3+w.t0)*12*dt;if(t.T>w.hitAt){w.alive=0;t.fx.deathSmall(SH.wasp,opp(),w.x,w.y,1.6,w.rot,[w.vx,0]);}return w.x>-40&&w.x<t.w+40;});},
  draw(t,g){t.st.w.forEach(w=>drawShip(g,SH.wasp,opp(),w.x,w.y,1.6,w.rot+Math.sin(t.T*3+w.t0)*.15,null,t.T,{bank:Math.cos(t.T*3+w.t0)*.6,thrust:1.2}));}});
duel({name:'Frigate destroyed',tag:'Death',target:'aegis',shooter:'lancer',ts:1.5,ss:1.3,period:4.6,sway:.06,sub:'One heavy hit: white flash and shockwave, then the hull breaks into three burning wedges that tumble apart and cook off.',spec:'3 fragments · secondary pops · burn 2.4 s',
  fire(t){const s=t.st.sh;if(!t.st.tg.alive)return;t.fx.snd('batteryCharge',.5,false);t.fx.charge(s,0,.5,()=>{const f=muzzle(s,0),tg=t.st.tg;t.fx.snd('batteryFire',false);t.fx.slug(f,[tg.x,tg.y],{col:'#ff7a2e',sp:240,w:2.8,len:14,mr:6,onHit:()=>{t.fx.impact(tg.x,tg.y,'l');tg.alive=0;t.fx.deathMedium(tg.d,opp(),tg.x,tg.y,tg.s,tg.rot,[0,-10]);t.fx.at(3,()=>{tg.alive=1;t.fx.launch(tg.x,tg.y,opp());});}});});}});
makeTile(fxGrid,{name:'Capital destroyed',tag:'Death',h:210,sub:'Chain blasts run along the hull, then it breaks into four burning sections that drift apart and cook off one by one.',spec:'4 blasts · 4 fragments · burn 3 s',period:7,
  setup(t){t.st.e=ent(SH.bastion,t.w/2,t.h*.48,fit(SH.bastion,t.w,t.h,.6,.5,2),0);t.st.alive=t.st.alive??1;},
  fire(t){const e=t.st.e;t.st.alive=0;t.fx.breakShip(e.d,opp(),e.x,e.y,e.s,e.rot);t.fx.at(5.6,()=>{t.st.alive=1;t.fx.launch(e.x,e.y,opp());});},
  draw(t,g){const e=t.st.e;if(t.st.alive)ds(g,e,opp(),t.T);}});
makeTile(fxGrid,{name:'Research refit',tag:'Research',h:210,period:4,sub:'When research finishes, every ship of that class is refitted on the spot: a scan line sweeps the hull and the new parts appear.',spec:'Scan 0.8 s · ring 0.7 s · rising chime',
  setup(t){t.st.up=t.st.up||0;t.st.e=ent(SH.lancer,t.w/2,t.h*.52,2.6,0);},
  fire(t){t.st.up=1-t.st.up;const e=t.st.e;e.d=t.st.up?variant(SH.lancer,['lancer_cap']):SH.lancer;t.fx.refit(e.x,e.y,e.s*24,TEAM);},
  step(t,dt){const e=t.st.e;e.y=t.h*.52+Math.sin(t.T)*2;tickTurrets(e,dt);aim(e,[t.w/2+Math.sin(t.T*.6)*t.w*.4,0],dt);},
  draw(t,g){ds(g,t.st.e,TEAM,t.T);g.fillStyle='#8393a8';g.font='500 11px "IBM Plex Mono", monospace';g.textAlign='left';g.fillText(t.st.up?'SABOT LOADER':'BASE HULL',10,18);}});
makeTile(fxGrid,{name:'Shield break',tag:'Defense',h:210,sub:'When shields hit zero the bubble flashes outward and scatters into shards with a glassy ring. After that, hits spark on the hull.',spec:'Pop 0.3 s · 18 shards · 4 s before regen',period:3.6,
  setup(t){t.st.e=ent(SH.prism,t.w/2,t.h*.5,fit(SH.prism,t.w,t.h,.5,.5,2.2),0);},
  fire(t){const e=t.st.e;for(let i=0;i<5;i++)t.fx.at(i*.16,()=>{t.fx.shieldHit(()=>ell(e),rnd(0,6.28));t.fx.snd('zap');});t.fx.at(.9,()=>t.fx.shieldBreak(ell(e)));},
  draw(t,g){ds(g,t.st.e,opp(),t.T);}});
makeTile(fxGrid,{name:'Mining',tag:'Economy',h:210,sub:'A Prospector holds an amber cutting beam on a rock; ore chunks stream back into its cargo pods.',spec:'Beam 2.2 s · chunk stream 16/s',period:3.8,
  setup(t){t.st.e=ent(SH.prospector,t.w/2,t.h*.74,1.9,0);},
  fire(t){const e=t.st.e;t.fx.beam(()=>L2W(e,0,-12),()=>[t.w/2,t.h*.26],2.2,{kind:'mine',col:WC.ore,w:2});},
  draw(t,g){drawRock(g,42,t.w/2,t.h*.26,24,true,t.T*.15);ds(g,t.st.e,TEAM,t.T);}});

// ---- pop-culture-inspired additions ----
makeTile(fxGrid,{name:'Hyperspace arrival',tag:'Warp',h:230,period:7.5,sub:'Warp Relay reinforcements: a rift tears open, light streaks gather for two seconds, then the ship drops out with a flash and coasts to a stop.',spec:'Rift 2 s · streaks · flash · coast',
  setup(t){t.st.e=ent(SH.minotaur,t.w/2,t.h*.5,fit(SH.minotaur,t.w,t.h,.62,.5,2),0);t.st.on=t.st.on||0;},
  fire(t){const e=t.st.e;t.st.on=0;e.y=t.h*.5;const b=bounds(e.d);t.fx.warpIn(e.x,e.y,0,(b.bot-b.top)*e.s,'#8fb8ff',2);t.fx.at(2,()=>{t.st.on=1;t.st.t0=t.T;e.y=t.h*.5+30;t.fx.snd('horn');});},
  step(t,dt){const e=t.st.e;tickTurrets(e,dt);if(t.st.on){const k=Math.min(1,(t.T-t.st.t0)/1.4);e.y=t.h*.5+30*(1-k)*(1-k)-0;if(t.T-t.st.t0>5)t.st.on=0;}},
  draw(t,g){if(!t.st.on)return;const a=Math.min(1,(t.T-t.st.t0)*4,(5.2-(t.T-t.st.t0))*2);ds(t.g,t.st.e,TEAM,t.T,{alpha:Math.max(0,a),thrust:2-Math.min(1.4,(t.T-t.st.t0))});}});
duel({name:'Hammer Cannon',tag:'Battlecruiser',target:'hive',shooter:'minotaur',ts:.62,ss:.72,period:6.5,sway:.04,sub:'The Minotaur\'s spinal gun. Energy pours into the bow between the horns for 2.4 s, then one enormous round that staggers a capital ship.',spec:'Charge 2.4 s · 560 armor-piercing damage',
  fire(t){const s=t.st.sh,nose=()=>L2W(s,0,-47);t.fx.charges.push({get:nose,life:2.4,max:2.4,col:WC.hammer,r:10,grow:1});t.fx.snd('hammerCharge',2.4);
    t.fx.at(2.4,()=>{const f=nose(),tg=t.st.tg,to=edge(tg,f,.5);t.fx.hammerShot(f,to,{onHit:()=>{t.fx.impact(to[0],to[1],'l');t.fx.boom(to[0],to[1],'m');t.fx.ring(to[0],to[1],6,50,'rgba(255,190,110,1)',.6,2);t.fx.kick(3);}});t.fx.snd('hammerFire');t.fx.kick(2.5);});}});
function specialTile(name,tag,shipId,scale,yNose,P,sub,spec,period){makeTile(fxGrid,{name,tag,h:250,period,sub,spec,
  setup(t){t.st.e=ent(SH[shipId],t.w/2,t.h*.82,scale,0);t.st.row=[.1,.24,.38].map(k=>({y:t.h*k,alive:1}));},
  step(t,dt){tickTurrets(t.st.e,dt);aim(t.st.e,[t.w/2,0],dt);},
  fire(t){const e=t.st.e,nose=()=>L2W(e,0,yNose);t.fx.charges.push({get:nose,life:P.ch,max:P.ch,col:P.col,r:P.w*.9,grow:1});t.fx.snd(P.snd||'waveCharge',P.ch);
    t.fx.at(P.ch,()=>{const hit=new Set();t.fx.wave(nose(),-Math.PI/2,{sp:P.sp,life:2.2,w:P.w,c1:P.c1,c2:P.c2,trail:26,kick:2.5,onTick:w=>{t.st.row.forEach(r=>{if(r.alive&&!hit.has(r)&&Math.abs(w.y-r.y)<P.w){hit.add(r);r.alive=0;t.fx.deathMedium(SH.lancer,opp(),t.w/2,r.y,1,Math.PI,[0,-20]);}});}});
      t.fx.at(3.2,()=>t.st.row.forEach(r=>{r.alive=1;t.fx.launch(t.w/2,r.y,opp());}));});},
  draw(t,g){t.st.row.forEach(r=>{if(r.alive)drawShip(g,SH.lancer,opp(),t.w/2,r.y,1,Math.PI,null,t.T);});ds(g,t.st.e,TEAM,t.T);}});}
makeTile(fxGrid,{name:'Positron cannon',tag:'Experimental',h:250,period:7.5,sub:'The Heimdall\'s bow aperture glows for 2.6 s, then a destructive positron beam lances out and holds for 2.4 s, burning through every ship along its length while the hull sweeps it.',spec:'Charge 2.6 s · beam 2.4 s · 520 to everything in line',
  setup(t){t.st.e=ent(SH.heimdall,t.w/2,t.h*.86,.62,0);t.st.row=[.1,.24,.38].map((k,i)=>({y:t.h*k,x:t.w/2+(i-1)*14,alive:1}));},
  step(t,dt){tickTurrets(t.st.e,dt);aim(t.st.e,[t.w/2,0],dt);t.st.e.rot=t.st.beam?Math.sin((t.T-t.st.beam)*1.6)*.06:0;},
  fire(t){const e=t.st.e,nose=()=>L2W(e,0,-88);t.fx.charges.push({get:nose,life:2.6,max:2.6,col:WC.wave,r:11,grow:1});t.fx.snd('waveCharge',2.6);
    t.fx.at(2.6,()=>{t.st.beam=t.T;t.fx.kick(2.5);t.fx.lance(nose,()=>e.rot-Math.PI/2,t.h,2.4,{w:9,col:'#9cb8ff',onTick:(f,a)=>{t.st.row.forEach(r=>{const pp=Math.abs((r.x-f[0])*Math.cos(a+Math.PI/2)+(r.y-f[1])*Math.sin(a+Math.PI/2));if(r.alive&&pp<14){r.hp=(r.hp??1)-.09;if(Math.random()<.4)t.fx.spark(r.x,r.y,2,'#cfe0ff',100,.3);if(r.hp<=0){r.alive=0;r.hp=1;t.fx.deathMedium(SH.lancer,opp(),r.x,r.y,1,Math.PI,[0,-20]);}}});}});
      t.fx.at(2.6,()=>{t.st.beam=0;});t.fx.at(4.2,()=>t.st.row.forEach(r=>{if(!r.alive){r.alive=1;t.fx.launch(r.x,r.y,opp());}}));});},
  draw(t,g){t.st.row.forEach(r=>{if(r.alive)drawShip(g,SH.lancer,opp(),r.x,r.y,1,Math.PI,null,t.T);});ds(g,t.st.e,TEAM,t.T);}});
makeTile(fxGrid,{name:'Weapon variety',tag:'Combat',h:230,period:1.6,sub:'Each weapon family reads differently at a glance: laser turrets fire instant pulse beams, laser batteries throw wobbling plasma bolts, broadside autocannons spit tracer streams, and kinetic batteries fire heavy orange slugs.',spec:'Pulse · plasma · tracer stream · slug',
  setup(t){t.st.e=ent(SH.bastion,t.w/2,t.h*.2,fit(SH.bastion,t.w,t.h,.32,.3,1.4),Math.PI);t.st.k=t.st.k||0;},
  fire(t){const e=t.st.e,src=[.14,.38,.62,.86].map(k=>[t.w*k,t.h*.9]),to=()=>[e.x+rnd(-14,14),e.y+rnd(-20,20)];t.st.k++;
    t.fx.zap(src[0],to(),WC.laser,1.3);t.fx.snd('laser');
    t.fx.at(.2,()=>{t.fx.plasma(src[1],to(),{col:WC.laser});t.fx.snd('batteryFire',true,1);});
    t.fx.at(.35,()=>{t.fx.stream(src[2],to,5,'#ffb35c');t.fx.snd('pd');});
    t.fx.at(.5,()=>{const q=to();t.fx.slug(src[3],q,{col:'#ff7a2e',sp:200,w:2.4,len:12,onHit:()=>t.fx.impact(q[0],q[1],'m')});t.fx.snd('batteryFire',false,1.4);});},
  draw(t,g){ds(g,t.st.e,opp(),t.T);g.fillStyle='#8393a8';g.font='500 10px "IBM Plex Mono", monospace';g.textAlign='center';['PULSE','PLASMA','TRACER','SLUG'].forEach((l,i)=>g.fillText(l,t.w*[.14,.38,.62,.86][i],t.h*.97));}});
makeTile(fxGrid,{name:'Mass driver',tag:'Experimental',h:250,period:7,sub:'The Tyrant charges its spine, then fires a dense white-gold slug. Shock rings pop along its path and it punches through every ship in line.',spec:'Charge 2.4 s · 420 piercing · shock-ring trail',
  setup(t){t.st.e=ent(SH.tyrant,t.w/2,t.h*.82,.55,0);t.st.row=[.1,.24,.38].map(k=>({y:t.h*k,alive:1}));},
  fire(t){const e=t.st.e,nose=()=>L2W(e,0,-80);t.fx.charges.push({get:nose,life:2.4,max:2.4,col:WC.spinal,r:13,grow:1});t.fx.snd('hammerCharge',2.4);t.fx.at(2.4,()=>{const hit=new Set();t.fx.driver(nose(),-Math.PI/2,{sp:280,life:1.4,onTick:p=>{t.st.row.forEach(r=>{if(r.alive&&!hit.has(r)&&Math.abs(p.y-r.y)<10){hit.add(r);r.alive=0;t.fx.deathMedium(SH.lancer,opp(),t.w/2,r.y,1,Math.PI,[0,-20]);}});}});t.fx.at(3,()=>t.st.row.forEach(r=>{r.alive=1;t.fx.launch(t.w/2,r.y,opp());}));});},
  draw(t,g){t.st.row.forEach(r=>{if(r.alive)drawShip(g,SH.lancer,opp(),t.w/2,r.y,1,Math.PI,null,t.T);});ds(g,t.st.e,TEAM,t.T);}});
makeTile(fxGrid,{name:'Ion storm',tag:'Experimental',h:250,period:7.5,sub:'The Dominion launches a slow ball of lightning. It arcs to every ship near its path, stunning them, then bursts in an EMP ring.',spec:'Charge 2.2 s · arcs every 0.28 s · EMP burst stuns 3 s',
  setup(t){t.st.e=ent(SH.dominion,t.w/2,t.h*.86,.4,0);t.st.f=[[.28,.3],[.7,.22],[.42,.12],[.62,.42]].map(p=>({x:t.w*p[0],y:t.h*p[1],st:0}));},
  fire(t){const e=t.st.e,nose=()=>L2W(e,0,-90);t.fx.charges.push({get:nose,life:2.2,max:2.2,col:WC.ion,r:13,grow:1});t.fx.snd('waveCharge',2.2);t.fx.at(2.2,()=>{t.fx.storm(nose(),-Math.PI/2,{sp:70,life:2.8,onTick:(p,dt)=>{p.zap-=dt;if(p.zap>0)return;p.zap=.28;t.st.f.forEach(f=>{if(Math.hypot(f.x-p.x,f.y-p.y)<100){t.fx.lightning([[p.x,p.y],[f.x,f.y]],WC.ion,.22);f.st=t.T+1.6;}});t.fx.snd('ion');},onEnd:p=>t.fx.nova(p.x,p.y,80,{c1:'110,150,255',life:.6})});});},
  draw(t,g){t.st.f.forEach(f=>{drawShip(g,SH.aegis,opp(),f.x,f.y,1,Math.PI,null,t.T);if(t.T<f.st){g.save();g.globalCompositeOperation='lighter';for(let i=0;i<2;i++){const a1=rnd(0,6.28);t.fx.arc(g,f.x+Math.cos(a1)*10,f.y+Math.sin(a1)*8,f.x+Math.cos(a1+1.2)*10,f.y+Math.sin(a1+1.2)*8,WC.ion);}g.restore();}});ds(g,t.st.e,TEAM,t.T);}});
makeTile(fxGrid,{name:'Halo Nova',tag:'Experimental',h:250,period:6,sub:'The Halo gathers light in its core, then releases an expanding double-helix ring. Enemies it crosses take damage; allied shields it crosses are recharged.',spec:'Radius 190 · 130 damage · +150 ally shields',
  setup(t){t.st.e=ent(SH.halo,t.w/2,t.h*.5,.9,0);t.st.f=[0,1,2,3,4].map(i=>{const a=i/5*6.283+.3;return {x:t.w/2+Math.cos(a)*t.w*.38,y:t.h*.5+Math.sin(a)*t.h*.36,alive:1};});},
  fire(t){const e=t.st.e;t.fx.charges.push({get:()=>[e.x,e.y],life:2.2,max:2.2,col:WC.shield,r:16,grow:1});t.fx.snd('waveCharge',2.2);t.fx.at(2.2,()=>{t.fx.nova(e.x,e.y,Math.max(t.w,t.h)*.48,{life:1.2,onRing:n=>{t.st.f.forEach(f=>{if(f.alive&&Math.hypot(f.x-n.x,f.y-n.y)<n.r){f.alive=0;t.fx.impact(f.x,f.y,'l');t.fx.at(2.4,()=>{f.alive=1;});}});}});});},
  draw(t,g){t.st.f.forEach(f=>{if(f.alive)drawShip(g,SH.wasp,opp(),f.x,f.y,1.4,Math.atan2(t.st.e.x-f.x,-(t.st.e.y-f.y)),null,t.T);});ds(g,t.st.e,TEAM,t.T);}});
duel({name:'Cloak and torpedoes',tag:'Raider',target:'hornet',shooter:'wraith',ts:1.2,ss:1.8,period:5.5,sway:.05,sub:'The Wraith is almost invisible until it strikes: it shimmers in, fires two plasma torpedoes and fades out again. Aegis sensors can see it.',spec:'Cloaked 93% · decloak 0.5 s · 2 × 110 plasma',
  init(t){t.st.cl=1;t.st.dec=0;},st(t,dt){t.st.dec-=dt;const want=t.st.dec>0?0:1;if(want&&t.st.was){t.st.was=0;t.fx.snd('cloak');}if(!want)t.st.was=1;t.st.cl+=(want-t.st.cl)*Math.min(1,dt*3);},
  fire(t){const s=t.st.sh;t.st.dec=3;t.fx.snd('decloak');t.fx.at(.55,()=>[-1,1].forEach((sd,k)=>t.fx.at(k*.28,()=>{const f=L2W(s,sd*2,-18),to=edge(t.st.tg,f,.5);t.fx.slug(f,to,{col:WC.plasma,sp:150,w:3.2,len:10,mr:6,onHit:()=>{t.fx.impact(to[0],to[1],'l');t.fx.flash(to[0],to[1],10,WC.plasma,.25);}});t.fx.snd('plasma');})));}});
tiles[tiles.length-1].o.draw=function(t,g){const s=t.st.sh,tg=t.st.tg,a=(1-.88*t.st.cl)*(.9+Math.sin(t.T*23)*.1);ds(g,tg,opp(),t.T);drawShip(g,s.d,TEAM,s.x,s.y,s.s,0,null,t.T,{alpha:a,shadow:a>.5});};
duel({name:'Ion cannon',tag:'Dreadnought',target:'bastion',shooter:'dominion',ts:.62,ss:.62,period:5.5,sway:.04,sub:'The Dominion\'s ion cannons fire electric-blue bolts that lock down the target: its turrets freeze and arcs crawl over the hull for 2.4 s.',spec:'Ion 40 dmg · stun 2.4 s · no turret fire',
  init(t){t.st.stun=0;},
  fire(t){const s=t.st.sh;[8,9].forEach((i,k)=>t.fx.at(k*.6,()=>battery(t,s,i,()=>edge(t.st.tg,tPos(s,i),.5),'ion',p=>{t.fx.impact(p[0],p[1],'m');t.st.stun=t.T+2.4;t.fx.snd('ion');})));},
  drawExtra(t,g){if(t.T<t.st.stun){const e=t.st.tg,r=bounds(e.d).hw*e.s,L=(bounds(e.d).bot-bounds(e.d).top)*e.s;g.save();g.globalCompositeOperation='lighter';for(let i=0;i<3;i++){const a1=rnd(0,6.28),a2=a1+rnd(.6,1.6);t.fx.arc(g,e.x+Math.cos(a1)*r,e.y+Math.sin(a1)*L*.4,e.x+Math.cos(a2)*r,e.y+Math.sin(a2)*L*.4,WC.ion);}g.restore();}}});

// ---- research-driven additions: frigate specialists and battleships ----
makeTile(fxGrid,{name:'Chain lightning',tag:'Ion frigate',h:220,period:4.2,sub:'The Arc charges its prongs, then a bolt jumps target to target. Great against shields and drone swarms.',spec:'3 jumps · 70% damage per jump · kills drones it passes',
  setup(t){t.st.e=ent(SH.arc,t.w/2,t.h*.8,1.6,0);t.st.f=[[.3,.24],[.5,.16],[.7,.26]].map(p=>({x:t.w*p[0],y:t.h*p[1],alive:1}));},
  fire(t){const e=t.st.e,src=()=>L2W(e,0,-25);t.fx.charges.push({get:src,life:.3,max:.3,col:WC.ion,r:5});t.fx.at(.3,()=>{t.fx.lightning([src()].concat(t.st.f.map(f=>[f.x,f.y])),WC.ion,.35);t.st.f.forEach(f=>t.fx.impact(f.x,f.y,'m'));t.fx.snd('ion');});},
  draw(t,g){t.st.f.forEach(f=>drawShip(g,SH.wasp,opp(),f.x,f.y,1.6,Math.PI,null,t.T));ds(g,t.st.e,TEAM,t.T);}});
makeTile(fxGrid,{name:'Minefield',tag:'Minelayer',h:220,period:6,sub:'The Sower lobs proximity mines ahead of the line. A ship that pushes through takes a heavy blast.',spec:'3 mines per volley · arm 0.9 s · 150 blast',
  setup(t){t.st.e=ent(SH.sower,t.w/2,t.h*.84,1.6,0);t.st.m=[];t.st.foe={y:-30,alive:0};},
  fire(t){const e=t.st.e;t.st.m=[];[-.22,0,.22].forEach((dx,i)=>t.fx.at(i*.3,()=>{const f=L2W(e,0,8),to=[t.w/2+dx*t.w,t.h*.5];t.fx.bolt(f,to,{col:'#ff7050',sp:120,ball:1,mr:4,onHit:()=>t.st.m.push({x:to[0],y:to[1],arm:.9})});t.fx.snd('clunk');}));t.fx.at(1.6,()=>{t.st.foe={y:-20,alive:1};});},
  step(t,dt){t.st.m.forEach(m=>m.arm-=dt);const f=t.st.foe;if(f.alive){f.y+=40*dt;const hit=t.st.m.find(m=>m.arm<=0&&Math.abs(m.y-f.y)<16&&Math.abs(m.x-t.w/2)<20);if(hit){f.alive=0;t.st.m.splice(t.st.m.indexOf(hit),1);t.fx.boom(hit.x,hit.y,'m');t.fx.deathMedium(SH.lancer,opp(),t.w/2,f.y,1.1,Math.PI,[0,30]);}}},
  draw(t,g){t.st.m.forEach(m=>{g.fillStyle='#2a313b';g.beginPath();g.arc(m.x,m.y,4,0,7);g.fill();if(m.arm<=0&&Math.sin(t.T*6)>.5){g.fillStyle='#ff7050';g.beginPath();g.arc(m.x,m.y,1.5,0,7);g.fill();}});if(t.st.foe.alive)drawShip(g,SH.lancer,opp(),t.w/2,t.st.foe.y,1.1,Math.PI,null,t.T);ds(g,t.st.e,TEAM,t.T);}});
makeTile(fxGrid,{name:'Barrier wall',tag:'Barrier frigate',h:220,period:.7,sub:'The Warden projects a curved energy wall ahead of itself. Shots aimed at ships behind it stop at the wall.',spec:'Soaks 420 · collapses for 8 s · regenerates',
  setup(t){t.st.e=ent(SH.warden,t.w/2,t.h*.62,1.5,0);t.st.al=ent(SH.lancer,t.w/2+12,t.h*.86,1.1,0);t.st.k=1;},
  fire(t){const e=t.st.e,R=46*e.s,a=-Math.PI/2+rnd(-.5,.5),bx=e.x+Math.cos(a)*R,by=e.y+Math.sin(a)*R,f=[t.w/2+rnd(-60,60),8];t.fx.bolt(f,[bx,by],{col:WC.laser,sp:300,len:10,w:1.8,onHit:()=>{t.fx.flash(bx,by,6,WC.shield,.18);t.fx.spark(bx,by,3,WC.shield,90,.3);t.st.k=1;}});},
  draw(t,g){const e=t.st.e,R=46*e.s;ds(g,t.st.al,TEAM,t.T);ds(g,e,TEAM,t.T);t.st.k=Math.max(0,t.st.k-.02);g.save();g.globalCompositeOperation='lighter';g.strokeStyle=WC.shield;g.globalAlpha=.3+t.st.k*.3;g.lineWidth=2.4;g.beginPath();g.arc(e.x,e.y,R,-Math.PI/2-.62,-Math.PI/2+.62);g.stroke();g.globalAlpha=.1;g.lineWidth=8;g.stroke();g.restore();}});
makeTile(fxGrid,{name:'Artillery',tag:'Battleship',h:230,period:3.6,sub:'The Leviathan lobs heavy shells in high arcs over its own line. Each one lands with a wide splash; it cannot hit anything closer than 110 px.',spec:'Range 420 · splash 34 · min range 110',
  setup(t){t.st.e=ent(SH.leviathan,t.w/2,t.h*.78,.95,0);t.st.k=0;},
  fire(t){const e=t.st.e,i=t.st.k++%3;const to=[t.w/2+rnd(-40,40),t.h*.12+rnd(0,14)];t.fx.charge(e,i,.5,()=>{t.fx.shell(muzzle(e,i),to,{onHit:p=>{t.fx.boom(p[0],p[1],'m');t.fx.impact(p[0],p[1],'l');}});t.fx.snd('batteryFire',false,2.2);});},
  step(t,dt){tickTurrets(t.st.e,dt);aim(t.st.e,[t.w/2,t.h*.1],dt);},
  draw(t,g){[[.35,.12],[.5,.08],[.65,.14]].forEach(p=>drawShip(g,SH.hornet,opp(),t.w*p[0],t.h*p[1],.7,Math.PI,null,t.T));ds(g,t.st.e,TEAM,t.T);}});
makeTile(fxGrid,{name:'Broadside',tag:'Battleship',h:230,period:5,sub:'The Paladin\'s six flank batteries swing out and fire together in a rolling broadside while the forward battery keeps working.',spec:'6 batteries · 50 per slug · 9 s volley',
  setup(t){t.st.e=ent(SH.paladin,t.w/2,t.h*.55,1,0);t.st.l=[t.w*.1,t.h*.5];t.st.r=[t.w*.9,t.h*.55];},
  step(t,dt){const e=t.st.e;tickTurrets(e,dt);(e.d.turrets||[]).forEach((tt,i)=>{if(tt.type==='pd')return;const tg=i===0?[t.w/2,0]:(tt.x<0?t.st.l:t.st.r),p=tPos(e,i),want=Math.atan2(tg[1]-p[1],tg[0]-p[0]),df=Math.atan2(Math.sin(want-e.angs[i]),Math.cos(want-e.angs[i]));e.angs[i]+=Math.max(-1.1*dt,Math.min(1.1*dt,df));});},
  fire(t){const e=t.st.e;[1,2,3,4,5,6].forEach((i,j)=>t.fx.at(j*.09,()=>{const tg=e.d.turrets[i].x<0?t.st.l:t.st.r;battery(t,e,i,()=>[tg[0]+rnd(-6,6),tg[1]+rnd(-12,12)],false);}));},
  draw(t,g){drawShip(g,SH.aegis,opp(),t.st.l[0],t.st.l[1],1.1,Math.PI/2,null,t.T);drawShip(g,SH.aegis,opp(),t.st.r[0],t.st.r[1],1.1,-Math.PI/2,null,t.T);ds(g,t.st.e,TEAM,t.T);}});

/* ---------- 4. map kit ---------- */
const mapGrid=document.getElementById('map-sheet');
makeTile(mapGrid,{name:'Backdrop',tag:'Layer 0–2',h:220,sub:'Dim nebula, a dust layer and three star sizes, plus a dark gas giant. Low contrast so ships always read on top. Near stars scroll at 40% for parallax when you pan.',spec:'Baked once per map · 440 × 1500 world',
  under(t,g){const n=bakeNebula(Math.round(t.w),Math.round(t.h),11,{planet:1});g.drawImage(n.cv,0,0,t.w,t.h);g.fillStyle='rgba(210,225,255,.55)';for(let i=0;i<30;i++){const y=(i*53.3+t.T*(4+i%4))%t.h,x=(i*97.7)%t.w;g.fillRect(x,y,1,1);}}});
makeTile(mapGrid,{name:'Asteroid kit',tag:'Props',h:220,sub:'Plain rock in three sizes, and ore rock with amber veins that mark mineable fields at a glance.',spec:'Baked per seed · slow spin · ore glints',
  draw(t,g){const row=(y,ore)=>[8,13,20].forEach((r,i)=>drawRock(g,i*7+(ore?3:1),t.w*(.2+i*.3),y,r,ore,t.T*.12*(i%2?1:-1)));row(t.h*.3,false);row(t.h*.72,true);
    g.fillStyle='#8393a8';g.font='500 11px "IBM Plex Mono", monospace';g.textAlign='left';g.fillText('PLAIN',10,16);g.fillText('ORE',10,t.h*.52);}});
makeTile(mapGrid,{name:'Lane markers',tag:'Overlay',h:220,sub:'Front line glow where the fleets meet, the Hold line and field yield tags. All overlays stay under 40% opacity.',spec:'Front line amber · Hold line team color · tags mono 10 px',
  draw(t,g){const w=t.w,h=t.h;const fy=h*.38+Math.sin(t.T*.6)*10;const gr=g.createLinearGradient(0,0,w,0);gr.addColorStop(0,'rgba(240,180,76,0)');gr.addColorStop(.5,'rgba(240,180,76,.6)');gr.addColorStop(1,'rgba(240,180,76,0)');g.fillStyle=gr;g.fillRect(16,fy-.75,w-32,1.5);
    g.fillStyle='#f0b44c';g.font='500 10px "IBM Plex Mono", monospace';g.textAlign='center';g.fillText('FRONT',w/2,fy-8);
    g.strokeStyle='rgba(79,179,255,.45)';g.setLineDash([4,6]);g.lineWidth=1.2;g.beginPath();g.moveTo(24,h*.66);g.lineTo(w-24,h*.66);g.stroke();g.setLineDash([]);g.fillStyle='#7cc8ff';g.fillText('HOLD LINE',w/2,h*.66-7);
    [[.2,'HOME 1×'],[.5,'CORE 3×'],[.8,'FLANK 2×']].forEach(([x,l],i)=>{drawRock(g,90+i,w*x,h*.86,7,true,t.T*.1);g.fillStyle='rgba(9,13,19,.8)';const tw=g.measureText(l).width+10;g.fillRect(w*x-tw/2,h*.86+11,tw,15);g.fillStyle='#d9e1eb';g.fillText(l,w*x,h*.86+22);});}});

/* ---------- 5. build + research sheets (inside the phone) ---------- */
function icon(d,size,team='blue'){const c=document.createElement('canvas');c.width=size*DPR;c.height=size*DPR;c.style.width=c.style.height=size+'px';const g=c.getContext('2d');g.setTransform(DPR,0,0,DPR,0,0);R2.res=1;const s=fit(d,size,size,.8,.8,3);drawShip(g,d,team,size/2,size/2+(-(bounds(d).top+bounds(d).bot)/2)*s,s,0,null,1.3,{nav:false,shadow:false});return c;}
const tierOf=u=>({T1:1,T2:2,T3:3,EXP:4}[u]);
const rows=document.getElementById('sheet-rows');
STATIONS.forEach(d=>{const row=document.createElement('div');row.className='srow';const ic=document.createElement('div');ic.className='sicon';ic.appendChild(icon(d,44));row.appendChild(ic);
  const tier=tierOf(d.unlock);const list=d.builds.length&&!['miningdock','relay','outpost'].includes(d.id)?d.builds:[null];
  const btns=list.map(sid=>{const cost=sid?COST[sid]:COST[d.id];const label=sid?SH[sid].name:'Build';const bt=tier;return `<button class="sbtn" data-build="${d.id}${sid?':'+sid:''}" data-cost="${cost}" data-tier="${bt}">${label}<small>${cost}</small></button>`;}).join('');
  row.insertAdjacentHTML('beforeend',`<div class="sinfo"><b>${d.name}</b><small data-lockmsg="${d.id}" hidden></small><div class="sbtns">${btns}</div></div>`);rows.appendChild(row);});
const wrows=document.getElementById('warp-rows');
WARP.forEach(o=>{const row=document.createElement('div');row.className='srow';const ic=document.createElement('div');ic.className='sicon';ic.appendChild(icon(SH[o.id],44));row.appendChild(ic);
  row.insertAdjacentHTML('beforeend',`<div class="sinfo"><b>${SH[o.id].name}${o.n>1?' ×'+o.n:''} <span class="for">${SH[o.id].cls}</span></b><p>${o.txt}</p><div class="sbtns"><button class="sbtn" data-warp="${o.id}">Warp in<small>${o.cost} · ${o.cd}s</small></button><small class="rstate" data-wstate="${o.id}"></small></div></div>`);wrows.appendChild(row);});
const rrows=document.getElementById('research-rows');
UPGRADES.forEach(u=>{const row=document.createElement('div');row.className='srow';const ic=document.createElement('div');ic.className='sicon';ic.appendChild(icon(u.ship?variant(SH[u.ship],[u.id]):u.id==='logistics'?ST.miningdock:u.id==='jumpdrive'?ST.relay:ST.capyard,44));row.appendChild(ic);
  row.insertAdjacentHTML('beforeend',`<div class="sinfo"><b>${u.name}${u.ship?` <span class="for">${SH[u.ship].name}</span>`:''}</b><p>${u.desc}</p><div class="sbtns"><button class="sbtn" data-research="${u.id}">Research<small>${u.cost} · ${u.time}s</small></button><small class="rstate" data-rstate="${u.id}"></small></div></div>`);rrows.appendChild(row);});
const kit=document.getElementById('kit-research');if(kit)UPGRADES.filter(u=>u.ship).slice(0,4).forEach(u=>{const row=document.createElement('div');row.className='srow';const ic=document.createElement('div');ic.className='sicon';ic.appendChild(icon(variant(SH[u.ship],[u.id]),44));row.appendChild(ic);row.insertAdjacentHTML('beforeend',`<div class="sinfo"><b>${u.name} <span class="for">${SH[u.ship].name}</span></b><p>${u.desc}</p></div>`);kit.appendChild(row);});

/* ---------- 6. game + loop ---------- */
const game=createGame(document.getElementById('game'));
const vis=new IntersectionObserver(es=>es.forEach(e=>{const t=tiles.find(t=>t.el===e.target);if(t)t.visible=e.isIntersecting;if(e.target.id==='game')game.visible=e.isIntersecting;}),{rootMargin:'120px'});
tiles.forEach(t=>vis.observe(t.el));vis.observe(document.getElementById('game'));game.visible=true;
let last=performance.now();
function loop(now){const dt=Math.min(.05,(now-last)/1000);last=now;
  if(game.visible){game.update(dt);game.render();}
  tiles.forEach(t=>{if(t.visible)tickTile(t,dt);});
  requestAnimationFrame(loop);}
requestAnimationFrame(loop);
addEventListener('resize',()=>tiles.forEach(t=>{t.w=0;}));
document.querySelectorAll('[data-team]').forEach(b=>b.addEventListener('click',()=>{TEAM=b.dataset.team;document.querySelectorAll('[data-team]').forEach(x=>x.setAttribute('aria-pressed',x===b));}));
document.querySelectorAll('[data-upg]').forEach(b=>b.addEventListener('click',()=>{UPGRADED=b.dataset.upg==='1';document.querySelectorAll('[data-upg]').forEach(x=>x.setAttribute('aria-pressed',x===b));}));
})();
