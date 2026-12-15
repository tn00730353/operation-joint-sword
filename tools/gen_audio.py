"""Generates the game's sound effects and ambience procedurally (no recordings).
Run: python3 tools/gen_audio.py godot/assets/audio
Needs numpy, scipy, soundfile and ffmpeg (for Ogg Vorbis)."""
import os, subprocess, sys
import numpy as np
from scipy import signal
import soundfile as sf

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else 'out'
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)

def t(sec): return np.arange(int(sec * SR)) / SR
def white(sec): return rng.standard_normal(int(sec * SR))
def pink(sec):
    w = white(sec); b, a = [0.049922035, -0.095993537, 0.050612699, -0.004408786], [1, -2.494956002, 2.017265875, -0.522189400]
    return signal.lfilter(b, a, w) * 3
def brown(sec):
    x = np.cumsum(white(sec)); x = x - signal.savgol_filter(x, 4001, 2) if len(x) > 4001 else x
    return x / (np.abs(x).max() + 1e-9)
def bp(x, lo, hi, order=2): return signal.sosfilt(signal.butter(order, [lo, hi], 'bandpass', fs=SR, output='sos'), x)
def lp(x, f, order=2): return signal.sosfilt(signal.butter(order, f, 'lowpass', fs=SR, output='sos'), x)
def hp(x, f, order=2): return signal.sosfilt(signal.butter(order, f, 'highpass', fs=SR, output='sos'), x)
def env(n, a, d, s=0.0, total=None):
    e = np.zeros(n); A = int(a * SR); D = int(d * SR)
    e[:A] = np.linspace(0, 1, A) if A else 0
    e[A:A + D] = np.exp(-np.linspace(0, 6, min(D, n - A)))[: max(0, min(D, n - A))]
    return e
def norm(x, peak=0.89): return x / (np.abs(x).max() + 1e-9) * peak
def loopify(x, fade=1.5):
    F = int(fade * SR); head = x[:F]; x = x[F:].copy(); w = np.linspace(0, 1, F)
    if x.ndim == 2: w = w[:, None]
    x[-F:] = x[-F:] * (1 - w) + head * w
    return x
def stereo(x, width=0.6, delay=0.011):
    d = int(delay * SR); r = np.concatenate([np.zeros(d), x[:-d]]) if d else x
    return np.stack([x * (1 - width * 0.2) + r * width * 0.2, r * (1 - width * 0.2) + x * width * 0.2], 1)
def reverb(x, sec=2.4, mix=0.3, taps=(0.019, 0.034, 0.047, 0.071, 0.093, 0.128, 0.161, 0.212)):
    n = int(sec * SR); tt = np.arange(n) / SR
    ir = rng.standard_normal(n) * np.exp(-tt * 6.5 / sec); ir = lp(ir, 6000)
    for tp in taps:
        k = int(tp * SR); ir[k] += 0.8 * np.exp(-tp * 4) * (1 if rng.random() < 0.5 else -1)
    ir /= np.abs(ir).sum() ** 0.5 * 4
    if x.ndim == 1: y = signal.fftconvolve(x, ir)[: len(x) + n]
    else: y = np.stack([signal.fftconvolve(x[:, c], ir * (1 if c == 0 else 0.97))[: len(x) + n] for c in range(2)], 1)
    dry = np.concatenate([x, np.zeros((n,) + x.shape[1:])])
    m = min(len(dry), len(y))
    return dry[:m] * (1 - mix) + y[:m] * mix
def save(name, x, q=5):
    x = norm(x); wav = os.path.join(OUT, name + '.wav')
    sf.write(wav, x.astype(np.float32), SR)
    subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', wav, '-c:a', 'libvorbis', '-q:a', str(q), os.path.join(OUT, name + '.ogg')], check=True)
    os.remove(wav); print('ok', name)

# ---------- Ambience loops ----------
def rain(sec, heavy):
    base = bp(pink(sec), 300, 9000) * (1.0 if heavy else 0.55)
    body = lp(brown(sec), 400) * (0.8 if heavy else 0.35)
    drops = np.zeros(int(sec * SR)); n = int(sec * (1400 if heavy else 520))
    idx = rng.integers(0, len(drops) - 600, n)
    k = np.exp(-np.arange(500) / 40) * rng.standard_normal(500)
    for i in idx: drops[i:i + 500] += k * rng.uniform(0.1, 1.0)
    drops = bp(drops, 1200, 11000)
    roof = np.zeros_like(drops); idx = rng.integers(0, len(drops) - 2000, int(sec * 60))
    kk = np.sin(2 * np.pi * 900 * np.arange(1800) / SR) * np.exp(-np.arange(1800) / 260)
    for i in idx: roof[i:i + 1800] += kk * rng.uniform(0.2, 1)
    x = base * 0.5 + body * 0.4 + drops * 0.25 + roof * 0.05
    return loopify(stereo(x, 0.9, 0.017))
