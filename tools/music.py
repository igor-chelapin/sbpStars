"""Оригинальная музыка игры: всё синтезируется здесь, чужих треков нет."""
import numpy as np, subprocess, os
from scipy.signal import butter, sosfilt, fftconvolve

SR = 32000
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'music')
rng = np.random.default_rng(7)

def hz(m): return 440.0 * 2 ** ((m - 69) / 12)
def t_(d): return np.arange(int(d * SR)) / SR
def filt(x, f, kind='low', order=2): return sosfilt(butter(order, np.array(f) / (SR / 2), kind, output='sos'), x)
def env(n, a, r):
    e = np.ones(n); na = min(n, int(a * SR)); nr = min(n, int(r * SR))
    e[:na] = np.linspace(0, 1, na); e[n - nr:] *= np.linspace(1, 0, nr)
    return e

def box(m, d=2.5):
    t = t_(d); f = hz(m)
    x = np.sin(2*np.pi*f*t) * np.exp(-t*2.2) + .35*np.sin(2*np.pi*f*2.76*t) * np.exp(-t*5) + .12*np.sin(2*np.pi*f*5.4*t) * np.exp(-t*9)
    return x * env(len(t), .002, .2) * .5

def piano(m, d=3.5, v=1.0):
    t = t_(d); f = hz(m); x = 0
    for k, a in enumerate([1, .5, .28, .16, .09, .05], 1):
        x = x + a * np.sin(2*np.pi*f*k*(1+0.0004*k*k)*t) * np.exp(-t*(0.9+0.55*k))
    return x * env(len(t), .004, .4) * .45 * v

def strings(m, d, cut=1400, a=1.2, r=1.5):
    t = t_(d); x = 0
    for det in (-0.11, -0.04, 0.05, 0.12):
        f = hz(m + det)
        ph = f*t + 0.0035*f/5.3*np.sin(2*np.pi*5.3*t + rng.random()*6)
        x = x + (2*(ph % 1) - 1)
    return filt(x, cut) * env(len(t), a, r) * .09

def choir(m, d, a=1.0, r=1.2):
    t = t_(d); x = 0
    for det in (-0.09, 0, 0.1):
        f = hz(m + det); ph = f*t + 0.006*f/4.8*np.sin(2*np.pi*4.8*t + rng.random()*6)
        x = x + (2*(ph % 1) - 1)
    y = filt(x, [650, 950], 'band') * 1.5 + filt(x, [1050, 1300], 'band') + filt(x, [2500, 3100], 'band') * .4
    return y * env(len(t), a, r) * .16

def bass(m, d=0.25):
    t = t_(d); f = hz(m)
    x = (2*((f*t) % 1) - 1) + np.sin(2*np.pi*f*t)
    return np.tanh(filt(x, 420)*2.2) * np.exp(-t*5) * env(len(t), .003, .03) * .4

def kick(v=1.0):
    t = t_(.45); f = 45 + 120*np.exp(-t*28)
    return np.tanh(2.5*np.sin(2*np.pi*np.cumsum(f)/SR)) * np.exp(-t*8) * .8 * v
def tom(f0=95, v=1.0):
    t = t_(.5); f = f0 + 60*np.exp(-t*20)
    return (np.sin(2*np.pi*np.cumsum(f)/SR) + .25*filt(rng.standard_normal(len(t)), 900)) * np.exp(-t*7) * .55 * v
def snare(v=1.0):
    t = t_(.3)
    return (filt(rng.standard_normal(len(t)), [900, 6000], 'band') + .4*np.sin(2*np.pi*190*t)) * np.exp(-t*16) * .5 * v
def hat(v=1.0):
    t = t_(.08)
    return filt(rng.standard_normal(len(t)), 7000, 'high') * np.exp(-t*55) * .22 * v
def hit():
    t = t_(2.5)
    x = kick(1.2); y = np.zeros(len(t)); y[:len(x)] += x
    y += filt(rng.standard_normal(len(t)), 2500) * np.exp(-t*3) * .25
    for m in (38, 39, 44): y += strings(m, 2.5, 900, .01, 2.0) * 2.2
    return y

