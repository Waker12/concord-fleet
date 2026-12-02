/* Sprite renderer. Hulls are baked once per team/scale into an offscreen canvas with lighting,
   panel seams, greebles and rim light (Godot: a baked PNG on a Sprite2D). Turrets, engine flames
   and nav lights stay live (Godot: child nodes / particles). */
"use strict";
// Mobile GPUs have tight per-tab canvas/GPU budgets. Keep backing stores modest.
const IS_MOBILE=/Android|iPhone|iPad|iPod/i.test(navigator.userAgent)||((navigator.maxTouchPoints||0)>1&&Math.min(screen.width,screen.height)<900);
const DPR=Math.min(window.devicePixelRatio||1,IS_MOBILE?1.25:1.5);
const TEAMS={blue:{t:'#4fb3ff',l:'#b5e2ff',d:'#17558c',e:'#7cc8ff',o:'red'},red:{t:'#ff5d4d',l:'#ffbcb2',d:'#8a1f17',e:'#ffa06a',o:'blue'}};
const SHADE={H:['#e6e4dc','#8f9eb2','#2b3749'],D:['#657080','#374252','#151b26'],P:['#c2c9d2','#6f7e92','#273244'],V:['#0e1520','#080d14','#04070c']};
const GLOWC={ion:'#6f9cff',mine:'#ff7050',hammer:'#ffb04a',wave:'#c4d4ff',plasma:'#b38cff',warp:'#8fb8ff',glass:'#7fc4ef',mtip:'#ff9a3c',W:'#e6f5ff',crystal:'#ff5ad1',heal:'#6dff9e',rail:'#ffb070',spinal:'#ffe08a',ore:'#ffb347',shield:'#7fe3ff',lanceC:'#8ff0ff'};
const WC={hammer:'#ffb04a',wave:'#c4d4ff',plasma:'#b38cff',ion:'#5c8cff',warp:'#8fb8ff',laser:'#6ee7ff',pulse:'#6ee7ff',kinetic:'#ff7a2e',rail:'#ff7a2e',flak:'#b9c0ca',pd:'#ffc861',missile:'#ff9a3c',beam:'#ff5ad1',heal:'#6dff9e',ore:'#ffb347',spinal:'#ffe08a',lance:'#8ff0ff',shield:'#7fe3ff'};
const LIGHT=(()=>{const x=-.42,y=-.9,l=Math.hypot(x,y);return [x/l,y/l];})();
const TL={quad:{len:2.9,rate:.9},pod:{len:1.2,rate:1.6},ion:{len:2.2,rate:1.2},artillery:{len:3.3,rate:.6},cannon:{len:2.9,rate:1.7},battery:{len:3,rate:1.1},lance:{len:2.8,rate:1.8},prism:{len:2,rate:2.2},dish:{len:1,rate:1},rail:{len:2.3,rate:2.4},laser:{len:2,rate:4.5},flak:{len:1.5,rate:3.2},pd:{len:1.9,rate:10},heal:{len:.2,rate:3}};
// Bound cached offscreen canvases by estimated RGBA backing-store bytes.
const CACHE=new Map();
const CACHE_BUDGET=IS_MOBILE?24*1024*1024:64*1024*1024;
let cacheBytes=0;
function canvasBytes(v){
  if(!v||typeof v!=='object')return 0;
  let n=0;
  for(const k of ['cv','sh','wh']){const c=v[k];if(c&&typeof c.width==='number'&&typeof c.height==='number')n+=c.width*c.height*4;}
  return n;
}
function cacheSet(k,v){
  if(CACHE.has(k)){const old=CACHE.get(k);cacheBytes-=old._cacheBytes||0;CACHE.delete(k);}
  const bytes=canvasBytes(v);
  if(bytes>CACHE_BUDGET)return v;
  while(cacheBytes+bytes>CACHE_BUDGET&&CACHE.size){
    const first=CACHE.keys().next().value,old=CACHE.get(first);
    CACHE.delete(first);cacheBytes-=old._cacheBytes||0;
    for(const key of ['cv','sh','wh'])if(old[key]){old[key].width=1;old[key].height=1;}
  }
  v._cacheBytes=bytes;CACHE.set(k,v);cacheBytes+=bytes;return v;
}
function cacheGet(k){const v=CACHE.get(k);if(!v)return null;CACHE.delete(k);CACHE.set(k,v);return v;}
const mkCanvas=(w,h)=>{const c=document.createElement('canvas');c.width=Math.max(1,w);c.height=Math.max(1,h);return c;};
function seeded(seed){let s=seed>>>0||1;return()=>{s^=s<<13;s^=s>>>17;s^=s<<5;return ((s>>>0)%100000)/100000;};}
function hash(str){let h=2166136261;for(let i=0;i<str.length;i++){h^=str.charCodeAt(i);h=Math.imul(h,16777619);}return h>>>0;}
const rnd=(a,b)=>a+Math.random()*(b-a);
const GRAIN_CV=(()=>{
  const c=mkCanvas(64,64),g=c.getContext('2d'),img=g.createImageData(64,64),rng=seeded(88);
  for(let y=0;y<64;y++)for(let x=0;x<64;x++){
    const i=(y*64+x)*4,prev=y>0?img.data[((y-1)*64+x)*4]:128;
    const v=Math.max(60,Math.min(196,Math.round(prev*.42+(128+(rng()-.5)*105)*.58)));
    img.data[i]=img.data[i+1]=img.data[i+2]=v;img.data[i+3]=255;
  }
  g.putImageData(img,0,0);return c;
})();

function bounds(d){
  if(d._b)return d._b;
  let hw=0,top=0,bot=0;const add=(x,y)=>{hw=Math.max(hw,Math.abs(x));top=Math.min(top,y);bot=Math.max(bot,y);};
  d.parts.forEach(p=>{if(p.p)p.p.forEach(q=>add(q[0],q[1]));if(p.circ){add(Math.abs(p.circ[0])+p.circ[2],p.circ[1]-p.circ[2]);add(Math.abs(p.circ[0])+p.circ[2],p.circ[1]+p.circ[2]);}if(p.ring){add(Math.abs(p.ring[0])+p.ring[2],p.ring[1]-p.ring[2]);add(Math.abs(p.ring[0])+p.ring[2],p.ring[1]+p.ring[2]);}});
  (d.engines||[]).forEach(e=>add(Math.abs(e[0])+e[2]*1.2,e[1]+1));
  (d.turrets||[]).forEach(t=>add(Math.abs(t.x)+t.r*2.4,t.y-t.r*2.4));
  if(d.inst){const ox=Math.max(...d.inst.map(i=>Math.abs(i[0]))),oy=Math.max(...d.inst.map(i=>i[1]));hw+=ox;bot+=oy;}
  return d._b={hw,top,bot};
}
function partPath(g,p){
  g.beginPath();
  if(p.p){p.p.forEach((q,i)=>i?g.lineTo(q[0],q[1]):g.moveTo(q[0],q[1]));g.closePath();}
  else if(p.circ){g.arc(p.circ[0],p.circ[1],p.circ[2],0,Math.PI*2);}
  else if(p.ring){const[cx,cy,r1,r2,a0,a1]=p.ring;if(a0===undefined){g.arc(cx,cy,r1,0,Math.PI*2);if(r2>0){g.moveTo(cx+r2,cy);g.arc(cx,cy,r2,0,Math.PI*2,true);}}else{g.arc(cx,cy,r1,a0,a1);g.arc(cx,cy,r2,a1,a0,true);g.closePath();}}
}
function partBox(p){
  if(p.p){let x0=1e9,y0=1e9,x1=-1e9,y1=-1e9;p.p.forEach(q=>{x0=Math.min(x0,q[0]);y0=Math.min(y0,q[1]);x1=Math.max(x1,q[0]);y1=Math.max(y1,q[1]);});return [x0,y0,x1,y1];}
  const c=p.circ||p.ring,r=c[2];return [c[0]-r,c[1]-r,c[0]+r,c[1]+r];
}
function shadeOf(c,team){if(c==='T'){const t=TEAMS[team];return [t.l,t.t,t.d];}return SHADE[c];}
function litGrad(g,box,cols){
  const cx=(box[0]+box[2])/2,cy=(box[1]+box[3])/2,e=Math.max(box[2]-box[0],box[3]-box[1])/2+.5;
  const gr=g.createLinearGradient(cx+LIGHT[0]*e,cy+LIGHT[1]*e,cx-LIGHT[0]*e,cy-LIGHT[1]*e);
  gr.addColorStop(0,cols[0]);gr.addColorStop(.45,cols[1]);gr.addColorStop(1,cols[2]);return gr;
}
function navLights(d){
  if(d._nav!==undefined)return d._nav;
  let best=null;d.parts.forEach(p=>{if(!p.p||(p.c!=='H'&&p.c!=='T'))return;p.p.forEach(q=>{if(!best||q[0]>best[0])best=q;});});
  d._nav=best?[[-best[0]+.8,best[1],'#ff4b4b'],[best[0]-.8,best[1],'#45ff8a']]:[];return d._nav;
}

