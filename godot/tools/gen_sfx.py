#!/usr/bin/env python3
"""Render the prototype's WebAudio synth recipes (art/sfx.js) to WAV takes for Godot.

Each sound gets several randomized takes (detune, variant pick) that Godot plays through an
AudioStreamRandomizer, so repeated fire never sounds identical. A short convolution reverb is
baked into each take (the in-game bus adds a little more room on top).

Usage: python3 godot/tools/gen_sfx.py      (needs numpy + scipy)
"""
import os, random, wave
import numpy as np
from scipy.signal import lfilter, fftconvolve

SR = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sfx")
rng = np.random.default_rng(7)
random.seed(7)

def vary(v, p=.07): return v * (1 + (random.random() * 2 - 1) * p)
def pick(a): return random.choice(a)

class Take:
    def __init__(self, length):
        self.dry = np.zeros(int(SR * length) + SR)
        self.wet = np.zeros_like(self.dry)
    def add(self, sig, t0, wet):
        i = int(t0 * SR); n = min(len(sig), len(self.dry) - i)
        if n <= 0: return
        self.dry[i:i + n] += sig[:n]
        if wet > 0: self.wet[i:i + n] += sig[:n] * wet

T = None  # current take

def env(n, vol, dur, att=.004):
    t = np.arange(n) / SR
    a = max(att, 1e-4)
    up = .0001 * (max(vol, .0002) / .0001) ** np.clip(t / a, 0, 1)
    dn = max(vol, .0002) * (.0001 / max(vol, .0002)) ** np.clip((t - a) / max(dur - a, 1e-3), 0, 1)
    return np.where(t < a, up, dn)

def sweep(f0, f1, n, dur):
    t = np.arange(n) / SR
    k = np.clip(t / max(dur, 1e-3), 0, 1)
    return f0 * (max(f1, 1) / f0) ** k

def biquad_coeffs(kind, f, q):
    f = min(max(f, 20), SR * .45)
    w = 2 * np.pi * f / SR; cs = np.cos(w); al = np.sin(w) / (2 * max(q, .1))
    if kind == 'lowpass':  b = [(1 - cs) / 2, 1 - cs, (1 - cs) / 2]
    elif kind == 'highpass': b = [(1 + cs) / 2, -(1 + cs), (1 + cs) / 2]
    else: b = [al, 0, -al]  # bandpass (constant 0 dB peak)
    a = [1 + al, -2 * cs, 1 - al]
    return np.array(b) / a[0], np.array(a) / a[0]

def filt(x, kind, f0, f1, dur, q=1):
    out = np.zeros_like(x); zi = np.zeros(2); B = 64
    fr = sweep(f0, f1 if f1 else f0, len(x), dur)
    for i in range(0, len(x), B):
        b, a = biquad_coeffs(kind, fr[i], q)
        out[i:i + B], zi = lfilter(b, a, x[i:i + B], zi=zi)
    return out

def wavef(kind, ph):
    if kind == 'sine': return np.sin(ph)
    if kind == 'square': return np.sign(np.sin(ph)) * .8
    if kind == 'sawtooth': return 2 * ((ph / (2 * np.pi)) % 1) - 1
    return 2 * np.abs(2 * ((ph / (2 * np.pi)) % 1) - 1) - 1  # triangle

def osc(kind, f0, f1, dur, vol, t0=0, lp=None, lp2=None, hp=None, q=1, wet=.2, att=.004, vib=None):
    n = int((dur + .05) * SR); f = sweep(f0, f1, n, dur)
    if vib: f = f + vib[1] * np.sin(2 * np.pi * vib[0] * np.arange(n) / SR)
    x = wavef(kind, np.cumsum(2 * np.pi * f / SR))
    if lp: x = filt(x, 'lowpass', lp, lp2 or lp, dur, q)
    if hp: x = filt(x, 'highpass', hp, hp, dur)
    T.add(x * env(n, vol, dur, att), t0, wet)

def nz(dur, vol, t0=0, type='lowpass', f0=2000, f1=None, q=1, att=.004, wet=.2):
    n = int((dur + .05) * SR); x = rng.uniform(-1, 1, n)
    x = filt(x, type, f0, f1 or f0, dur, q)
    T.add(x * env(n, vol, dur, att), t0, wet)

