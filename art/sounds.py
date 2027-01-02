#!/usr/bin/env python3
"""Synthesises every sound in assets/audio. Loops are written as Ogg Vorbis (Godot loops
those safely); one-shots as 16-bit WAV. Run: python art/sounds.py  (numpy, scipy, ffmpeg)"""
import os
import subprocess
import wave

import numpy as np
from scipy.signal import butter, fftconvolve, lfilter, sosfilt

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
SR = 22050
R = np.random.default_rng(404)


def T(sec):
    return np.arange(int(sec * SR)) / SR


def noise(sec):
    return R.uniform(-1, 1, int(sec * SR))


def lp(x, f, order=2):
    return sosfilt(butter(order, f, "lowpass", fs=SR, output="sos"), x)


def hp(x, f, order=2):
    return sosfilt(butter(order, f, "highpass", fs=SR, output="sos"), x)


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], "bandpass", fs=SR, output="sos"), x)


def reso(x, f, q):
    w = 2 * np.pi * f / SR
    r = np.exp(-w / (2 * q))
    return lfilter([1 - r], [1, -2 * r * np.cos(w), r * r], x)


def put(dst, src, at, gain=1.0):
    i = int(at * SR)
    n = min(len(src), len(dst) - i)
    if n > 0:
        dst[i:i + n] += src[:n] * gain


def norm(x, peak=0.9):
    m = np.abs(x).max()
    return x * (peak / m) if m > 0 else x


def room(x, wet=0.28, sec=0.9, damp=3200):
    ir = lp(noise(sec), damp) * np.exp(-T(sec) * 5.5 / sec)
    ir[: int(0.012 * SR)] = 0
    tail = fftconvolve(x, ir)
    tail = norm(tail, np.abs(x).max())
    out = np.concatenate([x, np.zeros(len(tail) - len(x))])
    return out * (1 - wet * 0.4) + tail * wet


def fade(x, a=0.004, b=0.03):
    na, nb = int(a * SR), int(b * SR)
    x = x.copy()
    x[:na] *= np.linspace(0, 1, na)
    x[-nb:] *= np.linspace(1, 0, nb)
    return x


def save(name, x, peak=0.9, loop=False):
    x = norm(x, peak) if loop else fade(norm(x, peak))
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    path = f"{OUT}/{name}.wav"
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm)
    if loop:
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-c:a", "libvorbis", "-q:a", "3", f"{OUT}/{name}.ogg"], check=True)
        os.remove(path)


def seamless(x, cross=0.5):
    n = int(cross * SR)
    ramp = np.linspace(0, 1, n)
    head = x[:n] * np.sqrt(ramp) + x[-n:] * np.sqrt(1 - ramp)
    return np.concatenate([head, x[n:-n]])


def thud(f, decay, sec=0.25, click=0.35):
    t = T(sec)
    body = np.sin(2 * np.pi * f * t * np.exp(-t * 3)) * np.exp(-t * decay)
    return body + lp(noise(sec), 900) * np.exp(-t * decay * 1.8) * click * 3


def clink(f, sec=0.18, decay=30):
    t = T(sec)
    return sum(np.sin(2 * np.pi * f * k * t) * np.exp(-t * decay * (1 + i * 0.4)) / (i + 1) for i, k in enumerate((1, 2.76, 5.4, 8.93)) if f * k < SR / 2)


def creak(sec, r0, r1, resonances, jitter=0.35):
    """Stick-slip: a train of tiny impacts ringing the wood."""
    n = int(sec * SR)
    pulses = np.zeros(n)
    t = 0.0
    while t < sec - 0.01:
        u = t / sec
        rate = r0 + (r1 - r0) * u + 14 * np.sin(u * 9)
        pulses[int(t * SR)] = (0.5 + R.random()) * np.sin(np.pi * min(max(u, 0.04), 0.96)) ** 0.7
        t += max(0.004, (1 + R.uniform(-jitter, jitter)) / max(rate, 8))
    return sum(norm(reso(pulses, f, q)) * g for f, q, g in resonances)


def voice(sec, f0, formants, breath=0.25):
    """A crude throat: buzzing source through vowel resonances."""
    t = T(sec)
    phase = np.cumsum(f0 / SR) if np.ndim(f0) else t * f0
    src = (np.mod(phase, 1.0) * 2 - 1) * (1 - breath) + noise(sec) * breath * 1.6
    return sum(norm(bp(src, f * 0.82, f * 1.18)) * g for f, g in formants)