class Song:
    def __init__(self, dur):
        self.n = int(dur * SR); self.L = np.zeros(self.n + SR*8); self.R = self.L.copy()
    def add(self, x, at, pan=0.0, g=1.0):
        i = int(at * SR) % self.n; j = min(len(self.L), i + len(x))
        self.L[i:j] += x[:j-i] * g * (1 - max(0, pan)); self.R[i:j] += x[:j-i] * g * (1 + min(0, pan))
    def render(self, name, wet=0.3, room=2.5, peak=0.85, loop=True):
        t = t_(room); out = []
        for ch in (self.L, self.R):
            ir = filt(rng.standard_normal(len(t)), 3800) * np.exp(-t * (6.0/room))
            ir /= np.sqrt(np.sum(ir**2))
            y = ch * (1 - wet*0.5) + fftconvolve(ch, ir)[:len(ch)] * wet * 0.55
            if loop:  # хвост заворачиваем в начало, петля без шва
                z = y[:self.n].copy(); tail = y[self.n:]
                k = 0
                while k < len(tail):
                    m = min(self.n, len(tail) - k); z[:m] += tail[k:k+m]; k += m
                y = z
            out.append(y)
        s = np.stack(out, 1); s = np.tanh(s / (np.percentile(np.abs(s), 99.7) + 1e-9) * 1.1) * peak
        raw = (np.clip(s, -1, 1) * 32767).astype('<i2').tobytes()
        subprocess.run(['ffmpeg', '-y', '-v', 'error', '-f', 's16le', '-ar', str(SR), '-ac', '2', '-i', '-',
                        '-c:a', 'libvorbis', '-q:a', '3', os.path.join(OUT, name + '.ogg')], input=raw, check=True)
        print(name, round(self.n/SR, 1), 's')

# --- меню: музыкальная шкатулка над гулом ---
s = Song(48)
for bar, root in enumerate([45, 45, 41, 40] * 2):
    at = bar * 6
    s.add(strings(root - 12, 7.5, 500, 2, 2.5), at, 0, 1.4)
    s.add(strings(root + 7, 7.5, 900, 2.5, 2.5), at, .3, .5)
mel = [(0,76),(1,72),(2,69),(3.5,71),(4,72),(6,76),(7,72),(8,69),(10,68),(12,77),(13,72),(14,69),(15.5,71),(16,72),(18,71),(19,68),(20,64),
       (24,81),(25,76),(26,72),(27.5,74),(28,76),(30,81),(31,76),(32,72),(34,71),(36,77),(37,76),(38,72),(39.5,71),(40,69),(42,68),(43,71),(44,64)]
for at, m in mel:
    s.add(box(m), at, rng.uniform(-.4, .4), .8)
for at in (11.5, 23.5, 35.5, 47): s.add(piano(28, 4), at, 0, 1.1)
s.render('menu', wet=.45, room=4)

# --- двор: редкие ноты и наплывы струнных ---
s = Song(64)
for k, (root, cl) in enumerate([(33, 57), (33, 58), (32, 56), (31, 54)] * 2):
    at = k * 8
    s.add(strings(root, 9.5, 380, 3, 3), at, 0, 1.6)
    if k % 2: s.add(strings(cl + 12, 6, 1800, 3.5, 2), at + 3, -.5, .35); s.add(strings(cl + 13, 6, 1800, 3.5, 2), at + 3.2, .5, .3)
for at, m, v in [(2,69,.7),(5,64,.5),(13,70,.6),(21,68,.6),(22.5,57,.5),(34,69,.7),(38,76,.4),(45,65,.5),(53,64,.6),(60,63,.5)]:
    s.add(piano(m, 5, v), at, rng.uniform(-.5, .5), .8)
for at in (16, 48): s.add(kick(.6), at); s.add(kick(.4), at + .45)
s.render('tension', wet=.5, room=4.5, peak=.7)

# --- встреча: тягучий вальс, сладко и неправильно ---
beat = 60/84; s = Song(beat*48)
chords = [(45,[60,64,69]), (45,[60,64,69]), (41,[60,65,69]), (40,[59,64,68]), (38,[62,65,69]), (45,[60,64,69]), (41,[61,65,68]), (40,[59,64,68])]
for k, (root, ch) in enumerate(chords * 2):
    at = k * 3 * beat
    s.add(piano(root, 3, .9), at)
    for b in (1, 2):
        for m in ch: s.add(piano(m, 1.4, .3), at + b*beat, .2)
    s.add(strings(ch[0], 3*beat+1, 1200, .8, 1), at, -.3, .6); s.add(strings(ch[2] + (1 if k % 8 == 6 else 0), 3*beat+1, 1500, 1, 1), at, .3, .35)
