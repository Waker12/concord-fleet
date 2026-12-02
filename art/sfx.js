/* Upgraded Web Audio SFX Synth: Master DynamicsCompressorNode + Per-Sound Voice Limiter
   + ±8% pitch / ±10% filter variation. Drop-in replacement preserving all window.SFX methods. */
"use strict";
let AC = null, master, verb, nb;
const voiceLast = {}, voiceCount = {};

function audio() {
  if (!AC) {
    try { AC = new (window.AudioContext || window.webkitAudioContext)(); } catch (e) { return null; }
    const comp = AC.createDynamicsCompressor();
    comp.threshold.value = -16; comp.knee.value = 18; comp.ratio.value = 6;
    comp.attack.value = 0.002; comp.release.value = 0.22;
    master = AC.createGain(); master.gain.value = 0.55; master.connect(comp); comp.connect(AC.destination);
    const conv = AC.createConvolver(), len = Math.floor(AC.sampleRate * 1.6), ir = AC.createBuffer(2, len, AC.sampleRate);
    for (let c = 0; c < 2; c++) {
      const d = ir.getChannelData(c);
      for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 2.7) * (i < AC.sampleRate * 0.01 ? i / (AC.sampleRate * 0.01) : 1);
    }
    conv.buffer = ir; verb = AC.createGain(); verb.gain.value = 0.28; verb.connect(conv); conv.connect(comp);
    nb = AC.createBuffer(1, AC.sampleRate * 2, AC.sampleRate);
    const d = nb.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
  }
  if (AC.state === 'suspended') AC.resume();
  return AC;
}
const vary = (v, p = 0.08) => v * (1 + (Math.random() * 2 - 1) * p);
const pick = a => a[Math.random() * a.length | 0];
function allowVoice(name, minGap = 0.04, maxActive = 4, dur = 0.35) {
  if (!AC) return false;
  const now = AC.currentTime;
  if (now - (voiceLast[name] || 0) < minGap) return false;
  if ((voiceCount[name] || 0) >= maxActive) return false;
  voiceLast[name] = now; voiceCount[name] = (voiceCount[name] || 0) + 1;
  setTimeout(() => { voiceCount[name] = Math.max(0, (voiceCount[name] || 1) - 1); }, dur * 1000);
  return true;
}
function route(node, wet) { node.connect(master); if (wet > 0) { const s = AC.createGain(); s.gain.value = wet; node.connect(s); s.connect(verb); } }
function envG(t, vol, dur, att = 0.004) {
  const g = AC.createGain(); g.gain.setValueAtTime(0.0001, t);
  g.gain.exponentialRampToValueAtTime(Math.max(vol, 0.0002), t + att);
  g.gain.exponentialRampToValueAtTime(0.0001, t + dur); return g;
}
function filt(type, f0, f1, dur, q, t) {
  const f = AC.createBiquadFilter(); f.type = type; f.frequency.setValueAtTime(vary(f0, 0.1), t);
  if (f1 !== f0) f.frequency.exponentialRampToValueAtTime(Math.max(20, vary(f1, 0.1)), t + dur);
  f.Q.value = q || 1; return f;
}
function osc(type, f0, f1, dur, vol, o = {}) {
  if (!AC) return; const t = AC.currentTime + (o.t0 || 0), v = AC.createOscillator(), g = envG(t, vol, dur, o.att);
  v.type = type; v.frequency.setValueAtTime(vary(f0, 0.08), t); v.frequency.exponentialRampToValueAtTime(Math.max(1, vary(f1, 0.08)), t + dur);
  if (o.vib) { const l = AC.createOscillator(), lg = AC.createGain(); l.frequency.value = o.vib[0]; lg.gain.value = o.vib[1]; l.connect(lg); lg.connect(v.frequency); l.start(t); l.stop(t + dur + 0.05); }
  let n = v; if (o.lp) { const f = filt('lowpass', o.lp, o.lp2 || o.lp, dur, o.q, t); n.connect(f); n = f; }
  if (o.hp) { const f = filt('highpass', o.hp, o.hp, dur, 1, t); n.connect(f); n = f; }
  n.connect(g); route(g, o.wet ?? 0.2); v.start(t); v.stop(t + dur + 0.05);
}
function nz(dur, vol, o = {}) {
  if (!AC) return; const t = AC.currentTime + (o.t0 || 0), s = AC.createBufferSource(), g = envG(t, vol, dur, o.att);
  const f = filt(o.type || 'lowpass', o.f0 || 2000, o.f1 || o.f0 || 2000, dur, o.q, t);
  s.buffer = nb; s.connect(f); f.connect(g); route(g, o.wet ?? 0.2); s.start(t, Math.random() * 1.5); s.stop(t + dur + 0.05);
}
function fm(fc, ratio, index, dur, vol, o = {}) {
  if (!AC) return; const t = AC.currentTime + (o.t0 || 0), c = AC.createOscillator(), m = AC.createOscillator(), mg = AC.createGain(), g = envG(t, vol, dur, o.att || 0.002);
  const baseF = vary(fc, 0.08); c.frequency.setValueAtTime(baseF, t); if (o.f1) c.frequency.exponentialRampToValueAtTime(vary(o.f1, 0.08), t + dur);
  m.frequency.setValueAtTime(baseF * ratio, t); mg.gain.setValueAtTime(baseF * index, t); mg.gain.exponentialRampToValueAtTime(baseF * 0.01, t + dur);
  m.connect(mg); mg.connect(c.frequency); c.connect(g); route(g, o.wet ?? 0.35); c.start(t); m.start(t); c.stop(t + dur + 0.05); m.stop(t + dur + 0.05);
}
function sustain(dur, o) {
  if (!AC) return null; const t = AC.currentTime, g = AC.createGain();
  g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(o.vol, t + (o.att || 0.06));
  g.gain.setValueAtTime(o.vol, t + dur); g.gain.exponentialRampToValueAtTime(0.0001, t + dur + (o.rel || 0.2));
  route(g, o.wet ?? 0.25); return { t, g };
}
const crackle = (n, dur, vol, t0 = 0, f = 3000) => { for (let i = 0; i < n; i++) nz(0.025, vol * Math.random(), { t0: t0 + Math.random() * dur, type: 'bandpass', f0: vary(f, 0.4), q: 3, wet: 0.3 }); };

