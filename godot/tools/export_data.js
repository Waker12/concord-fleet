// Exports the HTML prototype's data (art/ships.js + art/game.js) to godot/data/*.json.
// Usage: node godot/tools/export_data.js   (run from the repo root)
const fs=require('fs'),path=require('path'),vm=require('vm');
const root=path.resolve(__dirname,'../..'),art=path.join(root,'art'),out=path.join(root,'godot','data');
const win={devicePixelRatio:1,matchMedia:()=>({matches:false})};
const ctx={window:win,console,document:{createElement:()=>({getContext:()=>({})})},matchMedia:win.matchMedia};
vm.createContext(ctx);
vm.runInContext(fs.readFileSync(path.join(art,'ships.js'),'utf8'),ctx);
// game.js needs R2/FX globals only inside createGame; give it stubs so the top level runs
ctx.R2=win.R2={seeded:(s)=>{let x=s>>>0||1;return()=>{x^=x<<13;x^=x>>>17;x^=x<<5;return ((x>>>0)%100000)/100000;};},rnd:(a,b)=>a+Math.random()*(b-a)};
let src=fs.readFileSync(path.join(art,'game.js'),'utf8');
// expose the internal constants
src=src.replace("window.GAMEDATA={","window.GAMEDATA={STHP,STS,LAYOUT,LINES,FIELDS,SITES,MULT,SLOTS,");
vm.runInContext(src,ctx);
const {SHIPS,STATIONS,UPGRADES,variant}=win.CF,G=win.GAMEDATA;
function bounds(d){let hw=0,top=0,bot=0;const add=(x,y)=>{hw=Math.max(hw,Math.abs(x));top=Math.min(top,y);bot=Math.max(bot,y);};
  d.parts.forEach(p=>{if(p.p)p.p.forEach(q=>add(q[0],q[1]));if(p.circ){add(Math.abs(p.circ[0])+p.circ[2],p.circ[1]-p.circ[2]);add(Math.abs(p.circ[0])+p.circ[2],p.circ[1]+p.circ[2]);}if(p.ring){add(Math.abs(p.ring[0])+p.ring[2],p.ring[1]-p.ring[2]);add(Math.abs(p.ring[0])+p.ring[2],p.ring[1]+p.ring[2]);}});
  (d.engines||[]).forEach(e=>add(Math.abs(e[0])+e[2]*1.2,e[1]+1));(d.turrets||[]).forEach(t=>add(Math.abs(t.x)+t.r*2.4,t.y-t.r*2.4));return {hw,top,bot};}
const clean=d=>{const o={};['id','base','name','tier','cls','cost','role','nobuild','look','built','unlock','builds','bay','orb','lights','chase','salvo','rays','engines','turrets','parts','wpn','beats','loses','sh','ar','hu','spd','rng'].forEach(k=>{if(d[k]!==undefined)o[k]=d[k];});o.bounds=bounds(d);return o;};
const ships={};SHIPS.forEach(s=>{ships[s.id]=clean(s);});
UPGRADES.filter(u=>u.ship).forEach(u=>{const v=variant(win.CF.SHIPS.find(s=>s.id===u.ship),[u.id]);ships[v.id]=clean(v);});
const stations={};STATIONS.forEach(s=>{stations[s.id]=clean(s);});
const upgrades=UPGRADES.map(u=>({id:u.id,name:u.name,ship:u.ship,cost:u.cost,time:u.time,tier:u.tier||0,desc:u.desc,mods:u.mods||{},wadd:u.wadd||[]}));
const game={U:G.U,COST:G.COST,WARP:G.WARP,STHP:G.STHP,STS:G.STS,LAYOUT:G.LAYOUT,LINES:G.LINES,SITES:G.SITES,MULT:G.MULT,
  FIELDS:G.FIELDS.map(f=>({x:f.x,y:f.y,n:f.n,r:f.r,rocks:f.rocks}))};
fs.mkdirSync(out,{recursive:true});
fs.writeFileSync(path.join(out,'ships.json'),JSON.stringify(ships));
fs.writeFileSync(path.join(out,'stations.json'),JSON.stringify(stations));
fs.writeFileSync(path.join(out,'upgrades.json'),JSON.stringify(upgrades,null,1));
fs.writeFileSync(path.join(out,'game.json'),JSON.stringify(game,null,1));
console.log('ships',Object.keys(ships).length,'stations',Object.keys(stations).length,'upgrades',upgrades.length);