def footsteps():
    for i in range(4):
        x = np.zeros(int(0.3 * SR))
        put(x, thud(85 + i * 9, 38, 0.2, 0.25), 0.0, 0.8)
        put(x, bp(noise(0.05), 900, 3800) * np.exp(-T(0.05) * 90), 0.012, 0.7)
        if i % 2:
            put(x, creak(0.16, 90, 60, [(520 + i * 60, 9, 1), (1300, 12, 0.4)]), 0.07, 0.18)
        save(f"step{i + 1}", room(x, 0.16, 0.5), 0.55)
    for i in range(3):
        x = np.zeros(int(0.45 * SR))
        put(x, thud(52 + i * 6, 20, 0.35, 0.5), 0.0, 1.0)
        put(x, bp(noise(0.12), 300, 1600) * np.exp(-T(0.12) * 30), 0.02, 0.9)
        save(f"stalk{i + 1}", room(x, 0.3, 0.8), 0.85)


def doors():
    for i, (a, b) in enumerate(((28, 75), (60, 22))):
        x = creak(1.15, a, b, [(430 + i * 90, 14, 1.0), (1120 + i * 160, 18, 0.6), (2300, 20, 0.22)])
        save(f"creak{i + 1}", room(x, 0.3), 0.6)
    x = np.zeros(int(0.5 * SR))
    put(x, thud(70, 18, 0.4, 0.6), 0.02)
    put(x, clink(900, 0.1, 55), 0.0, 0.25)
    put(x, clink(1500, 0.06, 80), 0.06, 0.2)
    save("slam", room(x, 0.35, 1.1), 0.85)
    x = np.zeros(int(0.8 * SR))
    for k, at in enumerate((0.0, 0.14, 0.24, 0.42)):
        put(x, clink(620 + 40 * k, 0.12, 40), at, 0.4)
        put(x, thud(120, 40, 0.15, 0.4), at, 0.8)
    save("locked", room(x, 0.25), 0.75)
    x = np.zeros(int(1.5 * SR))
    for at in (0.0, 0.36, 0.72):
        put(x, thud(105, 24, 0.3, 0.35) + np.pad(clink(240, 0.18, 26), (0, int(0.12 * SR))) * 0.25, at, 1.0)
    save("knock", room(x, 0.4, 1.3), 0.9)
    x = np.zeros(int(0.7 * SR))
    put(x, bp(noise(0.4), 500, 2500) * np.sin(np.pi * T(0.4) / 0.4) ** 0.5 * (0.6 + 0.4 * np.sin(T(0.4) * 160)), 0.0, 0.5)
    put(x, thud(130, 35, 0.2, 0.4), 0.4, 0.8)
    save("drawer", room(x, 0.2, 0.6), 0.6)
    x = np.zeros(int(0.9 * SR))
    put(x, creak(0.45, 45, 80, [(610, 12, 1), (1500, 16, 0.4)]), 0.0, 0.7)
    put(x, thud(110, 28, 0.25, 0.3), 0.46, 0.6)
    save("wardrobe", room(x, 0.2, 0.6), 0.6)


