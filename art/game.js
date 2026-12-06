/* Live phone mock of the battle screen (throwaway prototype code).
   - Real class scale: capitals dwarf frigates. Pinch / ctrl+wheel / buttons to zoom, drag to pan.
   - Ships fly with steering physics and pass through each other; turrets do the aiming.
   - Formations space rows by ship length and stop where the back row can still fire.
   - Ships are visibly built inside their dock bay, then slide out. Capitals build on a pad. */
"use strict";
(()=>{
const {SHIPS,STATIONS,UPGRADES,UPG,variant}=window.CF;
const SH=Object.fromEntries(SHIPS.map(s=>[s.id,s])),ST=Object.fromEntries(STATIONS.map(s=>[s.id,s]));
const {drawShip,drawRock,drawAssembly,bakeNebula,bounds,TEAMS,WC,rnd,TL,DPR,tickTurrets}=window.R2;
const W=520,H=1800,VW=360,VH=722,WAVE=18,CX=W/2,CAP_BUILD=54,ZMIN=.7,ZMAX=2.4;
const U={
  kraken:{hp:9000,sh:0,sp:8,acc:4,turn:.3,rng:240,sc:1,role:'front',w:[{t:'lash',cd:2.6,dmg:110},{t:'corrupt',cd:10,rad:230,dmg:70},{t:'drones',cd:12,n:6}],size:'l',cap:1,exp:1},
  concordia:{hp:2400,sh:800,sp:9,acc:5,turn:.3,rng:340,sc:.8,role:'back',w:[{t:'gun',tur:0,cd:6,dmg:60},{t:'gun',tur:1,cd:6,dmg:60,off:3}],pd:1,size:'l'},
  gnat:{hp:110,sh:40,sp:34,acc:36,turn:2,rng:160,sc:1.3,role:'front',w:[{t:'gun',tur:0,cd:2.2,dmg:9},{t:'leech',cd:7,dur:3,dps:14}],size:'s'},
  jackal:{hp:240,sh:60,sp:30,acc:30,turn:1.6,rng:180,sc:1,role:'front',w:[{t:'gun',tur:0,cd:2.8,dmg:16},{t:'harpoon',cd:12,dur:5}],size:'s'},
  magpie:{hp:420,sh:140,sp:22,acc:20,turn:1.1,rng:220,sc:.95,role:'mid',w:[{t:'lasbeam',tur:0,cd:3.2,dps:13,dur:1.4,ch:.3}],scavenge:1,size:'m'},
  torch:{hp:460,sh:120,sp:26,acc:26,turn:1.3,rng:120,sc:1,role:'front',w:[{t:'flamer',cd:1.0,dmg:10}],rush:1,size:'m'},
  scrapmother:{hp:1500,sh:400,sp:10,acc:6,turn:.3,rng:340,sc:1,role:'back',w:[{t:'drones',cd:10,n:6},{t:'flak',tur:0,cd:3.6,dmg:16},{t:'flak',tur:1,cd:3.6,dmg:16,off:1.5}],weld:1,pd:1,size:'l',cap:1},
  maw:{hp:5200,sh:1500,sp:7,acc:4,turn:.2,rng:280,sc:1,role:'front',w:[{t:'magnet',cd:11,rad:240},{t:'gun',tur:0,cd:5,dmg:60},{t:'gun',tur:1,cd:5,dmg:60,off:2.5},{t:'flak',tur:2,cd:3.6,dmg:18},{t:'flak',tur:3,cd:3.6,dmg:18,off:1.8}],grinder:1,horn:1,size:'l',cap:1,exp:1},
  wasp:{hp:150,sh:50,sp:30,acc:34,turn:1.8,rng:190,sc:1.75,role:'front',aimHull:1,w:[{t:'pulse',cd:3.2,dmg:10,n:4}],size:'s'},
  lancer:{hp:180,sh:40,sp:26,acc:26,turn:1.4,rng:280,sc:.9,role:'front',w:[{t:'cannon',tur:0,cd:7.2,dmg:95,ch:.5}],size:'m'},
  aegis:{hp:160,sh:80,sp:26,acc:26,turn:1.4,rng:190,sc:1.22,role:'mid',w:[{t:'flak',tur:0,cd:3.6,dmg:16}],pd:1,size:'m'},
  hornet:{hp:300,sh:60,sp:22,acc:20,turn:1,rng:300,sc:.82,role:'back',w:[{t:'missiles',cd:11,dmg:26,n:4}],pd:1,size:'m'},
  prism:{hp:280,sh:120,sp:24,acc:22,turn:1.1,rng:250,sc:.82,role:'back',w:[{t:'beam',tur:0,cd:8,dps:22,dur:2.8,ch:.5}],size:'m'},
  mender:{hp:220,sh:100,sp:24,acc:22,turn:1.1,rng:230,sc:.82,role:'back',w:[{t:'heal',tur:0,cd:4.5,hps:26,dur:3}],size:'m'},
  bastion:{hp:1400,sh:450,sp:11,acc:7,turn:.35,rng:340,sc:1.2,role:'front',w:[{t:'gun',tur:0,cd:7.6,dmg:86,ch:.75,splash:20},{t:'gun',tur:1,cd:7.6,dmg:86,ch:.75,off:3.8,splash:20},{t:'gun',tur:2,cd:5.8,dmg:46,ch:.6,off:1.3},{t:'gun',tur:3,cd:5.8,dmg:46,ch:.6,off:3.2},{t:'gun',tur:4,cd:2,dmg:22},{t:'gun',tur:5,cd:2,dmg:22,off:1}],pd:1,size:'l',cap:1},
  hive:{hp:1500,sh:500,sp:12,acc:7,turn:.35,rng:380,sc:1.15,role:'back',w:[{t:'drones',cd:9,n:8},{t:'gun',tur:4,cd:6,dmg:46},{t:'gun',tur:5,cd:6,dmg:46,off:3}],pd:1,size:'l',cap:1},
  heimdall:{exp:1,hp:3400,sh:1500,sp:12,acc:8,turn:.32,rng:420,sc:1,role:'front',aimHull:1,w:[{t:'positron',cd:24,dmg:1800,ch:2.6,dur:2.4,bw:18,hitw:12,length:440,dtype:'wave'},{t:'missiles',cd:12,dmg:22,n:12},{t:'gun',tur:0,cd:7,dmg:60,ch:.6},{t:'gun',tur:1,cd:7,dmg:60,ch:.6,off:2},{t:'gun',tur:2,cd:7,dmg:70,ch:.6,off:4},{t:'gun',tur:3,cd:6,dmg:50,off:1},{t:'gun',tur:4,cd:6,dmg:50,off:3},{t:'gun',tur:5,cd:4.4,dmg:40},{t:'lasbeam',tur:6,cd:4,dps:20,dur:1.4,ch:.3},{t:'lasbeam',tur:7,cd:4,dps:20,dur:1.4,ch:.3,off:1}],pd:1,size:'l',cap:1},
  warden:{hp:300,sh:140,sp:24,acc:22,turn:1.2,rng:200,sc:.95,role:'front',barrier:420,w:[{t:'lasbeam',tur:0,cd:3,dps:15,dur:1.5,ch:.3}],size:'m'},
  vanguard:{hp:620,sh:200,sp:22,acc:20,turn:1,rng:270,sc:1,role:'front',w:[{t:'cannon',tur:0,cd:6.4,dmg:95,ch:.45},{t:'cannon',tur:1,cd:6.4,dmg:95,ch:.45,off:3.2}],pd:1,size:'m'},
  herald:{hp:420,sh:260,sp:22,acc:20,turn:1,rng:240,sc:1,role:'back',aura:150,w:[{t:'gun',tur:1,cd:2.6,dmg:18},{t:'gun',tur:2,cd:2.6,dmg:18,off:1.3}],size:'m'},
  leviathan:{hp:1800,sh:600,sp:9,acc:5,turn:.28,rng:520,minr:110,sc:1.15,role:'back',w:[{t:'arty',tur:0,cd:9,dmg:130,ch:.5},{t:'arty',tur:1,cd:9,dmg:130,ch:.5,off:3},{t:'arty',tur:2,cd:9,dmg:130,ch:.5,off:6}],pd:1,size:'l',cap:1},
  paladin:{hp:2000,sh:650,sp:10,acc:6,turn:.3,rng:360,sc:1.15,role:'front',w:[{t:'gun',tur:0,cd:7,dmg:90,ch:.6,splash:16},{t:'broadside',turs:[1,2,3,4,5,6],cd:9,dmg:50}],pd:1,size:'l',cap:1},
  wraith:{hp:200,sh:60,sp:34,acc:40,turn:2,rng:190,sc:.85,role:'back',aimHull:1,cloak:1,w:[{t:'torp',cd:12,dmg:110}],size:'m'},
  minotaur:{exp:1,hp:2200,sh:700,sp:10,acc:6,turn:.3,rng:360,sc:1.3,role:'front',prefCap:1,w:[{t:'hammer',cd:24,dmg:560,ch:2.4},{t:'gun',tur:0,cd:7.6,dmg:80,ch:.7,splash:18},{t:'gun',tur:1,cd:7.6,dmg:80,ch:.7,off:3.8,splash:18},{t:'gun',tur:2,cd:5.6,dmg:40},{t:'gun',tur:3,cd:5.6,dmg:40,off:2.8},{t:'gun',tur:8,cd:2,dmg:14},{t:'gun',tur:9,cd:2,dmg:14,off:1}],pd:1,size:'l',cap:1},
  dominion:{exp:1,hp:5000,sh:1800,sp:7,acc:4,turn:.18,rng:400,sc:1.25,role:'front',w:[...[0,1,2,3,4,5,6,7].map(i=>({t:'gun',tur:i,cd:8,dmg:70,ch:.6,off:i*.9,splash:16})),{t:'gun',tur:8,cd:9,dmg:40},{t:'gun',tur:9,cd:9,dmg:40,off:4.5},{t:'hangar',cd:16,n:1},{t:'storm',cd:22,dmg:60,ch:2.2}],pd:1,size:'l',cap:1},
  tyrant:{exp:1,hp:4000,sh:900,sp:7,acc:4,turn:.2,rng:420,sc:1.1,role:'front',w:[{t:'driver',cd:15,dmg:420,ch:2.4},{t:'flak',tur:0,cd:3.4,dmg:18},{t:'flak',tur:1,cd:3.4,dmg:18,off:1.1},{t:'flak',tur:2,cd:3.4,dmg:18,off:2.2},{t:'flak',tur:3,cd:3.4,dmg:18,off:.6}],size:'l',cap:1},
  auger:{hp:640,sh:150,sp:18,acc:16,turn:.8,rng:46,sc:.95,role:'back',siege:3,vsShip:.5,melee:1,w:[{t:'drill',cd:.25,dps:120}],pd:1,size:'m'},
  bombard:{hp:280,sh:80,sp:14,acc:12,turn:.8,rng:400,sc:.9,role:'back',siege:3,vsShip:.6,w:[{t:'megaplasma',tur:0,cd:8,dmg:110,ch:1.2}],pd:1,size:'m'},
  breacher:{hp:700,sh:220,sp:12,acc:10,turn:.6,rng:480,sc:1,role:'back',siege:3.5,vsShip:.5,w:[{t:'cannon',tur:0,cd:9,dmg:150,ch:1.2}],pd:1,size:'m'},
  anvil:{hp:2200,sh:600,sp:7,acc:4,turn:.2,rng:440,sc:1.15,role:'back',siege:3,vsShip:.5,w:[{t:'cannon',tur:0,cd:10,dmg:220,ch:1.4},{t:'lasbeam',tur:1,cd:6,dps:55,dur:2.6,ch:.5},{t:'lasbeam',tur:2,cd:6,dps:55,dur:2.6,ch:.5,off:2}],pd:1,size:'l',cap:1},
  tempest:{hp:480,sh:200,sp:19,acc:17,turn:.9,rng:300,sc:1,role:'mid',w:[{t:'photon',at:[4.1,-31],cd:12,dmg:200,aoe:34,sz:1.3},{t:'photon',at:[-4.1,-31],cd:12.6,dmg:200,aoe:34,sz:1.3}],pd:1,size:'m'},
  cinder:{hp:560,sh:220,sp:17,acc:15,turn:.8,rng:260,sc:1,role:'front',w:[{t:'megaplasma',tur:0,cd:8.5,dmg:170,ch:1.3,bw:8.5,aoe:22}],pd:1,size:'m'},
  pike:{hp:420,sh:160,sp:22,acc:19,turn:.95,rng:380,sc:1,role:'back',w:[{t:'cannon',tur:0,cd:7.5,dmg:150,ch:.9,pierce:1}],pd:1,size:'m'},
  harrier:{hp:460,sh:180,sp:19,acc:17,turn:.9,rng:330,sc:1,role:'mid',w:[{t:'missiles',cd:10,dmg:24,n:6}],pd:1,size:'m'},
  falchion:{hp:520,sh:180,sp:20,acc:18,turn:.9,rng:300,sc:1,role:'front',w:[{t:'gun',tur:0,cd:5.6,dmg:42,ch:.5},{t:'photon',at:[0,-29],cd:11,dmg:150}],pd:1,size:'m'},
  condor:{hp:1600,sh:500,sp:11,acc:7,turn:.35,rng:400,sc:1.15,role:'back',w:[{t:'bombers',cd:13,n:4,dmg:95},{t:'flak',tur:4,cd:3.6,dmg:16}],pd:1,size:'l',cap:1},
  halo:{exp:1,hp:3000,sh:1500,sp:8,acc:5,turn:.3,rng:320,sc:1.1,role:'mid',dome:70,w:[{t:'nova',cd:18,dmg:130,ch:2.2},{t:'lasbeam',tur:0,cd:4,dps:25,dur:1.6,ch:.4},{t:'lasbeam',tur:1,cd:4,dps:25,dur:1.6,ch:.4,off:1.5}],pd:1,size:'l',cap:1},
};
const STHP={torpedo:[1000,400],plasmabat:[1200,350],silo:[900,300],raytower:[1000,450],rift:[3000,0],citadel:[1500,500],artillery:[1100,350],lightdock:[700,250],heavydock:[900,300],miningdock:[600,200],lab:[600,200],defense:[1100,350],relay:[700,250],capyard:[1600,500],gantry:[1800,600],outpost:[500,200]};
const WARP=[{id:'wraith',n:2,cost:400,cd:40,txt:'Two cloaked raiders with plasma torpedoes.'}];
const MULT={plasma:[1,1.3],wave:[1.2,1.2],ap:[.5,1.5],laser:[1.5,.5],kinetic:[.5,1.2],missile:[.75,1.5],flak:[1,1],beam:[1.6,.6]};
const COST={tempest:300,cinder:320,pike:290,harrier:300,torpedo:320,plasmabat:340,silo:450,raytower:520,kraken:3000,concordia:1200,citadel:0,gnat:60,jackal:110,magpie:200,torch:220,scrapmother:550,maw:2000,auger:230,artillery:300,bombard:240,breacher:380,anvil:800,falchion:260,condor:620,warden:210,vanguard:300,herald:280,leviathan:650,paladin:600,tyrant:1800,halo:1800,outpost:250,heimdall:1800,wraith:200,minotaur:2000,dominion:3000,relay:300,wasp:100,lancer:125,aegis:125,hornet:225,prism:225,mender:200,bastion:500,hive:550,miningdock:150,defense:175,gantry:400,lab:250};
const STS={torpedo:1.1,plasmabat:1.1,silo:1.1,raytower:1.1,rift:1.4,citadel:1.2,artillery:1.1,outpost:1,gantry:.72,relay:1.1,lightdock:1.25,heavydock:.9,miningdock:1,lab:1,defense:1.3,capyard:1.3,gantry:1.05};
const SLOTS=[[66,1500],[146,1528],[66,1585],[146,1613],[100,1690],[454,1500],[374,1528],[454,1585],[374,1613],[420,1690],[CX,1562],[CX,1428]];
const PAD=10,XPAD=11;
const SITES=[[96,1215],[424,1215],[52,930],[468,930],[52,870],[468,870],[96,585],[424,585]];
const LAYOUT={blue:[['lightdock','lancer'],['lightdock','aegis'],['miningdock'],['lab']],
              red:[['lightdock','aegis'],['lightdock','lancer'],['miningdock'],['lab'],['defense']]};
const LINES={blue:{start:1330,hold:1200,home:1350,siege:330},red:{start:470,hold:600,home:450,siege:1470}};
const FIELDS=[{x:CX,y:900,n:5,r:10},{x:44,y:900,n:3,r:8},{x:476,y:900,n:3,r:8},{x:110,y:1330,n:3,r:7},{x:410,y:1330,n:3,r:7},{x:110,y:470,n:3,r:7},{x:410,y:470,n:3,r:7}];
FIELDS.forEach((f,i)=>{const rng=R2.seeded(i*31+5);f.rocks=Array.from({length:f.n},(_,j)=>({x:f.x+(rng()-.5)*f.r*5.5,y:f.y+(rng()-.5)*f.r*3.6,r:f.r*(.45+rng()*.75),seed:i*20+j,ore:rng()<.6,rot:rng()*6,vr:(rng()-.5)*.2}));});
const wrap=a=>Math.atan2(Math.sin(a),Math.cos(a));
const clamp=(v,a,b)=>Math.max(a,Math.min(b,v));
const SIZE_ORDER={l:0,m:1,s:2};

function createGame(root,opts={}){const DIFF={easy:{cap:6,warp:1.5,res:1.5,dmg:.85},normal:{cap:8,warp:1,res:1,dmg:1},hard:{cap:10,warp:.75,res:.75,dmg:1.15}}[opts.diff||'normal'];
  const cv=root.querySelector('canvas.world'),g=cv.getContext('2d'),mm=root.querySelector('canvas.minimap'),mg=mm.getContext('2d'),hud=n=>root.querySelector('[data-h="'+n+'"]');
  const fx=new FX();fx.sndGap=.09;
  const S={t:0,wave:0,waveT:6,credits:1240,income:8,stance:'push',tier:{blue:3,red:3},ups:{blue:new Set(['t3']),red:new Set(['t3'])},research:[],aiR:25,soundOn:false,
    builders:[],sites:SITES.map(()=>({owner:null})),aiOut:45,mines:[],cap:{blue:8,red:DIFF.cap},over:null,aiT:30,wcd:{blue:{},red:{}},aiWarp:[[125,'wraith']].map(([t,id])=>[t*DIFF.warp,id]),aiWarpT:260*DIFF.warp,units:[],drones:[],stations:[],miners:[],k:1,nextId:1,F:{blue:{ay:LINES.blue.start},red:{ay:LINES.red.start}},front:900};
  const cam={x:(W-VW)/2,y:H-VH,z:1,vx:0,vy:0,goal:null};
  const vw=()=>VW/cam.z,vh=()=>VH/cam.z;
  const flag={blue:{team:'blue',x:CX,y:1712,rot:0,d:SH.concordia,s:.8,isFlag:1,alive:1,hp:6000,maxhp:6000,sh:2000,maxsh:2000,lastHit:-9,ar:10,angs:[-1.57,-1.57,-1.57,-1.57],ts:[],cds:[1,2.5],pdcd:[]},
              red:{team:'red',x:CX,y:H-1712,rot:Math.PI,d:SH.concordia,s:.8,isFlag:1,alive:1,hp:6000,maxhp:6000,sh:2000,maxsh:2000,lastHit:-9,ar:10,angs:[1.57,1.57,1.57,1.57],ts:[],cds:[1,2.5],pdcd:[]}};
  const other=t=>t==='blue'?'red':'blue';
  const fwdOf=t=>t==='blue'?-1:1;
  const slotPos=(team,i)=>team==='blue'?SLOTS[i]:[SLOTS[i][0],H-SLOTS[i][1]];
  const defFor=(team,ship)=>variant(SH[ship],[...S.ups[team]]);
  function addStation(team,i,id,ship,built=1,pos){const d=ST[id],p=pos||slotPos(team,i);const st={team,i,x:p[0],y:p[1],rot:team==='blue'?0:Math.PI,d,ship,s:STS[id]||1,build:built,prog:rnd(.2,.6),isStation:1,alive:1,angs:(d.turrets||[]).map(()=>team==='blue'?-1.57:1.57),ts:[],cd:rnd(1,3),pdcd:[]};
    if(id==='capyard')st.prog=team==='blue'?.62:.5;const hp=STHP[id]||[600,200];st.hp=st.maxhp=hp[0];st.sh=st.maxsh=hp[1];st.ar=id==='defense'?8:5;st.lastHit=-9;if(id==='gantry')st.prog=0;
    S.stations=S.stations.filter(x=>!(x.team===team&&x.i===i));S.stations.push(st);return st;}
  ['blue','red'].forEach(team=>LAYOUT[team].forEach((l,i)=>{if(l)addStation(team,i,l[0],l[1]);}));
  ['blue','red'].forEach(team=>{const dock=S.stations.find(s=>s.team===team&&s.d.id==='miningdock');[0,1].forEach(j=>{const f=FIELDS[team==='blue'?[3,0][j]:[5,0][j]];S.miners.push({team,dock,f,ph:j*.5,x:dock.x,y:dock.y,rot:0,last:0,alive:1,hp:120,maxhp:120,sh:0,maxsh:0,rad:6,len:16,lastHit:-9,isMiner:1,d:SH.prospector,s:.7});});});
  function size(){const w=cv.parentElement.clientWidth;S.k=w/VW;cv.width=Math.round(w*DPR);cv.height=Math.round(VH*S.k*DPR);cv.style.height=VH*S.k+'px';mm.width=Math.round(mm.clientWidth*DPR);mm.height=Math.round(mm.clientHeight*DPR);}
  size();addEventListener('resize',size);

  /* ---- geometry ---- */
  const L2W=(e,lx,ly)=>{const c=Math.cos(e.rot),s=Math.sin(e.rot),k=e.s;return [e.x+(lx*c-ly*s)*k,e.y+(lx*s+ly*c)*k];};
  const tPos=(e,i)=>{const t=e.d.turrets[i];return L2W(e,t.x,t.y);};
  const muzzle=(e,i,side=0)=>{const t=e.d.turrets[i],p=tPos(e,i),a=e.angs[i],len=(TL[t.type]||{len:1}).len*t.r*e.s,off=side*t.r*.36*e.s;return [p[0]+Math.cos(a)*len-Math.sin(a)*off,p[1]+Math.sin(a)*len+Math.cos(a)*off];};
  const ell=e=>{const b=bounds(e.d);return {x:e.x,y:e.y,rx:b.hw*e.s*1.25+2,ry:(b.bot-b.top)/2*e.s*1.02+2,alive:e.alive};};
  const edge=(e,from,k=1)=>{const q=ell(e),a=Math.atan2(from[1]-q.y,from[0]-q.x);return [q.x+Math.cos(a)*q.rx*k,q.y+Math.sin(a)*q.ry*k];};
  const dist=(a,b)=>Math.hypot(a.x-b.x,a.y-b.y);
  const enemiesOf=team=>S.units.filter(u=>u.alive&&u.team!==team);
  const detected=(team,e)=>dist(flag[team],e)<140||S.units.some(o=>o.alive&&o.team===team&&o.def.aura&&dist(o,e)<200)||S.stations.some(s=>s.team===team&&s.d.id==='outpost'&&dist(s,e)<150)||S.units.some(o=>o.alive&&o.team===team&&dist(o,e)<(o.ship==='aegis'?170:60));
  const foes=team=>enemiesOf(team).filter(e=>!(e.cl>.5)||detected(team,e));
  function pickTarget(u){const def=u.def,c=foes(u.team).filter(e=>dist(e,u)<def.rng);if(!c.length)return null;let best=null,bs=1e9;
    c.forEach(e=>{const ar=SH[e.ship]&&SH[e.ship].ar||0,shieldy=e.sh>e.maxsh*.3,big=e.def.size==='l';let ctr=0;
      if(u.ship==='lancer'||u.ship==='minotaur')ctr=big?1:ar>=3?.6:0;else if(u.ship==='wasp'||u.ship==='prism'||u.ship==='heimdall')ctr=shieldy?.8:0;else if(u.ship==='hornet'||u.ship==='wraith')ctr=e.def.size==='m'||big?.5:0;else if(u.ship==='aegis')ctr=e.def.size==='s'?.6:0;
      const sc=dist(e,u)/def.rng*.6+(e.hp+e.sh)/(e.maxhp+e.maxsh)*.6-ctr*.5+(u.tgt===e?-.2:0);if(sc<bs){bs=sc;best=e;}});u.tgt=best;return best;}
  function barrierHit(w,from,t){const B=L2W(w,0,-46),fx_=Math.sin(w.rot),fy_=-Math.cos(w.rot),df=(from[0]-B[0])*fx_+(from[1]-B[1])*fy_,dt_=(t.x-B[0])*fx_+(t.y-B[1])*fy_;if(df<4||dt_>0||Math.hypot(t.x-B[0],t.y-B[1])>140)return false;
    const k=df/(df-dt_),px=from[0]+(t.x-from[0])*k,py=from[1]+(t.y-from[1])*k,lat=Math.abs((px-B[0])*fy_*-1+(py-B[1])*fx_);if(lat>30*w.s/0.95)return false;w._hp=[px,py];return true;}
  const power=team=>S.units.filter(u=>u.team===team&&!u.fall).reduce((a,u)=>a+u.hp+u.sh,0);
  const softs=team=>S.miners.filter(m=>m.alive&&m.team!==team).concat(S.builders.filter(b=>b.alive&&b.team!==team));
  function nearest(e,list,maxD){let best=null,bd=maxD;list.forEach(o=>{const d=dist(e,o);if(d<bd){bd=d;best=o;}});return best;}
  const vis=(x,y,m=60)=>x>cam.x-m&&x<cam.x+vw()+m&&y>cam.y-m&&y<cam.y+vh()+m;

  function setDef(u,nd){u.d=nd;const n=(nd.turrets||[]).length;u.angs=Array.from({length:n},(_,i)=>u.angs[i]??u.rot-1.57);u.ts=Array.from({length:n},(_,i)=>u.ts[i]||{});const b=bounds(nd);u.rad=b.hw*u.s;u.len=(b.bot-b.top)*u.s;}
  function spawn(team,ship,x,y,rot){
    const def=U[ship],n=def.n||1,out=[];
    for(let i=0;i<n;i++){
      const ox=(i-(n-1)/2)*9,u={id:S.nextId++,team,ship,def,role:def.role,x:x+ox*Math.cos(rot),y:y+ox*Math.sin(rot),rot,s:def.sc,hp:def.hp,maxhp:def.hp,sh:def.sh,maxsh:def.sh,av:0,bank:0,th:1.3,adv:0,
        vx:Math.sin(rot)*def.sp*.4,vy:-Math.cos(rot)*def.sp*.4,cds:def.w.map(w=>w.cd*rnd(.4,.9)+(w.off||0)),angs:[],ts:[],pdcd:[],alive:1,lastHit:-9,seed:rnd(0,100),cl:def.cloak?1:0,orbSt:SH[ship].orb?'att':null,st:'form',stT:1.2,shots:0,bwcd:4,bubble:0,bubbleT:0};
      setDef(u,defFor(team,ship));S.units.push(u);out.push(u);}
    return out;
  }
  /* ---- damage: visuals scale with caliber (s/m/l) ---- */
  function damage(t,amt,type,from,cal='m',by){if(by&&by.team==='red')amt*=DIFF.dmg;
    if(!t||!t.alive||S.over)return;
    const ang=Math.atan2(from[1]-t.y,from[0]-t.x),showFx=cal&&vis(t.x,t.y);
    if(t.team&&!t.isFlag&&!t.isStation&&type!=='beam'){const wb=S.units.find(w=>w.alive&&w.team===t.team&&w.def.barrier&&w.bar>0&&barrierHit(w,from,t));if(wb){const P=wb._hp;wb.bar-=amt;wb.barHit=S.t;if(vis(P[0],P[1])){fx.flash(P[0],P[1],cal==='l'?9:6,WC.shield,.18);fx.spark(P[0],P[1],3,WC.shield,90,.3);}wb.barFl=1;if(wb.bar<=0){wb.bar=0;wb.barDown=8;const B=L2W(wb,0,-46);fx.shieldBreak({x:B[0],y:B[1],rx:30,ry:12});}return;}}
    if(t.ship==='heimdall'&&t.orbSt==='att'&&type!=='beam'&&Math.abs(wrap(ang-(t.rot-Math.PI/2)))<1){const op=L2W(t,0,-30);if(cal&&vis(op[0],op[1])){fx.flash(op[0],op[1],7,WC.wave,.18);fx.spark(op[0],op[1],4,WC.wave,110,.3);fx.snd('zap');}return;}
    if(by&&by.rank)amt*=1+.12*by.rank;
    const m=MULT[type]||[1,1];
    if((t.isStation&&t.hp==null)){if(showFx)fx.shieldHit(()=>ell(t),ang,cal);return;}
    t.lastHit=S.t;
    if(cal)t.flash=Math.max(t.flash||0,{s:.12,m:.22,l:.35}[cal]);
    if(t.team&&!t.isFlag&&!t.isStation){const hal=S.units.find(h=>h.alive&&h.team===t.team&&h.def.dome&&dist(h,t)<h.def.dome*h.s);if(hal)amt*=.6;}
    if(t.bubble>0){t.bubble-=amt;if(showFx)fx.shieldHit(()=>{const q=ell(t);q.rx+=3;q.ry+=3;return q;},ang,cal);if(t.bubble<=0){t.bubble=0;t.bubbleT=0;fx.shieldBreak(ell(t));}return;}
    if(t.sh>0){t.sh-=amt*m[0];if(showFx)fx.shieldHit(()=>ell(t),ang,cal);if(t.sh<=0){t.sh=0;if(!t.isFlag)fx.shieldBreak(ell(t));}}
    else{const arBase=t.ar!=null?t.ar:(SH[t.ship]&&SH[t.ship].ar||0),ar=arBase*(type==='ap'?0:type==='kinetic'?.25:1),raw=amt*m[1];t.hp-=Math.max(raw*.2,raw-ar);
      if(showFx){const p=edge(t,from,.55);p[0]+=rnd(-2,2);p[1]+=rnd(-2,2);const deflect=ar>=4&&raw<ar*1.5;fx.impact(p[0],p[1],deflect?'s':cal);if(deflect)fx.spark(p[0],p[1],2,'#e8eef5',110,.2);}}
    if(t.hp<=0){if(t.isFlag)flagDown(t);else if(t.isStation)stationDown(t);else if(t.isMiner){t.alive=0;t.dead=15;fx.deathSmall(SH.prospector,t.team,t.x,t.y,.7,t.rot,[0,0]);}else if(t.isBuilder){t.alive=0;fx.deathSmall(SH.builder,t.team,t.x,t.y,1.1,t.rot,[0,0]);}else kill(t,by);}
  }
  function kill(u,by){u.alive=0;const v=[u.vx,u.vy];if(u.def.size==='s')fx.deathSmall(u.d,u.team,u.x,u.y,u.s,u.rot,v);else if(u.def.size==='m')fx.deathMedium(u.d,u.team,u.x,u.y,u.s,u.rot,v);else fx.breakShip(u.d,u.team,u.x,u.y,u.s,u.rot);
    if(u.team==='red'){const b=Math.round((COST[u.ship]||100)/(u.def.n||1)*.12);S.credits+=b;}
    if(by&&by.alive&&by.def){by.xp=(by.xp||0)+{s:1,m:2,l:6}[u.def.size];const r=by.xp>=16?3:by.xp>=8?2:by.xp>=3?1:0;if(r>(by.rank||0)){const gain=1+.1*r,old=1+.1*(by.rank||0);by.maxhp=by.maxhp/old*gain;by.hp=Math.min(by.maxhp,by.hp+by.maxhp*.25);by.rank=r;
      if(vis(by.x,by.y)){fx.ring(by.x,by.y,by.rad,by.rad*2.4,'rgba(255,200,90,1)',.6,1.4);fx.text(by.x,by.y-by.len*.5-6,['','Veteran','Elite','Ace'][r],'#ffc861');}if(S.soundOn)SFX.refit();}}}
  function stationDown(st){st.alive=0;fx.deathMedium(st.d,st.team,st.x,st.y,st.s,st.rot,[0,0]);fx.boom(st.x,st.y,'l');S.stations=S.stations.filter(x=>x!==st);}
  function flagDown(f){f.alive=0;fx.breakShip(f.d,f.team,f.x,f.y,f.s,f.rot);setTimeout(()=>fx.breakShip(f.d,f.team,f.x,f.y-30,f.s*.8,f.rot+.3),700);S.over=f.team==='blue'?'red':'blue';if(S.soundOn)SFX.deathL();
    setTimeout(()=>{const o=hud('over');o.hidden=false;o.dataset.win=S.over==='blue'?'1':'0';o.querySelector('b').textContent=S.over==='blue'?'Victory':'Defeat';o.querySelector('p').textContent=(S.over==='blue'?'The enemy flagship is destroyed':'Your flagship is lost')+' after '+Math.floor(S.t/60)+' min '+Math.floor(S.t%60)+' s, wave '+(S.wave+1)+'.';},2600);}
  const hitPt=(tg,f)=>tg.sh>0||tg.isFlag||tg.isStation||tg.bubble>0?edge(tg,f):edge(tg,f,.5);

  /* ---- weapons ---- */
  function fireBattery(e,i,tg,dmg,laser,splash=0,sides=[-1,1]){
    const D=(t,x,y,z,c)=>damage(t,x,y,z,c,e);fx.snd('batteryCharge',.5,laser);
    fx.charge(e,i,laser?.45:.6,()=>{sides.forEach((side,k)=>fx.at(k*(sides.length>2?.1:.16),()=>{if(e.alive===0)return;e.ts[i].b=k;e.ts[i].r=1;e.ts[i].f=1;const f=muzzle(e,i,side),to=tg.alive?hitPt(tg,f):[tg.x,tg.y];
      (laser===true?(a,b,o)=>fx.plasma(a,b,Object.assign(o,{sp:210,w:2.4,col:WC.laser})):fx.slug.bind(fx))(f,to,{col:laser==='ion'?WC.ion:laser?WC.laser:'#ff7a2e',sp:laser?240:200,w:laser?2.2:2.4,len:laser?16:12,onHit:()=>{D(tg,dmg,laser?'laser':'kinetic',f,laser?'m':'l');if(laser==='ion'&&tg.alive&&tg.def){tg.stunT=2.4;fx.snd('ion');}
        if(splash)enemiesOf(e.team).forEach(o=>{if(o!==tg&&Math.hypot(o.x-to[0],o.y-to[1])<splash)D(o,dmg*.45,'kinetic',to,'s');});}});fx.snd('batteryFire',laser,clamp(dmg/45,.8,2.4));if(!laser&&vis(f[0],f[1]))fx.kick(.5);}));});
  }
  function fireWeapon(u,w,tg){
    const D=(t,x,y,z,c)=>damage(t,x,y,z,c,u);const tt=w.tur!=null&&u.d.turrets[w.tur]?u.d.turrets[w.tur]:null,up=S.ups[u.team];
    switch(w.t){
      case 'gun':{if(tt.type==='quad'){fireBattery(u,w.tur,tg,w.dmg*.6,false,w.splash||12,[-1.6,-.55,.55,1.6]);return w.cd;}
        if(tt.type==='ion'){fireBattery(u,w.tur,tg,w.dmg,'ion',0);return w.cd;}
        if(tt.type==='pod'){u.ts[w.tur].f=1;for(let i=0;i<4;i++)fx.at(i*.15,()=>{if(!u.alive)return;const f=muzzle(u,w.tur);let last=[tg.x,tg.y];const goal=()=>{if(tg.alive)last=[tg.x,tg.y];return last;};fx.missile(f,[rnd(-40,40),rnd(-40,40)],goal,{team:u.team,sp:100,turn:2.4,hitR:9,onHit:q=>{fx.boom(q[0],q[1],'s');D(tg,24,'missile',q,'m');}});});return w.cd;}
        if(tt.type==='battery'){fireBattery(u,w.tur,tg,tt.wt==='laser'?Math.max(28,w.dmg):w.dmg,tt.wt==='ion'?'ion':tt.wt==='laser',tt.wt?0:w.splash||0);return tt.wt==='laser'?Math.max(5,w.cd):w.cd;}
        const f=muzzle(u,w.tur),to=hitPt(tg,f);u.ts[w.tur].r=1;u.ts[w.tur].f=1;fx.zap(f,to,WC.laser,1.3);fx.at(.02,()=>{if(tg.alive){D(tg,w.dmg,'laser',f,'m');fx.flash(to[0],to[1],3,WC.laser,.08);}});fx.snd('laser');return w.cd;}
      case 'cannon':{const cap=u.ship==='lancer'&&up.has('lancer_cap');u.shots++;const over=cap&&u.shots%3===0;fx.snd('batteryCharge',w.ch,false);
        fx.charge(u,w.tur,w.ch,()=>{if(!tg.alive)return;const f=muzzle(u,w.tur),to=hitPt(tg,f);
          if(over){fx.railShot(f,to,{w:3.4,kick:.8,over:260});const a=Math.atan2(to[1]-f[1],to[0]-f[0]);enemiesOf(u.team).forEach(e=>{const vx=e.x-f[0],vy=e.y-f[1],al=vx*Math.cos(a)+vy*Math.sin(a),pp=Math.abs(-vx*Math.sin(a)+vy*Math.cos(a));if(al>0&&al<480&&pp<14)D(e,w.dmg,'ap',f,'l');});}
          else{fx.slug(f,to,{col:'#ff7a2e',sp:240,w:2.8,len:14,mr:6,onHit:()=>D(tg,w.dmg,'ap',f,'l')});fx.snd('batteryFire',false,2.1);if(vis(f[0],f[1]))fx.kick(.3);}});return cap?w.cd*.6:w.cd;}
      case 'flak':{const f=muzzle(u,w.tur);u.ts[w.tur].r=1;fx.flak(f,[tg.x,tg.y],{onHit:p=>{enemiesOf(u.team).forEach(e=>{if(Math.hypot(e.x-p[0],e.y-p[1])<24)D(e,e.ship==='wasp'?w.dmg*3:w.dmg,'flak',p,null);});S.drones.forEach(d=>{if(d.team!==u.team&&Math.hypot(d.x-p[0],d.y-p[1])<24)d.alive=0;});}});return w.cd;}
      case 'missiles':{const cl=u.ship==='hornet'&&up.has('hornet_cluster'),pts=u.d.salvo[0].pts.concat(cl?[[12,-6.5],[-12,-6.5],[12,-1],[-12,-1]]:[]);
        for(let i=0;i<w.n+(cl?2:0);i++)fx.at(i*.22,()=>{if(!u.alive)return;const p=pts[i%pts.length],f=L2W(u,p[0],p[1]),dir=Math.sign(p[0]);let last=[tg.x,tg.y];const goal=()=>{if(tg.alive)last=[tg.x,tg.y];return last;};
          fx.missile(f,dir?[dir*rnd(35,55)*Math.cos(u.rot),dir*rnd(35,55)*Math.sin(u.rot)]:[Math.sin(u.rot)*60+rnd(-30,30),-Math.cos(u.rot)*60+rnd(-30,30)],goal,{team:u.team,sp:90,turn:2,hitR:cl?55:9,onHit:q=>{
            if(!cl){fx.boom(q[0],q[1],'s');D(tg,w.dmg,'missile',q,'m');return;}
            fx.flash(q[0],q[1],5,WC.missile,.15);fx.snd('pop');const gq=goal();for(let j=0;j<3;j++){const a=Math.atan2(gq[1]-q[1],gq[0]-q[0])+(j-1)*.7;fx.missile(q,[Math.cos(a)*80,Math.sin(a)*80],goal,{team:u.team,sp:120,turn:3.5,hitR:8,onHit:z=>{fx.boom(z[0],z[1],'s');D(tg,w.dmg*.5,'missile',z,null);}});}}});});return w.cd;}
      case 'beam':{const ref=up.has('prism_refract');fx.charge(u,w.tur,w.ch,()=>{if(!tg.alive)return;const f=()=>muzzle(u,w.tur);let tick=0;
          fx.beam(f,()=>tg.alive?hitPt(tg,f()):f(),w.dur,{col:WC.beam,onTick:()=>{if(u.alive&&tg.alive)D(tg,w.dps*.06,'beam',f(),tick++%4?null:'s');}});
          if(ref){const t2=enemiesOf(u.team).filter(e=>e!==tg&&dist(e,u)<u.def.rng+30).sort((a,b)=>dist(a,u)-dist(b,u))[0];
            if(t2){const src=()=>L2W(u,(t2.x<u.x)===(u.team==='blue')?-16.2:16.2,2.6);fx.beam(src,()=>t2.alive?hitPt(t2,src()):src(),w.dur*.85,{col:WC.beam,w:1.8,onTick:()=>{if(u.alive&&t2.alive)D(t2,w.dps*.5*.06,'beam',src(),null);}});}}});return w.cd;}
      case 'wave':{const nose=()=>L2W(u,0,-22);if(Math.abs(wrap(Math.atan2(tg.y-u.y,tg.x-u.x)-(u.rot-Math.PI/2)))>.15)return .3;
        fx.charges.push({get:nose,life:w.ch,max:w.ch,col:WC.wave,r:6,grow:1});fx.snd('waveCharge',w.ch);
        fx.at(w.ch,()=>{if(!u.alive)return;const f=nose(),a=u.rot-Math.PI/2,hit=new Set();fx.wave(f,a,{sp:200,life:1.7,w:6,onTick:wv=>{enemiesOf(u.team).forEach(e=>{if(!hit.has(e)&&Math.hypot(e.x-wv.x,e.y-wv.y)<e.rad+8){hit.add(e);D(e,w.dmg,'wave',[wv.x-wv.vx*.05,wv.y-wv.vy*.05],'l');}});}});});return w.cd;}
      case 'orb':{if(u.orbSt!=='att')return 1;u.orbSt='out';const p=L2W(u,0,-30);u.orbO={x:p[0],y:p[1],tg,st:'go',t:0};fx.snd('clunk');return w.cd;}
      case 'torp':{if(Math.abs(wrap(Math.atan2(tg.y-u.y,tg.x-u.x)-(u.rot-Math.PI/2)))>.35)return .3;if(u.cl>.5)fx.snd('decloak');u.decT=3.6;
        fx.at(.55,()=>{[-1,1].forEach((sd,k)=>fx.at(k*.28,()=>{if(!u.alive||!tg.alive)return;const f=L2W(u,sd*2,-18),to=hitPt(tg,f);fx.slug(f,to,{col:WC.plasma,sp:150,w:3.2,len:10,mr:6,onHit:()=>{D(tg,w.dmg,'plasma',f,'l');fx.flash(to[0],to[1],10,WC.plasma,.25);}});fx.snd('plasma');}));});return w.cd;}
      case 'hammer':{u.aimTgt=tg;if(Math.abs(wrap(Math.atan2(tg.y-u.y,tg.x-u.x)-(u.rot-Math.PI/2)))>.2)return .5;const nose=()=>L2W(u,0,-47);
        fx.charges.push({get:nose,life:w.ch,max:w.ch,col:WC.hammer,r:12,grow:1});fx.snd('hammerCharge',w.ch);
        fx.at(w.ch,()=>{u.aimTgt=null;if(!u.alive)return;const f=nose(),t2=tg.alive?tg:nearest(u,foes(u.team),u.def.rng);if(!t2)return;const to=hitPt(t2,f);
          fx.hammerShot(f,to,{onHit:()=>{D(t2,w.dmg,'ap',f,'l');fx.boom(to[0],to[1],'m');fx.ring(to[0],to[1],6,50,'rgba(255,190,110,1)',.6,2);fx.kick(3);}});fx.snd('hammerFire');fx.kick(2.5);});return w.cd;}
      case 'chain':{const src=()=>L2W(u,0,-25),pts=[src()],hit=[tg];let cur=tg;for(let j=1;j<w.jumps;j++){const nx=enemiesOf(u.team).filter(e=>!hit.includes(e)&&dist(e,cur)<90).sort((a,b)=>dist(a,cur)-dist(b,cur))[0];if(!nx)break;hit.push(nx);cur=nx;}
        fx.charges.push({get:src,life:.3,max:.3,col:WC.ion,r:5});fx.at(.3,()=>{if(!u.alive)return;const chain=[src()].concat(hit.filter(e=>e.alive).map(e=>[e.x,e.y]));fx.lightning(chain,WC.ion,.35);hit.forEach((e,j)=>{if(e.alive)D(e,w.dmg*(j?.7:1),'laser',j?[hit[j-1].x,hit[j-1].y]:src(),'m');});
          S.drones.forEach(d=>{if(d.team!==u.team&&d.alive&&chain.some(p=>Math.hypot(d.x-p[0],d.y-p[1])<45)){d.alive=0;fx.flash(d.x,d.y,4,WC.ion,.2);}});fx.snd('ion');});return w.cd;}
      case 'mines':{const fwd=fwdOf(u.team);for(let i=0;i<w.n;i++)fx.at(i*.3,()=>{if(!u.alive)return;const f=L2W(u,0,8),to=[clamp(u.x+rnd(-60,60),20,W-20),u.y+fwd*rnd(80,140)];
          fx.bolt(f,to,{col:'#ff7050',sp:120,ball:1,mr:4,onHit:()=>{S.mines.push({team:u.team,owner:u,x:to[0],y:to[1],arm:.9,life:50,dmg:w.dmg,ph:rnd(0,6)});const mine=S.mines.filter(m=>m.owner===u);if(mine.length>9)S.mines.splice(S.mines.indexOf(mine[0]),1);}});fx.snd('clunk');});return w.cd;}
      case 'arty':{if(dist(tg,u)<u.def.minr)return 1;fx.charge(u,w.tur,w.ch,()=>{if(!tg.alive)return;const f=muzzle(u,w.tur),lead=[tg.x+(tg.vx||0)*1.2+rnd(-10,10),tg.y+(tg.vy||0)*1.2+rnd(-10,10)];
          fx.shell(f,lead,{onHit:p=>{fx.boom(p[0],p[1],'m');enemiesOf(u.team).forEach(e=>{const dd=Math.hypot(e.x-p[0],e.y-p[1]);if(dd<34+e.rad*.5)D(e,dd<14+e.rad*.5?w.dmg:w.dmg*.55,'kinetic',p,'l');});S.stations.forEach(st=>{if(st.team!==u.team&&Math.hypot(st.x-p[0],st.y-p[1])<40)D(st,w.dmg*.6,'kinetic',p,'m');});}});fx.snd('batteryFire',false,2.2);});return w.cd;}
      case 'broadside':{let n=0;w.turs.forEach((ti,j)=>{const p=tPos(u,ti),ang=Math.abs(wrap(Math.atan2(tg.y-p[1],tg.x-p[0])-u.angs[ti]));if(ang<.4&&!(u.ts[ti]&&u.ts[ti].busy)){n++;fx.at(j*.09,()=>{if(!u.alive||!tg.alive)return;u.ts[ti].f=1;u.ts[ti].r=1;fx.stream(()=>muzzle(u,ti,j%2?1:-1),()=>tg.alive?hitPt(tg,tPos(u,ti)):[tg.x,tg.y],5,'#ffb35c',()=>{if(tg.alive)D(tg,w.dmg/5*1.2,'kinetic',tPos(u,ti),'s');});fx.snd('pd');});}});return n?w.cd:.5;}
      case 'positron':{u.aimTgt=tg;if(Math.abs(wrap(Math.atan2(tg.y-u.y,tg.x-u.x)-(u.rot-Math.PI/2)))>.16)return .5;const nose=()=>L2W(u,0,-88),dur=2.4,len=380;
        fx.charges.push({get:nose,life:w.ch,max:w.ch,col:WC.wave,r:11,grow:1});fx.snd('waveCharge',w.ch);
        fx.at(w.ch,()=>{if(!u.alive){u.aimTgt=null;return;}fx.kick(2.5);let n=0;fx.lance(()=>u.alive?nose():[u.x,u.y],()=>u.rot-Math.PI/2,len,dur,{w:9,col:'#9cb8ff',onTick:(f,a)=>{if(!u.alive)return;n++;if(tg.alive)u.aimTgt=tg;
          const ca=Math.cos(a),sa=Math.sin(a);enemiesOf(u.team).concat(S.stations.filter(st=>st.team!==u.team),[flag[u.team==='blue'?'red':'blue']]).forEach(e=>{if(!e.alive&&e.alive!==undefined)return;const vx=e.x-f[0],vy=e.y-f[1],al=vx*ca+vy*sa,pp=Math.abs(-vx*sa+vy*ca),r=e.rad||(e.isFlag?40:22);
            if(al>-r&&al<len+r&&pp<r+6)D(e,w.dmg*.06/dur*(e.isFlag||e.isStation?.6:1),'beam',f,n%5?null:'m');});}});fx.at(dur,()=>{u.aimTgt=null;});});return w.cd;}
      case 'helix':case 'tempest':{const P={helix:{y:-80,c1:'255,196,110',c2:'255,240,205',w:12,sp:175,col:WC.spinal,life:2.6},tempest:{y:-86,c1:'100,140,255',c2:'210,225,255',w:17,sp:140,col:WC.ion,life:3}}[w.t];
        u.aimTgt=tg;if(Math.abs(wrap(Math.atan2(tg.y-u.y,tg.x-u.x)-(u.rot-Math.PI/2)))>.16)return .5;const nose=()=>L2W(u,0,P.y);
        fx.charges.push({get:nose,life:w.ch,max:w.ch,col:P.col,r:P.w*.9,grow:1});fx.snd(w.t==='helix'?'hammerCharge':'waveCharge',w.ch);
        fx.at(w.ch,()=>{u.aimTgt=null;if(!u.alive)return;const f=nose(),a=u.rot-Math.PI/2,hit=new Set();fx.wave(f,a,{sp:P.sp,life:P.life,w:P.w,c1:P.c1,c2:P.c2,trail:26,kick:2.5,onTick:wv=>{enemiesOf(u.team).forEach(e=>{if(!hit.has(e)&&Math.hypot(e.x-wv.x,e.y-wv.y)<e.rad+P.w){hit.add(e);D(e,w.dmg,w.t==='tempest'?'laser':'wave',[wv.x-wv.vx*.05,wv.y-wv.vy*.05],'l');if(w.t==='tempest'&&e.alive){e.stunT=3;}}});
            if(w.t==='tempest')S.drones.forEach(d=>{if(d.team!==u.team&&Math.hypot(d.x-wv.x,d.y-wv.y)<P.w*2)d.alive=0;});}});});return w.cd;}
      case 'driver':case 'storm':{u.aimTgt=tg;if(Math.abs(wrap(Math.atan2(tg.y-u.y,tg.x-u.x)-(u.rot-Math.PI/2)))>.18)return .5;const nose=()=>L2W(u,0,w.t==='driver'?-80:-90),col=w.t==='driver'?WC.spinal:WC.ion;
        fx.charges.push({get:nose,life:w.ch,max:w.ch,col,r:13,grow:1});fx.snd(w.t==='driver'?'hammerCharge':'waveCharge',w.ch);
        fx.at(w.ch,()=>{u.aimTgt=null;if(!u.alive)return;const f=nose(),a=u.rot-Math.PI/2;
          if(w.t==='driver'){const hit=new Set();fx.driver(f,a,{sp:280,life:1.8,onTick:p=>{enemiesOf(u.team).forEach(e=>{if(!hit.has(e)&&Math.hypot(e.x-p.x,e.y-p.y)<e.rad+8){hit.add(e);D(e,w.dmg,'ap',[p.x-p.vx*.05,p.y-p.vy*.05],'l');}});}});}
          else fx.storm(f,a,{sp:85,life:3.6,onTick:(p,dt)=>{p.zap-=dt;if(p.zap>0)return;p.zap=.28;const near=enemiesOf(u.team).filter(e=>dist(e,p)<90).slice(0,3);near.forEach(e=>{fx.lightning([[p.x,p.y],[e.x,e.y]],WC.ion,.25);D(e,w.dmg,'laser',[p.x,p.y],'m');if(e.alive)e.stunT=Math.max(e.stunT||0,1.6);});S.drones.forEach(d=>{if(d.team!==u.team&&dist(d,p)<60)d.alive=0;});if(near.length)fx.snd('ion');},
            onEnd:p=>{fx.nova(p.x,p.y,90,{c1:'110,150,255',life:.6,onRing:n=>{enemiesOf(u.team).forEach(e=>{if(!n.hit.has(e)&&dist(e,n)<n.r+e.rad*.5){n.hit.add(e);D(e,90,'laser',[n.x,n.y],'m');if(e.alive)e.stunT=3;}});}});}});});return w.cd;}
      case 'nova':{if(dist(tg,u)>180)return 1;const c=()=>[u.x,u.y];fx.charges.push({get:c,life:w.ch,max:w.ch,col:WC.shield,r:16,grow:1});fx.snd('waveCharge',w.ch);
        fx.at(w.ch,()=>{if(!u.alive)return;fx.nova(u.x,u.y,190,{c1:'127,227,255',life:1.2,onRing:n=>{S.units.forEach(e=>{if(!e.alive||n.hit.has(e))return;const dd=Math.hypot(e.x-n.x,e.y-n.y);if(dd<n.r+e.rad*.5){n.hit.add(e);if(e.team!==u.team)D(e,w.dmg,'beam',[n.x,n.y],'m');else if(e!==u){e.sh=Math.min(e.maxsh,e.sh+150);}}});}});});return w.cd;}
      case 'hangar':{if(S.drones.filter(d=>d.owner===u).length>=8)return 4;for(let i=0;i<4;i++)fx.at(i*.25,()=>{if(!u.alive)return;const p=L2W(u,(i%2?6:-6),-1);fx.flash(p[0],p[1],4,WC.shield,.25);S.drones.push({team:u.team,owner:u,x:p[0],y:p[1],vx:(i%2?1:-1)*40,vy:0,st:'out',t:0,oa:rnd(0,6),cd:rnd(.3,.6),alive:1});fx.snd('clunk');});return w.cd;}
      case 'pulse':{if(Math.abs(wrap(Math.atan2(tg.y-u.y,tg.x-u.x)-(u.rot-Math.PI/2)))>.3)return .3;for(let k=0;k<w.n;k++)fx.at(k*.14,()=>{if(!u.alive||!tg.alive)return;const f=L2W(u,k%2?2.5:-2.5,-5),to=hitPt(tg,f);fx.bolt(f,to,{col:WC.pulse,sp:280,len:8,w:1.6,onHit:()=>D(tg,w.dmg,'laser',f,'s')});fx.snd('pew');});return w.cd;}
      case 'spinal':{u.aimTgt=tg;if(Math.abs(wrap(Math.atan2(tg.y-u.y,tg.x-u.x)-(u.rot-Math.PI/2)))>.15)return .5;const from=()=>L2W(u,0,-80);
        fx.spinal(from,()=>[tg.x,tg.y],{onHit:(t,a)=>{u.aimTgt=null;const o=from();enemiesOf(u.team).forEach(e=>{const vx=e.x-o[0],vy=e.y-o[1],al=vx*Math.cos(a)+vy*Math.sin(a),pp=Math.abs(-vx*Math.sin(a)+vy*Math.cos(a));if(al>0&&pp<e.rad+6)D(e,w.dmg,'ap',o,'l');});fx.boom(t[0],t[1],'m');}});return w.cd;}
      case 'drones':{const pts=u.d.salvo[0].pts,n=w.n+(up.has('hive_hangar')?2:0),extra=[[21,31],[-21,31]];for(let i=0;i<n;i++)fx.at(i*.25,()=>{if(!u.alive)return;const p=i<pts.length?pts[i]:(extra[i-pts.length]||pts[i%pts.length]),f=L2W(u,p[0],p[1]);fx.flash(f[0],f[1],4,WC.shield,.25);
          S.drones.push({team:u.team,owner:u,x:f[0],y:f[1],vx:Math.sign(p[0])*45*Math.cos(u.rot),vy:Math.sign(p[0])*45*Math.sin(u.rot),st:'out',t:0,oa:rnd(0,6),cd:rnd(.3,.6),alive:1});fx.snd('clunk');});return w.cd;}
    }
    return w.cd;
  }
  function pdUpdate(e,dt){(e.d.turrets||[]).forEach((t,i)=>{if(t.type!=='pd')return;const p=tPos(e,i);let best=null,bd=130;
      fx.missiles.forEach(m=>{if(m.team===e.team||m.dead)return;const d=Math.hypot(m.x-p[0],m.y-p[1]);if(d<bd){bd=d;best=m;}});
      S.drones.forEach(dr=>{if(dr.team===e.team||!dr.alive)return;const d=Math.hypot(dr.x-p[0],dr.y-p[1]);if(d<bd){bd=d;best=dr;}});
      e.pdT=e.pdT||[];e.pdT[i]=best;e.pdcd[i]=(e.pdcd[i]||0)-dt;
      if(best&&e.pdcd[i]<=0&&Math.abs(wrap(Math.atan2(best.y-p[1],best.x-p[0])-e.angs[i]))<.3){e.pdcd[i]=.12;const m=muzzle(e,i),aim=[best.x+(best.vx||0)*.25,best.y+(best.vy||0)*.25];
        fx.bolt(m,aim,{col:WC.pd,sp:420,len:4,w:1,muzzle:false,onHit:()=>{if(Math.random()<.28){if(best.alive!==undefined)best.alive=0;else best.dead=true;fx.flash(best.x,best.y,5,'#ffd27a',.16);fx.spark(best.x,best.y,4,'#ffc861',90,.35);fx.snd('pop');}}});fx.snd('pd');}});}
  function aimTurrets(e,tg,dt){(e.d.turrets||[]).forEach((t,i)=>{const p=tPos(e,i);let aim=tg?[tg.x,tg.y]:null;if(t.type==='pd'&&e.pdT&&e.pdT[i])aim=[e.pdT[i].x,e.pdT[i].y];
      if(t.type==='dish'){e.angs[i]+=dt*1.3;return;}
      const want=aim?Math.atan2(aim[1]-p[1],aim[0]-p[0]):e.rot-1.57,df=wrap(want-e.angs[i]),r=(TL[t.type]||{rate:2}).rate*dt;e.angs[i]+=clamp(df,-r,r);});}
  const aimed=(e,i,tg)=>{const p=tPos(e,i);return Math.abs(wrap(Math.atan2(tg.y-p[1],tg.x-p[0])-e.angs[i]))<.18;};

  /* ---- formations: rows spaced by ship length; stop where the back row still reaches ---- */
  function formation(team,dt){
    const F=S.F[team],fwd=fwdOf(team),Lp=LINES[team],all=S.units.filter(u=>u.team===team);all.filter(u=>u.fall).forEach(u=>{u.slot=[u.x+(CX-u.x)*.2,F.ay-fwd*(260+u.len)];});const mine=all.filter(u=>!u.fall),ships=mine.filter(u=>!u.def.fighter),fighters=mine.filter(u=>u.def.fighter);
    if(!ships.length&&!fighters.length){F.ay+=(Lp.start-F.ay)*Math.min(1,dt*.4);return;}
    let halfMax=40,off=0,prevDepth=0;
    ['front','mid','back'].forEach(role=>{const list=ships.filter(u=>u.role===role).sort((a,b)=>b.def.sc-a.def.sc||a.id-b.id);
      for(let r=0;r*4<list.length;r++){const row=list.slice(r*4,r*4+4),depth=Math.max(...row.map(u=>u.len)),ws=row.map(u=>u.rad*2+34),tot=ws.reduce((a,b)=>a+b,0);
        off=prevDepth?off+prevDepth/2+depth/2+28:0;prevDepth=depth;halfMax=Math.max(halfMax,tot/2);let x=CX-tot/2;
        row.forEach((u,j)=>{u.rowOff=off;u.slot=[x+ws[j]/2,F.ay-fwd*off];x+=ws[j];});}});
    fighters.sort((a,b)=>a.id-b.id).forEach((u,j)=>{const side=j%2?1:-1,idx=j>>1;u.slot=[clamp(CX+side*(halfMax+46+idx*22),16,W-16),F.ay-fwd*(14+idx*24)];});
    const outgunned=power(team)<power(other(team))*.65;F.out=outgunned;const stance=team==='blue'?S.stance:'push',goal=stance==='push'?(outgunned?Math.max(Lp.hold*(-fwd),F.ay*(-fwd))*(-fwd):Lp.siege):stance==='hold'?Lp.hold:Lp.home;
    const shooters=ships.filter(u=>u.role!=='mid');const frontHalf=Math.max(20,...ships.filter(u=>u.rowOff===0).map(u=>u.len/2));const need=Math.max(clamp(Math.min(...(shooters.length?shooters:ships).map(u=>u.def.rng-u.rowOff-u.len*.3-10)),150,240),frontHalf+70+110);
    const engaged=stance==='push'&&enemiesOf(team).some(e=>!e.def.fighter&&Math.abs(e.y-F.ay)<need&&Math.abs(e.x-CX)<240);
    let err=0;ships.forEach(u=>{err+=Math.hypot(u.slot[0]-u.x,u.slot[1]-u.y);});err/=Math.max(1,ships.length);
    const slow=ships.length?Math.min(...ships.map(u=>u.def.sp)):30,coh=err>70?.15:err>35?.55:1;
    if(!engaged){const d=goal-F.ay;F.ay+=Math.sign(d)*Math.min(Math.abs(d),slow*.8*coh*dt);}
  }
  /* ---- movement: no collisions; arrive at slot, bank, face travel direction ---- */
  function steerShip(u,dt,hasTarget){
    const aimT=u.aimTgt||(u.def.aimHull&&hasTarget&&hasTarget.x!=null?hasTarget:null);
    const def=u.def,fwd=fwdOf(u.team),fwdH=u.team==='blue'?0:Math.PI,slot=u.slot||[u.x,u.y];
    const near=!hasTarget&&enemiesOf(u.team).some(e=>dist(e,u)<def.rng+130);u.adv=clamp(u.adv+(near?14:-18)*dt,0,40);
    const tx=slot[0]+Math.sin(S.t*.3+u.seed)*3,ty=slot[1]+fwd*u.adv+Math.cos(S.t*.25+u.seed)*2.5;
    const dx=tx-u.x,dy=ty-u.y,d=Math.hypot(dx,dy)||1,maxV=def.sp*(u.team==='blue'&&S.stance==='retreat'?1.25:1);
    // facing: point the nose at the destination when it is far, otherwise hold the lane heading
    const behind=(dx*Math.sin(fwdH)-dy*Math.cos(fwdH))/d<-.2,far=d>45&&!(behind&&d<170),want=u.aimTgt?Math.atan2(aimT.x-u.x,-(aimT.y-u.y)):far?Math.atan2(dx,-dy):aimT?Math.atan2(aimT.x-u.x,-(aimT.y-u.y)):fwdH,sp0=Math.hypot(u.vx,u.vy);
    const turnEff=def.turn*(.5+.5*Math.min(1,sp0/maxV+(far?0:.5)));
    const tAv=clamp(wrap(want-u.rot)*1.5,-turnEff,turnEff);u.av+=(tAv-u.av)*Math.min(1,dt*1.8);u.rot+=u.av*dt;u.bank=clamp(u.av/def.turn,-1,1);
    // thrust: full along the nose, 35% retro, 25% lateral; the hull coasts on its momentum
    const fx_=Math.sin(u.rot),fy_=-Math.cos(u.rot),lx=Math.cos(u.rot),ly=Math.sin(u.rot);
    const align=Math.max(0,Math.cos(wrap(Math.atan2(dx,-dy)-u.rot))),ds=maxV*Math.min(1,d/80)*(far?(.25+.75*align):behind?.6:1);
    let ax=dx/d*ds-u.vx,ay=dy/d*ds-u.vy;let af=ax*fx_+ay*fy_,al=ax*lx+ay*ly;
    af=clamp(af,-def.acc*(behind&&!far?.7:.35),def.acc);al=clamp(al,-def.acc*.25,def.acc*.25);
    u.vx+=(fx_*af+lx*al)*dt;u.vy+=(fy_*af+ly*al)*dt;const sp=Math.hypot(u.vx,u.vy);if(sp>maxV*1.15&&!(u.warpT>0)){u.vx*=maxV*1.15/sp;u.vy*=maxV*1.15/sp;}
    u.x=clamp(u.x+u.vx*dt,14,W-14);u.y+=u.vy*dt;
    u.th+=((.25+.75*Math.max(0,af)/def.acc)-u.th)*Math.min(1,dt*3);
  }
  function steerFighter(u,dt){
    const def=u.def,ab=S.ups[u.team].has('wasp_ab');const tg=u.tg&&u.tg.alive&&dist(u,u.tg)<320?u.tg:nearest(u,foes(u.team).filter(e=>!e.def.fighter),260);u.tg=tg;u.stT-=dt;
    let goal,spd=def.sp;
    if(u.st==='form'){goal=u.slot||[u.x,u.y];spd=def.sp*Math.min(1,Math.hypot(goal[0]-u.x,goal[1]-u.y)/50+.35);if(tg&&u.stT<=0){u.st='run';u.stT=5;u.burn=ab?1:0;u.bursts=0;if(ab)fx.snd('launchShip');}}
    else if(u.st==='run'){if(!tg){u.st='form';u.stT=1;}else{goal=[tg.x,tg.y];spd=def.sp*(u.burn>0?1.9:1.1);u.burn-=dt;const dd=dist(u,tg);
        const ang=Math.abs(wrap(Math.atan2(tg.x-u.x,-(tg.y-u.y))-u.rot));u.cds[0]-=dt;
        if(dd<def.rng&&ang<.4&&u.cds[0]<=0){u.cds[0]=.16;u.bursts++;const f=L2W(u,rnd(-2.5,2.5),-5),to=hitPt(tg,f);fx.bolt(f,to,{col:WC.pulse,sp:260,len:8,w:1.6,onHit:()=>damage(tg,def.w[0].dmg,'laser',f,'s',u)});fx.snd('pew');if(u.bursts>=3){u.cds[0]=def.w[0].cd;u.bursts=0;}}
        if(dd<Math.max(26,tg.rad*.8)||u.stT<=0){u.st='exit';u.stT=.9;}}}
    if(u.st==='exit'){goal=[u.x+Math.sin(u.rot)*60,u.y-Math.cos(u.rot)*60];spd=def.sp*1.05;if(u.stT<=0){u.st='form';u.stT=1.6;}}
    if(!goal)goal=[u.x,u.y-1];
    const want=Math.atan2(goal[0]-u.x,-(goal[1]-u.y)),df=wrap(want-u.rot),turn=clamp(df*3,-def.turn,def.turn);u.av+=(turn-u.av)*Math.min(1,dt*6);u.rot+=u.av*dt;u.bank=clamp(u.av/def.turn,-1,1);
    const cur=Math.hypot(u.vx,u.vy),ns=cur+(spd-cur)*Math.min(1,dt*2.5);u.vx=Math.sin(u.rot)*ns;u.vy=-Math.cos(u.rot)*ns;
    u.x=clamp(u.x+u.vx*dt,10,W-10);u.y=clamp(u.y+u.vy*dt,40,H-40);u.th=u.burn>0?2.2:.6+.6*Math.min(1,ns/def.sp);
    if(u.burn>0&&Math.random()<.8)fx.parts.push({k:'trail',x:u.x-Math.sin(u.rot)*5,y:u.y+Math.cos(u.rot)*5,vx:0,vy:0,life:.5,max:.5,r:1.2});
  }

  /* ---- warp reinforcements: hyperspace streaks, a tunnel flare, then the ship drops out coasting ---- */
  const expAlive=team=>S.units.some(u=>u.team===team&&u.def.exp)||S.pending&&S.pending[team];
  const relayOf=team=>S.stations.some(s=>s.team===team&&s.d.id==='relay'&&s.build>=1);
  function warpState(team,o){if(!relayOf(team))return 'Build a Warp Relay';if(S.wcd[team][o.id]>0)return 'Recharging '+Math.ceil(S.wcd[team][o.id])+'s';
    if(!U[o.id].cap&&!U[o.id].exp&&S.units.filter(u=>u.team===team&&!u.def.cap&&!u.carrier).length+o.n>S.cap[team])return 'Fleet full';return '';}
  function warpIn(team,id){const o=WARP.find(x=>x.id===id),def=U[id],F=S.F[team],fwd=fwdOf(team),rot=team==='blue'?0:Math.PI,b=bounds(SH[id]),len=(b.bot-b.top)*def.sc,pts=[];
    for(let i=0;i<o.n;i++){const x=clamp(CX+(def.cap?rnd(-30,30):(i-(o.n-1)/2)*60+rnd(-50,50)),50,W-50),y=F.ay-fwd*(def.cap?120:60+rnd(0,40));pts.push([x,y]);
      const dur=def.exp?2.6:2;if(def.exp){S.pending=S.pending||{};S.pending[team]=1;}fx.warpIn(x,y,rot,len,team==='blue'?'#8fb8ff':'#ffa08a',dur);
      fx.at(dur,()=>{if(S.pending)S.pending[team]=0;spawn(team,id,x,y,rot).forEach(u=>{u.vx=Math.sin(rot)*Math.max(50,def.sp*4);u.vy=-Math.cos(rot)*Math.max(50,def.sp*4);u.th=2.2;u.warpT=1.4;u.arrive=1;});if(def.cap&&S.soundOn)SFX.horn(team!=='blue');});}
    S.wcd[team][id]=o.cd;return pts[0];}
  /* ---- expansion: constructor ships fly out and build outposts on sites inside your territory ---- */
  /* ---- field of control: flagship radius + completed outposts; free placement inside it ---- */
  const CTRL={flag:360,outpost:190},LIMIT={gantry:1,capyard:2};
  function fieldCircles(team,extra){const c=[];const f=flag[team];if(f.alive)c.push([f.x,f.y,CTRL.flag]);S.stations.forEach(s=>{if(s.team===team&&s.d.id==='outpost'&&s.build>=1&&s.alive!==0)c.push([s.x,s.y,CTRL.outpost]);});if(extra)c.push(extra);return c;}
  const inField=(team,x,y,m=0)=>fieldCircles(team).some(c=>Math.hypot(x-c[0],y-c[1])<=c[2]-m);
  const footprint=id=>{const d=ST[id],b=bounds(d),sc=STS[id]||1;return Math.max(b.hw,(b.bot-b.top)/2)*sc+6;};
  function canPlace(team,id,x,y){const fp=footprint(id);
    if(x<fp||x>W-fp||y<fp||y>H-fp)return 'Too close to the edge of the map';
    if(!inField(team,x,y,Math.min(fp*.5,30)))return 'Outside your field of control';
    if(LIMIT[id]&&S.stations.filter(s=>s.team===team&&s.d.id===id).length+(S.builders.filter(b=>b.team===team&&b.kind===id).length)>=LIMIT[id])return 'Limit reached ('+LIMIT[id]+')';
    if(S.units.some(u=>u.team!==team&&Math.hypot(u.x-x,u.y-y)<150))return 'Enemy ships too close';
    const f=flag[team];if(f.alive&&Math.hypot(f.x-x,f.y-y)<fp+62)return 'No space: too close to the flagship';
    if(S.stations.some(s=>s.alive!==0&&Math.hypot(s.x-x,s.y-y)<fp+footprint(s.d.id)-4))return 'No space: overlaps another structure';
    if(S.builders.some(b=>b.team===team&&b.tx!=null&&Math.hypot(b.tx-x,b.ty-y)<fp+footprint('outpost')))return 'No space: a Constructor is already headed there';
    if(FIELDS.some(fl=>fl.rocks.some(r=>Math.hypot(r.x-x,r.y-y)<fp+r.r)))return 'No space: asteroids in the way';
    return '';}
  function sendBuilder(team,x,y){const f=flag[team],b={team,tx:x,ty:y,kind:'outpost',x:f.x+rnd(-20,20),y:f.y+(team==='blue'?-50:50),rot:team==='blue'?0:Math.PI,vx:0,vy:0,alive:1,hp:160,maxhp:160,sh:0,maxsh:0,rad:7,len:22,lastHit:-9,isBuilder:1,st:'go',t:0,d:SH.builder,s:1.1};S.builders.push(b);}
  function updateBuilders(dt){S.builders.forEach(b=>{if(!b.alive)return;if(b.flash)b.flash=Math.max(0,b.flash-dt*5);const p=[b.tx,b.ty+(b.team==='blue'?14:-14)],dx=p[0]-b.x,dy=p[1]-b.y,d=Math.hypot(dx,dy);
      if(b.st==='go'){const sp=36;b.vx+=(dx/(d||1)*sp-b.vx)*Math.min(1,dt*1.5);b.vy+=(dy/(d||1)*sp-b.vy)*Math.min(1,dt*1.5);b.x+=b.vx*dt;b.y+=b.vy*dt;const want=Math.atan2(b.vx,-b.vy);b.rot+=clamp(wrap(want-b.rot),-2*dt,2*dt);
        if(d<16){b.st='build';b.vx=b.vy=0;b.stn=addStation(b.team,'o'+S.nextId++,'outpost',null,0,[b.tx,b.ty]);}}
      else{b.t+=dt;if(!b.stn||!S.stations.includes(b.stn)){b.alive=0;return;}if(vis(b.x,b.y)&&Math.random()<dt*5){const q=L2W(b,0,-10);fx.spark(q[0],q[1],2,'#ffe2b0',60,.25);}
        if(b.stn.build>=1){b.st='home';b.tx=null;}}
      if(b.st==='home'){const f=flag[b.team],hx=f.x-b.x,hy=f.y-b.y,hd=Math.hypot(hx,hy);b.vx+=(hx/(hd||1)*40-b.vx)*Math.min(1,dt*1.5);b.vy+=(hy/(hd||1)*40-b.vy)*Math.min(1,dt*1.5);b.x+=b.vx*dt;b.y+=b.vy*dt;b.rot+=clamp(wrap(Math.atan2(b.vx,-b.vy)-b.rot),-2*dt,2*dt);if(hd<40)b.alive=0;}});
    S.builders=S.builders.filter(b=>b.alive);}
  /* ---- research ---- */
  const labs=team=>S.stations.filter(s=>s.team===team&&s.d.id==='lab'&&s.build>=1).length;
  function canResearch(team,id){const u=UPG[id];if(!u||S.ups[team].has(id)||S.research.some(r=>r.team===team&&r.id===id))return false;if(u.tier&&S.tier[team]<u.tier)return false;return S.research.filter(r=>r.team===team).length<labs(team);}
  function startResearch(team,id){S.research.push({team,id,t:0,dur:UPG[id].time});}
  function finishResearch(r){S.ups[r.team].add(r.id);if(r.id==='t3'){S.tier[r.team]=3;return;}if(r.id==='logistics'){S.cap[r.team]+=3;return;}
    S.units.forEach(u=>{if(u.team!==r.team||u.ship!==UPG[r.id].ship)return;setDef(u,defFor(u.team,u.ship));if(vis(u.x,u.y))fx.refit(u.x,u.y,u.rad*1.4,u.team);});}

  /* ---- production: ships are printed in the bay, then slide out ---- */
  const capAlive=(team,ship)=>S.units.some(u=>u.team===team&&u.ship===ship);
  function launchFrom(st){const def=U[st.ship],b=st.d.bay||[0,0],p=L2W(st,b[0],b[1]);const us=spawn(st.team,st.ship,p[0],p[1],st.rot);
    if(vis(p[0],p[1])){fx.flash(p[0],p[1],def.cap?14:7,TEAMS[st.team].e,.25);fx.snd('launchShip');}
    if(def.cap){fx.ring(p[0],p[1],10,90,TEAMS[st.team].e,1.1,1.6);if(S.soundOn)SFX.horn(st.team!=='blue');us.forEach(u=>u.th=.6);}}

  /* ---- update ---- */
  function update(dt){
    if(S.over){fx.update(dt);S.units.forEach(u=>{u.x+=u.vx*dt;u.y+=u.vy*dt;});return;}
    S.t+=dt;fx.loud=S.soundOn;S.credits+=S.income*dt;
    if(cam.goal){cam.x+=(cam.goal.x-cam.x)*Math.min(1,dt*3.5);cam.y+=(cam.goal.y-cam.y)*Math.min(1,dt*3.5);if(Math.abs(cam.goal.y-cam.y)<1&&Math.abs(cam.goal.x-cam.x)<1)cam.goal=null;}
    if(!drag){cam.x+=cam.vx*dt;cam.y+=cam.vy*dt;cam.vx*=Math.pow(.03,dt);cam.vy*=Math.pow(.03,dt);}
    clampCam();
    ['blue','red'].forEach(t=>Object.keys(S.wcd[t]).forEach(k=>{S.wcd[t][k]-=dt;}));
    if(S.aiWarp.length&&S.t>=S.aiWarp[0][0]){const id=S.aiWarp[0][1];if(U[id].exp&&expAlive('red')){S.aiWarp[0][0]+=20;}else{S.aiWarp.shift();if(!warpState('red',WARP.find(o=>o.id===id))){warpIn('red',id);S.intelNote={t:S.t,txt:'Hyperspace signature: enemy '+SH[id].name+' inbound'};}}}
    if(S.t>S.aiWarpT){S.aiWarpT=S.t+rnd(60,80)*DIFF.warp;const id='wraith';if(!warpState('red',WARP.find(o=>o.id===id)))warpIn('red',id);}
    S.research.forEach(r=>{r.t+=dt;});S.research.filter(r=>r.t>=r.dur).forEach(finishResearch);S.research=S.research.filter(r=>r.t<r.dur);
    S.aiR-=dt;if(S.aiR<=0){S.aiR=rnd(30,42)*DIFF.res;const opts=UPGRADES.filter(u=>canResearch('red',u.id)&&(!u.ship||S.stations.some(s=>s.team==='red'&&s.ship===u.ship)));if(opts.length)startResearch('red',opts[Math.random()*opts.length|0].id);}
    // adaptive AI: every ~35 s the enemy retools one dock to counter what it sees
    S.aiT-=dt;if(S.aiT<=0){S.aiT=rnd(32,40);const bl=S.units.filter(u=>u.team==='blue'),cnt=k=>bl.filter(u=>u.ship===k).length;
      const want=cnt('wasp')>=3?'aegis':bl.some(u=>u.def.cap)||cnt('aegis')>=2?'lancer':cnt('lancer')>=3?'prism':cnt('hornet')>=2?'wasp':null;
      if(want){const has=S.stations.some(s=>s.team==='red'&&s.ship===want),dockT=want==='prism'?'heavydock':'lightdock';
        if(!has){const d=S.stations.find(s=>s.team==='red'&&s.d.id===dockT&&s.ship!==want&&!['aegis','lancer'].includes(s.ship)||s.team==='red'&&s.d.id===dockT&&s.ship!==want&&Math.random()<.4);if(d){d.ship=want;d.prog=0;if(vis(d.x,d.y))fx.refit(d.x,d.y,26,'red');S.intelNote={t:S.t,txt:'Enemy retooled a dock to '+SH[want].name};}
          else if(!S.stations.some(s=>s.team==='red'&&s.i===8)){addStation('red',8,dockT,want,0);S.intelNote={t:S.t,txt:'Enemy built a '+SH[want].name+' dock'};}}}}
    // production
    S.waveT-=dt;const waveNow=S.waveT<=0;if(waveNow){S.waveT=WAVE;S.wave++;}
    S.stations.forEach(st=>{
      if(st.build<1){st.build=Math.min(1,st.build+dt/3);if(vis(st.x,st.y)&&Math.random()<dt*6)fx.spark(st.x+rnd(-12,12),st.y+rnd(-12,12),2,'#ffe2b0',70,.3);if(st.build>=1){fx.ring(st.x,st.y,4,30,TEAMS[st.team].e,.4);fx.snd('build');}return;}
      tickTurrets(st,dt);if(!st.ship||!U[st.ship])return;const def=U[st.ship];
      if(def.cap){if(def.exp?!expAlive(st.team):!capAlive(st.team,st.ship)){st.prog=Math.min(1,st.prog+dt/(st.d.id==='gantry'?90:CAP_BUILD));if(st.prog>=1){st.prog=0;launchFrom(st);}}}
      else{st.prog=Math.min(1,st.prog+dt/(WAVE*.85));if(waveNow&&st.prog>=1&&S.units.filter(u=>u.team===st.team&&!u.def.cap&&!u.carrier).length<S.cap[st.team]){st.prog=0;launchFrom(st);}}});
    formation('blue',dt);formation('red',dt);
    S.units.forEach(u=>{if(!u.alive)return;const def=u.def;tickTurrets(u,dt);if(u.flash)u.flash=Math.max(0,u.flash-dt*7);
      if(u.sh<u.maxsh&&S.t-u.lastHit>4)u.sh=Math.min(u.maxsh,u.sh+u.maxsh*.1*dt);
      if(u.bubbleT>0){u.bubbleT-=dt;if(u.bubbleT<=0)u.bubble=0;}
      if(u.team==='blue'&&S.stance==='retreat'&&Math.abs(u.y-flag.blue.y)<260)u.hp=Math.min(u.maxhp,u.hp+u.maxhp*.02*dt);
      if(u.warpT>0){u.warpT-=dt;u.vx*=Math.pow(.12,dt);u.vy*=Math.pow(.12,dt);}if(u.arrive>0)u.arrive=Math.max(0,u.arrive-dt*1.1);
      if(u.stunT>0)u.stunT-=dt;
      if(def.cloak){u.decT=(u.decT||0)-dt;const wantC=u.decT>0?0:1;if(wantC&&u.wasDec){u.wasDec=0;fx.snd('cloak');}if(!wantC)u.wasDec=1;u.cl+=(wantC-u.cl)*Math.min(1,dt*3);}
      const hpFrac=u.hp/Math.max(1,u.maxhp);
      if(hpFrac<.45&&S.t>(u.fireSmokeAt||0)){
        u.fireSmokeAt=S.t+(hpFrac<.2?.4:.8);
        fx.fireSmoke(u.x+rnd(-u.rad*.18,u.rad*.18),u.y+rnd(-u.rad*.18,u.rad*.18),hpFrac<.2?2:1,Math.max(2,u.rad*.18),1.15,true);
      }
      if(u.ship==='heimdall'&&u.orbSt==='out'&&u.orbO){const o=u.orbO;o.t+=dt;const goal=o.st==='go'&&o.tg.alive?[o.tg.x,o.tg.y]:L2W(u,0,-30),ox=goal[0]-o.x,oy=goal[1]-o.y,od=Math.hypot(ox,oy)||1,osp=o.st==='go'?170:150;o.x+=ox/od*Math.min(od,osp*dt);o.y+=oy/od*Math.min(od,osp*dt);
        if(o.st==='go'&&(od<(o.tg.rad||10)+4||!o.tg.alive||o.t>3)){if(o.tg.alive)damage(o.tg,70,'kinetic',[o.x,o.y],'m',u);o.st='back';}else if(o.st==='back'&&od<3){u.orbSt='att';u.orbO=null;}}
      {const hf=u.hp/u.maxhp,th=def.cap?.2:.3;if(!u.fall&&hf<th&&S.t-u.lastHit<6){u.fall=1;}if(u.fall&&hf>.6)u.fall=0;if(u.fall&&S.t-u.lastHit>4)u.hp=Math.min(u.maxhp,u.hp+u.maxhp*.025*dt);}
      if(def.fighter){steerFighter(u,dt);return;}
      let tg=pickTarget(u);if(def.prefCap){const c=foes(u.team).filter(e=>e.def.cap&&dist(e,u)<def.rng)[0];if(c)tg=c;}
      if(!tg)tg=nearest(u,softs(u.team),def.rng);
      if(!tg){const sts=S.stations.filter(s=>s.team!==u.team&&s.alive!==0&&dist(u,s)<def.rng+20);tg=sts.find(s=>s.d.id==='defense')||nearest(u,sts,def.rng+20);const ef=flag[other(u.team)];if(!tg&&ef.alive&&dist(u,ef)<def.rng+50)tg=ef;}
      steerShip(u,dt,tg);
      if(def.pd&&!(u.stunT>0))pdUpdate(u,dt);
      let healT=null;if(def.w[0].t==='heal'){healT=S.units.filter(a=>a.alive&&a.team===u.team&&a!==u&&dist(a,u)<def.rng&&a.hp<a.maxhp).sort((a,b)=>a.hp/a.maxhp-b.hp/b.maxhp)[0];}
      aimTurrets(u,healT||tg,dt);
      u.buff=S.units.some(h=>h!==u&&h.alive&&h.team===u.team&&h.def.aura&&dist(h,u)<h.def.aura);if(def.barrier){if(u.bar==null)u.bar=def.barrier;if(u.barDown>0){u.barDown-=dt;if(u.barDown<=0)u.bar=def.barrier*.5;}else if(u.bar<def.barrier&&S.t-(u.barHit||-9)>3)u.bar=Math.min(def.barrier,u.bar+35*dt);if(u.barFl)u.barFl=Math.max(0,u.barFl-dt*4);}
      if(!(u.stunT>0))def.w.forEach((w,i)=>{u.cds[i]-=dt*(u.buff?1.25:1);if(u.cds[i]>0)return;
        if(w.t==='heal'){if(healT&&aimed(u,0,healT)){u.cds[i]=w.cd;fx.beam(()=>muzzle(u,0),()=>[healT.x,healT.y],w.dur,{kind:'heal',col:WC.heal,w:2,onTick:()=>{if(healT.alive)healT.hp=Math.min(healT.maxhp,healT.hp+w.hps*.06);}});}return;}
        if(!tg)return;if(w.tur!=null&&!aimed(u,w.tur,tg))return;if(w.tur!=null&&u.ts[w.tur]&&u.ts[w.tur].busy)return;
        u.cds[i]=fireWeapon(u,w,tg)*rnd(.92,1.08);});
      if(u.ship==='aegis'&&S.ups[u.team].has('aegis_bulwark')){u.bwcd-=dt;if(u.bwcd<=0){const a=S.units.filter(o=>o.alive&&o.team===u.team&&o!==u&&!o.def.fighter&&dist(o,u)<130&&o.sh<o.maxsh*.5&&o.bubble<=0)[0];
        if(a){u.bwcd=12;a.bubble=120;a.bubbleT=6;fx.bubble(()=>ell(a),6);fx.beam(()=>L2W(u,0,14),()=>[a.x,a.y],.4,{kind:'heal',col:WC.shield,w:1.4});}else u.bwcd=1;}}
    });
    S.units=S.units.filter(u=>u.alive);
    S.drones.forEach(d=>{d.t+=dt;if(!d.owner.alive&&d.st!=='out')d.alive=0;const tg=nearest(d,foes(d.team),240);let goal;
      if(d.st==='out'){if(!tg)d.st='back';else{goal=[tg.x,tg.y];if(dist(d,tg)<tg.rad+30)d.st='orb';}}
      if(d.st==='orb'){if(!tg||d.t>8)d.st='back';else{d.oa+=dt*1.2;const R=tg.rad+22;goal=[tg.x+Math.cos(d.oa)*R,tg.y+Math.sin(d.oa)*R*.75];d.cd-=dt;if(d.cd<=0){d.cd=.85;const to=hitPt(tg,[d.x,d.y]);fx.bolt([d.x,d.y],to,{col:WC.pulse,sp:240,len:5,w:1.1,muzzle:false,onHit:()=>damage(tg,10,'laser',[d.x,d.y],'s',d.owner)});fx.snd('drone');}}}
      if(d.st==='back'){goal=[d.owner.x,d.owner.y];if(dist(d,d.owner)<12){d.alive=0;fx.flash(d.x,d.y,3,WC.shield,.2);}}
      if(!goal)goal=[d.owner.x,d.owner.y];const dx=goal[0]-d.x,dy=goal[1]-d.y,dd=Math.hypot(dx,dy)||1,sp=d.st==='orb'?70:65;d.vx+=(dx/dd*sp-d.vx)*Math.min(1,3*dt);d.vy+=(dy/dd*sp-d.vy)*Math.min(1,3*dt);d.x+=d.vx*dt;d.y+=d.vy*dt;});
    S.drones=S.drones.filter(d=>d.alive);
    ['blue','red'].forEach(team=>{const f=flag[team];if(f.flash)f.flash=Math.max(0,f.flash-dt*5);if(f.sh<f.maxsh&&S.t-f.lastHit>6)f.sh=Math.min(f.maxsh,f.sh+40*dt);tickTurrets(f,dt);const tg=nearest(f,foes(team),300);pdUpdate(f,dt);aimTurrets(f,tg,dt);
      [0,1].forEach(i=>{f.cds[i]-=dt;if(f.cds[i]<=0&&tg&&aimed(f,i,tg)&&!(f.ts[i]&&f.ts[i].busy)){f.cds[i]=7.8;fireBattery(f,i,tg,60,false,16);}});});
    S.stations.forEach(st=>{if(st.flash)st.flash=Math.max(0,st.flash-dt*5);if(st.sh!=null&&st.sh<st.maxsh&&S.t-st.lastHit>6)st.sh=Math.min(st.maxsh,st.sh+20*dt);if(st.build<1)return;if(st.d.id==='lab'){st.angs[0]+=dt*1.3;return;}if(st.d.id!=='defense'){if(st.d.id==='outpost')pdUpdate(st,dt);return;}const tg=nearest(st,foes(st.team),260)||nearest(st,softs(st.team),260);pdUpdate(st,dt);aimTurrets(st,tg,dt);st.cd-=dt;
      if(tg&&st.cd<=0&&aimed(st,0,tg)&&!(st.ts[0]&&st.ts[0].busy)){st.cd=8.4;fireBattery(st,0,tg,60,false,14);}});
    updateBuilders(dt);
    S.mines.forEach(m=>{m.life-=dt;m.arm-=dt;m.ph+=dt*4;if(m.arm>0)return;const v=S.units.find(e=>e.alive&&e.team!==m.team&&!e.def.fighter&&dist(e,m)<18+e.rad*.6);if(v){m.life=0;fx.boom(m.x,m.y,'m');fx.ring(m.x,m.y,4,36,'rgba(255,140,90,1)',.4,1.4);enemiesOf(m.team).forEach(e=>{const dd=dist(e,m);if(dd<30+e.rad*.5)damage(e,dd<14+e.rad*.5?m.dmg:m.dmg*.5,'missile',[m.x,m.y],'l',m.owner);});}});S.mines=S.mines.filter(m=>m.life>0);
    S.income=8+3*S.stations.filter(s=>s.team==='blue'&&s.d.id==='outpost'&&s.build>=1).length;
    S.aiOut-=dt;if(S.aiOut<=0){S.aiOut=rnd(40,55);const cs=fieldCircles('red');for(let k=0;k<20;k++){const c=cs[Math.random()*cs.length|0],a=Math.PI/2+rnd(-1,1),x=c[0]+Math.cos(a)*c[2]*.85,y=c[1]+Math.sin(a)*c[2]*.85;if(y<H*.5&&!canPlace('red','outpost',x,y)){sendBuilder('red',x,y);break;}}}
    if(S.t>150&&!S.stations.some(s=>s.team==='red'&&s.d.id==='gantry'))addStation('red',XPAD,'gantry',['tyrant','halo','minotaur','dominion','heimdall'][Math.floor(Math.random()*5)],0);
    S.miners.forEach(m=>{if(!m.alive){m.dead-=dt;if(m.dead<=0&&S.stations.includes(m.dock)){m.alive=1;m.hp=m.maxhp;m.ph=-S.t*.035;m.last=0;}return;}if(m.flash)m.flash=Math.max(0,m.flash-dt*5);const cyc=((S.t*.035+m.ph)%1+1)%1,dock=[m.dock.x,m.dock.y],f=m.f,tgt=[f.x+(m.team==='blue'?12:-12),f.y+(m.team==='blue'?16:-16)];let x,y,rot;
      if(cyc<m.last&&m.team==='blue'){S.credits+=30;if(vis(dock[0],dock[1]))fx.text(dock[0],dock[1]-24,'+30','#ffb347');}m.last=cyc;
      if(cyc<.4){const k=cyc/.4,e=k*k*(3-2*k);x=dock[0]+(tgt[0]-dock[0])*e;y=dock[1]+(tgt[1]-dock[1])*e;rot=Math.atan2(tgt[0]-dock[0],-(tgt[1]-dock[1]));m.mining=0;}
      else if(cyc<.6){x=tgt[0];y=tgt[1];rot=Math.atan2(f.x-x,-(f.y-y));if(!m.mining){m.mining=1;if(vis(x,y))fx.beam(()=>L2W({x:m.x,y:m.y,rot:m.rot,s:.7},0,-12),()=>[f.x,f.y],3.5,{kind:'mine',col:WC.ore,w:1.4});}}
      else{const k=(cyc-.6)/.4,e=k*k*(3-2*k);x=tgt[0]+(dock[0]-tgt[0])*e;y=tgt[1]+(dock[1]-tgt[1])*e;rot=Math.atan2(dock[0]-tgt[0],-(dock[1]-tgt[1]));m.mining=0;}
      m.x=x;m.y=y;const dr=wrap(rot-m.rot);m.av=(m.av||0)+(clamp(dr*2,-2,2)-(m.av||0))*Math.min(1,dt*3);m.rot+=m.av*dt;});
    fx.update(dt);FIELDS.forEach(f=>f.rocks.forEach(r=>r.rot+=r.vr*dt));
    S.front+=(((S.F.blue.ay+S.F.red.ay)/2)-S.front)*Math.min(1,dt*.8);
    // capital presence: a low hum while any capital is on screen, a distant horn the first time you see an enemy one
    let pres=0;S.units.forEach(u=>{if(u.def.cap&&vis(u.x,u.y,0)){pres+=u.team==='red'?1.2:.8;if(u.team==='red'&&!u.seen){u.seen=1;if(S.soundOn)SFX.horn(true);}}});
    if(S.soundOn)SFX.presence(Math.min(1.5,pres));
  }
  function clampCam(){cam.z=clamp(cam.z,ZMIN,ZMAX);const w=vw(),h=vh();cam.x=w>=W?(W-w)/2:clamp(cam.x,0,W-w);cam.y=clamp(cam.y,0,H-h);}

  /* ---- render ---- */
  function render(){
    const k=S.k,Z=k*cam.z;R2.res=Math.min(R2.maxRes,Math.pow(2,Math.round(Math.log2(Z)*2)/2));
    g.setTransform(DPR*k,0,0,DPR*k,0,0);g.fillStyle='#04060b';g.fillRect(0,0,VW,VH);
    g.setTransform(DPR*Z,0,0,DPR*Z,0,0);g.drawImage(bakeNebula(W,H,11,{planet:1}).cv,-cam.x,-cam.y,W,H);
    g.setTransform(DPR*k,0,0,DPR*k,0,0);g.fillStyle='rgba(210,225,255,.45)';for(let i=0;i<46;i++){const px=((i*137.7-cam.x*.4*cam.z)%VW+VW)%VW,py=((i*97.3-cam.y*.4*cam.z)%VH+VH)%VH;g.fillRect(px,py,1,1);}
    g.setTransform(DPR*Z,0,0,DPR*Z,0,0);
    const so=fx.shakeOffset();g.save();g.translate(so[0]-cam.x,so[1]-cam.y);
    const gr=g.createLinearGradient(0,0,W,0);gr.addColorStop(0,'rgba(240,180,76,0)');gr.addColorStop(.5,'rgba(240,180,76,.14)');gr.addColorStop(1,'rgba(240,180,76,0)');g.fillStyle=gr;g.fillRect(40,S.front-.5,W-80,1);
    if(S.stance==='hold'){g.strokeStyle='rgba(79,179,255,.35)';g.setLineDash([4,6]);g.beginPath();g.moveTo(40,LINES.blue.hold-8);g.lineTo(W-40,LINES.blue.hold-8);g.stroke();g.setLineDash([]);}
    FIELDS.forEach(f=>f.rocks.forEach(r=>{if(vis(r.x,r.y))drawRock(g,r.seed,r.x,r.y,r.r,r.ore,r.rot);}));
    // capital pad markings

    S.stations.forEach(st=>{if(!vis(st.x,st.y,90))return;if(st.build<1){drawAssembly(g,st.d,st.team,st.x,st.y,st.s,st.rot,st.build,S.t);return;}drawShip(g,st.d,st.team,st.x,st.y,st.s,st.rot,st.angs,S.t,{ts:st.ts,flash:st.flash,shadowOff:st.d.id==='capyard'?[8,12]:undefined});hpBar(st,st.x,st.y+(st.team==='blue'?1:-1)*(bounds(st.d).bot*st.s+6),Math.max(20,bounds(st.d).hw*st.s*1.4));
      const def=st.ship&&U[st.ship];if(def&&st.d.bay){const d=defFor(st.team,st.ship),p=L2W(st,st.d.bay[0],st.d.bay[1]),n=def.n||1;
        if(!(def.cap&&capAlive(st.team,st.ship)))for(let i=0;i<n;i++){const ox=(i-(n-1)/2)*9;drawAssembly(g,d,st.team,p[0]+ox*Math.cos(st.rot),p[1]+ox*Math.sin(st.rot),def.sc,st.d.id==='gantry'?(st.team==='blue'?0:Math.PI):st.rot,st.prog,S.t+i);}}
      if(st.d.id==='relay'){g.save();g.globalCompositeOperation='lighter';g.strokeStyle=WC.warp;g.lineWidth=1.2;for(let i=0;i<3;i++){g.globalAlpha=.5;g.beginPath();g.arc(st.x,st.y,st.s*(5+i*2.4),S.t*(1.5+i*.6)+i*2,S.t*(1.5+i*.6)+i*2+2.2);g.stroke();}g.restore();}
      if(st.d.id==='lab'){const r=S.research.find(x=>x.team===st.team);if(r){g.strokeStyle=WC.shield;g.lineWidth=2;g.beginPath();g.arc(st.x,st.y,33,-Math.PI/2,-Math.PI/2+r.t/r.dur*Math.PI*2);g.stroke();}}});
    ['blue','red'].forEach(t=>{const f=flag[t];if(f.alive&&vis(f.x,f.y,110)){drawShip(g,f.d,t,f.x,f.y,f.s,f.rot,f.angs,S.t,{ts:f.ts,flash:f.flash,shadowOff:[9,14]});hpBar(f,f.x,f.y+(t==='blue'?1:-1)*62,70);}});
    S.miners.forEach(m=>{if(m.alive&&vis(m.x,m.y)){drawShip(g,SH.prospector,m.team,m.x,m.y,.7,m.rot,null,S.t,{shadowOff:[3,5],flash:m.flash});hpBar(m,m.x,m.y+12,14);}});
    S.builders.forEach(b=>{if(vis(b.x,b.y)){drawShip(g,SH.builder,b.team,b.x,b.y,b.s,b.rot,null,S.t,{shadowOff:[3,5],flash:b.flash,thrust:b.st==='build'?.2:1});hpBar(b,b.x,b.y+15,16);if(b.st==='build'&&b.stn){const q=L2W(b,0,-10);g.save();g.globalCompositeOperation='lighter';fx.glowLine(g,q,[b.stn.x+rnd(-6,6),b.stn.y+rnd(-6,6)],'#ffd28a',1,.6);g.restore();}}});
    S.mines.forEach(m=>{if(!vis(m.x,m.y))return;const own=m.team==='blue',seen=own||S.units.some(o=>o.team==='blue'&&dist(o,m)<120);if(!seen)return;g.fillStyle='#2a313b';g.beginPath();g.arc(m.x,m.y,3,0,7);g.fill();g.strokeStyle='#6a7482';g.lineWidth=.8;for(let i=0;i<4;i++){const a=i*1.571+.4;g.beginPath();g.moveTo(m.x+Math.cos(a)*3,m.y+Math.sin(a)*3);g.lineTo(m.x+Math.cos(a)*4.6,m.y+Math.sin(a)*4.6);g.stroke();}
      if(m.arm<=0&&Math.sin(m.ph)>.6){g.fillStyle=own?TEAMS.blue.e:'#ff7050';g.beginPath();g.arc(m.x,m.y,1.2,0,7);g.fill();}});
    fx.drawUnder(g);
    S.units.forEach(u=>{if(!vis(u.x,u.y,80))return;if(u.def.aura){g.strokeStyle=TEAMS[u.team].e;g.globalAlpha=.08;g.lineWidth=1;g.setLineDash([3,6]);g.beginPath();g.arc(u.x,u.y,u.def.aura,0,7);g.stroke();g.setLineDash([]);g.globalAlpha=1;}
      if(u.def.barrier&&u.bar>0&&S.units.some(e=>e.team!==u.team&&dist(e,u)<320)){const R=46*u.s,a0=u.rot-Math.PI/2,k=u.bar/u.def.barrier;g.save();g.globalCompositeOperation='lighter';g.strokeStyle=WC.shield;g.globalAlpha=.18+k*.22+(u.barFl||0)*.3;g.lineWidth=2.2;g.beginPath();g.arc(u.x,u.y,R,a0-.62,a0+.62);g.stroke();g.globalAlpha=.07+k*.06;g.lineWidth=7;g.stroke();
        g.globalAlpha=.25*k;g.lineWidth=.8;for(let i=-3;i<=3;i++){const a=a0+i*.18;g.beginPath();g.moveTo(u.x+Math.cos(a)*(R-3),u.y+Math.sin(a)*(R-3));g.lineTo(u.x+Math.cos(a)*(R+3),u.y+Math.sin(a)*(R+3));g.stroke();}g.restore();}});
    S.units.slice().sort((a,b)=>SIZE_ORDER[a.def.size]-SIZE_ORDER[b.def.size]).forEach(u=>{if(!vis(u.x,u.y,u.len))return;const ca=u.cl>.02?(u.team==='blue'?1-.6*u.cl:(detected('blue',u)?1-.5*u.cl:1-.93*u.cl))*(.9+Math.sin(S.t*23+u.seed)*.1):1;
      if(u.arrive>0){for(let k=4;k>=1;k--){const o=u.arrive*u.len*.55*k;drawShip(g,u.d,u.team,u.x-Math.sin(u.rot)*o,u.y+Math.cos(u.rot)*o,u.s,u.rot,u.angs,S.t,{alpha:.18*(1-k/5)*u.arrive,shadow:false,thrust:0,nav:false,orb:false});}}
      drawShip(g,u.d,u.team,u.x,u.y,u.s,u.rot,u.angs,S.t+u.seed,{thrust:u.th,bank:u.bank,hpPct:u.hp/Math.max(1,u.maxhp),ts:u.ts,flash:u.flash,alpha:ca,shadow:ca>.5,orb:u.orbSt==='att',shadowOff:u.def.cap?[12,20]:undefined});
      if(u.orbSt==='out'&&u.orbO)R2.drawOrb(g,u.orbO.x,u.orbO.y,4.2*u.s,S.t);
      if(u.stunT>0){g.save();g.globalCompositeOperation='lighter';for(let i=0;i<3;i++){const a1=rnd(0,6.28),a2=a1+rnd(.6,1.6);fx.arc(g,u.x+Math.cos(a1)*u.rad,u.y+Math.sin(a1)*u.len*.4,u.x+Math.cos(a2)*u.rad,u.y+Math.sin(a2)*u.len*.4,WC.ion);}g.restore();}
      if(u.rank){const cy=u.y+(u.team==='blue'?-1:1)*(u.len/2+5),w=4;g.strokeStyle='#ffc861';g.lineWidth=1.1;for(let r=0;r<u.rank;r++){const yy=cy+(u.team==='blue'?-r*2.6:r*2.6);g.beginPath();g.moveTo(u.x-w,yy+1.6);g.lineTo(u.x,yy-.6);g.lineTo(u.x+w,yy+1.6);g.stroke();}}
      hpBar(u,u.x,u.y+(u.team==='blue'?1:-1)*(u.len/2+6),Math.max(12,u.rad*2));});
    S.units.forEach(u=>{if(u.def.dome&&vis(u.x,u.y,120)){const r=u.def.dome*u.s;g.save();g.globalCompositeOperation='lighter';const gr=g.createRadialGradient(u.x,u.y,r*.7,u.x,u.y,r);gr.addColorStop(0,'rgba(127,227,255,0)');gr.addColorStop(1,'rgba(127,227,255,.07)');g.fillStyle=gr;g.beginPath();g.arc(u.x,u.y,r,0,7);g.fill();g.strokeStyle='rgba(127,227,255,.14)';g.lineWidth=1;g.stroke();g.restore();}});
    S.drones.forEach(d=>{if(!vis(d.x,d.y))return;const a=Math.atan2(d.vy,d.vx);g.save();g.translate(d.x,d.y);g.rotate(a+Math.PI/2);g.globalCompositeOperation='lighter';g.fillStyle=TEAMS[d.team].e;g.beginPath();g.arc(0,3.5,1.8,0,7);g.fill();g.globalCompositeOperation='source-over';g.fillStyle='#b9c3cf';g.beginPath();g.moveTo(0,-4.5);g.lineTo(3.2,3);g.lineTo(0,1.5);g.lineTo(-3.2,3);g.closePath();g.fill();g.fillStyle=TEAMS[d.team].t;g.fillRect(-.7,-1.5,1.4,2.6);g.restore();});
    fx.drawOver(g);
    if(S.place){const P=S.place,fp=footprint(P.id),ext=P.id==='outpost'?[P.x,P.y,CTRL.outpost]:null;drawField(g,'red',.05);drawField(g,'blue',.12,ext);
      const ok=!P.msg,col=ok?'109,255,158':'255,93,77';drawShip(g,ST[P.id],'blue',P.x,P.y,STS[P.id]||1,0,null,S.t,{alpha:.5,shadow:false,nav:false});
      g.strokeStyle=`rgba(${col},.9)`;g.lineWidth=1.4;g.setLineDash([5,4]);g.beginPath();g.arc(P.x,P.y,fp,0,7);g.stroke();g.setLineDash([]);g.fillStyle=`rgba(${col},.08)`;g.fill();
      if(P.ship){const sd=SH[P.ship];drawShip(g,sd,'blue',P.x,P.y-fp-12,.5,0,null,S.t,{alpha:.4,shadow:false,nav:false,thrust:0});}}
    g.restore();
    drawMinimap();hudUpdate();
  }
  function drawField(g,team,a,extra){const cs=fieldCircles(team,extra);if(!cs.length)return;const c=TEAMS[team].t;g.save();g.beginPath();cs.forEach(k=>{g.moveTo(k[0]+k[2],k[1]);g.arc(k[0],k[1],k[2],0,7);});g.fillStyle=c;g.globalAlpha=a*.35;g.fill('nonzero');
    g.globalAlpha=Math.min(1,a*4);g.fillStyle=c;cs.forEach((k,ci)=>{const n=Math.max(40,k[2]*.6|0);for(let i=0;i<n;i++){const an=i/n*6.283,x=k[0]+Math.cos(an)*k[2],y=k[1]+Math.sin(an)*k[2];if(cs.some((o,oi)=>oi!==ci&&Math.hypot(x-o[0],y-o[1])<o[2]-1))continue;g.fillRect(x-1,y-1,2,2);}});
    if(extra){g.globalAlpha=.6;g.strokeStyle='#6dff9e';g.setLineDash([4,5]);g.beginPath();g.arc(extra[0],extra[1],extra[2],0,7);g.stroke();g.setLineDash([]);}g.restore();}
  function hpBar(e,x,y,w){const dmg=e.hp<e.maxhp-1||e.sh<e.maxsh-1,age=S.t-(e.lastHit||-9);if(!dmg||age>4)return;g.globalAlpha=Math.min(1,(4-age)/1);g.fillStyle='rgba(0,0,0,.55)';g.fillRect(x-w/2-1,y-1,w+2,3);g.fillStyle='#c8d2de';g.fillRect(x-w/2,y,w*Math.max(0,e.hp/e.maxhp),1.1);if(e.maxsh){g.fillStyle=WC.shield;g.fillRect(x-w/2,y+1.1,w*Math.max(0,e.sh)/e.maxsh,.9);}g.globalAlpha=1;}
  function drawMinimap(){const w=mm.clientWidth,h=mm.clientHeight;if(!w)return;const sx=w/W,sy=h/H;mg.setTransform(DPR,0,0,DPR,0,0);mg.fillStyle='rgba(4,7,12,.85)';mg.fillRect(0,0,w,h);
    mg.fillStyle='rgba(255,179,71,.6)';FIELDS.forEach(f=>mg.fillRect(f.x*sx-1,f.y*sy-1,2,2));
    mg.fillStyle='rgba(240,180,76,.7)';mg.fillRect(0,S.front*sy-.5,w,1);
    ['blue','red'].forEach(t=>{mg.fillStyle=TEAMS[t].t;mg.fillRect(flag[t].x*sx-4,flag[t].y*sy-3,8,6);S.stations.forEach(s=>{if(s.team===t)mg.fillRect(s.x*sx-1,s.y*sy-1,2,2);});S.units.forEach(u=>{if(u.team===t){if(u.def.cap){mg.fillRect(u.x*sx-2.5,u.y*sy-3.5,5,7);}else mg.fillRect(u.x*sx-1,u.y*sy-1,2,2);}});});
    mg.strokeStyle='rgba(255,255,255,.75)';mg.lineWidth=1;mg.strokeRect(cam.x*sx+.5,cam.y*sy+.5,Math.min(w-1,vw()*sx-1),vh()*sy-1);}

  /* ---- HUD ---- */
  const fmt=n=>Math.floor(n).toLocaleString('en-US');
  function hudUpdate(){
    root.querySelectorAll('[data-warp]').forEach(el=>{const o=WARP.find(x=>x.id===el.dataset.warp),st=warpState('blue',o),txt=st||(S.credits<o.cost?'Not enough credits':'Ready');el.disabled=!!st||S.credits<o.cost;const ws=root.querySelector('[data-wstate="'+o.id+'"]');if(ws.textContent!==txt)ws.textContent=txt;});
    const wr=WARP.filter(o=>!warpState('blue',o)&&S.credits>=o.cost).length;hud('wbtn').querySelector('small').textContent=wr?wr:'';
    const fb=S.units.filter(u=>u.team==='blue'&&!u.def.cap&&!u.carrier).length;hud('fleet').textContent=fb+'/'+S.cap.blue;
    const reds=S.stations.filter(s=>s.team==='red'&&s.build>=1&&s.ship&&U[s.ship]),soon=reds.filter(s=>U[s.ship].cap?s.prog>.75:s.prog>.5).map(s=>SH[s.ship].name+(U[s.ship].cap?' (capital)':''));
    const note=S.intelNote&&S.t-S.intelNote.t<8?S.intelNote.txt:S.F.blue.out&&S.stance==='push'?'Outgunned: fleet holding for reinforcements':'Next enemy wave: '+(soon.length?[...new Set(soon)].join(', '):'assembling');if(hud('intel').textContent!==note)hud('intel').textContent=note;hud('intel').dataset.alert=S.intelNote&&S.t-S.intelNote.t<8?'1':'0';
    hud('credits').textContent=fmt(S.credits);hud('wave').textContent='Wave '+(S.wave+1);hud('timer').textContent='0:'+String(Math.ceil(S.waveT)).padStart(2,'0');
    hud('wavering').style.setProperty('--p',(1-S.waveT/WAVE).toFixed(3));hud('tier').textContent='T'+S.tier.blue;
    const mine=S.research.filter(r=>r.team==='blue'),r0=mine[0];hud('research').style.setProperty('--p',r0?(r0.t/r0.dur).toFixed(3):0);
    hud('tierlabel').textContent=r0?UPG[r0.id].name.split(' ')[0]+' '+Math.floor(r0.t/r0.dur*100)+'%':labs('blue')?'Lab idle':'No lab';
    hud('rbtn').querySelector('small').textContent=mine.length?mine.length+'/'+labs('blue'):'';
    root.querySelectorAll('.sheet.build [data-cost]').forEach(el=>{const id=el.dataset.build.split(':')[0],lim=LIMIT[id]&&S.stations.filter(s=>s.team==='blue'&&s.d.id===id).length>=LIMIT[id];el.disabled=lim||S.credits<+el.dataset.cost;});
    root.querySelectorAll('.sheet.build [data-lockmsg]').forEach(el=>{const id=el.dataset.lockmsg,n=S.stations.filter(s=>s.team==='blue'&&s.d.id===id).length;const txt=id==='outpost'?'Built by a Constructor · expands your field of control':LIMIT[id]?(n>=LIMIT[id]?'Limit reached ('+LIMIT[id]+')':'Max '+LIMIT[id]):'';el.hidden=!txt;if(el.textContent!==txt)el.textContent=txt;});
    hud('placebar').hidden=!S.place;hud('hudbottom').hidden=!!S.place;hud('openbuild').hidden=!!S.place;if(S.place){const m=S.place.msg||'Ready to build';if(hud('placemsg').textContent!==m)hud('placemsg').textContent=m;hud('placemsg').dataset.ok=S.place.msg?'0':'1';}
    root.querySelectorAll('[data-research]').forEach(el=>{const id=el.dataset.research,u=UPG[id],r=S.research.find(x=>x.team==='blue'&&x.id===id),done=S.ups.blue.has(id),st=root.querySelector('[data-rstate="'+id+'"]');
      el.disabled=done||!!r||!canResearch('blue',id)||S.credits<u.cost;
      const txt=done?'Installed':r?'Researching '+Math.floor(r.t/r.dur*100)+'%':u.tier&&S.tier.blue<u.tier?'Needs Tier 3':!labs('blue')?'Build a Research Lab':S.research.filter(x=>x.team==='blue').length>=labs('blue')?'All labs busy':'';
      if(st.textContent!==txt)st.textContent=txt;el.closest('.srow').dataset.state=done?'done':r?'active':'';});
  }
  /* ---- input: drag to pan, pinch / ctrl+wheel / buttons to zoom, tap to build or research ---- */
  let drag=null;const ptrs=new Map();let pinch=null;
  function zoomAt(f,sx,sy){const Z=S.k*cam.z,wx=cam.x+sx/Z,wy=cam.y+sy/Z;cam.z=clamp(cam.z*f,ZMIN,ZMAX);const Z2=S.k*cam.z;cam.x=wx-sx/Z2;cam.y=wy-sy/Z2;cam.goal=null;clampCam();}
  const css=()=>{const r=cv.getBoundingClientRect();return r.width/cv.clientWidth||1;};const rel=e=>{const r=cv.getBoundingClientRect(),q=r.width/cv.clientWidth||1;return [(e.clientX-r.left)/q,(e.clientY-r.top)/q];};
  cv.addEventListener('pointerdown',e=>{ptrs.set(e.pointerId,rel(e));try{cv.setPointerCapture(e.pointerId);}catch(_){}cam.goal=null;cam.vx=cam.vy=0;
    if(ptrs.size===2){const [a,b]=[...ptrs.values()];pinch={d:Math.hypot(a[0]-b[0],a[1]-b[1]),c:[(a[0]+b[0])/2,(a[1]+b[1])/2]};drag=null;return;}
    {const p=rel(e),Z=S.k*cam.z,wx=cam.x+p[0]/Z,wy=cam.y+p[1]/Z;if(S.place&&Math.hypot(wx-S.place.x,wy-S.place.y)<footprint(S.place.id)+12){drag={ghost:1,ox:S.place.x-wx,oy:S.place.y-wy,moved:false};return;}}
    drag={x:e.clientX,y:e.clientY,cx:cam.x,cy:cam.y,moved:false,lx:e.clientX,ly:e.clientY,lt:performance.now()};});
  cv.addEventListener('pointermove',e=>{if(!ptrs.has(e.pointerId))return;ptrs.set(e.pointerId,rel(e));
    if(pinch&&ptrs.size===2){const [a,b]=[...ptrs.values()],d=Math.hypot(a[0]-b[0],a[1]-b[1]),c=[(a[0]+b[0])/2,(a[1]+b[1])/2];zoomAt(d/pinch.d,c[0],c[1]);const Z=S.k*cam.z;cam.x-=(c[0]-pinch.c[0])/Z;cam.y-=(c[1]-pinch.c[1])/Z;clampCam();pinch={d,c};return;}
    if(drag&&drag.ghost){const p=rel(e),Z=S.k*cam.z;drag.moved=true;S.place.x=clamp(cam.x+p[0]/Z+drag.ox,0,W);S.place.y=clamp(cam.y+p[1]/Z+drag.oy,0,H);S.place.msg=canPlace('blue',S.place.id,S.place.x,S.place.y);return;}
    if(!drag)return;const Z=S.k*cam.z*css(),dx=(e.clientX-drag.x)/Z,dy=(e.clientY-drag.y)/Z;if(Math.abs(dx)+Math.abs(dy)>5/cam.z)drag.moved=true;cam.x=drag.cx-dx;cam.y=drag.cy-dy;clampCam();
    const now=performance.now(),dtm=Math.max(8,now-drag.lt);cam.vx=-(e.clientX-drag.lx)/Z/dtm*1000;cam.vy=-(e.clientY-drag.ly)/Z/dtm*1000;drag.lx=e.clientX;drag.ly=e.clientY;drag.lt=now;});
  const end=e=>{ptrs.delete(e.pointerId);if(ptrs.size<2)pinch=null;if(!drag)return;const was=drag;drag=null;if(was.ghost)return;if(performance.now()-was.lt>80){cam.vx=cam.vy=0;}
    if(!was.moved){cam.vx=cam.vy=0;const p=rel(e),Z=S.k*cam.z;tap(cam.x+p[0]/Z,cam.y+p[1]/Z);}};
  cv.addEventListener('pointerup',end);cv.addEventListener('pointercancel',e=>{ptrs.delete(e.pointerId);pinch=null;drag=null;});
  cv.addEventListener('wheel',e=>{e.preventDefault();const p=rel(e);if(e.ctrlKey||e.metaKey||e.altKey)zoomAt(Math.exp(-e.deltaY*.004),p[0],p[1]);else{const Z=S.k*cam.z;cam.goal=null;cam.y+=e.deltaY/Z*.8;cam.x+=e.deltaX/Z*.8;clampCam();}},{passive:false});
  hud('zin').addEventListener('click',()=>zoomAt(1.35,VW*S.k/2,VH*S.k/2));hud('zout').addEventListener('click',()=>zoomAt(1/1.35,VW*S.k/2,VH*S.k/2));
  const mmJump=e=>{const r=mm.getBoundingClientRect();cam.goal=null;cam.vx=cam.vy=0;cam.x=(e.clientX-r.left)/r.width*W-vw()/2;cam.y=(e.clientY-r.top)/r.height*H-vh()/2;clampCam();};
  let mmDown=false;mm.addEventListener('pointerdown',e=>{mmDown=true;try{mm.setPointerCapture(e.pointerId);}catch(_){}mmJump(e);});mm.addEventListener('pointermove',e=>{if(mmDown)mmJump(e);});mm.addEventListener('pointerup',()=>{mmDown=false;});
  const sheetB=root.querySelector('.sheet.build'),sheetR=root.querySelector('.sheet.research');let pendingSlot=null;
  const open=sh=>{sheetB.hidden=sh!==sheetB;sheetR.hidden=sh!==sheetR;root.querySelector('.sheet.warp').hidden=true;root.querySelector('.sheet.retool').hidden=true;if(S.soundOn)SFX.tap();};
  function tap(x,y){if(S.place){S.place.x=x;S.place.y=y;S.place.msg=canPlace('blue',S.place.id,x,y);return;}
    const lab=S.stations.find(s=>s.team==='blue'&&s.d.id==='lab'&&Math.hypot(s.x-x,s.y-y)<34);if(lab){open(sheetR);return;}
    const dock=S.stations.find(s=>s.team==='blue'&&(s.d.id==='lightdock'||s.d.id==='heavydock'||s.d.id==='capyard')&&s.build>=1&&Math.hypot(s.x-x,s.y-y)<(s.d.id==='capyard'?60:34));if(dock)openRetool(dock);}
  const sheetT=root.querySelector('.sheet.retool');let retoolDock=null;
  function openRetool(d){retoolDock=d;sheetB.hidden=true;sheetR.hidden=true;sheetT.hidden=false;sheetT.querySelector('[data-h="rtitle"]').textContent='Retool '+d.d.name;
    sheetT.querySelector('[data-h="rbtns"]').innerHTML=d.d.builds.map(id=>`<button class="sbtn" data-retool="${id}" ${id===d.ship?'disabled':''}>${SH[id].name}<small>${id===d.ship?'current':'60'}</small></button>`).join('');if(S.soundOn)SFX.tap();}
  sheetT.addEventListener('click',e=>{const b=e.target.closest('[data-retool]');if(!b||b.disabled||!retoolDock)return;if(S.credits<60)return;S.credits-=60;retoolDock.ship=b.dataset.retool;retoolDock.prog=0;fx.refit(retoolDock.x,retoolDock.y,26,'blue');sheetT.hidden=true;});
  const sheetW=root.querySelector('.sheet.warp');
  root.querySelectorAll('[data-h="closesheet"]').forEach(b=>b.addEventListener('click',()=>{sheetB.hidden=true;sheetR.hidden=true;sheetW.hidden=true;root.querySelector('.sheet.retool').hidden=true;}));
  hud('wbtn').addEventListener('click',()=>{sheetB.hidden=true;sheetR.hidden=true;root.querySelector('.sheet.retool').hidden=true;sheetW.hidden=false;if(S.soundOn)SFX.tap();});
  sheetW.addEventListener('click',e=>{const b=e.target.closest('[data-warp]');if(!b||b.disabled)return;const o=WARP.find(x=>x.id===b.dataset.warp);S.credits-=o.cost;const p=warpIn('blue',o.id);sheetW.hidden=true;cam.goal={x:clamp(p[0]-vw()/2,0,Math.max(0,W-vw())),y:clamp(p[1]-vh()/2,0,H-vh())};});
  hud('restart').addEventListener('click',()=>location.reload());
  function toast(m){const t=hud('toast');t.textContent=m;t.hidden=false;t.classList.remove('show');void t.offsetWidth;t.classList.add('show');clearTimeout(S.toastT);S.toastT=setTimeout(()=>{t.hidden=true;},1900);}
  sheetB.addEventListener('click',e=>{const b=e.target.closest('[data-build]');if(!b||b.disabled)return;const [id,ship]=b.dataset.build.split(':');sheetB.hidden=true;
    const Z=S.k*cam.z,c=[cam.x+vw()/2,cam.y+vh()/2],f=flag.blue,start=inField('blue',c[0],c[1],40)?c:[f.x,f.y-150];let best=start;outer:for(let r=0;r<=420;r+=18){for(let k=0;k<Math.max(1,r/6);k++){const a=k/Math.max(1,r/6)*6.283-1.57,x=start[0]+Math.cos(a)*r,y=start[1]+Math.sin(a)*r;if(!canPlace('blue',id,x,y)){best=[x,y];break outer;}}}
    S.place={id,ship:ship||null,cost:+b.dataset.cost,x:best[0],y:best[1]};S.place.msg=canPlace('blue',id,best[0],best[1]);cam.goal={x:clamp(best[0]-vw()/2,0,Math.max(0,W-vw())),y:clamp(best[1]-vh()/2,0,H-vh())};if(S.soundOn)SFX.tap();});
  hud('pcancel').addEventListener('click',()=>{S.place=null;});
  hud('pok').addEventListener('click',()=>{const P=S.place;if(!P)return;P.msg=canPlace('blue',P.id,P.x,P.y);if(P.msg){toast("Can't build here: "+P.msg.replace(/^No space: /,''));if(S.soundOn)SFX.zap();return;}if(S.credits<P.cost){toast('Not enough credits');return;}
    S.credits-=P.cost;if(P.id==='outpost')sendBuilder('blue',P.x,P.y);else addStation('blue','b'+S.nextId++,P.id,P.ship,0,[P.x,P.y]);S.place=null;if(S.soundOn)SFX.build();});
  sheetR.addEventListener('click',e=>{const b=e.target.closest('[data-research]');if(!b||b.disabled)return;S.credits-=UPG[b.dataset.research].cost;startResearch('blue',b.dataset.research);if(S.soundOn)SFX.build();});
  hud('openbuild').addEventListener('click',()=>open(sheetB));
  hud('rbtn').addEventListener('click',()=>open(sheetR));
  hud('front').addEventListener('click',()=>{const gap=S.F.red.ay-S.F.blue.ay,met=Math.abs(gap)<480,ty=met?S.front:S.F.blue.ay-120;cam.goal={x:clamp(CX-vw()/2,0,Math.max(0,W-vw())),y:clamp(ty-vh()/2,0,H-vh())};cam.vx=cam.vy=0;});
  root.querySelectorAll('[data-stance]').forEach(b=>b.addEventListener('click',()=>{S.stance=b.dataset.stance;root.querySelectorAll('[data-stance]').forEach(x=>x.setAttribute('aria-pressed',x===b));if(S.soundOn)SFX.tap();}));
  hud('sound').addEventListener('click',()=>{S.soundOn=!S.soundOn;if(S.soundOn)audio();else if(window.SFX&&SFX._pr)SFX.presence(0);hud('sound').setAttribute('aria-pressed',S.soundOn);hud('sound').textContent=S.soundOn?'Sound on':'Sound off';});
  return {update,render,S,cam};
}
window.createGame=createGame;window.GAMEDATA={U,COST,WARP};
})();