def fm(fc, ratio, index, dur, vol, t0=0, f1=None, wet=.35, att=.002):
    n = int((dur + .05) * SR); t = np.arange(n) / SR
    fcar = sweep(fc, f1, n, dur) if f1 else np.full(n, fc)
    idx = fc * index * ((.01 / index) ** np.clip(t / dur, 0, 1))
    mod = idx * np.sin(2 * np.pi * fc * ratio * t)
    x = np.sin(np.cumsum(2 * np.pi * (fcar + mod) / SR))
    T.add(x * env(n, vol, dur, att), t0, wet)

def crackle(n, dur, vol, t0=0, f=3000):
    for _ in range(n): nz(.025, vol * random.random(), t0=t0 + random.random() * dur, type='bandpass', f0=vary(f, .4), q=3, wet=.3)

def sustain_tone(dur, vol, parts, wet=.35, att=.08, rel=.25):
    """beam / mining hum: summed voices under one sustain envelope"""
    n = int((dur + rel + .05) * SR); t = np.arange(n) / SR
    g = np.where(t < att, t / att, np.where(t < dur, 1, np.clip(1 - (t - dur) / rel, 0, 1))) * vol
    x = sum(p(t) for p in parts)
    T.add(x * g, 0, wet)

# ---------------------------------------------------------------- recipes (from art/sfx.js)
def pew():
    pick([lambda: osc('square', vary(1700), vary(420), .08, .05, lp=3800),
          lambda: (osc('sawtooth', vary(2100), vary(600), .07, .045, lp=4200), nz(.02, .04, type='highpass', f0=5000)),
          lambda: fm(vary(1300), 1.41, 3, .08, .045, f1=500, wet=.15)])()
def laser():
    pick([lambda: (osc('sawtooth', vary(1500), vary(300), .16, .07, lp=3000, q=4), osc('sine', vary(3000), vary(900), .05, .03)),
          lambda: (fm(vary(900), 1.5, 6, .18, .07, f1=vary(260)), nz(.03, .05, type='highpass', f0=4000)),
          lambda: (osc('triangle', vary(2000), vary(480), .14, .09, vib=[38, 90]), osc('square', vary(1000), vary(300), .06, .025, lp=2000))])()
def battery_charge(dur=.55, las=False):
    osc('sawtooth' if las else 'triangle', vary(320), vary(1600 if las else 900), dur, .03, lp=2600, vib=[18, 30], wet=.15)
    nz(dur, .015, type='bandpass', f0=800, f1=3000, q=4, att=dur * .9, wet=.05)
def battery_fire(las=False, w=1.0):
    if w > 1.15 and not las:
        p = vary(1, .06) / (.75 + w * .25); L = .35 + w * .22
        osc('sawtooth', 480 * p, 70 * p, L, .1 + w * .02, lp=1400 / w, q=7, wet=.4); osc('square', 230 * p, 45 * p, L * .8, .07, lp=700)
        nz(.12 + w * .04, .28, type='bandpass', f0=2200 / w, f1=350, q=2, wet=.3); osc('sine', 78 * p / w * 1.3, 22, L + .25, .32 + w * .12, wet=.15)
        nz(.18, .25 * w / 2, type='lowpass', f0=500, f1=60, t0=.01); nz(.5 + w * .3, .07 + w * .03, type='lowpass', f0=1200, f1=80, wet=.75, t0=.03); return
    p = vary(1, .1)
    if las:
        osc('sawtooth', 900 * p, 180 * p, .3, .1, lp=3200, q=7, wet=.35); osc('square', 1800 * p, 400 * p, .12, .04, lp=4000); osc('sine', 120 * p, 40, .3, .25, wet=.1)
    else:
        osc('sawtooth', 560 * p, 95 * p, .3, .12, lp=1800, q=8, wet=.35); osc('square', 280 * p, 60 * p, .24, .08, lp=900)
        nz(.14, .3, type='bandpass', f0=2600, f1=500, q=2, wet=.3); osc('sine', 90 * p, 30, .42, .38, wet=.1)
    nz(.6, .07, type='lowpass', f0=1400, f1=150, wet=.7, t0=.03)
def flak_fire(): pick([lambda: osc('sine', vary(170), 55, .1, .22), lambda: (osc('sine', vary(140), 50, .12, .2), nz(.04, .1, type='bandpass', f0=1200, q=2))])()
def flak_burst(): nz(.26, .32, type='lowpass', f0=vary(1300), f1=160, wet=.35); osc('sine', vary(120), 40, .2, .22); crackle(5, .25, .12, .02, vary(2500, .3))
def pd(): osc('square', vary(2900, .15), vary(1900, .15), .02, .022, lp=6000, wet=.05)
def launch():
    pick([lambda: (nz(.42, .2, type='bandpass', f0=vary(500), f1=vary(3400), q=2.5, wet=.3), osc('sawtooth', vary(90), vary(160), .4, .05, lp=500)),
          lambda: (nz(.5, .18, type='bandpass', f0=vary(380), f1=vary(2600), q=3.5, wet=.35), nz(.08, .12, type='highpass', f0=3000))])()
