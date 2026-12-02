/* Concord Fleet Sprite Renderer — Starsector / Battlevoid: Harbinger Upgrade
   - 3D Steel hull shader: hue-shifted SHADE, louvered V mechanical bays, X-trusses,
     centerline 2-slope ridge, engraved naval armor seams, weathering streaks, rivets, brushed grain.
   - Welded matte non-glowing casemate turrets (zero idle glow, zero thermal glow, flush octagonal flak).
   - High-Visibility Progressive Battle Damage (drawHullDamage) + live o.bank turn-tilt.
   - Pass 2 Living Stations (chase lights, tracking weld cranes, counter-rotating gantry ring, glow spill). */
"use strict";
const IS_MOBILE=/Android|iPhone|iPad|iPod/i.test(navigator.userAgent)||((navigator.maxTouchPoints||0)>1&&Math.min(screen.width,screen.height)<900);
const DPR=Math.min(window.devicePixelRatio||1,IS_MOBILE?1.25:1.5);
const TEAMS = {
  blue: { t: '#4fb3ff', l: '#b5e2ff', d: '#17558c', e: '#7cc8ff', o: 'red' },
  red:  { t: '#ff5d4d', l: '#ffbcb2', d: '#8a1f17', e: '#ffa06a', o: 'blue' }
};
const SHADE = {
  H: ['#e6e4dc', '#8f9eb2', '#2b3749'],
  D: ['#657080', '#374252', '#151b26'],
  P: ['#c2c9d2', '#6f7e92', '#273244'],
  V: ['#0e1520', '#080d14', '#04070c']
};
const GLOWC = {
  ion: '#6f9cff', mine: '#ff7050', hammer: '#ffb04a', wave: '#c4d4ff', plasma: '#b38cff',
  warp: '#8fb8ff', glass: '#7fc4ef', mtip: '#ff9a3c', W: '#e6f5ff', crystal: '#ff5ad1',
  heal: '#6dff9e', rail: '#ffb070', spinal: '#ffe08a', ore: '#ffb347', shield: '#7fe3ff', lanceC: '#8ff0ff'
};
const WC = {
  hammer: '#ffb04a', wave: '#c4d4ff', plasma: '#b38cff', ion: '#5c8cff', warp: '#8fb8ff',
  laser: '#6ee7ff', pulse: '#6ee7ff', kinetic: '#ff7a2e', rail: '#ff7a2e', flak: '#b9c0ca',
  pd: '#ffc861', missile: '#ff9a3c', beam: '#ff5ad1', heal: '#6dff9e', ore: '#ffb347',
  spinal: '#ffe08a', lance: '#8ff0ff', shield: '#7fe3ff'
};
const LIGHT = (() => { const x = -0.42, y = -0.9, l = Math.hypot(x, y); return [x / l, y / l]; })();
const TL = {
  quad: { len: 2.9, rate: 0.9 }, pod: { len: 1.2, rate: 1.6 }, ion: { len: 2.2, rate: 1.2 },
  artillery: { len: 3.3, rate: 0.6 }, cannon: { len: 2.9, rate: 1.7 }, battery: { len: 3, rate: 1.1 },
  lance: { len: 2.8, rate: 1.8 }, prism: { len: 2, rate: 2.2 }, dish: { len: 1, rate: 1 },
  rail: { len: 2.3, rate: 2.4 }, laser: { len: 2, rate: 4.5 }, flak: { len: 1.78, rate: 3.2 },
  pd: { len: 1.9, rate: 10 }, heal: { len: 0.2, rate: 3 }
};
const CACHE=new Map();
const CACHE_BUDGET=IS_MOBILE?24*1024*1024:64*1024*1024;
let cacheBytes=0;
function canvasBytes(v){if(!v||typeof v!=='object')return 0;let n=0;for(const k of ['cv','sh','wh']){const c=v[k];if(c&&typeof c.width==='number'&&typeof c.height==='number')n+=c.width*c.height*4;}return n;}
function cacheSet(k,v){if(CACHE.has(k)){const old=CACHE.get(k);cacheBytes-=old._cacheBytes||0;CACHE.delete(k);}const bytes=canvasBytes(v);if(bytes>CACHE_BUDGET)return v;while(cacheBytes+bytes>CACHE_BUDGET&&CACHE.size){const first=CACHE.keys().next().value,old=CACHE.get(first);CACHE.delete(first);cacheBytes-=old._cacheBytes||0;for(const key of ['cv','sh','wh'])if(old[key]){old[key].width=1;old[key].height=1;}}v._cacheBytes=bytes;CACHE.set(k,v);cacheBytes+=bytes;return v;}
function cacheGet(k){const v=CACHE.get(k);if(!v)return null;CACHE.delete(k);CACHE.set(k,v);return v;}
const mkCanvas=(w,h)=>{const c=document.createElement('canvas');c.width=Math.max(1,w);c.height=Math.max(1,h);return c;};
function seeded(seed) { let s = seed >>> 0 || 1; return () => { s ^= s << 13; s ^= s >>> 17; s ^= s << 5; return ((s >>> 0) % 100000) / 100000; }; }
function hash(str) { let h = 2166136261; for (let i = 0; i < str.length; i++) { h ^= str.charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; }
const rnd = (a, b) => a + Math.random() * (b - a);

/* Startup brushed-steel micro-grain texture (64x64) */
const GRAIN_CV = (() => {
  const c = mkCanvas(64, 64), g = c.getContext('2d'), img = g.createImageData(64, 64), rng = seeded(88);
  for (let y = 0; y < 64; y++) for (let x = 0; x < 64; x++) {
    const i = (y * 64 + x) * 4, prev = y > 0 ? img.data[((y - 1) * 64 + x) * 4] : 128;
    const v = Math.max(60, Math.min(196, Math.round(prev * 0.42 + (128 + (rng() - 0.5) * 105) * 0.58)));
    img.data[i] = img.data[i + 1] = img.data[i + 2] = v; img.data[i + 3] = 255;
  }
  g.putImageData(img, 0, 0);
  return c;
})();

function bounds(d) {
  if (d._b) return d._b;
  let hw = 0, top = 0, bot = 0;
  const add = (x, y) => { hw = Math.max(hw, Math.abs(x)); top = Math.min(top, y); bot = Math.max(bot, y); };
  d.parts.forEach(p => {
    if (p.p) p.p.forEach(q => add(q[0], q[1]));
    if (p.circ) { add(Math.abs(p.circ[0]) + p.circ[2], p.circ[1] - p.circ[2]); add(Math.abs(p.circ[0]) + p.circ[2], p.circ[1] + p.circ[2]); }
    if (p.ring) { add(Math.abs(p.ring[0]) + p.ring[2], p.ring[1] - p.ring[2]); add(Math.abs(p.ring[0]) + p.ring[2], p.ring[1] + p.ring[2]); }
  });
  (d.engines || []).forEach(e => add(Math.abs(e[0]) + e[2] * 1.2, e[1] + 1));
  (d.turrets || []).forEach(t => add(Math.abs(t.x) + t.r * 2.4, t.y - t.r * 2.4));
  if (d.inst) { const ox = Math.max(...d.inst.map(i => Math.abs(i[0]))), oy = Math.max(...d.inst.map(i => i[1])); hw += ox; bot += oy; }
  return d._b = { hw, top, bot };
}
function partPath(g, p) {
  g.beginPath();
  if (p.p) { p.p.forEach((q, i) => i ? g.lineTo(q[0], q[1]) : g.moveTo(q[0], q[1])); g.closePath(); }
  else if (p.circ) { g.arc(p.circ[0], p.circ[1], p.circ[2], 0, Math.PI * 2); }
  else if (p.ring) {
    const [cx, cy, r1, r2, a0, a1] = p.ring;
    if (a0 === undefined) { g.arc(cx, cy, r1, 0, Math.PI * 2); if (r2 > 0) { g.moveTo(cx + r2, cy); g.arc(cx, cy, r2, 0, Math.PI * 2, true); } }
    else { g.arc(cx, cy, r1, a0, a1); g.arc(cx, cy, r2, a1, a0, true); g.closePath(); }
  }
}
function partBox(p) {
  if (p.p) { let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9; p.p.forEach(q => { x0 = Math.min(x0, q[0]); y0 = Math.min(y0, q[1]); x1 = Math.max(x1, q[0]); y1 = Math.max(y1, q[1]); }); return [x0, y0, x1, y1]; }
  const c = p.circ || p.ring, r = c[2]; return [c[0] - r, c[1] - r, c[0] + r, c[1] + r];
}
function shadeOf(c, team) { if (c === 'T') { const t = TEAMS[team]; return [t.l, t.t, t.d]; } return SHADE[c]; }
function jitterHex(hex, mult) {
  const n = parseInt(hex.slice(1), 16);
  const r = Math.min(255, Math.max(0, Math.round(((n >> 16) & 255) * mult)));
  const g = Math.min(255, Math.max(0, Math.round(((n >> 8) & 255) * mult)));
  const b = Math.min(255, Math.max(0, Math.round((n & 255) * mult)));
  return `rgb(${r},${g},${b})`;
}
function litGrad(g, box, cols) {
  const cx = (box[0] + box[2]) / 2, cy = (box[1] + box[3]) / 2, e = Math.max(box[2] - box[0], box[3] - box[1]) / 2 + 0.5;
  const gr = g.createLinearGradient(cx + LIGHT[0] * e, cy + LIGHT[1] * e, cx - LIGHT[0] * e, cy - LIGHT[1] * e);
  gr.addColorStop(0, cols[0]); gr.addColorStop(0.45, cols[1]); gr.addColorStop(1, cols[2]); return gr;
}
function navLights(d) {
  if (d._nav !== undefined) return d._nav;
  let best = null;
  d.parts.forEach(p => { if (!p.p || (p.c !== 'H' && p.c !== 'T')) return; p.p.forEach(q => { if (!best || q[0] > best[0]) best = q; }); });
  d._nav = best ? [[-best[0] + 0.8, best[1], '#ff4b4b'], [best[0] - 0.8, best[1], '#45ff8a']] : [];
  return d._nav;
}

/* Bake a hull (no turrets, no flames). sb = device px per unit. */
function bake(d, team, sb) {
  const key = d.id + '|' + team + '|' + Math.round(sb * 16);
  const cached=cacheGet(key);if(cached)return cached;
  const b = bounds(d), pad = 4, w = Math.ceil((b.hw * 2 + pad * 2) * sb), h = Math.ceil((b.bot - b.top + pad * 2) * sb);
  const cv = mkCanvas(w, h), g = cv.getContext('2d'), sh = mkCanvas(w, h), gs = sh.getContext('2d');
  const tf = c => { c.setTransform(sb, 0, 0, sb, w / 2, (-b.top + pad) * sb); };
  tf(g); tf(gs);
  const rng = seeded(hash(d.id)), ow = Math.max(0.35, 1.5 * DPR / sb), L = b.bot - b.top;
  const isStation = !(d.engines && d.engines.length);
  g.lineJoin = 'round'; gs.fillStyle = '#000';

  const nozzles = (d.engines || []).map(e => ({
    c: 'D', p: [[e[0] - e[2] * 1.15, e[1] - 2.4], [e[0] + e[2] * 1.15, e[1] - 2.4], [e[0] + e[2] * 0.95, e[1] + 0.8], [e[0] - e[2] * 0.95, e[1] + 0.8]]
  }));
  // Flush recessed sockets under major turrets only (skip pd, flak, dish, heal to prevent bullseye rings)
  const sockets = (d.turrets || [])
    .filter(t => !['pd', 'flak', 'dish', 'heal'].includes(t.type))
    .map(t => ({ c: 'D', circ: [t.x, t.y, t.r * 1.06], socket: true }));
  const allParts = [...nozzles, ...d.parts, ...sockets];
  const solid = allParts.filter(p => !GLOWC[p.c]);

  // Pass 1: dark silhouette border + shadow mask
  g.fillStyle = g.strokeStyle = '#05070a'; g.lineWidth = ow * 2;
  solid.forEach(p => { partPath(g, p); g.fill('evenodd'); g.stroke(); partPath(gs, p); gs.fill('evenodd'); });

  // Pass 2: Inter-layer cast shadows + Starsector/Harbinger painted-steel fills & micro-details
  allParts.forEach((p, idx) => {
    if (GLOWC[p.c]) {
      const box = partBox(p), cx = (box[0] + box[2]) / 2, cy = (box[1] + box[3]) / 2;
      const rad = Math.max(box[2] - box[0], box[3] - box[1]) * 1.7 + 1.8;
      // Bounced emissive glow clipped onto hull
      g.save(); g.globalCompositeOperation = 'source-atop';
      const gr = g.createRadialGradient(cx, cy, 0, cx, cy, rad);
      gr.addColorStop(0, GLOWC[p.c] + '77'); gr.addColorStop(1, 'rgba(0,0,0,0)');
      g.fillStyle = gr; g.fillRect(cx - rad, cy - rad, rad * 2, rad * 2); g.restore();
      partPath(g, p); g.fillStyle = GLOWC[p.c]; g.fill('evenodd');
      return;
    }

    // Inter-layer cast shadows (deeper on orbital stations)
    if (idx > nozzles.length && p.c !== 'V' && !p.socket) {
      const dist = isStation ? (p.c === 'D' ? 1.3 : 2.1) : (p.c === 'D' ? 0.9 : 1.6);
      const sx = -LIGHT[0] * dist, sy = -LIGHT[1] * dist;
      g.save(); g.globalCompositeOperation = 'source-atop';
      g.translate(sx, sy); partPath(g, p); g.fillStyle = 'rgba(4,7,12,0.40)'; g.fill('evenodd');
      g.translate(-sx * 0.5, -sy * 0.5); partPath(g, p); g.fillStyle = 'rgba(4,7,12,0.24)'; g.fill('evenodd');
      g.restore();
    }

    const box = partBox(p), bw = box[2] - box[0], bh = box[3] - box[1], area = bw * bh;
    let cols = shadeOf(p.c, team);
    if (p.c === 'P') { const jit = 1 + (rng() * 2 - 1) * 0.05; cols = cols.map(c => jitterHex(c, jit)); }
    partPath(g, p); g.fillStyle = litGrad(g, box, cols); g.fill('evenodd');

    g.save(); partPath(g, p); g.clip('evenodd');

    // A) Louvered mechanical radiator bays inside every 'V' part (zero flat black squares!)
    if (p.c === 'V') {
      const step = bh > 4 ? 1.35 : 0.95;
      for (let y = box[1] + 0.6; y < box[3] - 0.3; y += step) {
        g.fillStyle = '#253142'; g.fillRect(box[0] + 0.3, y, bw - 0.6, step * 0.45);
        g.fillStyle = 'rgba(135,160,192,0.32)'; g.fillRect(box[0] + 0.3, y, bw - 0.6, 0.22);
      }
      g.fillStyle = 'rgba(2,4,8,0.68)';
      g.fillRect(box[0], box[1], bw, 0.7); g.fillRect(box[0], box[1], 0.7, bh);
    }

    // B) Exposed structural X-trusses on boom/strut parts
    if (p.truss) {
      g.strokeStyle = 'rgba(12,17,24,0.82)'; g.lineWidth = 0.65;
      for (let x = box[0]; x < box[2]; x += 3.5) {
        g.beginPath(); g.moveTo(x, box[1]); g.lineTo(x + 3.5, box[3]); g.moveTo(x + 3.5, box[1]); g.lineTo(x, box[3]); g.stroke();
      }
    }

    // C) Centerline 2-slope ridge volume on symmetric main hull H parts
    if (p.c === 'H' && Math.abs(box[0] + box[2]) < 0.6 && bw > 6) {
      g.fillStyle = 'rgba(255,252,240,0.08)'; g.fillRect(box[0], box[1], -box[0], bh);
      g.fillStyle = 'rgba(8,14,24,0.24)'; g.fillRect(0, box[1], box[2], bh);
    }

    // D) Engraved naval armor seams + bow-to-stern weathering streaks + scale portholes
    if ((p.c === 'H' || p.c === 'P') && area > 34) {
      const stepY = bh > 20 ? 6.5 : 5.2;
      for (let y = box[1] + stepY * 0.7; y < box[3] - 1.5; y += stepY) {
        g.fillStyle = 'rgba(8,12,20,0.38)'; g.fillRect(box[0], y, bw, 0.38);
        g.fillStyle = 'rgba(235,240,248,0.14)'; g.fillRect(box[0], y + 0.38, bw, 0.24);
      }
      for (let k = 0; k < Math.min(5, (area / 55) | 0); k++) {
        const sx = box[0] + rng() * bw, sy = box[1] + rng() * (bh * 0.6), sl = 2.5 + rng() * 8;
        const wg = g.createLinearGradient(0, sy, 0, sy + sl);
        wg.addColorStop(0, 'rgba(10,14,20,0.24)'); wg.addColorStop(1, 'rgba(10,14,20,0)');
        g.fillStyle = wg; g.fillRect(sx, sy, 0.55 + rng() * 0.6, sl);
      }
      if (L > 60 && p.c === 'H' && idx < nozzles.length + 3) {
        const k = (L / 4) | 0;
        for (let i = 0; i < k; i++) {
          const x = box[0] + rng() * bw, y = box[1] + rng() * bh;
          g.fillStyle = rng() < 0.7 ? 'rgba(255,236,190,.72)' : 'rgba(170,220,255,.68)';
          g.fillRect(x, y, 0.7, 0.7);
        }
      }
    }

    // E) Per-edge directional 3D bevels (inverted on V vents) + bolted corner rivets on P plates
    if (p.p && p.p.length >= 3) {
      const pts = p.p; let areaS = 0;
      for (let i = 0; i < pts.length; i++) areaS += pts[i][0] * pts[(i + 1) % pts.length][1] - pts[(i + 1) % pts.length][0] * pts[i][1];
      const sign = areaS >= 0 ? 1 : -1;
      for (let i = 0; i < pts.length; i++) {
        const q1 = pts[i], q2 = pts[(i + 1) % pts.length], dx = q2[0] - q1[0], dy = q2[1] - q1[1], el = Math.hypot(dx, dy);
        if (el < 1e-4) continue;
        let dot = ((dy / el) * sign) * LIGHT[0] + ((-dx / el) * sign) * LIGHT[1];
        if (p.c === 'V') dot = -dot;
        if (dot > 0.15) {
          g.strokeStyle = `rgba(255,252,242,${(0.56 * Math.min(1, dot)).toFixed(2)})`;
          g.lineWidth = Math.max(0.3, 1.15 / sb);
          g.beginPath(); g.moveTo(q1[0], q1[1]); g.lineTo(q2[0], q2[1]); g.stroke();
        } else if (dot < -0.15) {
          g.strokeStyle = `rgba(6,10,16,${(0.74 * Math.min(1, -dot)).toFixed(2)})`;
          g.lineWidth = Math.max(0.4, 1.45 / sb);
          g.beginPath(); g.moveTo(q1[0], q1[1]); g.lineTo(q2[0], q2[1]); g.stroke();
        }
      }
      if (p.c === 'P' && area > 20) {
        const pcx = (box[0] + box[2]) / 2, pcy = (box[1] + box[3]) / 2;
        pts.forEach(q => {
          const rx = q[0] + (pcx - q[0]) * 0.18, ry = q[1] + (pcy - q[1]) * 0.18;
          g.fillStyle = 'rgba(10,14,22,0.52)'; g.beginPath(); g.arc(rx, ry, 0.28, 0, 7); g.fill();
        });
      }
    } else {
      g.lineWidth = 1.6; g.strokeStyle = 'rgba(6,10,16,.38)'; partPath(g, p); g.stroke();
      g.translate(0.45, 0.45); g.lineWidth = 0.9; g.strokeStyle = 'rgba(255,252,242,.28)'; partPath(g, p); g.stroke(); g.translate(-0.45, -0.45);
    }
    g.restore();
  });

  // Brushed metal micro-grain + exhaust soot
  g.save(); g.globalCompositeOperation = 'source-atop';
  g.save(); g.setTransform(1, 0, 0, 1, 0, 0); g.globalAlpha = 0.085;
  const pat = g.createPattern(GRAIN_CV, 'repeat'); if (pat) { g.fillStyle = pat; g.fillRect(0, 0, w, h); } g.restore();
  (d.engines || []).forEach(e => {
    const rad = e[2] * 3.0, ey = e[1] - e[2] * 0.6;
    const gr = g.createRadialGradient(e[0], ey, 0, e[0], ey, rad);
    gr.addColorStop(0, 'rgba(6,8,12,0.48)'); gr.addColorStop(1, 'rgba(6,8,12,0)');
    g.fillStyle = gr; g.fillRect(e[0] - rad, ey - rad, rad * 2, rad * 2);
  });
  g.restore();

  // Nozzle throats
  (d.engines || []).forEach(e => { g.fillStyle = '#0b0f15'; g.fillRect(e[0] - e[2] * 0.7, e[1] - 0.6, e[2] * 1.4, 1.2); });
  const wh = mkCanvas(w, h), gw = wh.getContext('2d'); gw.drawImage(sh, 0, 0); gw.globalCompositeOperation = 'source-in'; gw.fillStyle = '#fff'; gw.fillRect(0, 0, w, h);
  const out = { cv, sh, wh, w, h, pad, b, sb }; cacheSet(key, out); return out;
}

/* Matte Welded Casemate Turrets — Zero Idle Glow, Zero Thermal Glow, Flush Octagonal Flak */
function drawTurret(g, t, a, team, s, st) {
  const r = t.r, c = st ? st.c || 0 : 0, rc = st ? st.r || 0 : 0, fl = st ? st.f || 0 : 0;
  const kick = rc * rc * (3 - 2 * rc) * r * 0.52;
  const seam = 'rgba(10,15,24,0.6)', lw = Math.max(0.14, 0.7 / s);
  const glowCol = t.type === 'ion' || t.wt === 'ion' ? '#6f9cff' : t.wt === 'laser' || t.type === 'laser' ? WC.laser : t.type === 'prism' ? WC.beam : '#ffb070';

  g.save(); g.translate(t.x, t.y);
  // Tight world-space-locked contact shadow (welded, not floating)
  g.save(); g.translate(-LIGHT[0] * r * 0.18, -LIGHT[1] * r * 0.18); g.rotate(a);
  g.fillStyle = 'rgba(0,0,0,0.30)'; g.beginPath(); g.arc(0, 0, r * 0.96, 0, 7); g.fill();
  g.restore();

  const flashGlow = (x, y, rad, k) => {
    if (k <= 0.04) return;
    g.save(); g.globalCompositeOperation = 'lighter';
    const gr = g.createRadialGradient(x, y, 0, x, y, rad);
    gr.addColorStop(0, 'rgba(255,255,240,' + Math.min(0.85, k) + ')');
    gr.addColorStop(0.4, glowCol); gr.addColorStop(1, 'rgba(0,0,0,0)');
    g.globalAlpha = Math.min(0.85, k); g.fillStyle = gr;
    g.beginPath(); g.arc(x, y, rad, 0, 7); g.fill(); g.restore();
  };
  const drawCyl = (rx, ry, rw, rh) => {
    const gr = g.createLinearGradient(0, ry, 0, ry + rh);
    gr.addColorStop(0, '#313c4b'); gr.addColorStop(0.32, '#9aa8ba'); gr.addColorStop(1, '#1e2633');
    g.fillStyle = gr; g.fillRect(rx, ry, rw, rh);
    g.strokeStyle = seam; g.lineWidth = lw; g.strokeRect(rx, ry, rw, rh);
  };

  if (t.type === 'heal') {
    g.fillStyle = '#6f7e92'; g.strokeStyle = seam; g.lineWidth = lw;
    g.beginPath(); g.arc(0, 0, r * 0.9, 0, 7); g.fill(); g.stroke();
    g.fillStyle = WC.heal; g.beginPath(); g.arc(0, 0, r * 0.48, 0, 7); g.fill();
    g.restore(); return;
  }
  g.rotate(a);
  if (t.type === 'dish') {
    g.fillStyle = '#6f7e92'; g.beginPath(); g.arc(0, 0, r * 0.66, 0, 7); g.fill();
    g.fillStyle = '#bfc7d1'; g.strokeStyle = seam; g.lineWidth = lw;
    g.beginPath(); g.moveTo(r * 0.2, -r * 1.2); g.quadraticCurveTo(r * 1.26, 0, r * 0.2, r * 1.2);
    g.lineTo(-r * 0.18, r * 1.0); g.quadraticCurveTo(r * 0.75, 0, -r * 0.18, -r * 1.0); g.closePath();
    g.fill(); g.stroke(); g.fillStyle = '#d8e2ee'; g.fillRect(r * 0.2, -0.22, r * 1.0, 0.44);
    g.restore(); return;
  }
  if (t.type === 'prism') {
    g.fillStyle = '#485568'; g.strokeStyle = seam; g.lineWidth = lw; g.beginPath(); g.arc(0, 0, r * 0.85, 0, 7); g.fill(); g.stroke();
    g.fillStyle = WC.beam; g.beginPath(); g.moveTo(r * 0.12, 0); g.lineTo(r * 0.9, -r * 0.46); g.lineTo(r * 1.95, 0); g.lineTo(r * 0.9, r * 0.46); g.closePath(); g.fill(); g.stroke();
    flashGlow(r * 1.95, 0, r * 0.65, c); g.restore(); return;
  }
  if (t.type === 'pod') {
    g.fillStyle = '#7e8b9c'; g.strokeStyle = seam; g.lineWidth = lw;
    g.fillRect(-r * 0.8, -r * 0.84, r * 1.7, r * 1.68); g.strokeRect(-r * 0.8, -r * 0.84, r * 1.7, r * 1.68);
    for (let i = 0; i < 3; i++) for (let j = 0; j < 2; j++) {
      g.fillStyle = '#0b0f14'; g.beginPath(); g.arc(r * 0.2 + j * r * 0.42, -r * 0.52 + i * r * 0.52, r * 0.16, 0, 7); g.fill();
      g.fillStyle = fl > 0 ? '#ffd08a' : '#ff9a3c'; g.beginPath(); g.arc(r * 0.2 + j * r * 0.42, -r * 0.52 + i * r * 0.52, r * 0.06, 0, 7); g.fill();
    }
    g.fillStyle = TEAMS[team].t; g.fillRect(-r * 0.76, -r * 0.4, r * 0.16, r * 0.8); g.restore(); return;
  }
  if (t.type === 'ion') {
    drawCyl(r * 0.2, -r * 0.22, r * 1.8, r * 0.44);
    g.fillStyle = '#394557'; g.strokeStyle = seam; g.lineWidth = lw; g.beginPath(); g.arc(0, 0, r * 0.9, 0, 7); g.fill(); g.stroke();
    g.strokeStyle = 'rgba(111,156,255,0.65)'; g.lineWidth = Math.max(0.22, r * 0.1);
    [0.68, 0.44].forEach(k => { g.beginPath(); g.arc(0, 0, r * k, 0, 7); g.stroke(); });
    flashGlow(r * 2.0, 0, r * 0.55, c + fl); g.restore(); return;
  }

  // Ballistic, Energy, Flak & PD matte casemates
  const offs = t.type === 'quad' ? [-0.52, -0.18, 0.18, 0.52]
    : t.type === 'artillery' ? [-0.34, 0, 0.34]
    : t.type === 'battery' ? [-0.36, 0.36]
    : t.type === 'rail' ? [-0.34, 0.34]
    : t.type === 'flak' ? [-0.28, 0.28]
    : t.type === 'pd' ? [-0.22, 0.22] : [0];
  const bl = t.type === 'artillery' ? r * 3.1
    : (t.type === 'battery' || t.type === 'quad') ? r * 2.85
    : (t.type === 'cannon' || t.type === 'lance') ? r * 2.7
    : t.type === 'rail' ? r * 2.35
    : t.type === 'flak' ? r * 1.78 : r * 1.9;
  const bw = t.type === 'quad' ? r * 0.18
    : t.type === 'cannon' ? r * 0.42
    : (t.type === 'battery' || t.type === 'artillery' || t.type === 'flak' || t.type === 'lance') ? r * 0.24 : r * 0.18;

  offs.forEach((k, idx) => {
    const kOff = (st && st.b === idx) ? kick : kick * 0.45;
    drawCyl(r * 0.28 - kOff, k * r - bw / 2, bl - r * 0.28, bw);
    if (['battery', 'quad', 'artillery', 'cannon'].includes(t.type)) {
      drawCyl(bl - bw * 0.85 - kOff, k * r - bw * 0.65, bw * 0.85, bw * 1.3);
      drawCyl(r * 0.32, k * r - bw * 0.78, bl * 0.34, bw * 1.56);
    } else if (t.type === 'flak') {
      drawCyl(bl - bw * 0.65 - kOff, k * r - bw * 0.62, bw * 0.65, bw * 1.24);
    }
    flashGlow(bl - kOff, k * r, r * 0.62, c * 0.55 + fl * 0.75);
  });

  const gr = g.createLinearGradient(-r, -r, r, r);
  gr.addColorStop(0, '#c2c9d2'); gr.addColorStop(0.48, '#748396'); gr.addColorStop(1, '#2b3749');
  g.fillStyle = gr; g.strokeStyle = seam; g.lineWidth = lw; g.beginPath();
  if (['battery', 'quad', 'artillery', 'cannon'].includes(t.type)) {
    const hp = [[-r * 1.1, -r * 0.56], [-r * 0.8, -r * 0.88], [r * 0.44, -r * 0.9], [r * 0.92, -r * 0.54], [r * 0.92, r * 0.54], [r * 0.44, r * 0.9], [-r * 0.8, r * 0.88], [-r * 1.1, r * 0.56]];
    hp.forEach((q, i) => i ? g.lineTo(q[0], q[1]) : g.moveTo(q[0], q[1])); g.closePath();
  } else if (t.type === 'flak') {
    const fp = [[-r * 0.92, -r * 0.46], [-r * 0.58, -r * 0.82], [r * 0.42, -r * 0.82], [r * 0.78, -r * 0.46], [r * 0.78, r * 0.46], [r * 0.42, r * 0.82], [-r * 0.58, r * 0.82], [-r * 0.92, r * 0.46]];
    fp.forEach((q, i) => i ? g.lineTo(q[0], q[1]) : g.moveTo(q[0], q[1])); g.closePath();
  } else {
    g.arc(0, 0, r * 0.72, 0, 7);
  }
  g.fill(); g.stroke();

  if (['battery', 'quad', 'artillery', 'cannon'].includes(t.type)) {
    g.fillStyle = '#151c26'; g.fillRect(r * 0.68, -r * 0.45, r * 0.22, r * 0.9);
    g.fillStyle = 'rgba(20,28,38,0.38)'; g.fillRect(-r * 0.56, -r * 0.5, r * 0.96, r * 1.0);
    g.fillStyle = TEAMS[team].t; g.fillRect(-r * 1.02, -r * 0.3, r * 0.16, r * 0.6);
  } else if (t.type === 'flak') {
    g.fillStyle = 'rgba(22,30,42,0.30)'; g.fillRect(-r * 0.42, -r * 0.44, r * 0.72, r * 0.88);
    g.fillStyle = TEAMS[team].t; g.globalAlpha = 0.75; g.fillRect(-r * 0.86, -r * 0.26, r * 0.14, r * 0.52); g.globalAlpha = 1;
  } else {
    g.fillStyle = 'rgba(28,38,52,0.45)'; g.beginPath(); g.arc(0, 0, r * 0.24, 0, 7); g.fill();
  }
  g.restore();
}

/* High-Visibility Progressive Battle Damage (rotates cleanly with hull in local space) */
function initDamagePoints(d) {
  if (d._dmgPts) return d._dmgPts;
  const b = bounds(d), rng = seeded(hash(d.id) + 17), L = b.bot - b.top;
  d._dmgPts = [
    { x: -b.hw * 0.38, y: b.top + L * 0.26, r: Math.max(3.4, b.hw * 0.22), ph: rng() * 6.28 },
    { x:  b.hw * 0.34, y: b.top + L * 0.52, r: Math.max(3.8, b.hw * 0.25), ph: rng() * 6.28 },
    { x: -b.hw * 0.28, y: b.top + L * 0.72, r: Math.max(4.0, b.hw * 0.26), ph: rng() * 6.28 },
    { x:  b.hw * 0.12, y: b.top + L * 0.38, r: Math.max(3.6, b.hw * 0.24), ph: rng() * 6.28 },
    { x:  0,           y: b.top + L * 0.80, r: Math.max(4.8, b.hw * 0.32), ph: rng() * 6.28 }
  ];
  return d._dmgPts;
}
function drawHullDamage(g, d, hpPct, time) {
  if (hpPct >= 0.75) return;
  const pts = initDamagePoints(d), active = pts.slice(0, hpPct < 0.2 ? 5 : hpPct < 0.45 ? 3 : 2);
  active.forEach(pt => {
    const pulse = 0.75 + Math.sin(time * 9 + pt.ph) * 0.25;
    const cg = g.createRadialGradient(pt.x, pt.y, 0, pt.x, pt.y, pt.r * 1.45);
    cg.addColorStop(0, 'rgba(6,4,4,0.92)'); cg.addColorStop(0.55, 'rgba(18,12,10,0.72)'); cg.addColorStop(1, 'rgba(0,0,0,0)');
    g.fillStyle = cg; g.beginPath(); g.arc(pt.x, pt.y, pt.r * 1.45, 0, 7); g.fill();
    g.save(); g.globalCompositeOperation = 'lighter';
    const mg = g.createRadialGradient(pt.x, pt.y, 0, pt.x, pt.y, pt.r * (hpPct < 0.45 ? 1.15 : 0.75));
    mg.addColorStop(0, `rgba(255,245,195,${(hpPct < 0.45 ? 0.95 : 0.65) * pulse})`);
    mg.addColorStop(0.35, `rgba(255,122,36,${(hpPct < 0.45 ? 0.85 : 0.5) * pulse})`); mg.addColorStop(1, 'rgba(0,0,0,0)');
    g.fillStyle = mg; g.beginPath(); g.arc(pt.x, pt.y, pt.r * 1.15, 0, 7); g.fill();
    if (hpPct < 0.45) {
      const fLen = pt.r * (hpPct < 0.2 ? 3.8 : 2.5) * (0.78 + Math.sin(time * 26 + pt.ph) * 0.24);
      const sway = Math.sin(time * 18 + pt.ph) * pt.r * 0.45;
      const fg = g.createLinearGradient(pt.x, pt.y, pt.x + sway, pt.y + fLen);
      fg.addColorStop(0, 'rgba(255,252,220,0.95)'); fg.addColorStop(0.32, 'rgba(255,145,42,0.85)');
      fg.addColorStop(0.75, 'rgba(235,58,24,0.45)'); fg.addColorStop(1, 'rgba(0,0,0,0)');
      g.fillStyle = fg; g.beginPath(); g.moveTo(pt.x - pt.r * 0.58, pt.y);
      g.quadraticCurveTo(pt.x + sway * 0.5, pt.y + fLen * 0.5, pt.x + sway, pt.y + fLen);
      g.quadraticCurveTo(pt.x + pt.r * 0.35, pt.y + fLen * 0.45, pt.x + pt.r * 0.58, pt.y); g.closePath(); g.fill();
    }
    g.restore();
  });
  if (hpPct < 0.45 && Math.sin(time * 19) > -0.15) {
    const a = active[Math.floor(time * 7) % active.length], b = active[(Math.floor(time * 7) + 1) % active.length];
    if (a && b) {
      g.save(); g.globalCompositeOperation = 'lighter';
      [2.0, 0.8].forEach((w, pass) => {
        g.strokeStyle = pass ? '#ffffff' : '#6ee7ff'; g.globalAlpha = pass ? 0.9 : 0.65; g.lineWidth = w;
        g.beginPath(); g.moveTo(a.x, a.y);
        for (let k = 1; k < 5; k++) { const f = k / 5; g.lineTo(a.x + (b.x - a.x) * f + Math.sin(time * 55 + k * 7.3) * 3.2, a.y + (b.y - a.y) * f + Math.cos(time * 49 + k * 5.1) * 3.2); }
        g.lineTo(b.x, b.y); g.stroke();
      });
      g.restore();
    }
  }
  if (hpPct < 0.2) {
    const critP = 0.5 + Math.sin(time * 12) * 0.5, core = active[active.length - 1];
    g.save(); g.globalCompositeOperation = 'lighter';
    const rg = g.createRadialGradient(core.x, core.y, 0, core.x, core.y, core.r * 3.2);
    rg.addColorStop(0, `rgba(255,110,65,${0.42 + critP * 0.35})`); rg.addColorStop(1, 'rgba(0,0,0,0)');
    g.fillStyle = rg; g.beginPath(); g.arc(core.x, core.y, core.r * 3.2, 0, 7); g.fill(); g.restore();
  }
}

/* Pass 2 Living Station FX (chase lights, pulsing silos, dome spill, radar pulse) */
function drawLivingStationFX(g, d, team, time) {
  const te = TEAMS[team].e;
  if (d.chase) {
    g.save(); g.globalCompositeOperation = 'lighter';
    const n = d.chase.ys.length, activeIdx = Math.floor(time * 5.2) % n;
    d.chase.ys.forEach((y, idx) => {
      const dist = (idx - activeIdx + n) % n, a = dist === 0 ? 0.95 : dist === n - 1 ? 0.35 : 0.1;
      d.chase.xs.forEach(x => {
        const gr = g.createRadialGradient(x, y, 0, x, y, 2.6);
        gr.addColorStop(0, `rgba(255,255,255,${a})`); gr.addColorStop(0.4, te); gr.addColorStop(1, 'rgba(0,0,0,0)');
        g.globalAlpha = a; g.fillStyle = gr; g.fillRect(x - 2.6, y - 2.6, 5.2, 5.2);
      });
    });
    g.restore();
  }
  if (d.id === 'miningdock') {
    g.save(); g.globalCompositeOperation = 'lighter';
    const pul = 0.55 + Math.sin(time * 3.2) * 0.45;
    [[-6, 2], [6, 2]].forEach(([x, y]) => {
      const gr = g.createRadialGradient(x, y, 0, x, y, 6);
      gr.addColorStop(0, `rgba(255,195,95,${0.45 * pul})`); gr.addColorStop(1, 'rgba(0,0,0,0)');
      g.fillStyle = gr; g.beginPath(); g.arc(x, y, 6, 0, 7); g.fill();
    });
    g.restore();
  } else if (d.id === 'outpost') {
    g.save(); g.globalCompositeOperation = 'lighter';
    const k = (time * 0.55) % 1;
    g.strokeStyle = '#7fe3ff'; g.globalAlpha = (1 - k) * 0.5; g.lineWidth = 0.8;
    g.beginPath(); g.arc(4.2, -4.2, 2 + k * 18, 0, 7); g.stroke();
    g.restore();
  }
}

function drawAssembly(g, d, team, x, y, s, rot, p, time) {
  const k = Math.max(0, Math.min(1, p)), bk = bake(d, team, s * DPR * (window.R2.res || 1)), b = bk.b, kk = s / bk.sb;
  const ix = (-b.hw - bk.pad) * s, iy = (b.top - bk.pad) * s, iw = bk.w * kk, ih = bk.h * kk, te = TEAMS[team].e;
  g.save(); g.translate(x, y); g.rotate(rot);
  g.globalAlpha = 0.1 + k * 0.45; g.drawImage(bk.cv, ix, iy, iw, ih);
  g.globalCompositeOperation = 'lighter'; g.globalAlpha = 0.07 + 0.1 * (1 - k); g.drawImage(bk.wh, ix, iy, iw, ih);
  const top = b.top * s, bot = b.bot * s, hw = b.hw * s, sy = bot - (bot - top) * ((time * 0.45) % 1);
  g.globalAlpha = 0.55; g.fillStyle = te; g.fillRect(-hw, sy - 0.5, hw * 2, 1); g.globalAlpha = 0.12; g.fillRect(-hw, sy, hw * 2, 6);
  g.globalAlpha = 0.5; g.strokeStyle = te; g.lineWidth = 1; const c = Math.min(8, hw * 0.4);
  [[-hw, top, 1, 1], [hw, top, -1, 1], [-hw, bot, 1, -1], [hw, bot, -1, -1]].forEach(([cx, cy, sx, sy2]) => { g.beginPath(); g.moveTo(cx + sx * c, cy); g.lineTo(cx, cy); g.lineTo(cx, cy + sy2 * c); g.stroke(); });
  g.globalAlpha = 0.8; g.fillStyle = te; g.fillRect(-hw, bot + 4, hw * 2 * k, 1.4); g.globalAlpha = 0.2; g.fillRect(-hw, bot + 4, hw * 2, 1.4);
  g.restore();
}
function drawOrb(g, x, y, r, time) {
  g.save(); g.translate(x, y); g.globalCompositeOperation = 'lighter'; const p = 0.75 + Math.sin(time * 5) * 0.15;
  const gr = g.createRadialGradient(0, 0, 0, 0, 0, r * 1.9); gr.addColorStop(0, `rgba(230,240,255,${p})`); gr.addColorStop(0.35, `rgba(150,180,255,${p * 0.7})`); gr.addColorStop(1, 'rgba(0,0,0,0)');
  g.fillStyle = gr; g.beginPath(); g.arc(0, 0, r * 1.9, 0, 7); g.fill();
  g.globalCompositeOperation = 'source-over'; g.strokeStyle = '#9aa6b6'; g.lineWidth = Math.max(0.35, r * 0.16); g.beginPath(); g.arc(0, 0, r, 0, 7); g.stroke();
  g.strokeStyle = '#d8e0ea'; g.lineWidth = Math.max(0.3, r * 0.12);
  g.save(); g.rotate(time * 1.6); g.beginPath(); g.ellipse(0, 0, r, r * 0.35, 0, 0, 7); g.stroke(); g.restore();
  g.save(); g.rotate(-time * 1.1 + 1); g.beginPath(); g.ellipse(0, 0, r, r * 0.35, 0, 0, 7); g.stroke(); g.restore();
  g.fillStyle = '#ffffff'; g.beginPath(); g.arc(0, 0, r * 0.32, 0, 7); g.fill(); g.restore();
}
function tickTurrets(e, dt) { if (!e.ts) return; e.ts.forEach(s => { if (!s) return; s.r = Math.max(0, (s.r || 0) - dt * 3); s.f = Math.max(0, (s.f || 0) - dt * 5); }); }

function drawShip(g, d, team, x, y, s, rot = 0, angs = null, time = 0, o = {}) {
  const bk = bake(d, team, s * DPR * (window.R2.res || 1)), b = bk.b, k = s / bk.sb;
  const ix = (-b.hw - bk.pad) * s, iy = (b.top - bk.pad) * s, iw = bk.w * k, ih = bk.h * k;
  const alpha = o.alpha == null ? 1 : o.alpha, hpPct = o.hpPct == null ? 1 : o.hpPct;
  if (o.shadow !== false) {
    const so = o.shadowOff || [2 + s * 3, 3.5 + s * 5];
    g.save(); g.globalAlpha = 0.42 * alpha; g.translate(x + so[0], y + so[1]); g.rotate(rot); g.drawImage(bk.sh, ix, iy, iw, ih); g.restore();
  }
  g.save(); g.translate(x, y); g.rotate(rot); g.globalAlpha = alpha;
  // Pass 1 live hull banking tilt
  if (o.bank) g.scale(1 - Math.abs(o.bank) * 0.12, 1);

  const thrust = o.thrust == null ? 1 : o.thrust;
  if (thrust > 0 && d.engines && d.engines.length) {
    g.globalCompositeOperation = 'lighter'; const te = TEAMS[team].e;
    d.engines.forEach((e, i) => {
      const misfire = (hpPct < 0.2 && Math.sin(time * 43 + i * 3.1) > 0.15) ? 0.14 : 1;
      const ex = e[0] * s, ey = e[1] * s, ew = e[2] * s, Lf = ew * (4 + Math.sin(time * 31 + i * 1.7) * 0.7 + Math.sin(time * 13 + i) * 0.4) * thrust * misfire;
      const gr = g.createLinearGradient(0, ey, 0, ey + Lf);
      gr.addColorStop(0, 'rgba(255,255,255,.95)'); gr.addColorStop(0.22, te); gr.addColorStop(1, 'rgba(0,0,0,0)');
      g.fillStyle = gr; g.beginPath(); g.moveTo(ex - ew * 0.95, ey); g.lineTo(ex + ew * 0.95, ey); g.lineTo(ex + ew * 0.22, ey + Lf); g.lineTo(ex - ew * 0.22, ey + Lf); g.closePath(); g.fill();
      const hr = ew * 2.6, hg = g.createRadialGradient(ex, ey + ew * 0.6, 0, ex, ey + ew * 0.6, hr);
      hg.addColorStop(0, te + '66'); hg.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = hg; g.fillRect(ex - hr, ey + ew * 0.6 - hr, hr * 2, hr * 2);
    });
    g.globalCompositeOperation = 'source-over';
  }
  g.drawImage(bk.cv, ix, iy, iw, ih);
  if (d.orb && o.orb !== false) { g.save(); g.scale(s, s); drawOrb(g, d.orb[0], d.orb[1], d.orb[2], time); g.restore(); }
  if (o.flash > 0) { g.globalAlpha = Math.min(1, o.flash) * 0.6 * alpha; g.drawImage(bk.wh, ix, iy, iw, ih); g.globalAlpha = alpha; }
  if (d.turrets && d.turrets.length) {
    g.save(); g.scale(s, s);
    d.turrets.forEach((t, i) => drawTurret(g, t, (angs ? angs[i] : -Math.PI / 2) - rot, team, s, o.ts && o.ts[i]));
    g.restore();
  }
  // High-Visibility On-Hull Battle Damage + Living Station FX
  if (hpPct < 0.75) { g.save(); g.scale(s, s); drawHullDamage(g, d, hpPct, time); g.restore(); }
  if (!(d.engines && d.engines.length)) { g.save(); g.scale(s, s); drawLivingStationFX(g, d, team, time); g.restore(); }

  if (d.rays) {
    g.save(); g.scale(s, s); g.globalCompositeOperation = 'lighter';
    d.rays.forEach((r, i) => {
      const [x1, y1, x2, y2] = r, vert = (y2 - y1) > (x2 - x1), fl = 0.5 + Math.sin(time * 7 + i * 2) * 0.15 + Math.sin(time * 23 + i) * 0.08, flash = (o.rayFlash && o.rayFlash[i]) || 0;
      g.fillStyle = `rgba(127,227,255,${0.26 * fl + flash * 0.4})`; g.fillRect(x1, y1, x2 - x1, y2 - y1);
      g.strokeStyle = `rgba(170,240,255,${0.55 * fl + flash * 0.4})`; g.lineWidth = 0.35; g.strokeRect(x1, y1, x2 - x1, y2 - y1);
      const kk = (time * 0.8 + i * 0.37) % 1; g.fillStyle = 'rgba(235,255,255,.75)';
      if (vert) g.fillRect(x1 - 0.3, y1 + (y2 - y1) * kk, x2 - x1 + 0.6, 0.5); else g.fillRect(x1 + (x2 - x1) * kk, y1 - 0.3, 0.5, y2 - y1 + 0.6);
    });
    g.globalCompositeOperation = 'source-over'; g.restore();
  }
  if (o.nav !== false) {
    const ph = (time * 0.75 + (hash(d.id) % 100) / 100) % 1;
    if (ph < 0.1) {
      const a = 1 - ph / 0.1; g.globalCompositeOperation = 'lighter';
      (d.lights ? d.lights.map((l, i) => [l[0], l[1], i % 2 ? '#45ff8a' : '#ff4b4b']) : navLights(d)).forEach(n => {
        const nx = n[0] * s, ny = n[1] * s, r = Math.max(2.2, s * 1.8);
        const gr = g.createRadialGradient(nx, ny, 0, nx, ny, r * 2.2);
        gr.addColorStop(0, '#ffffff'); gr.addColorStop(0.25, n[2]); gr.addColorStop(1, 'rgba(0,0,0,0)');
        g.globalAlpha = a * alpha; g.fillStyle = gr; g.fillRect(nx - r * 2.2, ny - r * 2.2, r * 4.4, r * 4.4);
      });
      g.globalCompositeOperation = 'source-over';
    }
  }
  g.restore();
}

/* ---------- asteroids & nebula (unchanged API) ---------- */
function bakeRock(seed, r, ore) {
  const RS = DPR * (window.R2 && window.R2.res || 1), key = 'rock|' + seed + '|' + Math.round(r * RS) + '|' + ore;
  const cached=cacheGet(key);if(cached)return cached;
  const sz = Math.ceil(r * 2.6 * RS), cv = mkCanvas(sz, sz), g = cv.getContext('2d'), rng = seeded(seed * 7919 + 3);
  g.setTransform(RS, 0, 0, RS, sz / 2, sz / 2);
  const n = 9 + (rng() * 5 | 0), pts = [];
  for (let i = 0; i < n; i++) { const a = i / n * Math.PI * 2, rr = r * (0.72 + rng() * 0.34); pts.push([Math.cos(a) * rr, Math.sin(a) * rr * (0.8 + rng() * 0.2)]); }
  const path = () => { g.beginPath(); pts.forEach((p, i) => i ? g.lineTo(p[0], p[1]) : g.moveTo(p[0], p[1])); g.closePath(); };
  path(); g.fillStyle = '#07090c'; g.lineWidth = 1.4; g.strokeStyle = '#07090c'; g.fill(); g.stroke();
  path(); g.fillStyle = litGrad(g, [-r, -r, r, r], ore ? ['#9a8d7c', '#5d544a', '#221e1a'] : ['#8f8a84', '#55504b', '#1e1c1a']); g.fill();
  g.save(); path(); g.clip();
  for (let i = 0; i < 4 + r / 3; i++) { const cx = (rng() - 0.5) * r * 1.4, cy = (rng() - 0.5) * r * 1.2, cr = r * (0.1 + rng() * 0.18); g.fillStyle = 'rgba(0,0,0,.28)'; g.beginPath(); g.arc(cx, cy, cr, 0, 7); g.fill(); }
  if (ore) { g.globalCompositeOperation = 'lighter'; for (let i = 0; i < 3 + r / 4; i++) { const cx = (rng() - 0.5) * r * 1.3, cy = (rng() - 0.5) * r * 1.1, len = r * (0.2 + rng() * 0.35), a = rng() * Math.PI; g.strokeStyle = 'rgba(255,179,71,.85)'; g.lineWidth = 0.9 + rng(); g.beginPath(); g.moveTo(cx, cy); g.lineTo(cx + Math.cos(a) * len, cy + Math.sin(a) * len); g.stroke(); } }
  g.restore(); g.lineWidth = 1.6; g.strokeStyle = 'rgba(0,0,0,.35)'; path(); g.stroke();
  const out = { cv, r, sz: sz / RS }; cacheSet(key, out); return out;
}
function drawRock(g, seed, x, y, r, ore, rot) { const rk = bakeRock(seed, r, ore); g.save(); g.translate(x, y); g.rotate(rot || 0); g.drawImage(rk.cv, -rk.sz / 2, -rk.sz / 2, rk.sz, rk.sz); g.restore(); }
function bakeNebula(w, h, seed = 7, o = {}) {
  const key = 'neb|' + w + '|' + h + '|' + seed + '|' + (o.planet ? 1 : 0); const cached=cacheGet(key);if(cached)return cached;
  const cv = mkCanvas(Math.ceil(w * DPR), Math.ceil(h * DPR)), g = cv.getContext('2d'), rng = seeded(seed); g.setTransform(DPR, 0, 0, DPR, 0, 0);
  g.fillStyle = '#04060b'; g.fillRect(0, 0, w, h);
  const blobs = [['48,24,110', 0.5], ['14,64,92', 0.45], ['92,26,84', 0.3], ['30,40,120', 0.35], ['10,80,90', 0.25]];
  for (let i = 0; i < 9; i++) { const c = blobs[i % blobs.length], x = rng() * w, y = rng() * h, r = Math.max(w, h) * (0.18 + rng() * 0.32); const gr = g.createRadialGradient(x, y, 0, x, y, r); gr.addColorStop(0, `rgba(${c[0]},${c[1] * 0.42})`); gr.addColorStop(0.6, `rgba(${c[0]},${c[1] * 0.14})`); gr.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = gr; g.fillRect(0, 0, w, h); }
  const N = w * h / 260 | 0; for (let i = 0; i < N; i++) { const x = rng() * w, y = rng() * h, b = rng(); g.fillStyle = `rgba(${b < 0.15 ? '255,220,190' : b > 0.85 ? '180,210,255' : '230,235,255'},${0.08 + rng() * 0.4})`; const s = rng() < 0.97 ? 0.7 : 1.3; g.fillRect(x, y, s, s); }
  const out = { cv, w, h }; cacheSet(key,out); return out;
}
window.R2 = { res: 1, drawOrb, drawAssembly, tickTurrets, drawHullDamage, DPR, TEAMS, WC, TL, bounds, bake, drawShip, drawTurret, drawRock, bakeNebula, seeded, hash, rnd, mkCanvas };