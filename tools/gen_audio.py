#!/usr/bin/env python3
"""Generate every sound the game needs. Pure numpy, no samples downloaded."""
import numpy as np, wave, os, sys

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else 'audio'
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(20261230)

def write(name, x, sr=SR):
    x = np.asarray(x, dtype=np.float64)
    peak = np.max(np.abs(x)) or 1.0
    x = x / peak * 0.89                      # headroom, never clip
    pcm = (x * 32767).astype('<i2')
    path = os.path.join(OUT, name)
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes(pcm.tobytes())
    print('%-22s %5.1fs  %6.2f MB' % (name, len(x) / sr, os.path.getsize(path) / 1e6))

def lowpass(x, cutoff, sr=SR, order=2):
    """one-pole cascaded low pass, cheap and stable"""
    a = np.exp(-2 * np.pi * cutoff / sr)
    y = x.copy()
    for _ in range(order):
        out = np.empty_like(y); acc = 0.0
        for i in range(len(y)):
            acc = (1 - a) * y[i] + a * acc
            out[i] = acc
        y = out
    return y

def lowpass_fft(x, cutoff, sr=SR, slope=2.0):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / sr)
    with np.errstate(divide='ignore'):
        H = 1.0 / (1.0 + (f / max(cutoff, 1e-6)) ** slope)
    return np.fft.irfft(X * H, n=len(x))

def bandpass_fft(x, lo, hi, sr=SR, slope=2.0):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / sr)
    H = 1.0 / (1.0 + (f / max(hi, 1e-6)) ** slope)
    with np.errstate(divide='ignore'):
        H *= 1.0 / (1.0 + (max(lo, 1e-6) / np.maximum(f, 1e-6)) ** slope)
    return np.fft.irfft(X * H, n=len(x))

def wrap_loop(x, fade=1.0, sr=SR):
    """crossfade the tail into the head so the file loops without a click"""
    n = int(fade * sr)
    head, tail = x[:n].copy(), x[-n:].copy()
    w = np.linspace(0, 1, n)[:, None] if x.ndim > 1 else np.linspace(0, 1, n)
    x = x[:-n]
    x[:n] = head * w + tail * (1 - w)
    return x

# ---------------------------------------------------------------- camp fire
def fire_loop(seconds=9.0):
    n = int(seconds * SR)
    white = rng.normal(0, 1, n)
    brown = np.cumsum(white) * 0.02
    brown -= lowpass_fft(brown, 30)                       # remove DC drift
    bed = lowpass_fft(brown, 420, slope=2.4)
    bed /= np.max(np.abs(bed))
    # slow breathing of the flame
    t = np.arange(n) / SR
    wob = 0.78 + 0.22 * np.sin(2 * np.pi * 0.17 * t) * np.sin(2 * np.pi * 0.053 * t + 1.1)
    bed = bed * wob
    # crackles: short bright bursts, denser when the flame breathes up
    crack = np.zeros(n)
    tcur = 0.15
    while tcur < seconds - 0.1:
        tcur += rng.exponential(1 / 7.0)
        i = int(tcur * SR)
        if i >= n - 2000:
            break
        dur = int(rng.uniform(0.008, 0.055) * SR)
        burst = rng.normal(0, 1, dur) * np.exp(-np.linspace(0, 6, dur))
        burst = bandpass_fft(burst, rng.uniform(1200, 2600), rng.uniform(5000, 9000))
        amp = rng.uniform(0.10, 0.55) * (0.6 + 0.4 * wob[i])
        crack[i:i + dur] += burst * amp
    mix = bed * 0.75 + crack * 0.55
    return wrap_loop(mix, 0.7)

# ---------------------------------------------------------------- music
def pad(seconds, root, fifth_amp, brightness, pulse_hz, sr=SR):
    n = int(seconds * sr)
    t = np.arange(n) / sr
    def tone(f, detune=0.0, amp=1.0):
        ph = 2 * np.pi * (f + detune) * t
        # a few harmonics, rolled off: no buzz, no organ
        y = (np.sin(ph) + 0.42 * np.sin(2 * ph) + 0.18 * np.sin(3 * ph)
             + brightness * 0.09 * np.sin(4 * ph))
        return y * amp
    # the two-note bed: root and its fifth, each doubled and slightly detuned
    y = tone(root, 0.0, 1.0) + tone(root, 0.35, 0.7)
    y += tone(root * 1.5, 0.0, fifth_amp) + tone(root * 1.5, -0.28, fifth_amp * 0.6)
    # slow swell, period divides the loop length so the loop is seamless
    swell = 0.72 + 0.28 * np.sin(2 * np.pi * (1.0 / seconds) * t - np.pi / 2)
    y *= swell
    if pulse_hz:
        y *= 1.0 + 0.16 * np.sin(2 * np.pi * pulse_hz * t)
    return y