def objects():
    x = np.zeros(int(0.5 * SR))
    for k, f in enumerate((1900, 2500, 2100)):
        put(x, clink(f, 0.2, 35), k * 0.045, 0.35)
    put(x, bp(noise(0.1), 800, 3000) * np.exp(-T(0.1) * 35), 0.0, 0.4)
    save("pickup", room(x, 0.15, 0.5), 0.5)
    x = np.zeros(int(0.5 * SR))
    for _ in range(26):
        d = R.uniform(0.01, 0.05)
        put(x, hp(noise(d), 2200) * np.sin(np.pi * T(d) / d), R.uniform(0, 0.4), R.uniform(0.15, 0.7))
    save("paper", x, 0.4)
    save("beep", np.sin(2 * np.pi * 1180 * T(0.09)) + 0.3 * np.sin(2 * np.pi * 2360 * T(0.09)), 0.3)
    t = T(0.45)
    save("deny", lp(np.sign(np.sin(2 * np.pi * 118 * t)) + np.sign(np.sin(2 * np.pi * 124 * t)), 1400) * (t % 0.22 < 0.18), 0.45)
    x = np.zeros(int(1.4 * SR))
    for k in range(9):
        put(x, clink(1300 + R.integers(-150, 150), 0.07, 70), k * 0.055, 0.25)
    put(x, thud(62, 12, 0.5, 0.5), 0.55, 1.0)
    put(x, creak(0.6, 30, 55, [(280, 10, 1), (900, 14, 0.4)]), 0.65, 0.5)
    save("safe", room(x, 0.25), 0.75)
    x = np.zeros(int(0.5 * SR))
    put(x, clink(1700, 0.15, 30), 0.0, 0.5)
    put(x, thud(170, 35, 0.2, 0.4), 0.09, 0.9)
    save("fuse", room(x, 0.2, 0.5), 0.65)
    x = np.zeros(int(1.0 * SR))
    put(x, thud(75, 16, 0.4, 0.7), 0.0, 1.0)
    put(x, clink(430, 0.35, 12), 0.01, 0.5)
    zap = hp(noise(0.5), 1500) * (R.random(int(0.5 * SR)) < 0.08) * np.exp(-T(0.5) * 6)
    put(x, zap, 0.08, 2.5)
    save("lever", room(x, 0.3), 0.9)
    t = T(2.6)
    ramp = np.clip(t / 1.4, 0, 1)
    hum = sum(np.sin(2 * np.pi * np.cumsum((30 + 70 * ramp) * k) / SR) / k for k in (1, 2, 3, 5))
    save("power", room((hum * ramp + hp(noise(2.6), 2000) * np.exp(-t * 5) * 0.4) * np.exp(-np.maximum(t - 1.6, 0) * 3), 0.3), 0.7)


def horrors():
    t = T(1.7)
    f0 = 260 + 420 * np.clip(t * 4, 0, 1) - 130 * t + 45 * np.sin(2 * np.pi * 31 * t)
    x = voice(1.7, f0, [(850, 1), (1700, 0.8), (3100, 0.6)], 0.45)
    x += voice(1.7, f0 * 1.06, [(700, 0.7), (2300, 0.5)], 0.3)
    x = np.tanh(x * 2.5) * np.clip(t * 25, 0, 1) * np.clip((1.7 - t) * 2.2, 0, 1)
    save("screech", room(x, 0.35, 1.2, 5000), 0.95)
    for i in range(2):
        t = T(1.6)
        f0 = 55 + 14 * i + 10 * np.sin(2 * np.pi * 2.3 * t)
        x = voice(1.6, f0, [(320, 1), (760, 0.55), (1900, 0.15)], 0.35)
        x *= (0.55 + 0.45 * np.sin(2 * np.pi * (17 + i * 6) * t)) * np.sin(np.pi * t / 1.6) ** 0.8
        save(f"growl{i + 1}", room(x, 0.3), 0.8)
    t = T(2.2)
    x = sum(np.sin(2 * np.pi * np.cumsum(f * (1 - 0.12 * t)) / SR) for f in (196, 208, 277, 415, 587, 932))
    x = x * np.exp(-t * 1.8) + np.pad(thud(48, 6, 1.0, 1.0), (0, int(1.2 * SR))) * 6 + hp(noise(2.2), 3000) * np.exp(-t * 9) * 3
    save("sting", room(np.tanh(x * 0.5), 0.3, 1.2), 0.95)
    vowels = [(730, 1090), (530, 1840), (270, 2290), (570, 840), (300, 870)]
    for i in range(3):
        x = np.zeros(int(2.6 * SR))
        at = 0.05
        while at < 2.1:
            d = R.uniform(0.10, 0.28)
            f1, f2 = vowels[R.integers(len(vowels))]
            n = noise(d)
            s = norm(bp(n, f1 * 1.2, f1 * 1.6)) * 0.5 + norm(bp(n, f2 * 0.9, f2 * 1.15)) + norm(hp(n, 4200)) * (0.5 if R.random() < 0.4 else 0.05)
            put(x, s * np.sin(np.pi * T(d) / d) ** 1.5, at, R.uniform(0.4, 1.0))
            at += d * R.uniform(0.8, 1.35)
        save(f"whisper{i + 1}", room(x, 0.4, 1.4, 4500), 0.5)
    x = np.zeros(int(0.9 * SR))
    put(x, thud(52, 22, 0.25, 0.05), 0.02, 1.0)
    put(x, thud(46, 24, 0.25, 0.05), 0.24, 0.75)
    save("heart", lp(x, 220), 0.9)
    x = np.zeros(int(4.5 * SR))
    hiss = bp(noise(4.5), 500, 5000) * (0.35 + 0.25 * np.sin(T(4.5) * 13) * np.sin(T(4.5) * 3.1))
    x += hiss * 0.5
    at = 0.6
    for f1, f2, d in ((400, 2000, 0.3), (550, 850, 0.35), (300, 900, 0.25), (650, 1700, 0.3), (500, 1500, 0.55)):
        s = voice(d, 128 + R.uniform(-12, 12), [(f1, 1), (f2, 0.7)], 0.12) * np.sin(np.pi * T(d) / d) ** 0.6
        put(x, s, at, 0.9)
        at += d + R.uniform(0.08, 0.3)
    put(x, clink(300, 0.1, 50), 0.05, 1.0)
    save("recording", x, 0.75)