def boom():
    v = pick([0, 1, 2]); nz(vary(.65), .55, type='lowpass', f0=vary([1500, 1100, 2000][v]), f1=110, wet=.45); osc('sine', vary([80, 65, 95][v]), 26, .5, .45, wet=.1); crackle(6, .5, .1, .05, 2200)
def pop(): nz(.1, .18, type='highpass', f0=vary(3200), f1=1300, wet=.3); osc('sine', vary(300), 80, .08, .06)
def zap(): pick([lambda: nz(.06, .06, type='bandpass', f0=vary(4200), f1=2400, q=5, wet=.2), lambda: fm(vary(2600), 3.1, 2, .06, .025, wet=.2)])()
def hit_hull(): nz(.08, .18, type='bandpass', f0=vary(1800), f1=600, q=3); fm(vary(900), 2.3, 4, .15, .03)
def beam(dur=2.6, base=104):
    base = vary(base, .05); osc('sine', vary(280), vary(1500), .2, .07, wet=.3)
    def voice(t):
        f = base * (1 + .18 * np.clip(t / dur, 0, 1)); ph = 2 * np.pi * np.cumsum(f) / SR
        x = .5 * wavef('sawtooth', ph) + .35 * wavef('sawtooth', ph * 1.502) + .15 * wavef('square', ph * 2.003)
        x = filt(x, 'bandpass', 600, 2200, dur, 7) * 3 + .9 * np.sin(ph * .5)
        return x * (1 + .35 * np.sin(2 * np.pi * vary(5.5) * t))
    sustain_tone(dur, .11, [voice]); crackle(int(dur * 14), dur, .06, .1, 5000); osc('sine', vary(1400), 180, .3, .05, t0=dur, wet=.4)
def heal():
    a = pick([523, 587, 659, 784, 880, 1047]); osc('sine', a, a, .5, .07, wet=.5); osc('sine', a * 1.5, a * 1.5, .45, .04, t0=.09, wet=.5); osc('triangle', a * 2, a * 2, .4, .025, t0=.18, wet=.6)
def mine(dur=3.5):
    def voice(t):
        x = sum(wavef('sawtooth', 2 * np.pi * vary(f, .03) * t) for f in (55, 82.4)); return filt(x, 'lowpass', 420, 420, dur)
    sustain_tone(dur, .06, [voice], wet=.15); crackle(int(dur * 10), dur, .08, .1, 1600)
def drone(): pick([lambda: osc('square', vary(2400), vary(1000), .05, .025, lp=4500), lambda: fm(vary(2000), 1.5, 2, .05, .02)])()
def clunk(): osc('square', vary(200), 80, .08, .08, lp=700); nz(.08, .1, type='lowpass', f0=1200, f1=300); fm(vary(700), 2.1, 2, .2, .02)
def shield_break():
    for i in range(7): fm(vary(3000, .4), 2.9, 2, .25, .03, t0=i * .025, wet=.5)
    nz(.35, .2, type='highpass', f0=5000, f1=1200, wet=.4); osc('sine', 260, 80, .3, .12)
def death_s():
    nz(.14, .35, type='bandpass', f0=vary(1800), f1=300, q=2, wet=.3); osc('sine', vary(200), 50, .2, .16)
    for _ in range(4): fm(vary(2200, .5), 2.3, 3, .12, .02, t0=.05 + random.random() * .3, wet=.5)
def death_m():
    boom(); nz(.3, .2, type='bandpass', f0=vary(900), f1=200, q=2, t0=.02)
    for _ in range(5): fm(vary(1800, .5), 2.7, 3, .15, .02, t0=.1 + random.random() * .5, wet=.6)
def death_l():
    for i, t in enumerate([0, .18, .34, .5]): nz(.3, .3, t0=t, type='lowpass', f0=1800, f1=200, wet=.4); osc('sine', 120 - i * 12, 40, .3, .25, t0=t)
    nz(1.8, .7, t0=.75, type='lowpass', f0=1200, f1=45, wet=.6); osc('sine', 58, 18, 1.6, .7, t0=.75); nz(.5, .25, t0=.75, type='highpass', f0=2500, f1=600); crackle(10, 1.2, .12, .9, 1800)
