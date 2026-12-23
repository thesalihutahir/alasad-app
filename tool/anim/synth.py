# Original logo sting sounds for the AEF intro and outro, made from scratch (no samples):
# glassy FM bells and soft plucks that follow the pen, a bloom when the logo completes,
# tiny sparkles while the name writes, and a long ringing tail.
import numpy as np, wave
import os
SR = int(os.environ.get("SR", "48000"))
rng = np.random.default_rng(7)

def env(n, a, d):
    t = np.arange(n) / SR
    return np.minimum(1, t / max(a, 1e-4)) * np.exp(-t / d)

def bell(f, dur=3.0, amp=0.3, ratio=3.5, idx=2.2, a=0.002, d=1.1):
    n = int(dur * SR); t = np.arange(n) / SR
    e = env(n, a, d)
    mod = idx * np.exp(-t / 0.35) * np.sin(2 * np.pi * f * ratio * t)
    s = np.sin(2 * np.pi * f * t + mod) * e
    s += 0.35 * np.sin(2 * np.pi * f * 2.76 * t) * env(n, a, d * 0.45)
    s += 0.18 * np.sin(2 * np.pi * f * 5.40 * t) * env(n, a, d * 0.2)
    return amp * s

def pluck(f, dur=1.6, amp=0.25):
    n = int(dur * SR); t = np.arange(n) / SR
    s = sum((0.6 ** k) * np.sin(2 * np.pi * f * (k + 1) * t) * np.exp(-t * (2.2 + 2.5 * k)) for k in range(5))
    return amp * s * np.minimum(1, t / 0.0015)

def noise_band(dur, f0, f1, amp, a=0.08, shape='swish'):
    n = int(dur * SR); x = rng.standard_normal(n)
    X = np.fft.rfft(x); fr = np.fft.rfftfreq(n, 1 / SR)
    # Sweep: build in short frames with a moving band.
    out = np.zeros(n); fl = 2048; hop = 512; win = np.hanning(fl)
    for i in range(0, n - fl, hop):
        p = i / max(1, n - fl)
        fc = f0 * (f1 / f0) ** p
        seg = rng.standard_normal(fl) * win
        S = np.fft.rfft(seg); ff = np.fft.rfftfreq(fl, 1 / SR)
        S *= np.exp(-0.5 * (np.log(ff + 1) - np.log(fc)) ** 2 / 0.18)
        out[i:i + fl] += np.fft.irfft(S, fl) * win
    t = np.arange(n) / SR
    if shape == 'swish': e = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 2
    else: e = (np.clip(t / dur, 0, 1)) ** 2.2  # swell
    out = out / (np.abs(out).max() + 1e-9)
    return amp * out * e

def sparkle(dur, rate, fmin, fmax, amp):
    n = int(dur * SR); out = np.zeros(n)
    k = int(dur * rate)
    for _ in range(k):
        st = int(rng.uniform(0, dur - 0.3) * SR); f = rng.uniform(fmin, fmax)
        g = bell(f, 0.5, amp * rng.uniform(0.4, 1), ratio=2.0, idx=0.6, d=0.12)
        out[st:st + len(g)] += g[:n - st]
    return out

def sub(f, dur, amp):
    n = int(dur * SR); t = np.arange(n) / SR
    fs = f * (1 + 0.6 * np.exp(-t / 0.05))
    ph = 2 * np.pi * np.cumsum(fs) / SR
    return amp * np.sin(ph) * np.exp(-t / 0.5) * np.minimum(1, t / 0.004)

def add(buf, x, at, pan=0.0):
    i = int(at * SR); x = x[:max(0, buf.shape[1] - i)]
    l = np.cos((pan + 1) * np.pi / 4); r = np.sin((pan + 1) * np.pi / 4)
    buf[0, i:i + len(x)] += x * l * 1.41; buf[1, i:i + len(x)] += x * r * 1.41

def reverb(buf, secs=2.6, wet=0.32):
    n = int(secs * SR); t = np.arange(n) / SR
    out = np.zeros_like(buf)
    for c in range(2):
        ir = rng.standard_normal(n) * np.exp(-t / (secs / 6.5))
        ir[:int(0.012 * SR)] = 0; ir /= np.sqrt((ir ** 2).sum())
        L = buf.shape[1] + n
        y = np.fft.irfft(np.fft.rfft(buf[c], L) * np.fft.rfft(ir, L), L)[:buf.shape[1]]
        out[c] = buf[c] * (1 - wet * 0.5) + y * wet
    return out

def write(name, buf):
    buf = buf / np.abs(buf).max() * 10 ** (-1.5 / 20)
    pcm = (np.clip(buf.T, -1, 1) * 32767).astype(np.int16)
    w = wave.open(name, 'wb'); w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes()); w.close()

E5, Gs5, B5, Cs6, E6, Gs6, B6 = 659.3, 830.6, 987.8, 1108.7, 1318.5, 1661.2, 1975.5

def sting(buf, t0, steps=(E5, Gs5, B5, Cs6)):
    # The pen: a soft swish into each pluck, rising.
    for i, f in enumerate(steps):
        at = t0 + i * 0.3
        add(buf, noise_band(0.32, 1800, 6500, 0.05), at - 0.24, pan=-0.5 + i * 0.33)
        add(buf, pluck(f, 1.4, 0.22) + bell(f * 2, 1.4, 0.05, d=0.4), at, pan=-0.4 + i * 0.27)
    # The bloom as the logo completes: bell chord, a soft low thump, a sparkle burst.
    b = t0 + len(steps) * 0.3 + 0.15
    add(buf, noise_band(0.5, 900, 7000, 0.09), b - 0.42)
    for f, a, p in [(E5, 0.26, -0.2), (B5, 0.2, 0.25), (E6, 0.14, -0.35), (Gs6, 0.08, 0.4)]:
        add(buf, bell(f, 4.5, a, d=1.6), b, pan=p)
    add(buf, sub(82.4, 1.6, 0.5), b)
    add(buf, sparkle(1.4, 22, 2600, 6200, 0.05), b + 0.05, pan=0.15)
    # Sparkles while the name writes.
    add(buf, sparkle(1.0, 12, 3000, 5200, 0.035), b + 0.2, pan=-0.2)
    return b

# INTRO preview (7.5 s): pen from 0.45; the bloom ~1.8; a soft airy swell into the video 4.8-6.2.
intro = np.zeros((2, int(7.5 * SR)))
sting(intro, 0.45)
add(intro, noise_band(1.5, 500, 2600, 0.05, shape='swell'), 4.7)
add(intro, bell(B5, 2.5, 0.07, d=0.9), 6.15, pan=0.1)
write(os.environ.get('PFX','')+'intro2.wav', reverb(intro))

# OUTRO preview (9 s): the card arrives 1.4-3.3 (swell), pen from 2.05, bloom ~3.4,
# the address 4.65 and the six icons popping 5.0-5.5, ringing out.
outro = np.zeros((2, int(9.0 * SR)))
add(outro, noise_band(1.3, 400, 2200, 0.05, shape='swell'), 0.8)
b = sting(outro, 2.05)
add(outro, bell(E6, 2.4, 0.08, d=0.8), 4.65, pan=0)
for i, f in enumerate([E6, Gs6, B6, Cs6 * 2, E6 * 2, Gs6 * 2]):
    add(outro, pluck(f, 0.5, 0.05), 5.0 + i * 0.1, pan=-0.6 + i * 0.24)
write(os.environ.get('PFX','')+'outro2.wav', reverb(outro, 3.2, 0.36))
print('ok')