/* Bake a hull (no turrets, no flames). sb = device px per unit. */
function bake(d,team,sb){
  const key=d.id+'|'+team+'|'+Math.round(sb*16);
  const hit=cacheGet(key);if(hit)return hit;
  const b=bounds(d),pad=4,w=Math.ceil((b.hw*2+pad*2)*sb),h=Math.ceil((b.bot-b.top+pad*2)*sb);
  const cv=mkCanvas(w,h),g=cv.getContext('2d'),sh=mkCanvas(w,h),gs=sh.getContext('2d');
  const tf=c=>{c.setTransform(sb,0,0,sb,w/2,(-b.top+pad)*sb);};
  tf(g);tf(gs);
  const rng=seeded(hash(d.id)),ow=Math.max(.35,1.5*DPR/sb),L=b.bot-b.top;
  g.lineJoin='round';gs.fillStyle='#000';
  // engine nozzles and flush, recessed sockets for major weapons only
  const nozzles=(d.engines||[]).map(e=>({c:'D',p:[[e[0]-e[2]*1.15,e[1]-2.4],[e[0]+e[2]*1.15,e[1]-2.4],[e[0]+e[2]*.95,e[1]+.8],[e[0]-e[2]*.95,e[1]+.8]]}));
  const sockets=(d.turrets||[]).filter(t=>!['pd','flak','dish','heal'].includes(t.type))
    .map(t=>({c:'D',circ:[t.x,t.y,t.r*1.06],socket:true}));
  const solid=[...d.parts,...sockets].filter(p=>!GLOWC[p.c]);
  // pass 1: dark silhouette border + shadow mask
  g.fillStyle=g.strokeStyle='#05070a';g.lineWidth=ow*2;
  [...nozzles,...solid].forEach(p=>{partPath(g,p);g.fill('evenodd');g.stroke();partPath(gs,p);gs.fill('evenodd');});
  // pass 2: lit fills + details
  [...nozzles,...d.parts,...sockets].forEach((p,idx)=>{
    if(GLOWC[p.c]){partPath(g,p);g.fillStyle=GLOWC[p.c];g.fill('evenodd');
      if(p.circ){const bx=partBox(p),cx=(bx[0]+bx[2])/2,cy=(bx[1]+bx[3])/2,r=Math.max(bx[2]-bx[0],bx[3]-bx[1])*1.6+1;g.globalCompositeOperation='lighter';const gr=g.createRadialGradient(cx,cy,0,cx,cy,r);gr.addColorStop(0,GLOWC[p.c]+'99');gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.fillRect(cx-r,cy-r,r*2,r*2);g.globalCompositeOperation='source-over';}
      return;}
    const box=partBox(p),area=(box[2]-box[0])*(box[3]-box[1]);
    if(p.socket){
      partPath(g,p);g.fillStyle='#252f3c';g.fill('evenodd');
      g.strokeStyle='rgba(10,15,24,.72)';g.lineWidth=Math.max(.14,.7/sb);g.stroke();
      g.strokeStyle='rgba(220,230,242,.12)';g.lineWidth=Math.max(.1,.28/sb);g.stroke();
      return;
    }
    if(idx>nozzles.length&&p.c!=='V'){
      const station=!(d.engines&&d.engines.length),dist=station?(p.c==='D'?1.3:2.1):(p.c==='D'?.9:1.6);
      g.save();g.globalCompositeOperation='source-atop';
      g.translate(-LIGHT[0]*dist,-LIGHT[1]*dist);partPath(g,p);g.fillStyle='rgba(4,7,12,.40)';g.fill();
      g.translate(LIGHT[0]*dist*.5,LIGHT[1]*dist*.5);partPath(g,p);g.fillStyle='rgba(4,7,12,.24)';g.fill();
      g.restore();
    }
    partPath(g,p);g.fillStyle=litGrad(g,box,shadeOf(p.c,team));g.fill('evenodd');
    g.save();partPath(g,p);g.clip('evenodd');
    if((p.c==='H'||p.c==='P')&&area>40){
      // structured surface detail, mirrored on symmetric parts so it reads as designed, not noise
      const symm=Math.abs(box[0]+box[2])<.6,oy=(-b.top+pad)*sb;
      const inside=(x,y)=>{partPath(g,p);return g.isPointInPath(w/2+x*sb,oy+y*sb,'evenodd');};
      const DEC=[
        (x,y)=>{for(let i=0;i<3;i++){g.fillStyle='rgba(0,0,0,.42)';g.fillRect(x-1.2,y+i*.85,2.4,.38);g.fillStyle='rgba(255,255,255,.12)';g.fillRect(x-1.2,y+i*.85+.38,2.4,.22);}},
        (x,y)=>{g.fillStyle='rgba(0,0,0,.26)';g.beginPath();g.arc(x,y,.95,0,7);g.fill();g.strokeStyle='rgba(255,255,255,.2)';g.lineWidth=.25;g.beginPath();g.arc(x+.15,y+.15,.95,Math.PI*1.1,Math.PI*1.9);g.stroke();g.fillStyle='rgba(255,255,255,.18)';g.fillRect(x-.2,y-.2,.4,.4);},
        (x,y)=>{const pw=2.4+rng()*2.2,ph=2+rng()*2.6;g.fillStyle='rgba(255,255,255,.05)';g.fillRect(x-pw/2,y-ph/2,pw,ph);g.strokeStyle='rgba(0,0,0,.34)';g.lineWidth=.3;g.strokeRect(x-pw/2,y-ph/2,pw,ph);g.fillStyle='rgba(255,255,255,.14)';g.fillRect(x-pw/2,y-ph/2,pw,.22);},
        (x,y)=>{for(let i=0;i<4;i++){g.fillStyle='rgba(0,0,0,.4)';g.beginPath();g.arc(x-1.35+i*.9,y,.2,0,7);g.fill();}},
        (x,y)=>{g.save();g.beginPath();g.rect(x-1.4,y-.45,2.8,.9);g.clip();g.fillStyle='rgba(30,30,30,.5)';g.fillRect(x-1.4,y-.45,2.8,.9);g.fillStyle='rgba(235,170,60,.7)';for(let i=-2;i<3;i++){g.beginPath();g.moveTo(x+i*.9-.3,y+.45);g.lineTo(x+i*.9+.15,y-.45);g.lineTo(x+i*.9+.55,y-.45);g.lineTo(x+i*.9+.1,y+.45);g.fill();}g.restore();},
      ];
      const n=Math.min(18,area/(p.c==='H'?60:85)|0);
      for(let i=0,tries=0;i<n&&tries<n*6;tries++){
        let x=box[0]+rng()*(box[2]-box[0]),y=box[1]+rng()*(box[3]-box[1]);if(symm)x=Math.abs(x)+.8;
        if(!inside(x,y)||(symm&&!inside(-x,y)))continue;
        const r=rng(),f=DEC[r<.3?0:r<.5?1:r<.8?2:r<.94?3:4];
        g.save();partPath(g,p);g.clip('evenodd');f(x,y);if(symm)f(-x,y);g.restore();i++;}
      for(let i=0;i<Math.min(10,area/110|0);i++){const x=box[0]+rng()*(box[2]-box[0]),y=box[1]+rng()*(box[3]-box[1]);g.fillStyle=rng()<.55?'rgba(0,0,0,.14)':'rgba(255,255,255,.09)';g.fillRect(x,y,.6+rng()*1.6,.6+rng()*1.6);}
      if(box[3]-box[1]>14){let y=box[1]+4+rng()*4;while(y<box[3]){g.fillStyle='rgba(0,0,0,.24)';g.fillRect(box[0],y,box[2]-box[0],.45);g.fillStyle='rgba(255,255,255,.08)';g.fillRect(box[0],y+.45,box[2]-box[0],.35);y+=5+rng()*5;}}
      if(Math.abs(box[0]+box[2])<.5&&box[3]-box[1]>12){g.fillStyle='rgba(0,0,0,.16)';g.fillRect(-.22,box[1],.44,box[3]-box[1]);}
      if(L>60&&p.c==='H'&&idx<nozzles.length+3){const k=L/3|0;for(let i=0;i<k;i++){const x=box[0]+rng()*(box[2]-box[0]),y=box[1]+rng()*(box[3]-box[1]);g.fillStyle=rng()<.7?'rgba(255,236,190,.75)':'rgba(170,220,255,.7)';g.fillRect(x,y,.7,.7);}}
    }
    if(p.c==='V'){
      const bw=box[2]-box[0],bh=box[3]-box[1],step=bh>4?1.35:.95;
      for(let y=box[1]+.6;y<box[3]-.3;y+=step){
        g.fillStyle='#253142';g.fillRect(box[0]+.3,y,bw-.6,step*.45);
        g.fillStyle='rgba(135,160,192,.32)';g.fillRect(box[0]+.3,y,bw-.6,.22);
      }
      g.fillStyle='rgba(2,4,8,.68)';g.fillRect(box[0],box[1],bw,.7);g.fillRect(box[0],box[1],.7,bh);
    }
    if(p.truss){
      g.strokeStyle='rgba(12,17,24,.82)';g.lineWidth=.65;
      for(let x=box[0];x<box[2];x+=3.5){
        g.beginPath();g.moveTo(x,box[1]);g.lineTo(x+3.5,box[3]);g.moveTo(x+3.5,box[1]);g.lineTo(x,box[3]);g.stroke();
      }
    }
    if(p.c==='H'&&Math.abs(box[0]+box[2])<.6&&box[2]-box[0]>6){
      g.fillStyle='rgba(255,252,240,.08)';g.fillRect(box[0],box[1],Math.abs(box[0]),box[3]-box[1]);
      g.fillStyle='rgba(8,14,24,.24)';g.fillRect(0,box[1],box[2],box[3]-box[1]);
    }
    if((p.c==='H'||p.c==='P')&&area>34){
      // Naval panel seams, bow-to-stern weather marks and bolted P-plate corners.
      g.strokeStyle='rgba(10,15,24,.32)';g.lineWidth=.34;
      for(let x=box[0]+2.5;x<box[2]-1;x+=5.5){
        g.beginPath();g.moveTo(x,box[1]+1);g.lineTo(x,box[3]-1);g.stroke();
      }
      g.strokeStyle='rgba(210,224,240,.12)';g.lineWidth=.28;
      for(let y=box[1]+3;y<box[3]-1;y+=7){
        g.beginPath();g.moveTo(box[0]+1,y);g.lineTo(box[2]-1,y);g.stroke();
      }
      if(box[3]-box[1]>12){
        g.strokeStyle='rgba(18,24,33,.20)';g.lineWidth=.4;
        for(let i=0;i<Math.min(4,Math.floor((box[3]-box[1])/12));i++){
          const x=box[0]+(i+1)*(box[2]-box[0])/(Math.min(4,Math.floor((box[3]-box[1])/12))+1);
          g.beginPath();g.moveTo(x,box[1]+2);g.lineTo(x+.5,box[3]-2);g.stroke();
        }
      }
      if(p.c==='P'&&area>18){
        g.fillStyle='rgba(8,13,21,.82)';
        [[box[0]+.8,box[1]+.8],[box[2]-.8,box[1]+.8],[box[0]+.8,box[3]-.8],[box[2]-.8,box[3]-.8]].forEach(q=>{
          g.beginPath();g.arc(q[0],q[1],.38,0,7);g.fill();
          g.fillStyle='rgba(225,235,246,.38)';g.fillRect(q[0]-.15,q[1]-.15,.3,.3);g.fillStyle='rgba(8,13,21,.82)';
        });
      }
    }
    // ambient occlusion on inner edge, rim light on lit edge
    g.lineWidth=2.2;g.strokeStyle='rgba(0,0,0,.32)';partPath(g,p);g.stroke();
    g.translate(.55,.55);g.lineWidth=1.1;g.strokeStyle=p.c==='V'?'rgba(120,150,190,.12)':'rgba(255,255,255,.26)';partPath(g,p);g.stroke();g.translate(-.55,-.55);
    g.restore();
  });
  // Subtle brushed-steel micro-grain, clipped to pixels already occupied by the hull.
  g.save();g.globalCompositeOperation='source-atop';g.globalAlpha=.085;g.fillStyle=g.createPattern(GRAIN_CV,'repeat');
  g.fillRect(-b.hw-pad,b.top-pad,b.hw*2+pad*2,b.bot-b.top+pad*2);g.restore();
  // Exhaust soot carried back from each nozzle onto the stern plating.
  (d.engines||[]).forEach(e=>{
    const w0=e[2],gr=g.createLinearGradient(e[0],e[1]-w0*4,e[0],e[1]);
    gr.addColorStop(0,'rgba(6,8,12,0)');gr.addColorStop(1,'rgba(6,8,12,.48)');
    g.fillStyle=gr;g.fillRect(e[0]-w0*.65,e[1]-w0*4,w0*1.3,w0*4);
    g.fillStyle='#0b0f15';g.fillRect(e[0]-w0*.7,e[1]-.6,w0*1.4,1.2);
  });
  const wh=mkCanvas(w,h),gw=wh.getContext('2d');gw.drawImage(sh,0,0);gw.globalCompositeOperation='source-in';gw.fillStyle='#fff';gw.fillRect(0,0,w,h);
  const out={cv,sh,wh,w,h,pad,b,sb};cacheSet(key,out);return out;
}