const SFX = {
  pew() { if (!allowVoice('pew', 0.04, 4, 0.1)) return; pick([() => osc('square', 1700, 420, 0.08, 0.05, { lp: 3800 }), () => { osc('sawtooth', 2100, 600, 0.07, 0.045, { lp: 4200 }); nz(0.02, 0.04, { type: 'highpass', f0: 5000 }); }, () => fm(1300, 1.41, 3, 0.08, 0.045, { f1: 500, wet: 0.15 })])(); },
  laser() { if (!allowVoice('laser', 0.05, 4, 0.2)) return; pick([() => { osc('sawtooth', 1500, 300, 0.16, 0.07, { lp: 3000, q: 4 }); osc('sine', 3000, 900, 0.05, 0.03); }, () => { fm(900, 1.5, 6, 0.18, 0.07, { f1: 260 }); nz(0.03, 0.05, { type: 'highpass', f0: 4000 }); }, () => { osc('triangle', 2000, 480, 0.14, 0.09, { vib: [38, 90] }); }])(); },
  railCharge(dur = 0.42) { const d = Math.max(0.15, dur); osc('sine', 240, 2400, d, 0.035, { vib: [24, 40], wet: 0.1 }); nz(d, 0.018, { type: 'bandpass', f0: 2000, f1: 7000, q: 6, att: d * 0.8, wet: 0.05 }); },
  railFire() { if (!allowVoice('rail', 0.08, 3, 0.6)) return; const zf = pick([3800, 4400, 5200]); nz(0.045, 0.52, { type: 'highpass', f0: 7000, f1: 2500, wet: 0.1 }); nz(0.5, 0.16, { type: 'bandpass', f0: zf, f1: zf * 0.6, q: 22, wet: 0.5 }); fm(pick([1600, 1900, 2300]), 2.76, 7, 0.55, 0.06, { wet: 0.55 }); osc('sine', 260, 60, 0.12, 0.14, { wet: 0.1 }); crackle(4, 0.25, 0.08, 0.03, 6000); },
  batteryCharge(dur = 0.5, laser) { osc(laser ? 'sawtooth' : 'triangle', 320, laser ? 1600 : 900, dur, 0.03, { lp: 2600, vib: [18, 30], wet: 0.15 }); },
  batteryFire(laser, w = 1) { if (!allowVoice('battery', 0.05, 4, 0.45)) return; if (laser) { osc('sawtooth', 900, 180, 0.3, 0.1, { lp: 3200, q: 7, wet: 0.35 }); osc('sine', 120, 40, 0.3, 0.25, { wet: 0.1 }); } else { osc('sawtooth', 520, 80, 0.34, 0.12, { lp: 1600, q: 7, wet: 0.35 }); nz(0.14, 0.28, { type: 'bandpass', f0: 2400, f1: 420, q: 2, wet: 0.3 }); osc('sine', 84, 28, 0.44, 0.36, { wet: 0.12 }); } nz(0.5, 0.07, { type: 'lowpass', f0: 1200, f1: 120, wet: 0.65, t0: 0.03 }); },
  flakFire() { if (!allowVoice('flakF', 0.05, 4, 0.15)) return; osc('sine', 165, 52, 0.11, 0.2); },
  flakBurst() { if (!allowVoice('flakB', 0.06, 4, 0.3)) return; nz(0.26, 0.3, { type: 'lowpass', f0: 1300, f1: 160, wet: 0.35 }); osc('sine', 120, 40, 0.2, 0.2); crackle(4, 0.22, 0.1, 0.02, 2500); },
  pd() { if (!allowVoice('pd', 0.04, 4, 0.06)) return; osc('square', 2900, 1900, 0.022, 0.02, { lp: 5800, wet: 0.05 }); },
  launch() { if (!allowVoice('launch', 0.06, 4, 0.45)) return; nz(0.42, 0.18, { type: 'bandpass', f0: 500, f1: 3200, q: 2.5, wet: 0.3 }); osc('sawtooth', 90, 160, 0.4, 0.05, { lp: 500 }); },
  boom() { if (!allowVoice('boom', 0.08, 3, 0.65)) return; nz(0.65, 0.52, { type: 'lowpass', f0: 1500, f1: 110, wet: 0.45 }); osc('sine', 80, 26, 0.5, 0.42, { wet: 0.1 }); crackle(5, 0.45, 0.1, 0.05, 2200); },
  pop() { if (!allowVoice('pop', 0.04, 4, 0.12)) return; nz(0.1, 0.16, { type: 'highpass', f0: 3200, f1: 1300, wet: 0.3 }); osc('sine', 300, 80, 0.08, 0.06); },
  zap() { if (!allowVoice('zap', 0.04, 4, 0.08)) return; nz(0.06, 0.06, { type: 'bandpass', f0: 4200, f1: 2400, q: 5, wet: 0.2 }); },
  hitHull() { if (!allowVoice('hit', 0.04, 4, 0.15)) return; nz(0.08, 0.16, { type: 'bandpass', f0: 1800, f1: 600, q: 3 }); fm(900, 2.3, 4, 0.15, 0.03); },
  hitM() { if (!allowVoice('hitM', 0.05, 4, 0.15)) return; nz(0.09, 0.2, { type: 'bandpass', f0: 1400, f1: 500, q: 2, wet: 0.25 }); osc('sine', 180, 60, 0.1, 0.12); },
  hitL() { if (!allowVoice('hitL', 0.07, 3, 0.35)) return; nz(0.22, 0.32, { type: 'lowpass', f0: 1800, f1: 150, wet: 0.4 }); osc('sine', 95, 32, 0.3, 0.3); crackle(4, 0.2, 0.08, 0.03, 2500); },
  beam(dur = 1.8) { if (!AC || !allowVoice('beam', 0.2, 2, dur)) return; const S = sustain(dur, { vol: 0.11, att: 0.08, rel: 0.25, wet: 0.35 }), t = S.t; osc('sine', 280, 1500, 0.2, 0.07, { wet: 0.3 }); const bp = AC.createBiquadFilter(); bp.type = 'bandpass'; bp.Q.value = 7; bp.frequency.setValueAtTime(600, t); bp.frequency.exponentialRampToValueAtTime(2200, t + dur); const base = vary(104, 0.05); [[base, 'sawtooth'], [base * 1.5, 'sawtooth'], [base * 0.5, 'sine']].forEach(([f, ty], i) => { const o = AC.createOscillator(); o.type = ty; o.frequency.setValueAtTime(f, t); o.frequency.linearRampToValueAtTime(f * 1.18, t + dur); const g = AC.createGain(); g.gain.value = [0.5, 0.35, 0.9][i]; o.connect(g); g.connect(i === 2 ? S.g : bp); o.start(t); o.stop(t + dur + 0.3); }); bp.connect(S.g); },
  heal() { if (!allowVoice('heal', 0.15, 3, 0.5)) return; const a = pick([523, 587, 659, 784, 880, 1047]); osc('sine', a, a, 0.5, 0.07, { wet: 0.5 }); osc('sine', a * 1.5, a * 1.5, 0.45, 0.04, { t0: 0.09, wet: 0.5 }); },
  mine(dur = 2.2) { if (!AC || !allowVoice('mine', 0.3, 2, dur)) return; const S = sustain(dur, { vol: 0.06, wet: 0.15 }), t = S.t; [55, 82.4].forEach(f => { const o = AC.createOscillator(); o.type = 'sawtooth'; o.frequency.value = vary(f, 0.03); const lp = AC.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 420; o.connect(lp); lp.connect(S.g); o.start(t); o.stop(t + dur + 0.3); }); },
  drone() { if (!allowVoice('drone', 0.04, 4, 0.06)) return; osc('square', 2400, 1000, 0.05, 0.025, { lp: 4500 }); },
  clunk() { if (!allowVoice('clunk', 0.05, 4, 0.1)) return; osc('square', 200, 80, 0.08, 0.08, { lp: 700 }); nz(0.08, 0.1, { type: 'lowpass', f0: 1200, f1: 300 }); },
  shieldBreak() { if (!allowVoice('shBrk', 0.15, 2, 0.4)) return; for (let i = 0; i < 6; i++) fm(3000, 2.9, 2, 0.25, 0.03, { t0: i * 0.025, wet: 0.5 }); nz(0.35, 0.2, { type: 'highpass', f0: 5000, f1: 1200, wet: 0.4 }); osc('sine', 260, 80, 0.3, 0.12); },
  deathS() { if (!allowVoice('dS', 0.05, 4, 0.25)) return; nz(0.14, 0.32, { type: 'bandpass', f0: 1800, f1: 300, q: 2, wet: 0.3 }); osc('sine', 200, 50, 0.2, 0.16); },
  deathM() { SFX.boom(); },
  deathL() { if (!allowVoice('dL', 0.3, 2, 1.8)) return; [0, 0.18, 0.34, 0.5].forEach((t, i) => { nz(0.3, 0.28, { t0: t, type: 'lowpass', f0: 1800, f1: 200, wet: 0.4 }); osc('sine', 120 - i * 12, 40, 0.3, 0.24, { t0: t }); }); nz(1.6, 0.65, { t0: 0.75, type: 'lowpass', f0: 1200, f1: 45, wet: 0.6 }); osc('sine', 58, 18, 1.5, 0.65, { t0: 0.75 }); crackle(10, 1.2, 0.12, 0.9, 1800); },
  launchShip() { nz(0.5, 0.18, { type: 'bandpass', f0: 260, f1: 1600, q: 1.6, wet: 0.4 }); osc('sine', 80, 170, 0.35, 0.15); },
  build() { osc('square', 660, 660, 0.04, 0.035, { lp: 2000 }); osc('square', 990, 990, 0.05, 0.035, { t0: 0.07, lp: 2000 }); },
  refit() { [0, 1, 2, 3].forEach(i => osc('sine', 440 * Math.pow(1.26, i), 440 * Math.pow(1.26, i), 0.25, 0.05, { t0: i * 0.07, wet: 0.6 })); },
  tap() { osc('sine', 880, 660, 0.05, 0.05, { wet: 0.1 }); },
  spinal() { osc('sine', 55, 720, 0.9, 0.12, { vib: [12, 20], wet: 0.2 }); nz(0.2, 0.75, { t0: 0.9, type: 'highpass', f0: 2500, f1: 700, wet: 0.3 }); osc('sine', 52, 20, 1.2, 0.58, { t0: 0.9 }); },
  presence(level) { if (!AC) return; if (!SFX._pr) { const g = AC.createGain(); g.gain.value = 0; const lp = AC.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 180; [36.7, 55, 73.6].forEach((f, i) => { const o = AC.createOscillator(); o.type = i ? 'sawtooth' : 'sine'; o.frequency.value = f; o.connect(lp); o.start(); }); lp.connect(g); route(g, 0.5); SFX._pr = g; } SFX._pr.gain.setTargetAtTime(Math.min(0.09, level * 0.06), AC.currentTime, 0.6); },
  warpIn(d = 2) { nz(d, 0.16, { type: 'bandpass', f0: 120, f1: 4200, q: 3, att: d * 0.85, wet: 0.6 }); osc('sine', 60, 900, d, 0.09, { att: d * 0.8, wet: 0.5 }); },
  warpBoom() { nz(0.12, 0.55, { type: 'highpass', f0: 3000, f1: 800, wet: 0.3 }); osc('sine', 70, 24, 0.9, 0.55, { wet: 0.3 }); },
  waveCharge(d = 1.6) { [1, 1.25, 1.5].forEach((m, i) => osc('triangle', 180 * m, 520 * m, d, 0.03, { t0: i * 0.08, wet: 0.4 })); },
  waveFire() { osc('sawtooth', 420, 70, 0.5, 0.2, { lp: 2200, lp2: 300, q: 5, wet: 0.5 }); },
  plasma() { fm(320, 1.33, 6, 0.35, 0.08, { f1: 900, wet: 0.4 }); },
  ion() { for (let i = 0; i < 4; i++) nz(0.03, 0.12, { t0: i * 0.04, type: 'highpass', f0: 5000, f1: 2000, wet: 0.3 }); osc('square', 1200, 300, 0.25, 0.04, { vib: [40, 200], lp: 3000 }); },
  hammerCharge(d = 2.4) { osc('sawtooth', 40, 160, d, 0.12, { lp: 300, lp2: 900, q: 6, att: d * 0.7, wet: 0.4 }); },
  hammerFire() { nz(0.2, 0.8, { type: 'highpass', f0: 2500, f1: 500, wet: 0.3 }); osc('sine', 60, 18, 1.6, 0.75, { wet: 0.3 }); },
  cloak() { osc('sine', 1400, 300, 0.5, 0.04, { vib: [18, 60], wet: 0.6 }); },
  decloak() { osc('sine', 300, 1400, 0.4, 0.05, { vib: [18, 60], wet: 0.6 }); },
  klaxon() { [0, 0.42, 0.84].forEach(t => { osc('square', 620, 620, 0.18, 0.05, { t0: t, lp: 1800, wet: 0.4 }); osc('square', 465, 465, 0.18, 0.05, { t0: t + 0.2, lp: 1800, wet: 0.4 }); }); },
  horn(foe) { const b = foe ? 55 : 65.4; [1, 1.5, 2].forEach((m, i) => osc('sawtooth', b * m * 0.92, b * m, 1.8, [0.16, 0.1, 0.06][i], { t0: 0.05, lp: 300, lp2: 1400, q: 3, att: 0.25, wet: 0.55 })); },
  dome() { osc('triangle', 130, 200, 0.6, 0.08, { vib: [6, 6], wet: 0.6 }); }
};
SFX.flak = SFX.flakBurst;
window.SFX = SFX; window.audio = audio;