def launch_ship(): nz(.5, .18, type='bandpass', f0=vary(260), f1=vary(1600), q=1.6, wet=.4); osc('sine', vary(80), vary(170), .35, .15); fm(vary(500), 1.5, 2, .3, .03, wet=.4)
def build(): osc('square', 660, 660, .04, .035, lp=2000); osc('square', 990, 990, .05, .035, t0=.07, lp=2000)
def refit():
    for i in range(4): osc('sine', 440 * 1.26 ** i, 440 * 1.26 ** i, .25, .05, t0=i * .07, wet=.6)
    nz(.7, .04, type='bandpass', f0=3000, f1=6000, q=4, wet=.5)
def tap(): osc('sine', vary(880, .03), 660, .05, .05, wet=.1)
def error(): osc('square', 220, 180, .12, .05, lp=1200, wet=.1); osc('square', 165, 140, .16, .05, t0=.1, lp=1200, wet=.1)
def hit_m(): nz(.09, .2, type='bandpass', f0=vary(1400), f1=500, q=2, wet=.25); osc('sine', vary(180), 60, .1, .12); fm(vary(1100, .2), 2.3, 3, .12, .02, wet=.3)
def hit_l(): nz(.22, .35, type='lowpass', f0=vary(1800), f1=150, wet=.4); osc('sine', vary(95), 32, .3, .32); fm(vary(700, .2), 2.7, 5, .35, .04, wet=.5); crackle(4, .2, .08, .03, 2500)
def warp_in(d=2.6):
    nz(d, .16, type='bandpass', f0=120, f1=4200, q=3, att=d * .85, wet=.6); osc('sine', 60, 900, d, .09, att=d * .8, wet=.5, vib=[5, 6])
    osc('sawtooth', 35, 180, d, .06, lp=500, lp2=1400, att=d * .8); osc('triangle', 220, 880, d, .02, att=d * .9, vib=[9, 14], wet=.7)
def warp_boom(): nz(.12, .6, type='highpass', f0=3000, f1=800, wet=.3); osc('sine', vary(70), 24, .9, .6, wet=.3); nz(.9, .35, type='lowpass', f0=1400, f1=60, wet=.7); fm(vary(900), 1.5, 4, .6, .05, wet=.7)
def wave_charge(d=2.4):
    for i, m in enumerate([1, 1.25, 1.5, 2]): osc('triangle', 180 * m, 520 * m, d, .03, t0=i * .08, vib=[7 + i * 3, 8], wet=.4)
    nz(d, .03, type='bandpass', f0=800, f1=5000, q=6, att=d * .9, wet=.3)
def wave_fire():
    osc('sawtooth', vary(420), 70, .5, .2, lp=2200, lp2=300, q=5, wet=.5); nz(.3, .3, type='lowpass', f0=3000, f1=200, wet=.5)
    for m in (1, 1.5, 2): osc('sine', 520 * m, 260 * m, .7, .04, wet=.7)
def plasma(): fm(vary(320), 1.33, 6, .35, .08, f1=vary(900), wet=.4); nz(.2, .15, type='bandpass', f0=900, f1=300, q=3, wet=.4)
def ion():
    for i in range(5): nz(.03, .12, t0=i * .04 + random.random() * .02, type='highpass', f0=vary(5000), f1=2000, wet=.3)
    osc('square', vary(1200), vary(300), .25, .04, vib=[40, 200], lp=3000)
def hammer_charge(d=2.4):
    osc('sawtooth', 40, 160, d, .12, lp=300, lp2=900, q=6, att=d * .7, wet=.4); osc('sine', 80, 320, d, .08, att=d * .8, vib=[6, 10])
    nz(d, .06, type='bandpass', f0=150, f1=1800, q=4, att=d * .9, wet=.4)
def hammer_fire():
    nz(.2, .9, type='highpass', f0=2500, f1=500, wet=.3); osc('sine', 60, 18, 1.6, .85, wet=.3); osc('sawtooth', 140, 30, .9, .35, lp=800)
    nz(1.6, .5, type='lowpass', f0=1200, f1=40, wet=.8); fm(700, 2.76, 8, 1, .08, wet=.8)