/* Turrets. st = live state {c: charge 0..1, r: recoil 0..1, b: last barrel}. */
function drawTurretLegacy(g,t,a,team,s,st){
  const r=t.r,c=st?st.c||0:0,rc=st?st.r||0:0,px=r*s,tiny=px<3.6;g.save();g.translate(t.x,t.y);g.lineWidth=Math.min(r*.09,.5/s);g.strokeStyle='rgba(8,11,16,.55)';
  const base=g.createRadialGradient(-r*.35,-r*.4,r*.1,0,0,r);base.addColorStop(0,'#8a95a5');base.addColorStop(1,'#353e4b');
  const glowCol=t.type==='ion'||t.wt==='ion'?'#6f9cff':t.wt==='laser'||t.type==='laser'?WC.laser:t.type==='prism'?WC.beam:t.type==='lance'||t.type==='rail'||t.type==='cannon'?'#ffb27a':'#ffb070';
  const glow=(x,y,rad,k)=>{if(k<=.01)return;g.globalCompositeOperation='lighter';const gr=g.createRadialGradient(x,y,0,x,y,rad);gr.addColorStop(0,'rgba(255,255,255,'+Math.min(1,k)+')');gr.addColorStop(.35,glowCol);gr.addColorStop(1,'rgba(0,0,0,0)');g.globalAlpha=Math.min(1,k);g.fillStyle=gr;g.beginPath();g.arc(x,y,rad,0,7);g.fill();g.globalAlpha=1;g.globalCompositeOperation='source-over';};
  const metal=(y0,y1)=>{const gr=g.createLinearGradient(0,y0,0,y1);gr.addColorStop(0,'#c9d2dc');gr.addColorStop(.5,'#8b97a6');gr.addColorStop(1,'#4c5767');return gr;};
  const bar=(oy,len,w,x0=0)=>{g.fillStyle=metal(oy-w/2,oy+w/2);g.fillRect(x0,oy-w/2,len,w);g.strokeRect(x0,oy-w/2,len,w);g.fillStyle='#0d1117';g.fillRect(x0+len-w*.55,oy-w*.28,w*.55,w*.56);};
  if(t.type==='heal'){g.fillStyle=base;g.beginPath();g.arc(0,0,r,0,7);g.fill();g.stroke();g.fillStyle=WC.heal;g.beginPath();g.arc(0,0,r*.55,0,7);g.fill();g.globalCompositeOperation='lighter';g.fillStyle='rgba(109,255,158,.35)';g.beginPath();g.arc(0,0,r*1.2,0,7);g.fill();g.restore();return;}
  if(t.type==='dish'){g.fillStyle=base;g.beginPath();g.arc(0,0,r*.7,0,7);g.fill();g.stroke();g.rotate(a);g.fillStyle=metal(-r,r);g.beginPath();g.moveTo(r*.2,-r*1.25);g.quadraticCurveTo(r*1.3,0,r*.2,r*1.25);g.lineTo(-r*.2,r*1.05);g.quadraticCurveTo(r*.8,0,-r*.2,-r*1.05);g.closePath();g.fill();g.stroke();g.fillStyle='#d8e2ee';g.fillRect(r*.2,-.25,r*1.1,.5);glow(r*1.3,0,r*.5,.8);g.restore();return;}
  if(t.type==='quad'){
    g.fillStyle='#262e38';g.beginPath();g.arc(0,0,r*1.08,0,7);g.fill();g.stroke();g.rotate(a);const rec=rc*r*.5;
    [-1.6,-.55,.55,1.6].forEach((k,j)=>{const by=k*r*.22,rr=(st&&st.b===j)?rec:rec*.3;g.fillStyle=metal(by-r*.1,by+r*.1);g.fillRect(r*.35-rr,by-r*.09,r*2.5,r*.18);g.strokeRect(r*.35-rr,by-r*.09,r*2.5,r*.18);g.fillStyle='#10151b';g.fillRect(r*2.72-rr,by-r*.06,r*.13,r*.12);glow(r*2.85-rr,by,r*(.16+c*.22),c*.6+(st&&st.f?st.f*.5:0));});
    g.fillStyle=metal(-r,r);g.beginPath();g.moveTo(-r*1.05,-r*.62);g.lineTo(-r*.6,-r*.95);g.lineTo(r*.7,-r*.95);g.lineTo(r*1,-r*.6);g.lineTo(r*1,r*.6);g.lineTo(r*.7,r*.95);g.lineTo(-r*.6,r*.95);g.lineTo(-r*1.05,r*.62);g.closePath();g.fill();g.stroke();
    g.fillStyle='rgba(0,0,0,.3)';g.fillRect(-r*.75,-r*.7,r*.22,r*1.4);g.fillRect(r*.1,-r*.7,r*.22,r*1.4);g.fillStyle='rgba(255,255,255,.2)';g.fillRect(-r*.6,-r*.9,r*1.3,r*.1);g.fillStyle=TEAMS[team].t;g.fillRect(-r*1,-r*.16,r*.16,r*.32);g.restore();return;}
  if(t.type==='pod'){
    g.fillStyle='#2a323d';g.beginPath();g.arc(0,0,r*.95,0,7);g.fill();g.stroke();g.rotate(a);g.fillStyle=metal(-r,r);g.fillRect(-r*.8,-r*.85,r*1.75,r*1.7);g.strokeRect(-r*.8,-r*.85,r*1.75,r*1.7);
    for(let i=0;i<3;i++)for(let j=0;j<2;j++){const x=r*.2+j*r*.42,y=-r*.6+i*r*.46;g.fillStyle='#0b0f14';g.beginPath();g.arc(x,y,r*.16,0,7);g.fill();g.fillStyle=(st&&st.f>0)?'#ffd08a':'#ff9a3c';g.beginPath();g.arc(x,y,r*.07,0,7);g.fill();}
    g.fillStyle=TEAMS[team].t;g.fillRect(-r*.72,-r*.75,r*.18,r*1.5);g.restore();return;}
  if(t.type==='ion'){
    g.fillStyle='#242c36';g.beginPath();g.arc(0,0,r,0,7);g.fill();g.stroke();g.rotate(a);const pul=.5+Math.sin(Date.now()/160)*.5;
    g.strokeStyle='rgba(111,156,255,'+(.35+c*.5)+')';g.lineWidth=Math.max(.3,r*.12);[.75,.52].forEach(k=>{g.beginPath();g.arc(0,0,r*k,0,7);g.stroke();});
    g.fillStyle=metal(-r*.3,r*.3);g.fillRect(r*.2,-r*.28,r*1.8,r*.56);g.strokeRect(r*.2,-r*.28,r*1.8,r*.56);[.6,1,1.4].forEach(x=>{g.fillStyle='#6f9cff';g.globalAlpha=.4+c*.6;g.fillRect(r*x,-r*.3,r*.12,r*.6);g.globalAlpha=1;});
    g.fillStyle='#d8e6ff';g.beginPath();g.arc(0,0,r*.3,0,7);g.fill();glow(r*2.1,0,r*(.3+c*.5),.25*pul+c+(st&&st.f?st.f:0));g.restore();return;}
  if(t.type==='artillery'){
    g.fillStyle='#2a323d';g.beginPath();g.arc(0,0,r*1.05,0,7);g.fill();g.stroke();g.rotate(a);const rec=rc*r*.55;
    [-1,0,1].forEach(k=>{const by=k*r*.34;g.fillStyle=metal(by-r*.12,by+r*.12);g.fillRect(r*.4-rec,by-r*.12,r*2.9,r*.24);g.strokeRect(r*.4-rec,by-r*.12,r*2.9,r*.24);g.fillStyle='#10151b';g.fillRect(r*3.1-rec,by-r*.08,r*.2,r*.16);glow(r*3.3-rec,by,r*(.2+c*.25),c*.6+(st&&st.f?st.f*.6:0));});
    g.fillStyle=metal(-r,r);g.beginPath();g.moveTo(-r*1.1,-r*.7);g.quadraticCurveTo(-r*1.3,0,-r*1.1,r*.7);g.lineTo(r*.5,r*.9);g.lineTo(r*.95,r*.55);g.lineTo(r*.95,-r*.55);g.lineTo(r*.5,-r*.9);g.closePath();g.fill();g.stroke();
    g.strokeStyle='rgba(0,0,0,.35)';g.lineWidth=Math.max(.2,.6/s);g.beginPath();g.moveTo(-r*.4,-r*.8);g.lineTo(-r*.4,r*.8);g.moveTo(r*.3,-r*.85);g.lineTo(r*.3,r*.85);g.stroke();
    g.fillStyle='rgba(255,255,255,.2)';g.fillRect(-r,-r*.66,r*1.4,r*.1);g.fillStyle=TEAMS[team].t;g.fillRect(-r*1.05,-r*.18,r*.16,r*.36);g.restore();return;}
  if(t.type==='battery'){
    // armored ring, then a rotating boxy housing with twin long barrels, shrouds, recoil and charge glow
    g.fillStyle='#2a323d';g.beginPath();g.arc(0,0,r*1.02,0,7);g.fill();g.stroke();
    g.rotate(a);const rec=rc*r*.5,bl=r*2.7;
    [-1,1].forEach(sd=>{const by=sd*r*.36,rr=(st&&st.b===(sd<0?0:1))?rec:rec*.35;bar(by,bl,r*.24,r*.3-rr);g.fillStyle=metal(by-r*.2,by+r*.2);g.fillRect(r*.3-rr,by-r*.2,r*.95,r*.4);g.strokeRect(r*.3-rr,by-r*.2,r*.95,r*.4);
      g.fillStyle='rgba(0,0,0,.35)';g.fillRect(r*.3-rr+r*.95,by-r*.12,r*.12,r*.24);
      if(c>0){g.globalCompositeOperation='lighter';g.fillStyle=glowCol;g.globalAlpha=c*.28;g.fillRect(r*1.3-rr,by-r*.04,bl-r*1.1,r*.08);g.globalAlpha=1;g.globalCompositeOperation='source-over';}
      glow(r*.3-rr+bl,by,r*(.2+c*.3),c*.7+(st&&st.f?st.f*.6:0));});
    g.fillStyle=metal(-r*.85,r*.85);g.beginPath();g.moveTo(-r*.95,-r*.78);g.lineTo(r*.55,-r*.85);g.lineTo(r*.9,-r*.45);g.lineTo(r*.9,r*.45);g.lineTo(r*.55,r*.85);g.lineTo(-r*.95,r*.78);g.closePath();g.fill();g.stroke();
    g.strokeStyle='rgba(0,0,0,.35)';g.lineWidth=Math.max(.2,.7/s);g.beginPath();g.moveTo(-r*.5,-r*.78);g.lineTo(-r*.5,r*.78);g.moveTo(r*.25,-r*.82);g.lineTo(r*.25,r*.82);g.stroke();
    g.fillStyle='rgba(255,255,255,.22)';g.fillRect(-r*.9,-r*.76,r*1.4,r*.12);g.fillStyle='#1a2129';g.fillRect(-r*.35,-r*.3,r*.45,r*.6);g.fillStyle=glowCol;g.globalAlpha=.6+c*.4;g.fillRect(-r*.28,-r*.22,r*.3,r*.12);g.globalAlpha=1;
    g.fillStyle=TEAMS[team].t;g.fillRect(-r*.92,-r*.2,r*.16,r*.4);g.restore();return;}
  if(tiny&&t.type==='pd'){g.fillStyle='#6c7787';g.beginPath();g.arc(0,0,r*.8,0,7);g.fill();g.rotate(a);g.fillStyle='#c9d2dc';g.fillRect(-r*.2,-r*.22,r*2.1,r*.44);g.fillStyle='#e6edf4';g.beginPath();g.arc(0,0,r*.42,0,7);g.fill();g.restore();return;}
  g.fillStyle=base;g.beginPath();g.arc(0,0,r,0,7);g.fill();if(!tiny)g.stroke();
  g.rotate(a);const rec=rc*r*.4;
  if(t.type==='cannon'){bar(0,r*2.5,r*.5,-rec*1.4);g.fillStyle=metal(-r*.4,r*.4);g.fillRect(r*2.3-rec*1.4,-r*.38,r*.6,r*.76);g.strokeRect(r*2.3-rec*1.4,-r*.38,r*.6,r*.76);g.fillStyle='#10151b';g.fillRect(r*2.42-rec*1.4,-r*.38,r*.1,r*.76);g.fillRect(r*2.66-rec*1.4,-r*.38,r*.1,r*.76);glow(r*2.9-rec*1.4,0,r*(.25+c*.45),c*.7+(st&&st.f?st.f*.8:0));}
  else if(t.type==='rail'){bar(-r*.38,r*2.3,r*.36,-rec);bar(r*.38,r*2.3,r*.36,-rec);glow(r*2.3-rec,0,r*(.4+c*.6),c);}
  else if(t.type==='lance'){bar(0,r*2.8,r*.46,-rec);g.fillStyle='rgba(255,150,80,'+(.35+c*.65)+')';g.fillRect(r*.6-rec,-r*.07,r*2-rec*0,r*.14);g.fillStyle=metal(-r*.4,r*.4);g.fillRect(r*2.2-rec,-r*.36,r*.36,r*.72);g.strokeRect(r*2.2-rec,-r*.36,r*.36,r*.72);glow(r*2.8-rec,0,r*(.5+c*.9),c*1.2+(st&&st.f?st.f:0));}
  else if(t.type==='prism'){const k=.5+c*.5;g.fillStyle=WC.beam;g.beginPath();g.moveTo(r*.1,0);g.lineTo(r*.9,-r*.5);g.lineTo(r*2,0);g.lineTo(r*.9,r*.5);g.closePath();g.globalAlpha=.75+c*.25;g.fill();g.globalAlpha=1;g.stroke();g.fillStyle='rgba(255,255,255,.55)';g.beginPath();g.moveTo(r*.5,-.1);g.lineTo(r*.95,-r*.32);g.lineTo(r*1.5,-.1);g.closePath();g.fill();glow(r*2,0,r*(.6+c),k*(c+.15));}
  else if(t.type==='laser'){bar(0,r*2,r*.44,-rec);g.fillStyle=WC.laser;g.fillRect(r*1.72-rec,-r*.18,r*.28,r*.36);glow(r*2-rec,0,r*.6,st&&st.f?st.f:0);}
  else if(t.type==='flak'){bar(-r*.3,r*1.5,r*.32,-rec);bar(r*.3,r*1.5,r*.32,-rec);}
  else if(t.type==='pd'){bar(0,r*1.9,r*.34);}
  const cap=g.createRadialGradient(-r*.25,-r*.3,0,0,0,r*.66);cap.addColorStop(0,'#e8eef5');cap.addColorStop(1,'#7c8898');
  if(t.type!=='prism'){g.fillStyle=cap;g.beginPath();g.arc(0,0,r*.64,0,7);g.fill();if(!tiny)g.stroke();}
  if(!tiny&&t.type!=='pd'){g.fillStyle=TEAMS[team].t;g.beginPath();g.arc(0,0,r*.2,0,7);g.fill();}
  g.restore();
}
/* Matte, welded ship-gun casemates. Charge state is intentionally not rendered as idle glow. */
function drawTurret(g,t,a,team,s,st){
  if(['dish','heal','ion','prism','pod'].includes(t.type)){
    drawTurretLegacy(g,t,a,team,s,st);
    return;
  }
  const r=t.r,rc=st?st.r||0:0,fl=st?st.f||0:0;
  const kick=rc*rc*(3-2*rc)*r*.52;
  const seam='rgba(10,15,24,.6)',lw=Math.max(.14,.7/s);
  g.save();g.translate(t.x,t.y);
  // Small key-light contact shadow, fixed in world space before barrel rotation.
  g.save();g.translate(-LIGHT[0]*r*.18,-LIGHT[1]*r*.18);g.rotate(a);
  g.fillStyle='rgba(0,0,0,.30)';g.beginPath();g.arc(0,0,r*.96,0,7);g.fill();g.restore();
  g.rotate(a);
  const drawCyl=(x,y,w,h)=>{
    const gr=g.createLinearGradient(0,y,0,y+h);
    gr.addColorStop(0,'#313c4b');gr.addColorStop(.32,'#9aa8ba');gr.addColorStop(1,'#1e2633');
    g.fillStyle=gr;g.fillRect(x,y,w,h);g.strokeStyle=seam;g.lineWidth=lw;g.strokeRect(x,y,w,h);
  };
  const offsets=t.type==='quad'?[-.52,-.18,.18,.52]:
    t.type==='artillery'?[-.34,0,.34]:
    t.type==='battery'?[-.36,.36]:
    t.type==='flak'?[-.28,.28]:
    t.type==='pd'?[-.22,.22]:[0];
  const bl=t.type==='artillery'?r*3.1:
    (t.type==='battery'||t.type==='quad')?r*2.85:
    t.type==='cannon'?r*2.7:
    t.type==='rail'?r*2.35:
    t.type==='flak'?r*1.78:
    t.type==='pd'?r*1.65:r*1.9;
  const bw=t.type==='quad'?r*.18:
    t.type==='cannon'?r*.42:
    (t.type==='battery'||t.type==='artillery'||t.type==='flak')?r*.24:
    t.type==='pd'?r*.16:r*.18;
  offsets.forEach((k,idx)=>{
    const recoil=st&&st.b===idx?kick:kick*.45;
    drawCyl(r*.28-recoil,k*r-bw/2,bl-r*.28,bw);
    if(['battery','quad','artillery','cannon'].includes(t.type)){
      drawCyl(bl-bw*.85-recoil,k*r-bw*.65,bw*.85,bw*1.3);
      drawCyl(r*.32,k*r-bw*.78,bl*.34,bw*1.56);
    } else if(t.type==='flak'){
      drawCyl(bl-bw*.65-recoil,k*r-bw*.62,bw*.65,bw*1.24);
    }
    // Brief firing flash only. No thermal barrel heat and no idle optic glow.
    if(fl>.04){
      g.save();g.globalCompositeOperation='lighter';
      const fg=g.createRadialGradient(bl-recoil,k*r,0,bl-recoil,k*r,r*.65);
      fg.addColorStop(0,'rgba(255,255,235,'+Math.min(1,fl*.8)+')');
      fg.addColorStop(.4,'rgba(255,170,70,'+Math.min(1,fl*.6)+')');
      fg.addColorStop(1,'rgba(0,0,0,0)');
      g.fillStyle=fg;g.beginPath();g.arc(bl-recoil,k*r,r*.65,0,7);g.fill();g.restore();
    }
  });
  const housing=g.createLinearGradient(-r,-r,r,r);
  housing.addColorStop(0,'#c2c9d2');housing.addColorStop(.48,'#748396');housing.addColorStop(1,'#2b3749');
  g.fillStyle=housing;g.strokeStyle=seam;g.lineWidth=lw;g.beginPath();
  if(['battery','quad','artillery','cannon','rail','laser'].includes(t.type)){
    const hp=[[-1.1,-.56],[-.8,-.88],[.44,-.9],[.92,-.54],[.92,.54],[.44,.9],[-.8,.88],[-1.1,.56]];
    hp.forEach((q,i)=>i?g.lineTo(q[0]*r,q[1]*r):g.moveTo(q[0]*r,q[1]*r));g.closePath();
  } else {
    const fp=[[-.92,-.46],[-.58,-.82],[.42,-.82],[.78,-.46],[.78,.46],[.42,.82],[-.58,.82],[-.92,.46]];
    fp.forEach((q,i)=>i?g.lineTo(q[0]*r,q[1]*r):g.moveTo(q[0]*r,q[1]*r));g.closePath();
  }
  g.fill();g.stroke();
  if(['battery','quad','artillery','cannon','rail','laser'].includes(t.type)){
    g.fillStyle='#151c26';g.fillRect(r*.68,-r*.45,r*.22,r*.9);
    g.fillStyle='rgba(20,28,38,.38)';g.fillRect(-r*.56,-r*.5,r*.96,r);
    g.fillStyle=TEAMS[team].t;g.fillRect(-r*1.02,-r*.3,r*.16,r*.6);
  } else {
    g.fillStyle='rgba(22,30,42,.30)';g.fillRect(-r*.42,-r*.44,r*.72,r*.88);
    g.fillStyle=TEAMS[team].t;g.globalAlpha=.75;g.fillRect(-r*.86,-r*.26,r*.14,r*.52);g.globalAlpha=1;
  }
  g.restore();
}