save('rain_light_loop', rain(24, False))
save('rain_heavy_loop', rain(24, True))
def wind(sec):
    x = pink(sec); m = 0.5 + 0.5 * np.sin(2 * np.pi * t(sec) * 0.11) * np.sin(2 * np.pi * t(sec) * 0.037 + 1)
    f = bp(x, 180, 900) * (0.4 + m) + bp(x, 900, 2400) * 0.15 * m
    return loopify(stereo(f, 0.8, 0.03))
save('wind_loop', wind(30))
def sea(sec):
    tt = t(sec); x = lp(pink(sec), 1100)
    swell = 0.35 + 0.65 * (0.5 + 0.5 * np.sin(2 * np.pi * tt / 7.3)) ** 2
    hiss = bp(white(sec), 2000, 8000) * (0.5 + 0.5 * np.sin(2 * np.pi * tt / 7.3 + 0.8)) ** 4
    slap = np.zeros(len(tt)); kk = lp(rng.standard_normal(4000), 600) * np.exp(-np.arange(4000) / 900)
    for i in rng.integers(0, len(tt) - 4000, int(sec * 1.6)): slap[i:i + 4000] += kk * rng.uniform(0.3, 1)
    return loopify(stereo(x * swell + hiss * 0.25 + slap * 0.6, 0.9, 0.02))
save('sea_loop', sea(30))
def city(sec):
    tt = t(sec); hum = lp(brown(sec), 220) * 0.9 + bp(pink(sec), 200, 1500) * 0.25
    cars = np.zeros(len(tt))
    for _ in range(int(sec / 3)):
        c = rng.uniform(0, sec - 6); d = rng.uniform(3, 6); i0 = int(c * SR); n = int(d * SR)
        e = np.sin(np.linspace(0, np.pi, n)) ** 2
        cars[i0:i0 + n] += bp(rng.standard_normal(n), 120, 1400) * e * rng.uniform(0.2, 0.8)
    scoot = np.zeros(len(tt))
    for _ in range(int(sec / 5)):
        c = rng.uniform(0, sec - 4); n = int(3.2 * SR); i0 = int(c * SR); tl = np.arange(n) / SR
        f0 = rng.uniform(70, 110); fr = f0 * (1 + 0.25 * np.sin(np.pi * tl / 3.2))
        ph = np.cumsum(fr) / SR * 2 * np.pi
        s = signal.square(ph) * 0.5 + np.sin(ph * 2) * 0.3
        scoot[i0:i0 + n] += lp(s, 1600) * np.sin(np.pi * tl / 3.2) ** 3 * rng.uniform(0.05, 0.18)
    return loopify(stereo(hum + cars + scoot, 0.7, 0.025))
save('city_loop', city(40))
def interior_hum(sec):
    tt = t(sec); x = sum(np.sin(2 * np.pi * f * tt) * a for f, a in [(60, 0.3), (120, 0.2), (180, 0.08)]) + lp(brown(sec), 300) * 0.6
    return loopify(stereo(x, 0.4))
save('train_cabin_loop', interior_hum(20) + 0)

# ---------- One-shots ----------
def thunder(seed, sec=9.0):
    r = np.random.default_rng(seed); n = int(sec * SR); tt = np.arange(n) / SR
    crack = hp(r.standard_normal(n), 900) * np.exp(-tt * 14) * 0.8
    roll = lp(np.cumsum(r.standard_normal(n)), 700); roll /= np.abs(roll).max()
    e = np.zeros(n); tk = 0.15
    for _ in range(6):
        tk += r.uniform(0.25, 1.1); e += np.exp(-np.maximum(0, tt - tk) * r.uniform(1.0, 2.2)) * (tt >= tk) * r.uniform(0.4, 1)
    e = np.minimum(e, 1.6) * np.exp(-tt * 0.25)
    sub = np.sin(2 * np.pi * 34 * tt) * np.exp(-tt * 0.9) * 0.3
    return reverb(stereo(crack + roll * e + sub, 1.0, 0.02), 3.5, 0.35)