def cloak(): osc('sine', 1400, 300, .5, .04, vib=[18, 60], wet=.6); nz(.4, .05, type='bandpass', f0=5000, f1=800, q=5, wet=.6)
def decloak(): osc('sine', 300, 1400, .4, .05, vib=[18, 60], wet=.6); nz(.35, .05, type='bandpass', f0=800, f1=5000, q=5, wet=.6)
def horn(foe=True):
    b = 55 if foe else 65.4
    for i, m in enumerate([1, 1.5, 2, 1.007]): osc('sawtooth', b * m * .92, b * m, 1.8, [.16, .1, .06, .12][i], t0=.05, lp=300, lp2=1400, q=3, att=.25, wet=.55)
    osc('sine', b / 2, b / 2 * .9, 1.9, .35, t0=.05, att=.2, wet=.2); nz(1.6, .12, t0=.05, type='lowpass', f0=400, f1=120, att=.3, wet=.6)
def dome(): osc('triangle', vary(130), vary(200), .6, .08, vib=[6, 6], wet=.6); fm(vary(1200), 1.5, 1.5, .5, .02, wet=.6)
def presence():
    def voice(t):
        return sum((np.sin if i == 0 else (lambda p: wavef('sawtooth', p)))(2 * np.pi * f * t + .6 / (.13 + i * .07) * np.sin(2 * np.pi * (.13 + i * .07) * t)) for i, f in enumerate([36.7, 55, 73.6]))
    n = int(8 * SR); t = np.arange(n) / SR; x = filt(voice(t), 'lowpass', 180, 180, 8); T.add(x * .35, 0, .5)

# name -> (fn, takes, length seconds, loop)
def klaxon():
    # ambush alarm: two-tone pulses, harsh but short
    for i in range(4):
        f = 620 if i % 2 == 0 else 470
        osc('square', f, f * .98, .18, .07, t0=i * .2, lp=2600, wet=.3, att=.01)
        osc('sawtooth', f / 2, f / 2, .18, .04, t0=i * .2, lp=1200, wet=.3, att=.01)
def raid_horn():
    # pirate raid: warbling saw horn with a metallic rattle
    b = vary(98, .03)
    for i, m in enumerate([1, 1.5, 2.02]):
        osc('sawtooth', b * m, b * m * .94, 1.4, [.12, .07, .05][i], lp=700, lp2=1800, q=2, att=.08, wet=.5, vib=[6, 9])
    for i in range(7): nz(.05, .08, t0=.15 + i * .11, type='bandpass', f0=vary(3200, .2), f1=1800, q=6, wet=.3)
def warp_heavy():
    # a capital ship drops out of warp: deep boom, rumble, and a sub swell
    osc('sine', 160, 28, 1.6, .5, wet=.5, att=.02); nz(1.5, .35, type='lowpass', f0=1100, f1=50, wet=.7)
    nz(.15, .4, type='highpass', f0=4000, f1=900, wet=.3); osc('sawtooth', 45, 30, 1.6, .12, lp=200, wet=.4)
def comms():
    # radio chirp: squelch burst then two quick beeps
    nz(.07, .12, type='bandpass', f0=2400, f1=1600, q=3, wet=.1)
    osc('sine', 1320, 1320, .05, .07, t0=.08, wet=.1); osc('sine', 1760, 1760, .06, .07, t0=.15, wet=.1)
def deploy():
    # a Concordia unfolding into a Citadel: clanks over a rising hum
    osc('sawtooth', 70, 210, 1.8, .1, lp=500, lp2=1400, att=.5, wet=.5)
    for i in range(6): clunk_at(.15 + i * .26)
    osc('sine', 440, 880, .4, .05, t0=1.5, wet=.5)
def clunk_at(t0):
    osc('square', vary(190), 80, .08, .09, t0=t0, lp=700); nz(.08, .12, t0=t0, type='lowpass', f0=1300, f1=300)
def mission_ok():
    for i, f in enumerate([523, 659, 784, 1046]): osc('triangle', f, f, .16, .09, t0=i * .1, wet=.4)
def mission_fail():
    for i, f in enumerate([392, 311, 233]): osc('triangle', f, f * .98, .22, .09, t0=i * .16, wet=.4)
def old_roar():
    # an Old One: a deep wet groan with a growl on top
    osc('sawtooth', 52, 34, 2.2, .3, lp=260, lp2=700, q=4, att=.3, wet=.7, vib=[3, 4])
    osc('sine', 70, 45, 2.2, .25, att=.4, wet=.6, vib=[2.2, 6])
    nz(2.0, .2, type='bandpass', f0=380, f1=160, q=2, att=.5, wet=.7)