tune = [76,0,74,72,0,71,69,72,76,75,0,0,74,0,77,76,0,72,73,0,77,76,0,0]
for k, m in enumerate(tune * 2):
    if m: s.add(box(m if k < len(tune) else m + 12, 2.2), k*beat, .15, .6 if k < len(tune) else .4)
s.render('lera', wet=.4, room=3)

# --- погоня ---
beat = 60/156; bar = beat*4; s = Song(bar*16)
for b in range(16):
    at = b*bar; root = [38,38,39,38, 38,38,41,39][b % 8]
    for i in range(8):
        s.add(bass(root - 12 + (12 if i in (3, 6) else 0), .2), at + i*beat/2, 0, 1.2)
        s.add(hat(1 if i % 2 else .5), at + i*beat/2, .3)
    for i in (0, 1.5, 2, 3): s.add(kick(), at + i*beat)
    for i in (1, 3): s.add(snare(), at + i*beat, -.1)
    if b % 4 == 3:
        for i in range(8): s.add(tom(150 - i*10), at + 2*beat + i*beat/4, -.6 + i*.17)
    for i in range(16):
        s.add(strings(root + 36 + (1 if (b % 4 == 2) else 0), beat/4*.9, 3500, .005, .03), at + i*beat/4, .4 if i % 2 else -.4, .9 if b >= 4 else .4)
    if b % 2 == 0: s.add(strings(root + 12, beat*1.5, 900, .01, .5), at, 0, 2.2); s.add(strings(root + 18, beat*1.5, 900, .01, .5), at, 0, 1.6)
    if b >= 8: s.add(choir(root + 24 + (b % 3), bar, .3, .3), at, 0, .8)
s.render('chase', wet=.18, room=1.6)

# --- охота и босс ---
beat = 60/138; bar = beat*4; s = Song(bar*16)
riff = [0,0,12,0,1,0,13,0, 0,0,12,0,3,1,0,-1]
for b in range(16):
    at = b*bar; root = [36,36,36,37, 36,36,39,35][b % 8]
    for i in range(16):
        s.add(bass(root - 12 + riff[(i + (b % 2)*8) % 16], .19), at + i*beat/4, 0, 1.1 if i % 4 == 0 else .7)
    for i in (0, .75, 2, 2.5): s.add(kick(1.1), at + i*beat)
    for i in (1, 3): s.add(snare(1.1), at + i*beat); s.add(tom(80, .8), at + i*beat)
    for i in range(8): s.add(hat(.8), at + i*beat/2, -.3)
    if b % 2 == 0:
        for iv, p in ((24, -.4), (31, .4), (27 + (b % 4)//2, 0)): s.add(choir(root + iv, bar*2, .15, .5), at, p, .85)
    if b % 8 == 7:
        for i in range(12): s.add(tom(170 - i*9), at + i*beat/3, .5 - i*.09)
    if b % 8 == 0: s.add(hit(), at, 0, .8)
    if b >= 8 and b % 2 == 1:
        for i, iv in enumerate([48, 47, 48, 51]): s.add(strings(root + iv, beat, 2600, .02, .1), at + i*beat, .2, 1.1)
s.render('fight', wet=.2, room=1.8)

# --- финал ---
s = Song(36)
for k, (root, ch) in enumerate([(45,[60,64,69]), (41,[60,65,69]), (43,[59,62,67]), (40,[56,59,64])] ):
    at = k*8
    s.add(strings(root - 12, 10, 600, 2, 3), at, 0, 1.3)
    for i, m in enumerate(ch): s.add(strings(m, 10, 1600, 2.5 + i*.3, 3), at + i*.2, -.4 + i*.4, .55); s.add(piano(m + 12, 4, .6), at + 1 + i*1.6, .2)
s.render('ending', wet=.5, room=4, loop=False)

# --- дождь и гудение лампы ---
n = SR*12
r = filt(rng.standard_normal(n), [700, 6500], 'band') * .25 + filt(rng.standard_normal(n), 400) * .6
for _ in range(1500):
    i = rng.integers(0, n - 600); tt = np.arange(500)/SR
    r[i:i+500] += np.sin(2*np.pi*rng.uniform(900, 3500)*tt) * np.exp(-tt*500) * rng.uniform(.1, .5)
s = Song(11)
fade = SR
r[:fade] = r[:fade]*np.linspace(0, 1, fade) + r[11*SR:11*SR+fade]*np.linspace(1, 0, fade)
s.L[:11*SR] = r[:11*SR]; s.R[:11*SR] = np.roll(r[:11*SR], 4000)
s.render('rain', wet=0.05, room=.5, peak=.5)