/* a ship being built in a dock bay: printed from stern to nose, with a glowing build line */
function drawAssembly(g,d,team,x,y,s,rot,p,time){
  // a translucent hologram that firms up as it nears completion, with a scan line and corner brackets
  const k=Math.max(0,Math.min(1,p)),bk=bake(d,team,s*DPR*(window.R2.res||1)),b=bk.b,kk=s/bk.sb,ix=(-b.hw-bk.pad)*s,iy=(b.top-bk.pad)*s,iw=bk.w*kk,ih=bk.h*kk,te=TEAMS[team].e;
  g.save();g.translate(x,y);g.rotate(rot);
  g.globalAlpha=.1+k*.45;g.drawImage(bk.cv,ix,iy,iw,ih);
  g.globalCompositeOperation='lighter';g.globalAlpha=.07+.1*(1-k);g.drawImage(bk.wh,ix,iy,iw,ih);
  const top=b.top*s,bot=b.bot*s,hw=b.hw*s,sy=bot-(bot-top)*((time*.45)%1);
  g.globalAlpha=.55;g.fillStyle=te;g.fillRect(-hw,sy-.5,hw*2,1);g.globalAlpha=.12;g.fillRect(-hw,sy,hw*2,6);
  g.globalAlpha=.5;g.strokeStyle=te;g.lineWidth=1;const c=Math.min(8,hw*.4);[[-hw,top,1,1],[hw,top,-1,1],[-hw,bot,1,-1],[hw,bot,-1,-1]].forEach(([cx,cy,sx,sy2])=>{g.beginPath();g.moveTo(cx+sx*c,cy);g.lineTo(cx,cy);g.lineTo(cx,cy+sy2*c);g.stroke();});
  g.globalAlpha=.8;g.fillStyle=te;g.fillRect(-hw,bot+4,hw*2*k,1.4);g.globalAlpha=.2;g.fillRect(-hw,bot+4,hw*2,1.4);
  g.restore();
}
/* Heimdall's Ward orb: a caged glowing sphere. Drawn in the caller's units. */
function drawOrb(g,x,y,r,time,s=1){
  g.save();g.translate(x,y);g.globalCompositeOperation='lighter';const p=.75+Math.sin(time*5)*.15;
  const gr=g.createRadialGradient(0,0,0,0,0,r*1.9);gr.addColorStop(0,`rgba(230,240,255,${p})`);gr.addColorStop(.35,`rgba(150,180,255,${p*.7})`);gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.beginPath();g.arc(0,0,r*1.9,0,7);g.fill();
  g.globalCompositeOperation='source-over';g.strokeStyle='#9aa6b6';g.lineWidth=Math.max(.35,r*.16);g.beginPath();g.arc(0,0,r,0,7);g.stroke();
  g.strokeStyle='#d8e0ea';g.lineWidth=Math.max(.3,r*.12);g.save();g.rotate(time*1.6);g.beginPath();g.ellipse(0,0,r,r*.35,0,0,7);g.stroke();g.restore();g.save();g.rotate(-time*1.1+1);g.beginPath();g.ellipse(0,0,r,r*.35,0,0,7);g.stroke();g.restore();
  g.fillStyle='#ffffff';g.beginPath();g.arc(0,0,r*.32,0,7);g.fill();g.restore();
}
/* advance turret state: recoil spring and muzzle flash decay */
function tickTurrets(e,dt){if(!e.ts)return;e.ts.forEach(s=>{if(!s)return;s.r=Math.max(0,(s.r||0)-dt*3);s.f=Math.max(0,(s.f||0)-dt*5);});}
function pointInPoly(x,y,poly){
  let inside=false;
  for(let i=0,j=poly.length-1;i<poly.length;j=i++){
    const xi=poly[i][0],yi=poly[i][1],xj=poly[j][0],yj=poly[j][1];
    const hit=((yi>y)!==(yj>y))&&(x<(xj-xi)*(y-yi)/((yj-yi)||1e-9)+xi);
    if(hit)inside=!inside;
  }
  return inside;
}
function drawHullDamage(g,d,hpPct,time,s,alpha){
  if(!d._dmgPts){
    const rng=seeded(hash(d.id+'|persistent-damage')),pts=[];
    for(const p of d.parts){
      if(pts.length>=5||!p.p||!['H','P','D'].includes(p.c))continue;
      const xs=p.p.map(q=>q[0]),ys=p.p.map(q=>q[1]);
      const box=[Math.min(...xs),Math.min(...ys),Math.max(...xs),Math.max(...ys)];
      for(let tries=0;tries<16;tries++){
        const x=box[0]+rng()*(box[2]-box[0]),y=box[1]+rng()*(box[3]-box[1]);
        if(pointInPoly(x,y,p.p)){pts.push([x,y]);break;}
      }
    }
    d._dmgPts=pts;
  }
  const count=hpPct>=.45?2:hpPct>=.20?3:5;
  g.save();g.scale(s,s);
  for(let i=0;i<Math.min(count,d._dmgPts.length);i++){
    const q=d._dmgPts[i],pulse=.65+.35*Math.sin(time*4+i*2.1),r=1.05+(i%2)*.35;
    g.fillStyle='rgba(4,7,11,.9)';g.beginPath();g.arc(q[0],q[1],r*1.8,0,7);g.fill();
    g.strokeStyle='rgba(95,64,48,.78)';g.lineWidth=.48;g.beginPath();g.arc(q[0],q[1],r*1.35,0,7);g.stroke();
    g.globalCompositeOperation='lighter';g.fillStyle='rgba(255,76,22,'+(.28+pulse*.34)+')';g.beginPath();g.arc(q[0],q[1],r*.55,0,7);g.fill();g.globalCompositeOperation='source-over';
    if(hpPct<.45){
      const flame=[0,-r*(1.8+pulse*.7)],ang=Math.sin(time*6+i)*.22,fx=flame[0]*Math.cos(ang)-flame[1]*Math.sin(ang),fy=flame[0]*Math.sin(ang)+flame[1]*Math.cos(ang);
      g.strokeStyle='rgba(255,110,35,'+(.55*pulse)+')';g.lineWidth=.9;g.beginPath();g.moveTo(q[0],q[1]);g.lineTo(q[0]+fx,q[1]+fy);g.stroke();
      g.strokeStyle='rgba(104,224,255,.54)';g.lineWidth=.35;g.beginPath();g.moveTo(q[0]-r*2,q[1]-r*.6);g.lineTo(q[0]-r*.8,q[1]-r*.9);g.lineTo(q[0]+r*.1,q[1]-r*.2);g.lineTo(q[0]+r*1.3,q[1]-r*.5);g.stroke();
    }
    if(hpPct<.20){
      g.fillStyle='rgba(255,65,18,.12)';g.beginPath();g.arc(q[0],q[1],r*(1.8+pulse*.25),0,7);g.fill();
      g.fillStyle='rgba(255,192,72,'+(.7*pulse)+')';g.beginPath();g.arc(q[0],q[1],r*.3,0,7);g.fill();
    }
  }
  g.globalAlpha=alpha;g.restore();
}