def loops():
    sec = 24.5
    t = T(sec)
    wind = bp(noise(sec), 120, 620) * (0.55 + 0.45 * np.sin(2 * np.pi * t / 9.7) * np.sin(2 * np.pi * t / 4.3))
    drone = np.sin(2 * np.pi * 43 * t) * 0.5 + np.sin(2 * np.pi * 43.4 * t) * 0.5 + np.sin(2 * np.pi * 65.2 * t) * 0.15
    x = norm(wind, 0.35) + drone * 0.16
    for at in (3.1, 9.4, 15.8, 20.2):
        put(x, room(creak(R.uniform(0.5, 1.0), 20, 45, [(R.uniform(250, 500), 16, 1), (1100, 18, 0.3)]), 0.6, 1.8), at, 0.09)
    for at in np.cumsum(R.uniform(0.9, 2.8, 14)):
        if at < sec - 1:
            drip = np.sin(2 * np.pi * np.cumsum(900 + 1400 * T(0.06) / 0.06) / SR) * np.exp(-T(0.06) * 55)
            put(x, room(drip, 0.6, 1.2), at, 0.07)
    put(x, room(thud(55, 14, 0.5, 0.5), 0.7, 2.0), 12.3, 0.22)
    save("ambience", seamless(x, 0.5), 0.6, True)
    sec = 6.6
    x = np.zeros(int(sec * SR))
    for k in range(16):
        put(x, thud(60, 16, 0.3, 0.4), k * 0.4, 1.0 if k % 2 == 0 else 0.6)
        put(x, hp(noise(0.06), 3500) * np.exp(-T(0.06) * 60), k * 0.4 + 0.2, 0.35)
    t = T(sec)
    strings = sum((np.mod(t * f, 1.0) * 2 - 1) for f in (233, 247, 311, 349)) * (0.6 + 0.4 * np.sin(2 * np.pi * 7.5 * t))
    x += lp(strings, 2400) * 0.12
    save("chase", seamless(x, 0.2), 0.75, True)
    sec = 4.6
    t = T(sec)
    cycle = np.mod(t / 2.2, 1.0)
    env = np.where(cycle < 0.42, np.sin(np.pi * cycle / 0.42), np.where(cycle > 0.5, 0.75 * np.sin(np.pi * (cycle - 0.5) / 0.5), 0))
    rasp = bp(noise(sec), 250, 1500) * (0.6 + 0.4 * np.sin(2 * np.pi * 34 * t))
    x = (norm(rasp) + norm(voice(sec, 62 + 4 * np.sin(t * 5), [(420, 1), (1100, 0.4)], 0.5)) * 0.35) * np.abs(env) ** 1.4
    save("breathing", seamless(x, 0.2), 0.7, True)
    t = T(3.2)
    buzz = sum(np.sin(2 * np.pi * 100 * k * t) / k for k in (1, 2, 3, 5, 7, 11))
    x = buzz * 0.4 + hp(noise(3.2), 4000) * (R.random(len(t)) < 0.01) * 3
    save("buzz", seamless(x, 0.2), 0.35, True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    footsteps()
    doors()
    objects()
    horrors()
    loops()
    print(len(os.listdir(OUT)), "sounds,", sum(os.path.getsize(f"{OUT}/{f}") for f in os.listdir(OUT)) // 1024, "KB")