def music_calm(seconds=32.0):
    y = pad(seconds, 73.42, 0.55, 0.5, 0.0625)          # D2, very slow swell
    y = lowpass_fft(y, 900, slope=1.6)
    return wrap_loop(y, 2.0)

def music_tension(seconds=32.0):
    y = pad(seconds, 55.0, 0.72, 0.9, 0.5)              # A1, a heartbeat pulse
    y += 0.35 * pad(seconds, 82.41, 0.3, 0.3, 0.25)     # E2 layer, beats slowly
    y = lowpass_fft(y, 700, slope=1.5)
    y = np.tanh(y * 1.4) * 0.8                          # gentle saturation, darker
    return wrap_loop(y, 2.0)

# ---------------------------------------------------------------- footsteps
def step(kind, seconds=0.22):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    noise = rng.normal(0, 1, n)
    if kind == 'dirt':
        body = lowpass_fft(noise, 900, slope=2.0)
        thump = np.sin(2 * np.pi * 78 * t) * np.exp(-t * 30) * 0.8
        env = np.exp(-t * 22)
    elif kind == 'grass':
        body = lowpass_fft(noise, 2600, slope=1.4)
        thump = np.sin(2 * np.pi * 62 * t) * np.exp(-t * 34) * 0.5
        env = np.exp(-t * 30) * (0.55 + 0.45 * np.sin(2 * np.pi * 55 * t) ** 2)
    else:  # stone
        body = bandpass_fft(noise, 900, 5200)
        thump = np.sin(2 * np.pi * 96 * t) * np.exp(-t * 42) * 0.9
        env = np.exp(-t * 45)
    y = (body * 0.9 + thump) * env
    y[:int(0.002 * SR)] *= np.linspace(0, 1, int(0.002 * SR))   # no click at the start
    return y

# ---------------------------------------------------------------- npc murmurs
def murmur(seconds, base, syll, seed):
    r = np.random.default_rng(seed)
    n = int(seconds * SR)
    t = np.arange(n) / SR
    # pitch falls a little through the phrase, like a spoken line ending
    f0 = base * (1.0 - 0.12 * t / seconds) * (1.0 + 0.012 * np.sin(2 * np.pi * 4.6 * t))
    ph = 2 * np.pi * np.cumsum(f0) / SR
    voice = (np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.28 * np.sin(3 * ph) + 0.12 * np.sin(4 * ph))
    # two formant-ish bands give it a vowel colour instead of a pure tone
    voice = bandpass_fft(voice, 180, 900, slope=1.2) + 0.5 * bandpass_fft(voice, 900, 2400, slope=1.4)
    # syllable envelope
    env = np.zeros(n)
    step = seconds / syll
    for k in range(syll):
        a = int(k * step * SR); b = int(min(n, (k + 0.82) * step * SR))
        if b <= a:
            continue
        seg = np.linspace(0, 1, b - a)
        env[a:b] = np.maximum(env[a:b], np.sin(np.pi * seg) ** 0.6 * r.uniform(0.75, 1.0))
    breath = lowpass_fft(r.normal(0, 1, n), 1400) * 0.05
    y = (voice * env + breath * env) * np.exp(-t * 1.2)
    y[:200] *= np.linspace(0, 1, 200); y[-400:] *= np.linspace(1, 0, 400)
    return y

if __name__ == '__main__':
    write('fire_loop.wav', fire_loop())
    write('music_calm.wav', music_calm())
    write('music_tension.wav', music_tension())
    for k in ('dirt', 'grass', 'stone'):
        write('step_%s.wav' % k, step(k))
    for i, (dur, base, syl) in enumerate([(1.15, 128.0, 4), (0.95, 152.0, 3), (1.35, 112.0, 5)], start=1):
        write('npc_murmur_%d.wav' % i, murmur(dur, base, syl, 1000 + i))