/* Draw a ship or station. x,y in CSS px, s = CSS px per unit, rot in radians, angs = world turret angles. */
function drawShip(g,d,team,x,y,s,rot=0,angs=null,time=0,o={}){
  const bk=bake(d,team,s*DPR*(window.R2.res||1)),b=bk.b,k=s/bk.sb;
  const ix=(-b.hw-bk.pad)*s,iy=(b.top-bk.pad)*s,iw=bk.w*k,ih=bk.h*k;
  const alpha=o.alpha==null?1:o.alpha;
  if(o.shadow!==false){const so=o.shadowOff||[2+s*3,3.5+s*5];g.save();g.globalAlpha=.42*alpha;g.translate(x+so[0],y+so[1]);g.rotate(rot);g.drawImage(bk.sh,ix,iy,iw,ih);g.restore();}
  g.save();g.translate(x,y);g.rotate(rot);g.scale(1-Math.abs(o.bank||0)*.12,1);g.globalAlpha=alpha;
  const thrust=o.thrust==null?1:o.thrust;
  if(thrust>0&&d.engines&&d.engines.length){
    g.globalCompositeOperation='lighter';const te=TEAMS[team].e;
    d.engines.forEach((e,i)=>{
      const ex=e[0]*s,ey=e[1]*s,ew=e[2]*s;
      const misfire=o.hpPct!=null&&o.hpPct<.2&&Math.sin(time*43+i*3.1)>.15?.12:1;
      const Lf=ew*(4+Math.sin(time*31+i*1.7)*.7+Math.sin(time*13+i)*.4)*thrust*misfire;
      const gr=g.createLinearGradient(0,ey,0,ey+Lf);gr.addColorStop(0,'rgba(255,255,255,.95)');gr.addColorStop(.22,te);gr.addColorStop(1,'rgba(0,0,0,0)');
      g.fillStyle=gr;g.beginPath();g.moveTo(ex-ew*.95,ey);g.lineTo(ex+ew*.95,ey);g.lineTo(ex+ew*.22,ey+Lf);g.lineTo(ex-ew*.22,ey+Lf);g.closePath();g.fill();
      const hr=ew*2.6,hg=g.createRadialGradient(ex,ey+ew*.6,0,ex,ey+ew*.6,hr);hg.addColorStop(0,te+'66');hg.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=hg;g.fillRect(ex-hr,ey+ew*.6-hr,hr*2,hr*2);
    });
    g.globalCompositeOperation='source-over';
  }
  g.drawImage(bk.cv,ix,iy,iw,ih);
  if(d.orb&&o.orb!==false){g.save();g.scale(s,s);drawOrb(g,d.orb[0],d.orb[1],d.orb[2],time,s);g.restore();}
  if(o.flash>0){g.globalAlpha=Math.min(1,o.flash)*.6*alpha;g.drawImage(bk.wh,ix,iy,iw,ih);g.globalAlpha=alpha;}
  if(d.turrets&&d.turrets.length){g.save();g.scale(s,s);d.turrets.forEach((t,i)=>drawTurret(g,t,(angs?angs[i]:-Math.PI/2)-rot,team,s,o.ts&&o.ts[i]));g.restore();}
  if(o.hpPct!=null&&o.hpPct<.75)drawHullDamage(g,d,o.hpPct,time,s,alpha);
  // ray shields: hangar membranes that shimmer, with a scanline sweeping along them
  if(d.rays){g.save();g.scale(s,s);g.globalCompositeOperation='lighter';
    d.rays.forEach((r,i)=>{const[x1,y1,x2,y2]=r,vert=(y2-y1)>(x2-x1),fl=.5+Math.sin(time*7+i*2)*.15+Math.sin(time*23+i)*.08,flash=(o.rayFlash&&o.rayFlash[i])||0;
      g.fillStyle=`rgba(127,227,255,${.13*fl*2+flash*.4})`;g.fillRect(x1,y1,x2-x1,y2-y1);
      g.strokeStyle=`rgba(170,240,255,${.55*fl+flash*.4})`;g.lineWidth=.35;g.strokeRect(x1,y1,x2-x1,y2-y1);
      g.fillStyle=`rgba(127,227,255,${.06*fl})`;g.fillRect(x1-1,y1-1,x2-x1+2,y2-y1+2);
      const k=((time*.8+i*.37)%1);g.fillStyle='rgba(235,255,255,.75)';
      if(vert)g.fillRect(x1-.3,y1+(y2-y1)*k,x2-x1+.6,.5);else g.fillRect(x1+(x2-x1)*k,y1-.3,.5,y2-y1+.6);});
    g.globalCompositeOperation='source-over';g.restore();}
  if(o.nav!==false){const ph=(time*.75+(hash(d.id)%100)/100)%1;if(ph<.1){const a=1-ph/.1;g.globalCompositeOperation='lighter';
    (d.lights?d.lights.map((l,i)=>[l[0],l[1],i%2?'#45ff8a':'#ff4b4b']):navLights(d)).forEach(n=>{const nx=n[0]*s,ny=n[1]*s,r=Math.max(2.2,s*1.8);const gr=g.createRadialGradient(nx,ny,0,nx,ny,r*2.2);gr.addColorStop(0,'#ffffff');gr.addColorStop(.25,n[2]);gr.addColorStop(1,'rgba(0,0,0,0)');g.globalAlpha=a*alpha;g.fillStyle=gr;g.fillRect(nx-r*2.2,ny-r*2.2,r*4.4,r*4.4);});
    g.globalCompositeOperation='source-over';}}
  g.restore();
}