for i in range(3): save(f'thunder_{i + 1}', thunder(30 + i))
def explosion(near, seed):
    r = np.random.default_rng(seed); sec = 6 if near else 7; n = int(sec * SR); tt = np.arange(n) / SR
    blast = r.standard_normal(n); fc = 5000 * np.exp(-tt * 3) + 80
    out = np.zeros(n); blk = 2048
    for i in range(0, n, blk):
        sos = signal.butter(2, min(fc[i], SR / 2 - 100), 'lowpass', fs=SR, output='sos'); out[i:i + blk] = signal.sosfilt(sos, blast[i:i + blk])
    out *= np.exp(-tt * (1.6 if near else 1.1)) * (1 - np.exp(-tt * 400))
    thump = np.sin(2 * np.pi * (55 * np.exp(-tt * 2) + 22) * tt) * np.exp(-tt * 2.5) * (1.3 if near else 0.6)
    debris = np.zeros(n)
    if near:
        for i in r.integers(int(0.3 * SR), n - 3000, 120):
            debris[i:i + 3000] += hp(r.standard_normal(3000), 2500) * np.exp(-np.arange(3000) / 300) * r.uniform(0.05, 0.3) * np.exp(-i / SR)
    x = out + thump + debris
    if not near: x = lp(x, 1500)
    return reverb(stereo(x, 1.0, 0.012), 3.0, 0.3 if near else 0.5)
save('explosion_near', explosion(True, 11)); save('explosion_far', explosion(False, 12))
def missile_launch():
    sec = 6.5; n = int(sec * SR); tt = np.arange(n) / SR
    crack = hp(white(sec), 1500) * np.exp(-tt * 18)
    roar = lp(brown(sec), 900) * (1 - np.exp(-tt * 25)) * np.exp(-np.maximum(0, tt - 1.2) * 0.7)
    crackle = bp(white(sec), 1800, 6000) * (signal.square(2 * np.pi * 27 * tt) * 0.5 + 0.5) * np.exp(-tt * 0.8) * 0.4
    hiss = bp(white(sec), 3000, 9000) * np.exp(-tt * 0.5) * 0.2
    x = stereo(crack * 0.7 + roar + crackle + hiss, 1.0, 0.01)
    pan = np.clip(tt / sec * 1.6 - 0.2, 0, 1)[:, None]; x = x * np.concatenate([1 - pan * 0.6, 0.4 + pan * 0.6], 1)
    return reverb(x, 3.2, 0.35)
save('missile_launch', missile_launch())
def jet_flyby():
    sec = 7; n = int(sec * SR); tt = np.arange(n) / SR; c = 3.0
    dist = np.sqrt(((tt - c) * 250) ** 2 + 120 ** 2); amp = 120 / dist
    dop = 1 / (1 + (250 * (tt - c) / dist) * 250 / 343 / 250)
    noise = pink(sec); out = np.zeros(n)
    for i in range(0, n, 2048):
        f = np.clip(1800 * dop[i] * (0.4 + amp[i]), 200, 12000)
        out[i:i + 2048] = signal.sosfilt(signal.butter(2, [f * 0.25, f], 'bandpass', fs=SR, output='sos'), noise[i:i + 2048])
    ph = np.cumsum(2100 * dop) / SR * 2 * np.pi; whine = np.sin(ph) * 0.04
    x = (out + whine) * amp; rumble = lp(brown(sec), 120) * amp * 0.8
    st = stereo(x + rumble, 1.0, 0.004); pan = np.clip((tt - c) / 3 * 0.5 + 0.5, 0, 1)[:, None]
    return reverb(st * np.concatenate([1.2 - pan, 0.2 + pan], 1), 2.6, 0.3)
save('jet_flyby', jet_flyby())
def ciws():
    sec = 3.0; n = int(sec * SR); tt = np.arange(n) / SR; on = (tt > 0.05) & (tt < 2.2)
    buzz = signal.square(2 * np.pi * 75 * tt) * 0.5 + 0.5
    x = bp(white(sec), 400, 3500) * buzz * on + signal.sawtooth(2 * np.pi * 75 * tt) * 0.3 * on
    x = lp(x, 5000) + hp(white(sec), 5000) * on * 0.1
    return reverb(stereo(x, 0.8), 2.2, 0.3)
save('ciws_burst', ciws())
def artillery_far():
    sec = 5; tt = t(sec); x = lp(white(sec), 300) * np.exp(-tt * 1.8) * (1 - np.exp(-tt * 60)) + np.sin(2 * np.pi * 38 * tt) * np.exp(-tt * 2)
    return reverb(stereo(x, 1.0), 3.5, 0.55)
save('artillery_far', artillery_far())
def footstep(seed, wet=True):
    r = np.random.default_rng(seed); sec = 0.35; n = int(sec * SR); tt = np.arange(n) / SR
    heel = lp(r.standard_normal(n), 900) * np.exp(-tt * 60)
    scuff = bp(r.standard_normal(n), 1500, 7000) * np.exp(-np.maximum(0, tt - 0.03) * 35) * (tt > 0.03) * 0.5
    splash = bp(r.standard_normal(n), 2500, 10000) * np.exp(-tt * 18) * (0.6 if wet else 0)
    return stereo(heel + scuff + splash, 0.2)
for i in range(4): save(f'step_wet_{i + 1}', footstep(50 + i))
def ui_click():
    tt = t(0.08); return stereo(np.sin(2 * np.pi * 2400 * tt) * np.exp(-tt * 90) + hp(white(0.08), 4000) * np.exp(-tt * 200) * 0.3, 0)
