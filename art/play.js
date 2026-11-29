/* Playable test: start menu, difficulty, pause, sound. Reuses the art-bible game (game.js). */
"use strict";
(()=>{
const {SHIPS,STATIONS,UPGRADES,variant}=window.CF;
const SH=Object.fromEntries(SHIPS.map(s=>[s.id,s])),ST=Object.fromEntries(STATIONS.map(s=>[s.id,s]));
const {drawShip,bounds,DPR}=window.R2;
const {COST,WARP}=window.GAMEDATA;
const $=id=>document.getElementById(id);

/* ---- build / warp / research rows (same as the art bible) ---- */
const fit=(d,w,h,fh=.62,fw=.74,cap=5)=>{const b=bounds(d);return Math.min(h*fh/(b.bot-b.top),w*fw/(2*b.hw),cap);};
function icon(d,size,team='blue'){const c=document.createElement('canvas');c.width=size*DPR;c.height=size*DPR;c.style.width=c.style.height=size+'px';const g=c.getContext('2d');g.setTransform(DPR,0,0,DPR,0,0);R2.res=1;const s=fit(d,size,size,.8,.8,3);drawShip(g,d,team,size/2,size/2+(-(bounds(d).top+bounds(d).bot)/2)*s,s,0,null,1.3,{nav:false,shadow:false});return c;}
const tierOf=u=>({T1:1,T2:2,T3:3,EXP:4}[u]);
const row=(d)=>{const r=document.createElement('div');r.className='srow';const ic=document.createElement('div');ic.className='sicon';ic.appendChild(icon(d,44));r.appendChild(ic);return r;};
STATIONS.forEach(d=>{const r=row(d);const tier=tierOf(d.unlock);const list=d.builds.length&&!['miningdock','relay','outpost'].includes(d.id)?d.builds:[null];
  const btns=list.map(sid=>{const cost=sid?COST[sid]:COST[d.id];return `<button class="sbtn" data-build="${d.id}${sid?':'+sid:''}" data-cost="${cost}" data-tier="${tier}">${sid?SH[sid].name:'Build'}<small>${cost}</small></button>`;}).join('');
  r.insertAdjacentHTML('beforeend',`<div class="sinfo"><b>${d.name}</b><small data-lockmsg="${d.id}" hidden></small><div class="sbtns">${btns}</div></div>`);$('sheet-rows').appendChild(r);});
WARP.forEach(o=>{const r=row(SH[o.id]);
  r.insertAdjacentHTML('beforeend',`<div class="sinfo"><b>${SH[o.id].name}${o.n>1?' ×'+o.n:''} <span class="for">${SH[o.id].cls}</span></b><p>${o.txt}</p><div class="sbtns"><button class="sbtn" data-warp="${o.id}">Warp in<small>${o.cost} · ${o.cd}s</small></button><small class="rstate" data-wstate="${o.id}"></small></div></div>`);$('warp-rows').appendChild(r);});
UPGRADES.forEach(u=>{const r=row(u.ship?variant(SH[u.ship],[u.id]):u.id==='logistics'?ST.miningdock:u.id==='jumpdrive'?ST.relay:ST.capyard);
  r.insertAdjacentHTML('beforeend',`<div class="sinfo"><b>${u.name}${u.ship?` <span class="for">${SH[u.ship].name}</span>`:''}</b><p>${u.desc}</p><div class="sbtns"><button class="sbtn" data-research="${u.id}">Research<small>${u.cost} · ${u.time}s</small></button><small class="rstate" data-rstate="${u.id}"></small></div></div>`);$('research-rows').appendChild(r);});

/* ---- fit: below 360 px wide, lay out at 360x722 and scale down so the HUD keeps its proportions ---- */
function fitScreen(){const vw=document.body.clientWidth||innerWidth,vh=document.body.clientHeight||innerHeight,w=Math.floor(Math.min(vw,vh*360/722)),box=$('fitbox'),pl=$('game');
  box.style.width=w+'px';box.style.height=Math.floor(w*722/360)+'px';
  if(w<360){pl.classList.add('small');pl.style.transform=`scale(${w/360})`;pl.style.width=pl.style.height='';}
  else{pl.classList.remove('small');pl.style.transform='';pl.style.width=w+'px';pl.style.height=Math.floor(w*722/360)+'px';}}
fitScreen();addEventListener('resize',fitScreen);

/* ---- menus ---- */
let diff='normal',game=null,paused=false,soundWanted=true;
try{const d=localStorage.getItem('cf-diff');if(d)diff=d;}catch(e){}
const diffBtns=[...document.querySelectorAll('[data-diff]')];
const setDiff=d=>{diff=d;diffBtns.forEach(b=>b.setAttribute('aria-pressed',b.dataset.diff===d));try{localStorage.setItem('cf-diff',d);}catch(e){}};
setDiff(diff);diffBtns.forEach(b=>b.addEventListener('click',()=>setDiff(b.dataset.diff)));
const hidSound=document.querySelector('[data-h="sound"]');
function setSound(on){soundWanted=on;$('b-sound').setAttribute('aria-pressed',on);$('b-snd2').textContent='Sound: '+(on?'on':'off');
  if(game&&game.S.soundOn!==on)hidSound.click();}
function ctx(fn){try{if(typeof AC!=='undefined'&&AC)AC[fn]();}catch(e){}}
function pause(on){if(!game||game.S.over)return;paused=on;$('m-pause').hidden=!on;
  if(on){const S=game.S;$('p-info').textContent=`${diff[0].toUpperCase()+diff.slice(1)} · wave ${S.wave+1} · ${Math.floor(S.t/60)}:${String(Math.floor(S.t%60)).padStart(2,'0')}`;ctx('suspend');$('b-resume').focus();}
  else{ctx('resume');last=performance.now();}}
$('b-start').addEventListener('click',()=>{$('m-start').hidden=true;game=window.CFGAME=createGame($('game'),{diff});if(soundWanted)hidSound.click();last=performance.now();});
$('b-pause').addEventListener('click',()=>pause(true));
$('b-resume').addEventListener('click',()=>pause(false));
$('b-quit').addEventListener('click',()=>location.reload());
$('b-sound').addEventListener('click',()=>setSound(!soundWanted));
$('b-snd2').addEventListener('click',()=>setSound(!soundWanted));
document.addEventListener('visibilitychange',()=>{if(document.hidden&&game&&!paused)pause(true);});
addEventListener('keydown',e=>{if((e.key==='Escape'||e.key==='p')&&game)pause(!paused);});

/* ---- loop ---- */
let last=performance.now();
function loop(now){const dt=Math.min(.05,(now-last)/1000);last=now;if(game&&!paused){game.update(dt);game.render();}requestAnimationFrame(loop);}
requestAnimationFrame(loop);
})();