/* ---------- asteroids ---------- */
function bakeRock(seed,r,ore){
  const RS=DPR*(window.R2&&window.R2.res||1);const key='rock|'+seed+'|'+Math.round(r*RS)+'|'+ore;const hit=cacheGet(key);if(hit)return hit;
  const sz=Math.ceil(r*2.6*RS),cv=mkCanvas(sz,sz),g=cv.getContext('2d'),rng=seeded(seed*7919+3);
  g.setTransform(RS,0,0,RS,sz/2,sz/2);
  const n=9+(rng()*5|0),pts=[];for(let i=0;i<n;i++){const a=i/n*Math.PI*2,rr=r*(.72+rng()*.34);pts.push([Math.cos(a)*rr,Math.sin(a)*rr*(.8+rng()*.2)]);}
  const path=()=>{g.beginPath();pts.forEach((p,i)=>i?g.lineTo(p[0],p[1]):g.moveTo(p[0],p[1]));g.closePath();};
  path();g.fillStyle='#07090c';g.lineWidth=1.4;g.strokeStyle='#07090c';g.fill();g.stroke();
  path();g.fillStyle=litGrad(g,[-r,-r,r,r],ore?['#9a8d7c','#5d544a','#221e1a']:['#8f8a84','#55504b','#1e1c1a']);g.fill();
  g.save();path();g.clip();
  for(let i=0;i<4+r/3;i++){const cx=(rng()-.5)*r*1.4,cy=(rng()-.5)*r*1.2,cr=r*(.1+rng()*.18);g.fillStyle='rgba(0,0,0,.28)';g.beginPath();g.arc(cx,cy,cr,0,7);g.fill();g.strokeStyle='rgba(255,240,220,.16)';g.lineWidth=.7;g.beginPath();g.arc(cx+.4,cy+.4,cr,Math.PI*.1,Math.PI*.9);g.stroke();}
  if(ore){g.globalCompositeOperation='lighter';for(let i=0;i<3+r/4;i++){const cx=(rng()-.5)*r*1.3,cy=(rng()-.5)*r*1.1,len=r*(.2+rng()*.35),a=rng()*Math.PI;g.strokeStyle='rgba(255,179,71,.85)';g.lineWidth=.9+rng();g.beginPath();g.moveTo(cx,cy);g.lineTo(cx+Math.cos(a)*len,cy+Math.sin(a)*len);g.stroke();g.fillStyle='rgba(255,200,120,.9)';g.beginPath();g.arc(cx,cy,.9+rng()*.9,0,7);g.fill();}}
  g.restore();g.lineWidth=1.6;g.strokeStyle='rgba(0,0,0,.35)';path();g.stroke();
  const out={cv,r,sz:sz/RS};return cacheSet(key,out);
}
function drawRock(g,seed,x,y,r,ore,rot){const rk=bakeRock(seed,r,ore);g.save();g.translate(x,y);g.rotate(rot||0);g.drawImage(rk.cv,-rk.sz/2,-rk.sz/2,rk.sz,rk.sz);g.restore();}