save('ui_click', ui_click())
def car_horn():
    tt = t(0.6); x = (signal.square(2 * np.pi * 420 * tt) + signal.square(2 * np.pi * 500 * tt)) * np.minimum(1, tt * 60) * np.minimum(1, (0.6 - tt) * 30)
    return reverb(stereo(lp(x, 3000), 0.3), 1.5, 0.25)
save('car_horn', car_horn())

# ---------- Taiwan civil-defence air-raid siren (synthesised) ----------
# Pattern per the 2025 New Taipei civil-defence notice: one long tone (15 s) and two short tones (5 s),
# 5 s between tones, repeated 3 times, about 115 s. The all-clear is one 90 s long tone.
def motor_siren(schedule, total, f_top=465.0):
    n = int(total * SR); tt = np.arange(n) / SR; target = np.zeros(n)
    for s, d in schedule: target[int(s * SR):int((s + d) * SR)] = 1.0
    sp = np.zeros(n); v = 0.0
    for i in range(0, n, 256):
        goal = target[i]; rate = 1.4 if goal > v else 0.55
        v += (goal - v) * (1 - np.exp(-rate * 256 / SR)); sp[i:i + 256] = v
    f = f_top * sp; ph = np.cumsum(f) / SR * 2 * np.pi
    tone = sum(np.sin(ph * k) / k ** 1.1 for k in (1, 2, 3, 4, 5, 6)) + 0.35 * np.sin(ph * 1.5)
    tone = tone + bp(white(total), 300, 3000) * 0.04
    wob = 1 + 0.06 * np.sin(2 * np.pi * 0.31 * tt) + 0.04 * np.sin(2 * np.pi * 0.83 * tt + 1)
    x = tone * sp ** 1.4 * wob
    x = lp(x, 3800)
    st = stereo(x, 1.0, 0.045)
    return reverb(st, 5.0, 0.55, taps=(0.21, 0.37, 0.58, 0.81, 1.12, 1.46))
sched = []; c = 0.0
for rep in range(3):
    sched.append((c, 15)); c += 20; sched.append((c, 5)); c += 10; sched.append((c, 5)); c += 10
save('siren_air_raid', motor_siren(sched, c + 4), q=4)
save('siren_all_clear', motor_siren([(0, 90)], 96), q=4)
# Phone national-level alert attention tone: 853 Hz + 960 Hz together,
# cadence of one 2 s tone and two 1 s tones with 0.5 s pauses, played twice.
def pws():
    seq = [(0, 2), (2.5, 1), (4, 1), (6, 2), (8.5, 1), (10, 1)]; total = 11.5; tt = t(total); g = np.zeros(len(tt))
    for s, d in seq:
        i0, i1 = int(s * SR), int((s + d) * SR); g[i0:i1] = 1
    g = signal.lfilter([1 - 0.995], [1, -0.995], g)
    x = (np.sin(2 * np.pi * 853 * tt) + np.sin(2 * np.pi * 960 * tt)) * g
    return stereo(x, 0.0)
save('pws_alert', pws())

# ---------- Transit ----------
def door_chime():
    tt = t(1.6); x = np.zeros(len(tt))
    for i, (f, st) in enumerate([(880, 0.0), (659, 0.32), (880, 0.64), (659, 0.96)]):
        e = (tt >= st) * np.exp(-np.maximum(0, tt - st) * 5.0)
        x += (np.sin(2 * np.pi * f * tt) + 0.3 * np.sin(2 * np.pi * 2 * f * tt)) * e
    return reverb(stereo(x, 0.2), 1.2, 0.2)
save('door_chime', door_chime())
def gate_beep():
    tt = t(0.25); x = np.sin(2 * np.pi * 1950 * tt) * (tt < 0.12) * np.minimum(1, tt * 400)
    return stereo(x, 0.0)
save('gate_beep', gate_beep())
def train_run(sec):
    tt = t(sec); x = lp(brown(sec), 260) * 0.9 + bp(pink(sec), 300, 2500) * 0.35
    clack = np.zeros(len(tt)); k = lp(rng.standard_normal(3000), 900) * np.exp(-np.arange(3000) / 500)
    for c in np.arange(0.3, sec - 0.2, 0.9):
        for dd in (0.0, 0.11):
            i = int((c + dd) * SR); clack[i:i + 3000] += k
    motor = np.sin(2 * np.pi * np.cumsum(np.full(len(tt), 420.0)) / SR) * 0.05 + np.sin(2 * np.pi * np.cumsum(np.full(len(tt), 840.0)) / SR) * 0.02
    return loopify(stereo(x + clack * 0.6 + motor, 0.6, 0.02))
save('train_run_loop', train_run(18))