def alert():
    for i in range(3): osc('sine', 980, 980, .08, .08, t0=i * .14, wet=.2)

SOUNDS = {
    'pew': (pew, 6, .4), 'laser': (laser, 6, .5), 'battery_charge': (lambda: battery_charge(.55), 3, 1),
    'battery_charge_laser': (lambda: battery_charge(.45, True), 3, 1),
    'battery_fire': (lambda: battery_fire(False, 1.0), 5, 1.3), 'battery_fire_heavy': (lambda: battery_fire(False, 1.7), 4, 1.8),
    'battery_fire_huge': (lambda: battery_fire(False, 2.3), 3, 2.2), 'battery_fire_laser': (lambda: battery_fire(True), 5, 1.2),
    'flak_fire': (flak_fire, 4, .4), 'flak_burst': (flak_burst, 4, .8), 'pd': (pd, 4, .2), 'launch': (launch, 4, .9),
    'boom': (boom, 4, 1.2), 'pop': (pop, 4, .4), 'zap': (zap, 4, .3), 'hit_hull': (hit_hull, 4, .4), 'hit_m': (hit_m, 5, .5), 'hit_l': (hit_l, 4, .9),
    'beam': (lambda: beam(2.6), 3, 3.4), 'beam_long': (lambda: beam(2.4, 70), 2, 3.2), 'heal': (heal, 6, .9), 'mine': (mine, 2, 4.2),
    'drone': (drone, 4, .2), 'clunk': (clunk, 4, .5), 'shield_break': (shield_break, 3, .8), 'death_s': (death_s, 4, .8),
    'death_m': (death_m, 4, 1.4), 'death_l': (death_l, 2, 3.2), 'launch_ship': (launch_ship, 4, .9), 'build': (build, 1, .3),
    'refit': (refit, 2, 1.2), 'tap': (tap, 3, .2), 'error': (error, 1, .4), 'warp_in': (warp_in, 2, 3.2), 'warp_boom': (warp_boom, 3, 1.6),
    'wave_charge': (wave_charge, 2, 3.0), 'wave_fire': (wave_fire, 3, 1.2), 'plasma': (plasma, 4, .7), 'ion': (ion, 4, .5),
    'hammer_charge': (hammer_charge, 2, 3.0), 'hammer_fire': (hammer_fire, 2, 2.4), 'cloak': (cloak, 2, .9), 'decloak': (decloak, 2, .8),
    'horn_foe': (lambda: horn(True), 2, 2.6), 'klaxon': (klaxon, 2, 1.0), 'raid_horn': (raid_horn, 2, 1.7), 'warp_heavy': (warp_heavy, 2, 2.0), 'comms': (comms, 3, .4), 'deploy': (deploy, 1, 2.2), 'mission_ok': (mission_ok, 1, .9), 'mission_fail': (mission_fail, 1, 1.0), 'alert': (alert, 1, .6), 'old_roar': (old_roar, 2, 2.6), 'horn_ally': (lambda: horn(False), 2, 2.6), 'dome': (dome, 2, 1.0), 'presence': (presence, 1, 8),
}

def make_ir():
    n = int(SR * 1.8); i = np.arange(n)
    ir = rng.uniform(-1, 1, n) * (1 - i / n) ** 2.6
    ir[:int(SR * .01)] *= np.linspace(0, 1, int(SR * .01))
    return ir / np.sqrt(np.sum(ir ** 2)) * .3

def write(path, x):
    x = np.clip(x, -1, 1); data = (x * 32767).astype('<i2').tobytes()
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(data)

def main():
    global T
    os.makedirs(OUT, exist_ok=True); ir = make_ir(); total = 0
    for name, (fn, takes, length) in SOUNDS.items():
        for k in range(takes):
            T = Take(length); fn()
            mix = T.dry + fftconvolve(T.wet, ir)[:len(T.dry)]
            mix = mix[:int(SR * length)] * 1.0
            if name != 'presence':
                fade = min(len(mix), int(SR * .03)); mix[-fade:] *= np.linspace(1, 0, fade)
            # soft-limit like the prototype's compressor
            mix = np.tanh(mix * 1.6) / 1.6
            p = os.path.join(OUT, f"{name}_{k}.wav"); write(p, mix); total += os.path.getsize(p)
    print(len(SOUNDS), 'sounds,', round(total / 1e6, 1), 'MB')

if __name__ == '__main__':
    main()