/* ---------- backdrop ---------- */
function bakeNebula(w,h,seed=7,o={}){
  const key='neb|'+w+'|'+h+'|'+seed+'|'+(o.planet?1:0);const hit=cacheGet(key);if(hit)return hit;
  const cv=mkCanvas(Math.ceil(w*DPR),Math.ceil(h*DPR)),g=cv.getContext('2d'),rng=seeded(seed);g.setTransform(DPR,0,0,DPR,0,0);
  g.fillStyle='#04060b';g.fillRect(0,0,w,h);
  const blobs=[['48,24,110',.5],['14,64,92',.45],['92,26,84',.3],['30,40,120',.35],['10,80,90',.25]];
  for(let i=0;i<9;i++){const c=blobs[i%blobs.length],x=rng()*w,y=rng()*h,r=Math.max(w,h)*(.18+rng()*.32);const gr=g.createRadialGradient(x,y,0,x,y,r);gr.addColorStop(0,`rgba(${c[0]},${c[1]*.42})`);gr.addColorStop(.6,`rgba(${c[0]},${c[1]*.14})`);gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.fillRect(0,0,w,h);}
  // dust filaments
  g.globalCompositeOperation='lighter';
  for(let i=0;i<5;i++){let x=rng()*w,y=rng()*h,a=rng()*6.28;g.strokeStyle=`rgba(${rng()<.5?'120,90,200':'70,160,190'},.035)`;for(let j=0;j<30;j++){g.lineWidth=6+rng()*18;g.beginPath();g.moveTo(x,y);a+=(rng()-.5)*.6;x+=Math.cos(a)*14;y+=Math.sin(a)*14;g.lineTo(x,y);g.stroke();}}
  // stars
  const N=w*h/260|0;for(let i=0;i<N;i++){const x=rng()*w,y=rng()*h,b=rng();g.fillStyle=`rgba(${b<.15?'255,220,190':b>.85?'180,210,255':'230,235,255'},${.08+rng()*.4})`;const s=rng()<.97?.7:1.3;g.fillRect(x,y,s,s);}
  for(let i=0;i<w*h/22000;i++){const x=rng()*w,y=rng()*h,r=1.2+rng()*1.4;const gr=g.createRadialGradient(x,y,0,x,y,r*4);gr.addColorStop(0,'rgba(255,255,255,.9)');gr.addColorStop(.2,'rgba(170,200,255,.35)');gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.fillRect(x-r*4,y-r*4,r*8,r*8);g.fillStyle='rgba(200,220,255,.25)';g.fillRect(x-r*3,y-.25,r*6,.5);g.fillRect(x-.25,y-r*3,.5,r*6);}
  g.globalCompositeOperation='source-over';
  if(o.planet){const px=w*1.13,py=h*.27,pr=Math.min(w,h)*.3;const gr=g.createRadialGradient(px-pr*.5,py-pr*.3,pr*.1,px,py,pr);gr.addColorStop(0,'#2d3c5a');gr.addColorStop(.7,'#141c2e');gr.addColorStop(1,'#070a12');g.fillStyle=gr;g.beginPath();g.arc(px,py,pr,0,7);g.fill();
    g.save();g.beginPath();g.arc(px,py,pr,0,7);g.clip();g.globalAlpha=.14;for(let i=0;i<9;i++){g.fillStyle=i%2?'#3a4d70':'#1e2a40';g.fillRect(px-pr,py-pr+i*pr*.22+rng()*6,pr*2,pr*.08);}g.restore();
    g.strokeStyle='rgba(120,170,255,.16)';g.lineWidth=1.5;g.beginPath();g.arc(px,py,pr+1,Math.PI*.62,Math.PI*1.38);g.stroke();}
  const vg=g.createRadialGradient(w/2,h/2,Math.min(w,h)*.3,w/2,h/2,Math.max(w,h)*.75);vg.addColorStop(0,'rgba(0,0,0,0)');vg.addColorStop(1,'rgba(0,0,0,.55)');g.fillStyle=vg;g.fillRect(0,0,w,h);
  const out={cv,w,h};return cacheSet(key,out);
}
window.R2={res:1,maxRes:IS_MOBILE?1.25:1.75,drawOrb,drawAssembly,tickTurrets,DPR,TEAMS,WC,TL,bounds,bake,drawShip,drawTurret,drawRock,bakeNebula,seeded,hash,rnd,mkCanvas};
