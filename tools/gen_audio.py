#!/usr/bin/env python3
"""Procedural sound set for "Harlan Road".

Synthesizes every sound effect / ambience bed of the game with numpy only,
writes a temporary 44.1 kHz 16-bit mono WAV per sound and encodes it to
OGG Vorbis (ffmpeg, libvorbis -q:a 5) in assets/audio/<id>.ogg.

    python3 tools/gen_audio.py            # regenerate everything
    python3 tools/gen_audio.py id1 id2    # regenerate only these ids
    python3 tools/gen_audio.py --check    # only verify the files on disk
    python3 tools/gen_audio.py --list     # print the ids

Everything is deterministic: each sound draws from its own RNG seeded by its
id. Loops are built periodically (circular FFT filtering, integer-cycle
oscillators, wrap-around event placement) so the last sample runs straight
into the first. assets/audio/manifest.json is rewritten on every run.
"""
import json
import multiprocessing
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import wave
import zlib

import numpy as np

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "audio")
TAU = 2.0 * np.pi


# =============================================================================
# DSP toolkit
# =============================================================================
def N(seconds):
    return int(round(seconds * SR))


def T(n):
    return np.arange(n) / SR


def db(x):
    return 10.0 ** (x / 20.0)


def white(n, rng):
    return rng.standard_normal(n)


def _fastlen(n):
    m = 1
    while m < n:
        m *= 2
    return m


# ---- magnitude shapes (functions of frequency in Hz) ------------------------
def g_lp(f, fc, order=2):
    return 1.0 / np.sqrt(1.0 + (f / fc) ** (2 * order))


def g_hp(f, fc, order=2):
    ff = np.maximum(f, 1e-9)
    return 1.0 / np.sqrt(1.0 + (fc / ff) ** (2 * order))


def g_bp(f, lo, hi, order=2):
    return g_hp(f, lo, order) * g_lp(f, hi, order)


def g_res(f, fc, q):
    """Two-pole band-pass resonance, unity gain at fc, 6 dB/oct skirts."""
    r = f / fc
    return (r / q) / np.sqrt((1.0 - r * r) ** 2 + (r / q) ** 2)


def _minphase(G, n):
    """Minimum-phase spectrum with magnitude G (rfft grid of an n-point FFT)."""
    c = np.fft.irfft(np.log(np.maximum(G, 1e-4)), n)
    w = np.zeros(n)
    w[0] = 1.0
    w[1:(n + 1) // 2] = 2.0
    if n % 2 == 0:
        w[n // 2] = 1.0
    return np.exp(np.fft.rfft(c * w))


def filt(x, gain, circ=False, minphase=False):
    """FFT-domain filter. gain: callable f->magnitude.

    circ=True  : circular convolution (output is periodic -> loop safe).
    circ=False : zero padded so nothing wraps around.
    minphase   : causal (no pre-ringing) instead of zero-phase.
    """
    n = len(x)
    if circ:
        m, pad, xp = n, 0, x
    else:
        pad = 8192
        m = _fastlen(n + 2 * pad)
        xp = np.zeros(m)
        xp[pad:pad + n] = x
    G = gain(np.fft.rfftfreq(m, 1.0 / SR))
    if minphase:
        G = _minphase(G, m)
    y = np.fft.irfft(np.fft.rfft(xp) * G, m)
    return y if circ else y[pad:pad + n]


def lp(x, fc, order=2, **kw):
    return filt(x, lambda f: g_lp(f, fc, order), **kw)


def hp(x, fc, order=2, **kw):
    return filt(x, lambda f: g_hp(f, fc, order), **kw)


def bp(x, lo, hi, order=2, **kw):
    return filt(x, lambda f: g_bp(f, lo, hi, order), **kw)


def formfilt(x, forms, base=0.0, **kw):
    """Parallel formant bank: forms = [(fc, q, amp), ...]."""
    return filt(x, lambda f: base + sum(a * g_res(f, fc, q) for fc, q, a in forms), **kw)


def unit(x):
    s = np.std(x)
    return x / s if s > 0 else x


def nrm(x):
    p = np.max(np.abs(x))
    return x / p if p > 0 else x


def bn(n, rng, lo, hi, order=2):
    """Stationary band-limited noise, unit RMS, periodic over n samples."""
    return unit(bp(white(n, rng), lo, hi, order, circ=True))


def colored(n, rng, slope_db_oct, lo=20.0, hi=20000.0):
    """Noise with a spectral slope (-3 pink, -6 brown), unit RMS, periodic."""
    e = slope_db_oct / 6.0206
    return unit(filt(white(n, rng),
                     lambda f: np.maximum(f, lo) ** e * g_hp(f, lo, 2) * g_lp(f, hi, 2),
                     circ=True))


def wander(n, rng, rate):
    """Smooth random modulation: zero mean, unit std, periodic over n."""
    return unit(filt(white(n, rng), lambda f: g_lp(f, rate, 2), circ=True))


def sat(x, drive):
    """Soft saturation that keeps the peak where it was."""
    p = np.max(np.abs(x))
    if p <= 0:
        return x
    return np.tanh(drive * x / p) / np.tanh(drive) * p


def phase(f):
    return TAU * np.cumsum(f) / SR


def loop_phase(f):
    """Phase of a time-varying oscillator nudged to an integer cycle count."""
    n = len(f)
    cyc = np.sum(f) / SR
    return TAU * np.cumsum(f + (np.round(cyc) - cyc) * SR / n) / SR


def seg(n, pts):
    """Piecewise linear curve through [(t, v), ...] sampled at n points."""
    ts, vs = zip(*pts)
    return np.interp(T(n), ts, vs)


def ad_at(n, t0, att, dec, hold=0.0):
    """Raised-cosine attack then exponential decay, starting at t0."""
    t = T(n) - t0
    a = np.clip(t / max(att, 1e-5), 0.0, 1.0)
    a = 0.5 - 0.5 * np.cos(np.pi * a)
    d = np.exp(-np.maximum(t - att - hold, 0.0) / dec)
    return np.where(t < 0, 0.0, a * d)


def bump_arr(m, rise=0.3, p=1.0):
    """Smooth 0->1->0 hump of m samples; peak at rise*m."""
    u = np.arange(m) / max(m, 1)
    up = 0.5 - 0.5 * np.cos(np.pi * np.clip(u / rise, 0, 1))
    dn = 0.5 + 0.5 * np.cos(np.pi * np.clip((u - rise) / (1 - rise), 0, 1))
    return (up * dn) ** p


def put(buf, x, t0, g=1.0, wrap=False):
    """Mix x into buf at time t0 (seconds). wrap=True wraps around (loops)."""
    i = int(round(t0 * SR))
    n = len(buf)
    if wrap:
        np.add.at(buf, (i + np.arange(len(x))) % n, g * x)
        return
    if i < 0:
        x = x[-i:]
        i = 0
    m = min(len(x), n - i)
    if m > 0:
        buf[i:i + m] += g * x[:m]


def bump(n, t0, dur, rise=0.3, p=1.0, wrap=False):
    out = np.zeros(n)
    put(out, bump_arr(N(dur), rise, p), t0, 1.0, wrap)
    return out


def fade(x, fi=0.005, fo=0.015):
    x = x.copy()
    a, b = min(N(fi), len(x) // 2), min(N(fo), len(x) // 2)
    if a > 0:
        x[:a] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(a) / a)
    if b > 0:
        x[-b:] *= 0.5 + 0.5 * np.cos(np.pi * (np.arange(b) + 1) / b)
    return x


def conv(x, h):
    m = len(x) + len(h) - 1
    k = _fastlen(m)
    return np.fft.irfft(np.fft.rfft(x, k) * np.fft.rfft(h, k), k)[:m]


def modes(n, freqs, decs, amps, rng=None, t0=0.0, att=0.0004):
    """Modal impact: sum of exponentially decaying sines starting at t0."""
    out = np.zeros(n)
    i0 = N(t0)
    if i0 >= n:
        return out
    t = T(n - i0)
    y = np.zeros(n - i0)
    for f, d, a in zip(freqs, decs, amps):
        m = min(len(t), N(8 * d) + 1)
        ph = rng.uniform(0, TAU) if rng is not None else 0.0
        y[:m] += a * np.exp(-t[:m] / d) * np.sin(TAU * f * t[:m] + ph)
    k = min(len(y), max(2, N(att)))
    y[:k] *= np.linspace(0, 1, k)
    out[i0:] = y
    return out


def nburst(n, rng, t0, lo, hi, att, dec, order=2):
    """Band-limited noise burst with attack/decay envelope at t0."""
    return bn(n, rng, lo, hi, order) * ad_at(n, t0, att, dec)


def reverb(x, rng, rt=1.2, wet=0.3, lo=200.0, hi=4000.0, pre=0.015, dark_rt=None):
    """Cheap diffuse reverb: convolution with decaying coloured noise."""
    m = N(1.2 * max(rt, dark_rt or 0.0))
    t = T(m)
    ir = bn(m, rng, lo, hi, 1) * np.exp(-6.91 * t / rt)
    if dark_rt:
        ir += 1.6 * bn(m, rng, lo * 0.5, lo * 3.0, 2) * np.exp(-6.91 * t / dark_rt)
    k = N(0.003)
    ir[:k] *= np.linspace(0, 1, k)
    ir /= np.sqrt(np.sum(ir ** 2))
    y = conv(x, ir)
    out = x.copy()
    d = N(pre)
    out[d:] += wet * y[:len(x) - d]
    return out


def harm(f0, nh=40, tilt=1.0, fmax=9000.0):
    """Additive band-limited harmonic source. Returns (signal, phase)."""
    ph = phase(f0)
    y = np.zeros(len(f0))
    for k in range(1, nh + 1):
        if k * f0.min() > fmax:
            break
        y += k ** (-tilt) * np.sin(k * ph) * np.clip((fmax - k * f0) / (0.1 * fmax), 0, 1)
    return y, ph


def stickslip(n, rng, rate_pts, amp_pts, jitter=0.08, amp_jit=0.3):
    """Irregular impulse train (stick-slip friction). rate in pulses/s."""
    rt, rv = zip(*rate_pts)
    at, av = zip(*amp_pts)
    buf = np.zeros(n)
    t = rt[0]
    end = min(n / SR, rt[-1])
    while t < end:
        r = np.interp(t, rt, rv)
        a = np.interp(t, at, av)
        buf[min(n - 1, int(t * SR))] += a * max(0.15, 1 + amp_jit * rng.standard_normal())
        t += (1.0 / max(r, 2.0)) * max(0.3, 1 + jitter * rng.standard_normal())
    return buf


def body_ir(rng, freqs, decs, amps, noise=0.0, nlo=600.0, nhi=5000.0, ndec=0.003):
    """Short resonant-body impulse response (modes + a little noise)."""
    n = N(min(1.0, 8 * max(decs))) + 64
    ir = modes(n, freqs, decs, amps, None, 0.0, 0.0002)
    if noise:
        ir += noise * bn(n, rng, nlo, nhi) * np.exp(-T(n) / ndec)
    return ir


def click_metal(n, rng, t0, base=2000.0, dec=0.012, g=1.0, tick=0.5):
    """Small metallic click (latch, switch contact, pin)."""
    ratios = np.array([1.0, 1.47, 2.09, 2.83, 3.91, 5.3]) * (1 + 0.04 * rng.standard_normal(6))
    fr = base * ratios
    fr = fr[fr < 16000]
    k = len(fr)
    y = modes(n, fr, dec * np.array([1, .8, .6, .45, .3, .2])[:k],
              rng.uniform(0.4, 1.0, k) * np.array([1, .9, .7, .5, .35, .2])[:k], rng, t0)
    y += tick * nburst(n, rng, t0, 1800, 9000, 0.0002, 0.0012)
    return g * y


def thunk(n, rng, t0, f0=120.0, dec=0.06, g=1.0, bright=0.3, nz=0.5):
    """Dull wooden / hollow thump."""
    ratios = np.array([1.0, 1.87, 2.83, 4.31, 6.1]) * (1 + 0.05 * rng.standard_normal(5))
    y = modes(n, f0 * ratios, dec * np.array([1, .6, .42, .3, .2]),
              np.array([1, .55, .32, .2 * (0.5 + bright), .12 * bright]), rng, t0, 0.001)
    y += nz * nburst(n, rng, t0, 60, max(400.0, f0 * 6), 0.0015, 0.010) * 0.6
    return g * y


def metal_ping(n, rng, t0, base, dec, g=1.0, nm=6, spread=1.0):
    """Inharmonic metallic ping (keys, chain links, glass shards)."""
    ratios = np.cumprod(np.concatenate([[1.0], rng.uniform(1.25, 1.75, nm - 1) ** spread]))
    fr = base * ratios
    fr = fr[fr < 17000]
    k = len(fr)
    decs = dec * (fr[0] / fr) ** 0.6 * rng.uniform(0.6, 1.2, k)
    amps = rng.uniform(0.3, 1.0, k) * (fr[0] / fr) ** 0.4
    return g * modes(n, fr, decs, amps, rng, t0, 0.0002)


# Fixed random phase table for dense harmonic buzzes (quadratic phases chirp audibly).
_BUZZ_PH = np.random.default_rng(1966).uniform(0, TAU, 96)


def buzz(ph, k0, k1, step=1, tilt=0.5):
    """Sum of harmonics k0..k1 of phase ph with fixed scrambled phases."""
    return sum(np.sin(k * ph + _BUZZ_PH[k % 96]) / k ** tilt for k in range(k0, k1, step))


# =============================================================================
# Registry
# =============================================================================
SOUNDS = {}


def reg(sid, seconds, fn, desc, loop=False, peak=None, rms=None, v=1):
    SOUNDS[sid] = dict(fn=fn, seconds=seconds, loop=loop, desc=desc, peak=peak, rms=rms, v=v)


def reg_n(prefix, count, seconds, fn, desc, **kw):
    secs = seconds if isinstance(seconds, (list, tuple)) else [seconds] * count
    for i in range(count):
        reg("%s_%02d" % (prefix, i + 1), secs[i], fn, "%s (variant %d)" % (desc, i + 1), v=i + 1, **kw)


# =============================================================================
# Ambience loops
# =============================================================================
def g_crickets(n, rng, v):
    L = n / SR
    out = np.zeros(n)
    # pitch Hz, chirps per loop, pulses per chirp, pulse period s, gain, resting share
    voices = [(4380.0, 46, 4, 0.034, 1.00, 0.10),
              (4810.0, 53, 3, 0.030, 0.48, 0.28),
              (4090.0, 41, 4, 0.039, 0.28, 0.38),
              (5120.0, 57, 3, 0.028, 0.15, 0.45)]
    for fc, nch, npl, pp, g, rest in voices:
        per = L / nch
        off = rng.uniform(0, per)
        act = wander(n, rng, 0.12)
        thr = np.quantile(act, rest)
        m = N(pp * 0.64)
        u = np.arange(m) / m
        e = np.sin(np.pi * u ** 0.8) ** 1.6
        tt = T(m)
        for c in range(nch):
            t0 = off + c * per + rng.normal(0, 0.004)
            if act[int(t0 * SR) % n] < thr:
                continue
            ca = g * (1 + 0.12 * rng.standard_normal())
            for p in range(npl):
                f = fc * (1 + 0.003 * rng.standard_normal())
                ph = TAU * (f * tt + 0.5 * (0.035 * fc / (m / SR)) * tt ** 2)
                tone = np.sin(ph) + 0.04 * np.sin(2 * ph)
                put(out, tone * e, t0 + p * pp, ca * (0.5 + 0.5 * min(1.0, (p + 1) / 2.0)), wrap=True)
    # slight distance softening and a touch of slap from the field edge
    out = out + 0.18 * np.roll(lp(out, 3800, 1, circ=True), N(0.085))
    t = T(n)
    kat = bn(n, rng, 7500, 11500, 3) * (0.5 + 0.5 * np.sin(TAU * 9 * t)) ** 4
    kat *= 0.55 + 0.45 * np.tanh(wander(n, rng, 0.2))
    air = colored(n, rng, -6, 30, 1500)
    return out + 0.035 * kat + 0.012 * air


def g_wind_loop(n, rng, v):
    swell = np.exp(0.45 * wander(n, rng, 0.11))
    swell2 = np.exp(0.5 * wander(n, rng, 0.17))
    flut = 1 + 0.12 * wander(n, rng, 2.5)
    low = colored(n, rng, -5, 42, 280) * swell
    mid = np.zeros(n)
    for fc in (170.0, 310.0, 520.0):
        w = 0.5 + 0.5 * np.tanh(wander(n, rng, 0.14))
        mid += unit(filt(white(n, rng), lambda f: g_res(f, fc, 1.6) * g_lp(f, 900, 2), circ=True)) * w
    air = bn(n, rng, 1800, 6500, 1) * swell2 ** 1.5
    return (low + 0.6 * mid * swell2 + 0.04 * air) * flut


def g_corn(n, rng, v):
    sw = 0.65 * wander(n, rng, 0.55) + 0.35 * wander(n, rng, 0.2)
    sw = (0.5 + 0.5 * np.tanh(1.5 * sw)) ** 1.5 + 0.05
    dens = 0.003 + 0.05 * sw
    sp = white(n, rng) * (rng.random(n) < dens) * rng.random(n)
    leaf = lambda f: g_bp(f, 1400, 9000, 2) * (0.5 + g_res(f, 3400, 2.0) + 0.7 * g_res(f, 5600, 2.5))
    crack = filt(sp, leaf, circ=True)
    crack = sat(crack, 4.0)
    crack /= np.std(crack) + 1e-12
    flut = np.maximum(0, 0.6 + 0.6 * wander(n, rng, 11)) * np.maximum(0, 0.7 + 0.5 * wander(n, rng, 3))
    rustle = unit(filt(white(n, rng), leaf, circ=True)) * flut * sw
    body = bn(n, rng, 250, 1200, 1) * sw
    return sat(0.8 * crack * (0.3 + 0.7 * sw) + 0.7 * rustle + 0.10 * body, 2.5)


def g_fridge(n, rng, v):
    t = T(n)
    L = n / SR
    out = np.zeros(n)
    for k, a in ((1, 0.55), (2, 1.0), (3, 0.30), (4, 0.34), (5, 0.10), (6, 0.14), (8, 0.05)):
        out += a * np.sin(TAU * 60 * k * t + rng.uniform(0, TAU)) * (1 + 0.03 * np.sin(TAU * t / L * (k % 3 + 1)))
    rot = 175.0 / L  # compressor rotation (~29.2 Hz at 6 s), integer cycles
    for k, a in ((1, 0.25), (2, 0.12), (3, 0.08), (7, 0.03)):
        out += a * np.sin(TAU * rot * k * t + rng.uniform(0, TAU))
    buzz = bn(n, rng, 350, 1500, 2) * np.abs(np.sin(TAU * 60 * t)) ** 3
    # loose-panel rattle: tiny pings once per rotation, random strength
    imp = np.zeros(n)
    idx = (np.arange(175) * (n / 175.0)).astype(int)
    imp[idx] = rng.random(175) ** 3
    rat = filt(imp, lambda f: g_res(f, 740, 9) + 0.6 * g_res(f, 1830, 12) + 0.3 * g_res(f, 2900, 10),
               circ=True, minphase=True)
    hiss = colored(n, rng, -3, 200, 6000)
    return out + 0.10 * buzz + 0.5 * rat / (np.max(np.abs(rat)) + 1e-9) * 0.12 + 0.02 * hiss


def g_tv_static(n, rng, v):
    t = T(n)
    x = filt(white(n, rng), lambda f: g_hp(f, 250, 1) * g_lp(f, 8500, 1) * (1 + 0.5 * g_res(f, 3000, 0.8)),
             circ=True)
    x = unit(x)
    flut = 1 + 0.07 * wander(n, rng, 7) + 0.04 * np.sin(TAU * 60 * t) + 0.03 * wander(n, rng, 0.7)
    grain = unit(white(n, rng) * (rng.random(n) < 0.02))
    grain = bp(grain, 1500, 9000, 1, circ=True)
    whine = 0.010 * np.sin(TAU * 7867 * t) + 0.004 * np.sin(TAU * 15734 * t)
    return x * flut + 0.12 * unit(grain) + whine


def _radio_band(x, circ=True):
    return filt(x, lambda f: g_hp(f, 300, 3) * g_lp(f, 3500, 4) * (1 + 0.6 * g_res(f, 1800, 1.2)), circ=circ)


def g_radio_static(n, rng, v):
    L = n / SR
    hiss = white(n, rng) * (1 + 0.25 * wander(n, rng, 0.6) + 0.12 * wander(n, rng, 5))
    hiss2 = bn(n, rng, 600, 1400, 2) * (0.5 + 0.5 * np.tanh(wander(n, rng, 0.4)))
    x = hiss + 1.2 * hiss2
    ev = np.zeros(n)
    for _ in range(26):  # crackles
        m = N(rng.uniform(0.004, 0.045))
        put(ev, white(m, rng) * bump_arr(m, 0.2) * rng.uniform(1.2, 3.0), rng.uniform(0, L), wrap=True)
    for _ in range(14):  # pops
        m = N(0.004)
        put(ev, np.exp(-T(m) / 0.0006) * rng.choice([-1, 1]) * rng.uniform(5, 16), rng.uniform(0, L), wrap=True)
    y = _radio_band(x + ev)
    return sat(y, 2.2)


def g_radio_whine(n, rng, v):
    L = n / SR
    t = T(n)
    x = np.zeros(n)
    bases = [(820.0, 110.0, 1.0), (1040.0, 160.0, 0.8), (1730.0, 260.0, 0.6), (2260.0, 220.0, 0.4)]
    phs = []
    for fb, dev, a in bases:
        f = fb + dev * wander(n, rng, 0.35) + 0.25 * dev * wander(n, rng, 2.0)
        ph = loop_phase(f)
        phs.append(ph)
        am = 0.65 + 0.35 * np.tanh(wander(n, rng, 0.5))
        x += a * np.sin(ph) * am
    x += 0.5 * np.sin(phs[1] - phs[0]) * np.sin(TAU * round(430 * L) / L * t)  # heterodyne product
    x += 0.25 * np.sin(phs[2]) * np.sin(phs[0])
    st = white(n, rng) * (1 + 0.3 * wander(n, rng, 3))
    y = _radio_band(0.55 * x + 0.5 * st)
    y *= 1 + 0.1 * wander(n, rng, 9)
    return sat(y, 2.5)


def g_room_tone(n, rng, v):
    t = T(n)
    x = colored(n, rng, -5, 38, 500) * (1 + 0.1 * wander(n, rng, 0.3))
    x += 0.05 * colored(n, rng, -3, 300, 7000)
    hum = 0.10 * np.sin(TAU * 60 * t) + 0.07 * np.sin(TAU * 120 * t + 1.0) + 0.03 * np.sin(TAU * 180 * t + 2.0)
    return x + hum


def g_creek(n, rng, v):
    L = n / SR
    out = np.zeros(n)
    for _ in range(2600):
        f = np.exp(rng.uniform(np.log(420.0), np.log(4200.0)))
        d = rng.uniform(0.005, 0.022) * (900.0 / f) ** 0.45
        m = N(7 * d)
        tt = T(m)
        fr = f * (1 + rng.uniform(0.03, 0.4) * tt / (7 * d))
        y = np.sin(phase(fr)) * np.exp(-tt / d) * np.minimum(1, tt / 0.0015)
        put(out, y, rng.uniform(0, L), rng.random() ** 3 * (700.0 / f) ** 0.3, wrap=True)
    out = unit(out)
    bed = unit(filt(white(n, rng), lambda f: g_bp(f, 350, 7000, 1) * np.maximum(f, 200) ** -0.4, circ=True))
    gur = np.zeros(n)
    for fc in (560.0, 980.0, 1750.0, 2900.0):
        w = np.maximum(0, wander(n, rng, 3.5)) ** 2
        gur += unit(filt(white(n, rng), lambda f: g_res(f, fc, 3.0), circ=True)) * w
    return out + 0.45 * bed * (1 + 0.15 * wander(n, rng, 1.5)) + 0.30 * gur


def g_dread_drone(n, rng, v):
    L = n / SR
    t = T(n)
    out = np.zeros(n)
    q = 1.0 / L  # all partials and LFOs sit on multiples of 1/L -> periodic
    parts = [(36.0, 1.0, 1), (36.0 + 7 * q, 0.8, 2), (48.0 + q, 0.55, 3), (54.0 + 4 * q, 0.6, 1),
             (55.0 + 9 * q, 0.45, 2), (69.0 - q, 0.4, 3), (41.0 + 3 * q, 0.35, 2)]
    for f, a, k in parts:
        f = round(f * L) / L
        am = 0.6 + 0.4 * np.sin(TAU * k * q * t + rng.uniform(0, TAU))
        ph = rng.uniform(0, TAU)
        out += a * am * (np.sin(TAU * f * t + ph) + 0.18 * np.sin(TAU * 2 * f * t + 2 * ph + 1)
                         + 0.06 * np.sin(TAU * 3 * f * t))
    rum = colored(n, rng, -6, 22, 95) * np.exp(0.35 * wander(n, rng, 0.15))
    x = out / np.max(np.abs(out)) + 0.30 * rum
    return sat(x, 1.4)


def _chitter_click(rng, f=4200.0, dec=0.0012):
    m = N(0.012)
    t = T(m)
    y = np.sin(TAU * f * t + rng.uniform(0, TAU)) * np.exp(-t / dec)
    y += 0.5 * np.sin(TAU * f * 1.63 * t) * np.exp(-t / (dec * 0.7))
    y += 0.35 * np.sin(TAU * f * 0.27 * t) * np.exp(-t / (dec * 2.5))
    y[:8] *= np.linspace(0, 1, 8)
    return y


def _chitter_burst(buf, rng, t0, dur, r0, r1, g, wrap):
    """A run of dry clicks whose rate glides r0 -> r1 (clicks/s)."""
    t = 0.0
    fbase = rng.uniform(3200, 5200)
    while t < dur:
        u = t / dur
        a = g * np.sin(np.pi * min(1.0, u * 0.9 + 0.1)) ** 0.7 * rng.uniform(0.4, 1.0)
        put(buf, _chitter_click(rng, fbase * rng.uniform(0.9, 1.1), rng.uniform(0.0007, 0.002)),
            t0 + t, a, wrap=wrap)
        t += (1.0 / (r0 + (r1 - r0) * u)) * rng.uniform(0.75, 1.3)


def g_moth_presence(n, rng, v):
    L = n / SR
    t = T(n)
    npulse = 7  # 0.7 Hz over 10 s
    per = L / npulse
    pe = np.zeros(n)
    m = N(per)
    shape = bump_arr(m, 0.22, 1.3)
    for k in range(npulse):
        put(pe, shape, k * per, 1.0 + 0.1 * rng.standard_normal(), wrap=True)
    f1, f2, f3 = round(45 * L) / L, round(61.5 * L) / L, round(90 * L) / L
    sub = (np.sin(TAU * f1 * t) + 0.6 * np.sin(TAU * f2 * t + 1.1) + 0.3 * np.sin(TAU * f3 * t)
           + 0.12 * np.sin(TAU * 2 * f2 * t + 0.4)) * (0.12 + pe)
    rum = colored(n, rng, -6, 25, 110) * (0.3 + pe)
    ch = np.zeros(n)
    for _ in range(9):
        _chitter_burst(ch, rng, rng.uniform(0, L), rng.uniform(0.12, 0.5), rng.uniform(25, 60),
                       rng.uniform(40, 110), rng.uniform(0.3, 1.0), True)
    pe_late = np.roll(pe, N(0.35))
    leather = bn(n, rng, 160, 950, 2) * (0.15 + pe_late) * (1 + 0.4 * wander(n, rng, 6))
    imp = np.zeros(n)
    tt = 0.0
    while tt < L:  # leathery creak, denser on the pulses
        i = int(tt * SR) % n
        imp[i] += rng.uniform(0.2, 1.0) * (0.1 + pe_late[i])
        tt += rng.uniform(0.012, 0.05)
    creak = filt(imp, lambda f: (g_res(f, 340, 3) + 0.6 * g_res(f, 720, 4)) * g_lp(f, 1800, 2), circ=True,
                 minphase=True)
    breath = bn(n, rng, 900, 3000, 1) * (0.1 + pe_late) ** 1.5
    return nrm(sub) + 0.35 * rum + 0.16 * nrm(ch) + 0.14 * leather + 0.10 * nrm(creak) + 0.025 * breath


def _heart_thump(rng, f_hi, f_lo, dec, g):
    m = N(0.45)
    t = T(m)
    f = f_lo + (f_hi - f_lo) * np.exp(-t / 0.035)
    y = np.sin(phase(f)) * ad_at(m, 0.0, 0.014, dec)
    y += 0.5 * bn(m, rng, 30, 140, 2) * ad_at(m, 0.0, 0.010, dec * 0.6)
    y += 0.22 * bn(m, rng, 120, 400, 2) * ad_at(m, 0.0, 0.006, 0.025)
    return g * y


def g_heartbeat(n, rng, v):
    out = np.zeros(n)
    per = (n / SR) / 4
    for k in range(4):
        a = 1 + 0.06 * rng.standard_normal()
        put(out, _heart_thump(rng, 96, 54, 0.060, a), 0.05 + k * per, wrap=True)
        put(out, _heart_thump(rng, 112, 66, 0.045, 0.62 * a), 0.05 + k * per + 0.27 + 0.006 * rng.standard_normal(),
            wrap=True)
    return lp(out, 500, 2, circ=True)


def _snort(rng, dur=0.5, g=1.0):
    m = N(dur)
    t = T(m)
    e = bump_arr(m, 0.12, 1.0)
    x = filt(white(m, rng), lambda f: g_bp(f, 250, 3500, 2) * (0.4 + g_res(f, 700, 1.5) + 0.6 * g_res(f, 1900, 2)),
             circ=True)
    flut = 1 + 0.55 * np.sin(TAU * rng.uniform(22, 30) * t) * np.exp(-t / (dur * 0.5))
    return g * unit(x) * e * flut


def g_cattle(n, rng, v):
    out = 0.05 * bn(n, rng, 1200, 6000, 1) * np.maximum(0, wander(n, rng, 1.2)) ** 2  # straw
    out += 0.03 * colored(n, rng, -6, 30, 400)
    m = N(0.5)
    for t0, g in ((0.35, 1.0), (1.9, 0.6), (2.15, 0.8), (4.3, 0.9), (5.7, 0.5), (6.6, 0.75)):
        st = thunk(m, rng, 0.002, rng.uniform(62, 95), rng.uniform(0.045, 0.07), 1.0, 0.2, 0.9)
        st += 0.25 * nburst(m, rng, 0.004, 400, 2500, 0.004, 0.035)  # dirt scrape
        put(out, st, t0 + rng.uniform(-0.05, 0.05), g, wrap=True)
    for t0 in (0.9, 2.6, 3.4, 5.0, 7.1):  # chain clink groups
        for j in range(int(rng.integers(2, 5))):
            pg = metal_ping(N(0.25), rng, 0.001, rng.uniform(1900, 3800), rng.uniform(0.02, 0.06))
            put(out, pg, t0 + j * rng.uniform(0.04, 0.11), 0.10 * rng.uniform(0.4, 1.0), wrap=True)
    for t0, g in ((1.25, 0.45), (3.75, 0.6), (6.05, 0.4)):
        put(out, _snort(rng, rng.uniform(0.4, 0.6)), t0, g * 0.32, wrap=True)
    return out


def _chicken(rng, dur, f_pts, rough=0.15, noise=0.15, g=1.0):
    m = N(dur)
    pts = [(u * dur, f) for u, f in f_pts]
    f0 = seg(m, pts) * (1 + 0.02 * wander(m, rng, 45))
    src, ph = harm(f0, 24, 0.85, 9000)
    src *= 1 + rough * np.sin(0.5 * ph + rng.uniform(0, TAU))
    src = unit(src) + noise * bn(m, rng, 800, 6000, 1)
    y = formfilt(src, [(1150, 4, 1.0), (2300, 5, 0.8), (3500, 6, 0.4), (5200, 6, 0.15)], 0.03)
    e = ad_at(m, 0.0, 0.006, dur * 0.35, dur * 0.25) * np.clip((dur - T(m)) / 0.015, 0, 1)
    return g * nrm(y * e)


def _wing_flutter(rng, dur, rate, lo=250, hi=3200):
    m = N(dur)
    ph = phase(rate * (1 + 0.1 * wander(m, rng, 3)))
    am = np.maximum(0, np.sin(ph)) ** 2.5
    return bn(m, rng, lo, hi, 1) * am * bump_arr(m, 0.25)


def g_chicken_panic(n, rng, v):
    L = n / SR
    out = np.zeros(n)
    t0 = 0.0
    while t0 < L - 0.05:
        bird = rng.integers(0, 4)
        base = (1.0, 1.12, 0.9, 1.25)[bird]
        dur = rng.uniform(0.12, 0.34)
        hi = rng.uniform(780, 1050) * base
        c = _chicken(rng, dur, [(0, hi * 0.55), (0.2, hi), (0.7, hi * 0.92), (1, hi * 0.55)],
                     rough=rng.uniform(0.3, 0.8), noise=rng.uniform(0.2, 0.5))
        put(out, c, t0, rng.uniform(0.35, 1.0) * (1.0, 0.7, 0.55, 0.4)[bird], wrap=True)
        t0 += rng.uniform(0.09, 0.26)
    fl = np.zeros(n)
    for ft in (0.2, 1.3, 2.2, 3.1, 4.0):
        put(fl, _wing_flutter(rng, rng.uniform(0.6, 1.0), rng.uniform(10, 14)), ft + rng.uniform(-0.1, 0.1),
            rng.uniform(0.5, 1.0), wrap=True)
    return nrm(out) + 0.30 * fl + 0.03 * bn(n, rng, 1500, 6000, 1)


def g_dog_growl(n, rng, v):
    L = n / SR
    t = T(n)
    npl = 124  # ~31 pulses/s
    imp = np.zeros(n)
    per = L / npl
    env = np.zeros(n)
    for k in range(npl):
        tk = k * per + rng.normal(0, 0.0022)
        a = rng.uniform(0.55, 1.0)
        imp[int(tk * SR) % n] += a
        put(env, bump_arr(N(per * 0.8), 0.15), tk, a, wrap=True)
    voiced = filt(imp, lambda f: (g_res(f, 340, 2.5) + 0.7 * g_res(f, 820, 3.5) + 0.3 * g_res(f, 2100, 5)
                                  + 0.25 * g_lp(f, 180, 2)) * g_lp(f, 3500, 2), circ=True, minphase=True)
    f0 = 93.0 * (1 + 0.03 * wander(n, rng, 3))
    ph = loop_phase(f0)
    tone = sum(k ** -1.2 * np.sin(k * ph) for k in range(1, 9)) * (0.4 + env)
    tone = formfilt(tone, [(340, 2.5, 1.0), (820, 3.5, 0.5)], 0.1, circ=True)
    nz = filt(white(n, rng), lambda f: g_bp(f, 180, 1700, 2) * (0.4 + g_res(f, 420, 2) + 0.5 * g_res(f, 1100, 3)),
              circ=True)
    nz = unit(nz) * (0.25 + env)
    swell = 0.8 + 0.2 * np.sin(TAU * 2 * t / L - 1.0) + 0.08 * wander(n, rng, 1.5)
    x = (nrm(voiced) * 1.0 + 0.30 * unit(tone) * 0.4 + 0.22 * nz) * swell
    return sat(x, 2.0)


def _pad_voice(n, rng, f, wow, loop, harm_amps=(1.0, 0.25, 0.10, 0.03)):
    out = np.zeros(n)
    for cents in (-7.0, 0.0, 6.0):
        fr = f * 2 ** (cents / 1200.0) * wow
        ph = loop_phase(fr) if loop else phase(fr)
        p0 = rng.uniform(0, TAU)
        for k, a in enumerate(harm_amps, 1):
            out += a * np.sin(k * (ph + p0))
    return out / 3.0


def g_title_hum(n, rng, v):
    L = n / SR
    t = T(n)
    wow = 1 + 0.003 * np.sin(TAU * 6 * t / L) + 0.0012 * np.sin(TAU * 78 * t / L + 1.0) \
        + 0.0015 * wander(n, rng, 1.2)
    e1 = (0.5 + 0.5 * np.cos(TAU * (t - 3.0) / L)) ** 1.6
    e2 = (0.5 + 0.5 * np.cos(TAU * (t - 8.6) / L)) ** 1.6
    pad = _pad_voice(n, rng, 174.61, wow, True) * e1 + 0.9 * _pad_voice(n, rng, 146.83, wow, True) * e2
    pad += 0.25 * _pad_voice(n, rng, 73.42, wow, True, (1.0, 0.2)) * (0.6 + 0.4 * e2)
    pad = lp(pad, 1400, 1, circ=True) * (1 + 0.05 * wander(n, rng, 4))
    hum = np.sin(TAU * 60 * t) + 0.55 * np.sin(TAU * 120 * t + 0.7) + 0.3 * np.sin(TAU * 180 * t + 1.9) \
        + 0.12 * np.sin(TAU * 300 * t)
    hiss = colored(n, rng, -2, 800, 9000) * (1 + 0.08 * wander(n, rng, 5))
    room = colored(n, rng, -6, 25, 400)
    return 0.55 * pad + 0.085 * hum + 0.06 * hiss + 0.10 * room


def _breath_layers(n, rng):
    inh = unit(filt(white(n, rng), lambda f: g_hp(f, 500, 2) * g_lp(f, 6500, 2)
                    * (0.30 + g_res(f, 2100, 1.6) + 0.5 * g_res(f, 3700, 2.5)), circ=True))
    exh = unit(filt(white(n, rng), lambda f: g_hp(f, 250, 2) * g_lp(f, 4500, 2)
                    * (0.25 + g_res(f, 950, 1.5) + 0.6 * g_res(f, 1750, 2.0)), circ=True))
    return inh, exh


def _breath_voice(n, rng, f0, env, circ):
    """Faint voiced 'huh' under an exhale."""
    f = f0 * (1 + 0.02 * wander(n, rng, 4)) * (1 - 0.10 * env / (np.max(env) + 1e-9))
    ph = loop_phase(f) if circ else phase(f)
    src = sum(k ** -1.3 * np.sin(k * ph) for k in range(1, 24))
    y = formfilt(src, [(620, 3, 1.0), (1150, 4, 0.5), (2500, 5, 0.15)], 0.02, circ=True)
    return unit(y) * env


def g_breath_calm(n, rng, v):
    inh, exh = _breath_layers(n, rng)
    ei = np.zeros(n)
    ee = np.zeros(n)
    for c in range(2):
        b = c * 3.0 + 0.1
        put(ei, bump_arr(N(1.15 + 0.05 * c), 0.45, 1.2), b, 0.8, wrap=True)
        put(ee, bump_arr(N(1.45), 0.25, 1.0), b + 1.3, 1.0 - 0.1 * c, wrap=True)
    tex = 1 + 0.15 * wander(n, rng, 18)
    return (0.55 * inh * ei + exh * ee) * tex


def g_breath_hard(n, rng, v):
    inh, exh = _breath_layers(n, rng)
    L = n / SR
    ei = np.zeros(n)
    ee = np.zeros(n)
    per = L / 3
    for c in range(3):
        b = c * per + 0.04
        put(ei, bump_arr(N(0.52), 0.35, 0.9), b, 0.9 + 0.1 * rng.standard_normal(), wrap=True)
        put(ee, bump_arr(N(0.68), 0.16, 0.8), b + 0.56, 1.0 + 0.1 * rng.standard_normal(), wrap=True)
    tex = 1 + 0.22 * wander(n, rng, 25)
    voiced = _breath_voice(n, rng, 118.0, ee, True)
    vin = _breath_voice(n, rng, 150.0, ei, True)
    return (0.8 * inh * ei + exh * ee) * tex + 0.12 * voiced + 0.04 * vin


def g_breath_shaky(n, rng, v):
    inh, exh = _breath_layers(n, rng)
    t = T(n)
    L = n / SR
    ei = np.zeros(n)
    ee = np.zeros(n)
    # three uneven cycles; inhales come in stuttered steps
    for b, steps, ex in ((0.1, 3, 0.9), (2.15, 2, 1.1), (4.05, 3, 0.8)):
        tt = b
        for s in range(steps):
            d = rng.uniform(0.22, 0.34)
            put(ei, bump_arr(N(d), 0.4, 1.0), tt, rng.uniform(0.55, 0.9), wrap=True)
            tt += d * 0.85 + rng.uniform(0.02, 0.06)
        put(ee, bump_arr(N(ex), 0.2, 1.0), tt + 0.08, 0.9, wrap=True)
    trem = 1 + 0.45 * np.sin(loop_phase(8.0 * (1 + 0.15 * wander(n, rng, 0.8)))) * (0.6 + 0.4 * np.sin(TAU * t / L))
    tex = 1 + 0.2 * wander(n, rng, 20)
    voiced = _breath_voice(n, rng, 135.0, ee * trem, True)
    return (0.75 * inh * ei + exh * ee * trem) * tex + 0.06 * voiced


# =============================================================================
# One-shots: breath, wind, house
# =============================================================================
def g_breath_release(n, rng, v):
    inh, exh = _breath_layers(n, rng)
    ee = np.zeros(n)
    ei = np.zeros(n)
    put(ee, bump_arr(N(0.72), 0.09, 0.9), 0.01)
    put(ei, bump_arr(N(0.58), 0.3, 1.0), 0.80)
    voiced = _breath_voice(n, rng, 125.0, ee, False)
    burst = bn(n, rng, 600, 5000, 1) * ad_at(n, 0.012, 0.01, 0.05)
    return exh * ee + 0.6 * inh * ei + 0.10 * voiced + 0.25 * burst


def g_wind_gust(n, rng, v):
    pk = (2.1, 2.7)[v - 1]
    t = T(n)
    L = n / SR
    env = np.interp(t, [0, pk * 0.5, pk, pk + 0.8, L], [0.03, 0.35, 1.0, 0.55, 0.0])
    env = lp(env, 1.2, 2) * (1 + 0.15 * wander(n, rng, 1.5))
    env = np.maximum(env, 0)
    low = colored(n, rng, -5, 42, 320)
    mid = unit(filt(white(n, rng), lambda f: g_res(f, 420 + 60 * v, 1.2) * g_lp(f, 1500, 2), circ=True))
    hi = unit(filt(white(n, rng), lambda f: g_res(f, 900, 1.0) + 0.3 * g_bp(f, 1500, 6000, 1), circ=True))
    flut = 1 + 0.2 * wander(n, rng, 5) * env
    return (low * env + 0.55 * mid * env ** 1.6 + 0.22 * hi * env ** 2.6) * flut


_CREAKS = {
    1: dict(rate=[(0.03, 38), (0.35, 62), (0.75, 96), (1.05, 70), (1.15, 45)],
            amp=[(0.03, 0.2), (0.3, 0.9), (0.8, 1.0), (1.15, 0.2)], base=1.0, jit=0.07, tick=True),
    2: dict(rate=[(0.05, 22), (0.5, 28), (1.0, 44), (1.4, 30), (1.72, 18)],
            amp=[(0.05, 0.4), (0.4, 1.0), (1.2, 0.8), (1.72, 0.15)], base=0.72, jit=0.12, tick=False),
    3: dict(rate=[(0.05, 55), (0.5, 120), (0.9, 150), (1.3, 85), (1.5, 40), (1.9, 64), (2.3, 30)],
            amp=[(0.05, 0.3), (0.6, 1.0), (1.3, 0.6), (1.5, 0.2), (1.9, 0.7), (2.3, 0.1)], base=1.15, jit=0.05,
            tick=True),
    4: dict(rate=[(0.04, 30), (0.3, 34), (0.6, 80), (0.75, 110), (1.1, 48), (1.42, 26)],
            amp=[(0.04, 0.5), (0.5, 0.7), (0.75, 1.0), (1.42, 0.2)], base=0.88, jit=0.09, tick=False),
}


def _wood_ir(rng, base=1.0, low=0.5):
    fr = np.array([118, 210, 345, 560, 840, 1260, 1900, 2700]) * base * (1 + 0.05 * rng.standard_normal(8))
    de = np.array([0.022, 0.014, 0.011, 0.008, 0.006, 0.004, 0.003, 0.002])
    am = np.array([low, 0.9, 1.0, 0.8, 0.55, 0.35, 0.18, 0.08])
    return body_ir(rng, fr, de, am, 0.15, 500, 4000, 0.002)


def g_creak_wood(n, rng, v):
    c = _CREAKS[v]
    imp = stickslip(n, rng, c["rate"], c["amp"], c["jit"], 0.35)
    press = 1 + 0.3 * wander(n, rng, 6)
    y = conv(imp * press, _wood_ir(rng, c["base"], 0.6 if v in (2, 4) else 0.3))[:n]
    amp = seg(n, c["amp"])
    fric = bn(n, rng, 300, 2600, 1) * amp * (seg(n, c["rate"]) / 100.0) * 0.35
    y = nrm(y) + 0.06 * fric
    if c["tick"]:
        y += 0.5 * thunk(n, rng, c["rate"][-1][0] + 0.01, 260 * c["base"], 0.02, 1.0, 0.8, 0.4)
    return reverb(y, rng, 0.35, 0.25, 200, 3000, 0.008)


def g_drip(n, rng, v):
    f = (1050.0, 1380.0, 860.0)[v - 1] * (1 + 0.03 * rng.standard_normal())
    t0 = 0.008
    t = np.maximum(T(n) - t0, 0)
    on = (T(n) >= t0)
    fr = f * (1 + 0.55 * (1 - np.exp(-t / 0.018)))
    y = np.sin(phase(fr * on)) * np.exp(-t / 0.035) * on * np.minimum(1, t / 0.001)
    t2 = t0 + rng.uniform(0.045, 0.075)
    tb = np.maximum(T(n) - t2, 0)
    on2 = (T(n) >= t2)
    fr2 = f * rng.uniform(1.5, 1.9) * (1 + 0.4 * (1 - np.exp(-tb / 0.012)))
    y += 0.35 * np.sin(phase(fr2 * on2)) * np.exp(-tb / 0.02) * on2 * np.minimum(1, tb / 0.001)
    y += 0.25 * nburst(n, rng, t0, 2500, 9000, 0.0003, 0.002)
    y += 0.12 * modes(n, [f * 0.5], [0.02], [1.0], rng, t0)
    return reverb(y, rng, 0.5, 0.5, 300, 5000, 0.012)


# ---- footsteps -----------------------------------------------------------------
def g_step_wood(n, rng, v):
    t0 = 0.006
    f0 = 104 * (1 + 0.10 * rng.standard_normal())
    y = thunk(n, rng, t0, f0, 0.05, 1.0, 0.5, 0.7)
    y += 0.35 * modes(n, [238 * (1 + 0.06 * rng.standard_normal()), 415], [0.03, 0.018], [1.0, 0.5], rng, t0, 0.001)
    y += 0.10 * nburst(n, rng, t0, 1500, 5000, 0.002, 0.014)
    tt = t0 + rng.uniform(0.085, 0.125)
    y += 0.38 * thunk(n, rng, tt, f0 * rng.uniform(1.2, 1.5), 0.04, 1.0, 0.5, 0.6)
    y += 0.05 * nburst(n, rng, tt, 1200, 4500, 0.004, 0.02)
    if v in (2, 4, 5):  # board gives a little
        c0 = t0 + rng.uniform(0.03, 0.07)
        r = rng.uniform(55, 95)
        imp = stickslip(n, rng, [(c0, r), (c0 + 0.09, r * rng.uniform(1.1, 1.5))], [(c0, 0.6), (c0 + 0.09, 0.2)], 0.1)
        y += rng.uniform(0.05, 0.10) * nrm(conv(imp, _wood_ir(rng, 1.1, 0.2))[:n])
    return lp(y, 5000, 1)


def g_step_grass(n, rng, v):
    t0 = 0.006
    toe = t0 + rng.uniform(0.07, 0.10)
    env = bump(n, t0, rng.uniform(0.13, 0.16), 0.15) + rng.uniform(0.6, 0.9) * bump(n, toe, rng.uniform(0.16, 0.21), 0.3)
    sw = unit(filt(white(n, rng), lambda f: g_bp(f, 700, 5500, 1) * (0.5 + g_res(f, 2200, 1.2)), circ=True))
    sw *= env * (1 + 0.5 * wander(n, rng, 70))
    sp = white(n, rng) * (rng.random(n) < 0.03) * rng.random(n) ** 2
    cr = bp(sp, 2000, 9000, 2, circ=True)
    cr = cr / (np.std(cr) + 1e-9) * env
    th = nburst(n, rng, t0, 50, 260, 0.004, 0.03)
    body = bn(n, rng, 200, 900, 1) * env
    return sw + 0.4 * cr + 0.3 * body + 0.6 * th


def g_step_gravel(n, rng, v):
    t0 = 0.006
    toe = t0 + rng.uniform(0.075, 0.105)
    y = np.zeros(n)
    m = N(0.06)
    ng = int(rng.integers(40, 60))
    for i in range(ng):
        tg = (t0 + abs(rng.normal(0, 0.035))) if i < ng * 0.55 else (toe + abs(rng.normal(0, 0.05)))
        fc = np.exp(rng.uniform(np.log(1100), np.log(6500)))
        g = bn(m, rng, fc * 0.7, fc * 1.4, 2) * ad_at(m, 0.0, 0.0004, rng.uniform(0.002, 0.011))
        put(y, g, tg, rng.random() ** 1.8)
    env = bump(n, t0, 0.15, 0.12) + 0.7 * bump(n, toe, 0.19, 0.3)
    body = bn(n, rng, 180, 1100, 1) * env * (1 + 0.6 * wander(n, rng, 90))
    th = nburst(n, rng, t0, 50, 220, 0.004, 0.03)
    return nrm(y) + 0.22 * body + 0.35 * th


def g_step_concrete(n, rng, v):
    t0 = 0.006
    fr = np.array([470, 880, 1520, 2350, 3400]) * (1 + 0.07 * rng.standard_normal(5))
    y = modes(n, fr, [0.018, 0.013, 0.009, 0.006, 0.004], [0.8, 1.0, 0.7, 0.4, 0.2], rng, t0)
    y += 0.7 * nburst(n, rng, t0, 900, 7000, 0.0004, 0.005)
    y += 0.9 * thunk(n, rng, t0, 118 * (1 + 0.08 * rng.standard_normal()), 0.028, 1.0, 0.2, 0.6)
    toe = t0 + rng.uniform(0.03, 0.05)
    grit = white(n, rng) * (0.25 + (rng.random(n) < 0.05) * 3 * rng.random(n))
    grit = unit(bp(grit, 700, 5500, 1, circ=True)) * bump(n, toe, rng.uniform(0.11, 0.16), 0.3)
    y += rng.uniform(0.07, 0.12) * grit
    y += 0.25 * modes(n, fr * 1.1, [0.010, 0.008, 0.005, 0.003, 0.002], [0.6, 1.0, 0.6, 0.3, 0.1], rng, toe + 0.05)
    return y


def g_step_dirt(n, rng, v):
    t0 = 0.006
    y = nburst(n, rng, t0, 45, 230, 0.005, 0.038)
    y += 0.8 * modes(n, [72 * (1 + 0.1 * rng.standard_normal())], [0.04], [1.0], rng, t0, 0.004)
    y += 0.30 * nburst(n, rng, t0, 200, 1300, 0.006, 0.035)
    toe = t0 + rng.uniform(0.09, 0.13)
    y += 0.35 * nburst(n, rng, toe, 60, 400, 0.008, 0.04) + 0.12 * nburst(n, rng, toe, 300, 1800, 0.01, 0.04)
    m = N(0.03)
    for _ in range(int(rng.integers(4, 9))):  # straw
        fc = rng.uniform(2200, 6500)
        g = bn(m, rng, fc * 0.7, fc * 1.5, 2) * ad_at(m, 0.0, 0.0003, rng.uniform(0.0015, 0.004))
        put(y, g, t0 + rng.uniform(0.01, 0.2), 0.10 * rng.random() ** 1.5)
    return y


# ---- doors, drawers, switches ---------------------------------------------------
def _hinge_ir(rng, base=1.0):
    fr = np.array([310, 640, 1150, 1780, 2600, 3900]) * base * (1 + 0.05 * rng.standard_normal(6))
    return body_ir(rng, fr, [0.012, 0.012, 0.010, 0.008, 0.005, 0.003], [0.5, 1.0, 0.9, 0.6, 0.35, 0.15],
                   0.1, 800, 6000, 0.0015)


def g_door_open(n, rng, v):
    y = 0.25 * nburst(n, rng, 0.008, 400, 3000, 0.02, 0.03)  # knob turning
    y += 0.5 * click_metal(n, rng, 0.07, 1500, 0.014) + 0.35 * thunk(n, rng, 0.071, 210, 0.03, 1.0, 0.5)
    y += 0.3 * click_metal(n, rng, 0.115, 2300, 0.008)
    if v == 1:
        rate = [(0.26, 34), (0.6, 58), (0.95, 92), (1.25, 70), (1.5, 40)]
        amp = [(0.26, 0.2), (0.6, 0.8), (1.0, 1.0), (1.5, 0.1)]
    else:
        rate = [(0.24, 70), (0.45, 48), (0.8, 44), (1.1, 80), (1.35, 118), (1.52, 90)]
        amp = [(0.24, 0.5), (0.5, 0.6), (1.1, 1.0), (1.52, 0.1)]
    imp = stickslip(n, rng, rate, amp, 0.06, 0.3) * (1 + 0.3 * wander(n, rng, 5))
    cr = conv(imp, _hinge_ir(rng, 1.0 + 0.12 * (v - 1)))[:n]
    y += 0.55 * nrm(cr)
    y += 0.04 * bn(n, rng, 80, 500, 1) * bump(n, 0.25, 1.25, 0.4)  # door moving air
    return reverb(y, rng, 0.4, 0.2, 200, 4000, 0.01)


def g_door_close(n, rng, v):
    t0 = 0.012
    y = 0.08 * bn(n, rng, 100, 700, 1) * np.clip(T(n) / t0, 0, 1) ** 3 * (T(n) < t0)  # swoosh in
    f0 = (98, 112)[v - 1]
    y += thunk(n, rng, t0, f0, 0.07, 1.0, 0.5, 0.9)
    y += 0.5 * modes(n, np.array([260, 410, 690]) * (1 + 0.05 * rng.standard_normal(3)), [0.03, 0.022, 0.015],
                     [1, 0.7, 0.4], rng, t0)
    y += 0.45 * nburst(n, rng, t0, 300, 4000, 0.0006, 0.008)
    y += 0.4 * click_metal(n, rng, t0 + 0.028 + 0.01 * (v - 1), 1700, 0.012)
    for k in range(3):  # frame rattle
        y += 0.10 / (k + 1) * thunk(n, rng, t0 + 0.06 + 0.035 * k + 0.01 * rng.random(), 330, 0.012, 1.0, 0.8)
    return reverb(y, rng, 0.45, 0.3, 150, 3500, 0.01)


def g_door_locked(n, rng, v):
    y = np.zeros(n)
    for t0, g in ((0.010, 0.8), (0.105, 1.0), (0.185, 0.7), (0.300, 0.95), (0.385, 0.5)):
        t0 += 0.006 * rng.standard_normal() if t0 > 0.02 else 0
        y += g * click_metal(n, rng, t0, rng.uniform(1300, 1900), 0.011)
        y += 0.5 * g * thunk(n, rng, t0 + 0.002, rng.uniform(170, 230), 0.03, 1.0, 0.5)
        y += 0.2 * g * nburst(n, rng, t0 + 0.01, 600, 3500, 0.01, 0.02)
    return reverb(y, rng, 0.3, 0.15, 200, 4000, 0.008)


def g_knock(n, rng, v):
    y = np.zeros(n)
    for t0, g in ((0.03, 0.85), (0.31, 1.0), (0.60, 0.8)):
        fr = np.array([235, 410, 640, 980, 1500]) * (1 + 0.02 * rng.standard_normal(5))
        y += g * modes(n, fr, [0.045, 0.03, 0.02, 0.012, 0.007], [1.0, 0.8, 0.5, 0.3, 0.12], rng, t0, 0.0012)
        y += 0.3 * g * nburst(n, rng, t0, 300, 2500, 0.0008, 0.004)
    return reverb(lp(y, 3500, 1), rng, 0.45, 0.25, 150, 3000, 0.012)


def _slide(n, rng, t0, dur, rate=22.0):
    env = bump(n, t0, dur, 0.25, 0.6)
    bumps = np.maximum(0.2, 1 + 0.7 * wander(n, rng, rate))
    fr = filt(white(n, rng), lambda f: g_bp(f, 250, 3000, 1) * (0.5 + g_res(f, 620, 2) + 0.5 * g_res(f, 1400, 2.5)),
              circ=True)
    rum = bn(n, rng, 70, 300, 2)
    return (unit(fr) + 0.6 * rum) * env * bumps


def g_drawer_open(n, rng, v):
    y = 0.4 * thunk(n, rng, 0.008, 240, 0.02, 1.0, 0.6)  # pull breaks friction
    y += 0.35 * _slide(n, rng, 0.02, 0.5)
    y += 0.8 * thunk(n, rng, 0.52, 150, 0.045, 1.0, 0.5) + 0.25 * click_metal(n, rng, 0.535, 2600, 0.01)
    for _ in range(3):
        y += 0.12 * thunk(n, rng, 0.54 + rng.uniform(0.01, 0.08), rng.uniform(400, 800), 0.012, 1.0, 1.0)
    return y


def g_drawer_close(n, rng, v):
    y = 0.4 * _slide(n, rng, 0.006, 0.30, 28.0)
    y += 1.0 * thunk(n, rng, 0.29, 135, 0.05, 1.0, 0.5, 0.9) + 0.4 * nburst(n, rng, 0.29, 300, 3500, 0.0006, 0.006)
    for _ in range(4):
        y += 0.10 * thunk(n, rng, 0.30 + rng.uniform(0.01, 0.09), rng.uniform(450, 900), 0.012, 1.0, 1.0)
    return y


def g_switch(n, rng, v):
    y = 0.45 * click_metal(n, rng, 0.006, 2400, 0.004) + 1.0 * click_metal(n, rng, 0.019, 1900, 0.007)
    y += 0.5 * thunk(n, rng, 0.019, 320, 0.014, 1.0, 0.8, 0.3)
    return y


def g_flashlight(n, rng, v):
    y = 0.9 * click_metal(n, rng, 0.006, 1500, 0.006, 1.0, 0.3) + 0.5 * click_metal(n, rng, 0.016, 2700, 0.004, 1, 0.2)
    y += 0.6 * thunk(n, rng, 0.007, 420, 0.010, 1.0, 0.6, 0.3)
    return lp(y, 7000, 1)


def _hum(n, f=60.0, pitch=None, bz_amt=0.3):
    """Mains hum (+ optional pitch multiplier array)."""
    fr = f * (np.ones(n) if pitch is None else pitch)
    ph = phase(fr)
    y = np.sin(ph) + 0.9 * np.sin(2 * ph + 0.6) + 0.35 * np.sin(3 * ph + 1.4) + 0.3 * np.sin(4 * ph) \
        + 0.12 * np.sin(6 * ph + 0.3)
    if bz_amt:
        y += bz_amt * buzz(ph, 7, 40, 2) * 0.12
    return y


def g_breaker(n, rng, v):
    tc = 0.36
    t = T(n)
    gate = np.where(t < tc, 1.0, np.exp(-(t - tc) / 0.012)) * np.clip(t / 0.03, 0, 1)
    y = 0.16 * _hum(n, 60.0, None, 0.6) * gate
    y += 0.3 * nburst(n, rng, tc - 0.05, 300, 2500, 0.03, 0.01) * (t < tc)  # lever travel
    y += 1.0 * thunk(n, rng, tc, 84, 0.08, 1.0, 0.5, 1.0)
    fr = np.array([310, 470, 760, 1180, 1650, 2380]) * (1 + 0.04 * rng.standard_normal(6))
    y += 0.7 * modes(n, fr, [0.12, 0.10, 0.07, 0.05, 0.035, 0.02], [1, 0.8, 0.7, 0.5, 0.3, 0.2], rng, tc)
    y += 0.9 * nburst(n, rng, tc, 400, 7000, 0.0004, 0.006)
    y += 0.3 * click_metal(n, rng, tc + 0.004, 2300, 0.03)  # spring
    for k in range(4):  # panel door rattle
        y += 0.12 / (k + 1) * click_metal(n, rng, tc + 0.07 + 0.045 * k, 900, 0.02)
    return reverb(y, rng, 0.6, 0.25, 120, 3000, 0.012)


def g_power_down(n, rng, v):
    t = T(n)
    pitch = 0.12 + 0.88 * np.exp(-t / 0.75)
    amp = np.clip(1 - t / 2.3, 0, 1) ** 1.4
    hum = _hum(n, 60.0, None, 0.4) * np.exp(-np.maximum(t - 0.08, 0.0) / 0.05)
    ph = phase(118.0 * pitch)
    whir = np.sin(ph) * np.clip(pitch * 2.2, 0, 1) + 0.5 * np.sin(2 * ph) + 0.25 * np.sin(3 * ph + 1)
    ph2 = phase(960.0 * pitch)
    whine = 0.25 * np.sin(ph2) + 0.12 * np.sin(1.5 * ph2)
    hi = bn(n, rng, 800, 4000, 1)
    lo = bn(n, rng, 120, 700, 1)
    w = np.clip(pitch, 0, 1)
    fan = (hi * w ** 2 + lo * (1 - w ** 2)) * (0.85 + 0.15 * np.sin(phase(29.0 * pitch)))
    y = 0.5 * hum + (0.6 * whir + whine + 0.35 * fan) * amp
    y += 0.6 * click_metal(n, rng, 0.08, 1400, 0.012) + 0.5 * thunk(n, rng, 0.082, 150, 0.04)
    for k, tk in enumerate((1.75, 1.93, 2.13)):  # compressor shudders to a stop
        y += 0.28 / (k + 1) * thunk(n, rng, tk, 70, 0.05, 1.0, 0.3)
    return y


def g_power_up(n, rng, v):
    t = T(n)
    tc = 0.05
    on = np.clip((t - tc) / 0.02, 0, 1)
    surge = on * (1 + 0.9 * np.exp(-np.maximum(t - tc, 0) / 0.22))
    pitch = 1 - 0.75 * np.exp(-np.maximum(t - tc, 0) / 0.4)
    y = 0.75 * click_metal(n, rng, tc, 1300, 0.014) + 0.9 * thunk(n, rng, tc + 0.001, 130, 0.05, 1.0, 0.6)
    y += 0.3 * click_metal(n, rng, tc + 0.035, 2100, 0.008)
    y += 0.30 * _hum(n, 60.0, None, 0.4) * surge
    ph = phase(118.0 * pitch)
    y += 0.22 * (np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.2 * np.sin(3 * ph)) * on * np.clip((t - tc) / 0.5, 0, 1) ** 0.5
    y += 0.10 * bn(n, rng, 500, 3500, 1) * on * pitch ** 2
    # fluorescent ballast buzz, stuttering as the tubes strike
    ph120 = TAU * 120 * t
    bz = buzz(ph120, 6, 34, 1, 0.0) / 4.0
    flick = (wander(n, rng, 14) > 0.2).astype(float)
    flick = lp(flick, 200, 1)
    gate = np.where(t < 0.75, flick, 1.0) * on * (0.55 + 0.45 * np.exp(-np.maximum(t - 0.75, 0) / 0.5))
    y += 0.20 * bz * gate
    return y * np.clip((2.0 - t) / 0.35, 0, 1)


# ---- small handling sounds --------------------------------------------------------
def g_pickup(n, rng, v):
    y = 0.5 * bn(n, rng, 1000, 6000, 1) * bump(n, 0.006, 0.11, 0.3) * (1 + 0.5 * wander(n, rng, 60))
    y += 1.0 * thunk(n, rng, 0.05, 290, 0.02, 1.0, 0.7, 0.4)
    y += 0.25 * bn(n, rng, 800, 4000, 1) * bump(n, 0.12, 0.14, 0.3)
    return y


def g_keys(n, rng, v):
    y = np.zeros(n)
    keys = [rng.uniform(1700, 3600) for _ in range(5)]
    times = np.concatenate([0.008 + np.abs(rng.normal(0, 0.03, 6)), 0.17 + np.abs(rng.normal(0, 0.04, 6)),
                            0.36 + np.abs(rng.normal(0, 0.035, 4))])
    for tk in times:
        k = keys[int(rng.integers(0, 5))]
        y += rng.uniform(0.3, 1.0) * metal_ping(n, rng, tk, k * rng.uniform(0.98, 1.02), rng.uniform(0.03, 0.09), 1.0, 5)
        y += 0.2 * nburst(n, rng, tk, 3000, 10000, 0.0002, 0.001)
    y += 0.15 * bn(n, rng, 2000, 8000, 1) * bump(n, 0.0, 0.5, 0.2)
    return y


def g_cloth(n, rng, v):
    env = bump(n, 0.006, 0.26, 0.3) + 0.7 * bump(n, 0.24, 0.24, 0.35) + 0.4 * bump(n, 0.45, 0.22, 0.3)
    x = filt(white(n, rng), lambda f: g_bp(f, 700, 7000, 1) * (0.5 + g_res(f, 1900, 1.0)), circ=True)
    y = unit(x) * env * np.maximum(0.1, 1 + 0.6 * wander(n, rng, 35))
    y += 0.5 * bn(n, rng, 60, 300, 2) * bump(n, 0.05, 0.16, 0.3)  # flap
    y += 0.09 * click_metal(n, rng, 0.03, 3200, 0.004, 1.0, 0.2)  # clothes-pin
    return y


def g_feed_pour(n, rng, v):
    t = T(n)
    env = np.interp(t, [0, 0.05, 0.18, 1.15, 1.5, 1.8], [0, 0.3, 1.0, 0.9, 0.25, 0.0])
    imp = white(n, rng) * (rng.random(n) < 0.035 * env) * rng.random(n) ** 2
    fr = np.array([430, 690, 1040, 1620, 2350, 3300, 4700]) * (1 + 0.03 * rng.standard_normal(7))
    ir = body_ir(rng, fr, [0.11, 0.09, 0.07, 0.05, 0.035, 0.02, 0.012], [0.6, 1, 0.9, 0.8, 0.6, 0.4, 0.25])
    ring = conv(imp, ir)[:n]
    fill = np.clip(t / 1.3, 0, 1)
    grain = filt(imp, lambda f: g_bp(f, 1500, 9000, 2), circ=True)
    hiss = bn(n, rng, 2000, 8000, 1) * env
    y = nrm(ring) * (1 - 0.75 * fill) + 0.9 * nrm(grain) * (0.5 + 0.5 * fill) + 0.10 * hiss * (0.4 + 0.6 * fill)
    y += 0.2 * bn(n, rng, 200, 900, 1) * env * fill
    return y


def g_bucket(n, rng, v):
    t0 = 0.006
    fr = np.array([212, 318, 525, 790, 1160, 1740, 2420, 3350, 4600]) * (1 + 0.02 * rng.standard_normal(9))
    de = np.array([0.10, 0.16, 0.14, 0.11, 0.09, 0.07, 0.05, 0.035, 0.02])
    y = modes(n, fr, de, [0.5, 1, 0.9, 0.8, 0.7, 0.5, 0.4, 0.25, 0.15], rng, t0)
    y += 0.8 * nburst(n, rng, t0, 500, 8000, 0.0003, 0.004) + 0.5 * thunk(n, rng, t0, 95, 0.03)
    y += 0.3 * modes(n, fr * 1.01, de * 0.6, [0.2, 0.6, 1, 0.8, 0.6, 0.5, 0.4, 0.3, 0.2], rng, t0 + 0.055)
    for tk, g in ((0.14, 0.4), (0.19, 0.22), (0.225, 0.12)):  # bail handle drops
        y += g * metal_ping(n, rng, tk, 2900, 0.03, 1.0, 5) + 0.3 * g * modes(n, fr[2:6], de[2:6] * 0.5,
                                                                              [1, .8, .6, .4], rng, tk)
    return y


def g_phone_buzz(n, rng, v):
    y = np.zeros(n)
    t = T(n)
    for b0 in (0.01, 0.50):
        gate = np.clip((t - b0) / 0.03, 0, 1) * np.clip((b0 + 0.36 - t) / 0.06, 0, 1)
        f = 172.0 * (0.75 + 0.25 * gate) * (1 + 0.004 * wander(n, rng, 20))
        ph = phase(f)
        motor = np.sin(ph) + 0.4 * np.sin(2 * ph) + 0.2 * np.sin(3 * ph)
        hitp = np.maximum(0, np.sin(ph)) ** 6 * (0.6 + 0.4 * rng.random(n))  # case tapping the table
        tap = filt(hitp * gate, lambda fq: g_res(fq, 290, 3) + 0.8 * g_res(fq, 640, 4) + 0.5 * g_res(fq, 1500, 3)
                   + 0.3 * g_bp(fq, 2000, 6000, 1), circ=True, minphase=True)
        y += 0.5 * motor * gate + 2.0 * unit(tap) * np.max(gate)
    return y


def g_squelch(n, rng, v):
    t = T(n)
    gate = np.clip((t - 0.008) / 0.002, 0, 1) * np.where(t < 0.27, 1.0, np.exp(-(t - 0.27) / 0.004))
    st = white(n, rng) * (1 + 0.3 * wander(n, rng, 12)) * gate
    ck = np.zeros(n)
    put(ck, np.exp(-T(N(0.01)) / 0.0008) * 6, 0.008)
    put(ck, -np.exp(-T(N(0.01)) / 0.001) * 8, 0.272)
    tail = white(n, rng) * ad_at(n, 0.285, 0.004, 0.022) * 0.5  # squelch tail spit
    y = _radio_band(st + ck + tail, circ=False)
    return sat(y, 2.5)


def g_radio_click(n, rng, v):
    ck = np.zeros(n)
    put(ck, np.exp(-T(N(0.01)) / 0.0007) * 6, 0.006)
    ck += white(n, rng) * ad_at(n, 0.007, 0.001, 0.012) * 0.7
    y = _radio_band(ck, circ=False)
    y += 0.4 * click_metal(n, rng, 0.006, 2000, 0.005, 1.0, 0.2) * np.max(np.abs(y))
    return y


# =============================================================================
# Shotgun, glass, objects, farm hardware
# =============================================================================
def g_shotgun_blast(n, rng, v):
    t = T(n)
    t0 = 0.006
    tr = np.maximum(t - t0, 0)
    crack = white(n, rng) * ad_at(n, t0, 0.0002, 0.004)
    body = bn(n, rng, 250, 3500, 1) * ad_at(n, t0, 0.0008, 0.06)
    high = bn(n, rng, 2000, 9000, 1) * ad_at(n, t0, 0.0005, 0.028)
    f = 52 + 85 * np.exp(-tr / 0.04)
    boom = np.sin(phase(f * (t >= t0))) * ad_at(n, t0, 0.003, 0.085)
    thump = bn(n, rng, 45, 200, 2) * ad_at(n, t0, 0.003, 0.10)
    dry = 1.2 * crack + 1.4 * body + 0.7 * high + 0.75 * boom + 0.45 * thump
    dry = nrm(sat(dry, 3.0))
    # long outdoor tail: bright part dies fast, dark rumble rolls on, a few slap echoes
    m = N(2.7)
    tm = T(m)
    ir = 1.3 * bn(m, rng, 400, 7000, 1) * np.exp(-6.91 * tm / 1.0)
    ir += 1.3 * bn(m, rng, 150, 1500, 1) * np.exp(-6.91 * tm / 1.9)
    ir += 0.8 * bn(m, rng, 50, 320, 2) * np.exp(-6.91 * tm / 2.8)
    ir[:N(0.004)] *= np.linspace(0, 1, N(0.004))
    ir /= np.sqrt(np.sum(ir ** 2))
    tail = 0.45 * nrm(conv(dry, ir)[:n])
    for d, g, c in ((0.118, 0.20, 2500), (0.305, 0.12, 1600), (0.52, 0.07, 1000)):
        put(tail, lp(dry, c, 1), d, g)
    return sat(dry + tail, 1.3)


def g_dry_click(n, rng, v):
    y = 0.4 * click_metal(n, rng, 0.006, 2800, 0.004) + 1.0 * click_metal(n, rng, 0.02, 1150, 0.022)
    y += 0.7 * thunk(n, rng, 0.02, 380, 0.018, 1.0, 0.8, 0.4)
    y += 0.25 * modes(n, [3300, 4450], [0.03, 0.02], [1, 0.6], rng, 0.022)  # spring ring
    return y


def _scrape(n, rng, t0, dur, lo=700, hi=5500):
    e = bump(n, t0, dur, 0.35, 0.7)
    x = bn(n, rng, lo, hi, 1) * np.maximum(0.15, 1 + 0.6 * wander(n, rng, 140))
    return x * e


def g_pump(n, rng, v):
    y = 0.35 * _scrape(n, rng, 0.008, 0.14)
    tb = 0.145
    y += 0.9 * click_metal(n, rng, tb, 980, 0.03) + 0.7 * thunk(n, rng, tb, 290, 0.035, 1.0, 0.8, 0.6)
    y += 0.6 * nburst(n, rng, tb, 800, 7000, 0.0004, 0.006)
    y += 0.2 * click_metal(n, rng, tb + 0.05, 2600, 0.01)  # shell lifter
    y += 0.4 * _scrape(n, rng, 0.27, 0.12, 900, 6500)
    tf = 0.385
    y += 1.0 * click_metal(n, rng, tf, 1150, 0.035) + 0.85 * thunk(n, rng, tf, 250, 0.04, 1.0, 0.8, 0.7)
    y += 0.8 * nburst(n, rng, tf, 800, 8000, 0.0004, 0.007)
    y += 0.25 * modes(n, [2900, 4100], [0.04, 0.03], [1, 0.6], rng, tf + 0.003)
    return y


def g_shell_load(n, rng, v):
    y = 0.3 * _scrape(n, rng, 0.006, 0.11, 500, 4000)
    y += 0.25 * modes(n, [820, 1260], [0.02, 0.015], [1, 0.6], rng, 0.02)  # hull against the tube mouth
    tc = 0.125
    y += 0.9 * click_metal(n, rng, tc, 1700, 0.012) + 0.7 * thunk(n, rng, tc, 340, 0.03, 1.0, 0.7, 0.5)
    y += 0.3 * modes(n, [2500, 3700], [0.035, 0.02], [1, 0.5], rng, tc + 0.004)  # magazine spring
    y += 0.3 * click_metal(n, rng, tc + 0.07, 2400, 0.006)
    return y


def _shard(n, rng, t0, g=1.0, lo=1800.0, hi=7500.0):
    base = np.exp(rng.uniform(np.log(lo), np.log(hi)))
    y = metal_ping(n, rng, t0, base, rng.uniform(0.015, 0.11), 1.0, 5, 1.1)
    y += 0.3 * nburst(n, rng, t0, 4000, 12000, 0.0002, 0.0012)
    return g * y


def g_glass_break(n, rng, v):
    t0 = 0.006
    y = 1.0 * nburst(n, rng, t0, 1200, 12000, 0.0003, 0.03) + 0.6 * nburst(n, rng, t0, 300, 3000, 0.0005, 0.02)
    y += 0.8 * thunk(n, rng, t0, 150, 0.04, 1.0, 0.7, 0.8)
    for _ in range(40):  # the pane shattering
        y += rng.uniform(0.15, 0.6) * _shard(n, rng, t0 + abs(rng.normal(0, 0.05)), 1.0, 900, 6000)
    y += 0.5 * bn(n, rng, 1500, 10000, 1) * ad_at(n, t0 + 0.02, 0.03, 0.12)
    for _ in range(46):  # shards hitting the floor
        tk = 0.16 + rng.exponential(0.36)
        if tk < 1.65:
            y += rng.uniform(0.15, 0.7) * np.exp(-tk / 1.0) * _shard(n, rng, tk, 1.0, 1800, 8000)
    return reverb(y, rng, 0.5, 0.2, 400, 8000, 0.01)


def g_glass_tinkle(n, rng, v):
    y = np.zeros(n)
    for _ in range(18):
        tk = 0.006 + rng.exponential(0.2)
        if tk < 0.75:
            y += rng.uniform(0.15, 1.0) * np.exp(-tk / 0.5) * _shard(n, rng, tk, 1.0, 2400, 9000)
    y += 0.5 * _shard(n, rng, 0.006, 1.0, 2500, 5000)
    return reverb(y, rng, 0.35, 0.15, 500, 8000, 0.008)


def g_object_fall(n, rng, v):
    t0 = 0.006
    y = thunk(n, rng, t0, 86, 0.075, 1.0, 0.5, 1.0)
    y += 0.7 * modes(n, np.array([182, 291, 437, 660]) * (1 + 0.04 * rng.standard_normal(4)),
                     [0.06, 0.045, 0.03, 0.02], [1, 0.8, 0.5, 0.3], rng, t0)
    y += 0.7 * nburst(n, rng, t0, 200, 5000, 0.0005, 0.008)
    y += 0.32 * thunk(n, rng, 0.185, 96, 0.05, 1.0, 0.6, 0.8) + 0.2 * nburst(n, rng, 0.185, 300, 4000, 0.0005, 0.006)
    y += 0.14 * thunk(n, rng, 0.275, 120, 0.03, 1.0, 0.7)
    for _ in range(4):
        y += 0.06 * thunk(n, rng, rng.uniform(0.05, 0.3), rng.uniform(380, 700), 0.012, 1.0, 1.0)
    return reverb(y, rng, 0.4, 0.2, 100, 3000, 0.01)


def g_can(n, rng, v):
    fr = np.array([880, 1370, 2240, 3120, 4580, 6100]) * (1 + 0.02 * rng.standard_normal(6))
    de = np.array([0.05, 0.06, 0.045, 0.035, 0.025, 0.015])
    y = np.zeros(n)
    tk, gap, g = 0.006, 0.21, 1.0
    while tk < 0.82 and gap > 0.012:
        am = rng.uniform(0.3, 1.0, 6) * [0.7, 1, 0.9, 0.7, 0.5, 0.3]
        y += g * modes(n, fr * rng.uniform(0.985, 1.015), de * rng.uniform(0.7, 1.1), am, rng, tk)
        y += 0.6 * g * nburst(n, rng, tk, 1500, 9000, 0.0003, 0.003)
        y += 0.25 * g * thunk(n, rng, tk, 210, 0.015, 1.0, 0.8, 0.3)
        tk += gap * rng.uniform(0.9, 1.1)
        gap *= 0.68
        g *= 0.74
    roll = bn(n, rng, 900, 5000, 1) * bump(n, 0.55, 0.42, 0.3) * np.maximum(0, np.sin(TAU * 17 * T(n))) ** 2
    rr = filt(roll, lambda f: g_res(f, fr[1], 8) + g_res(f, fr[2], 8) + 0.3, circ=True)
    return y + 0.02 * unit(rr) * np.max(np.abs(y))


def g_chain(n, rng, v):
    y = np.zeros(n)
    links = [rng.uniform(1700, 4200) for _ in range(6)]
    for c0, cn, sd in ((0.01, 14, 0.05), (0.30, 16, 0.07), (0.62, 12, 0.08)):
        for _ in range(cn):
            tk = c0 + abs(rng.normal(0, sd))
            if tk > 0.93:
                continue
            base = links[int(rng.integers(0, 6))] * rng.uniform(0.97, 1.03)
            y += rng.uniform(0.2, 1.0) * metal_ping(n, rng, tk, base, rng.uniform(0.012, 0.045), 1.0, 5)
            y += 0.3 * nburst(n, rng, tk, 2500, 10000, 0.0002, 0.0015)
        y += 0.5 * modes(n, np.array([410, 660, 1010, 1580]) * rng.uniform(0.97, 1.03), [0.06, 0.05, 0.04, 0.03],
                         [1, 0.9, 0.6, 0.4], rng, c0 + 0.01)  # chain slapping the gate tube
    return y


def g_gate_creak(n, rng, v):
    rate_lo = [(0.02, 30), (0.4, 46), (0.75, 70), (1.2, 52), (1.72, 28)]
    amp_lo = [(0.02, 0.3), (0.5, 0.9), (1.2, 0.8), (1.72, 0.1)]
    lo = conv(stickslip(n, rng, rate_lo, amp_lo, 0.10, 0.3),
              body_ir(rng, [240, 520, 930, 1480, 2250, 3300], [0.03, 0.025, 0.02, 0.014, 0.01, 0.006],
                      [0.6, 1, 0.9, 0.7, 0.4, 0.2], 0.1))[:n]
    rate_hi = [(0.35, 190), (0.6, 260), (0.9, 340), (1.15, 300), (1.4, 215)]
    amp_hi = [(0.35, 0.0), (0.55, 0.8), (0.9, 1.0), (1.2, 0.7), (1.4, 0.0)]
    sq = stickslip(n, rng, rate_hi, amp_hi, 0.025, 0.2) * np.maximum(0, 1 + 0.5 * wander(n, rng, 9))
    hi = conv(sq, body_ir(rng, [980, 1610, 2380, 3350, 4700], [0.012, 0.012, 0.01, 0.007, 0.004],
                          [0.7, 1, 0.9, 0.5, 0.25], 0.05))[:n]
    y = nrm(lo) + 0.55 * nrm(hi)
    for k, tk in enumerate((1.58, 1.66, 1.71)):  # latch end bouncing
        y += 0.25 / (k + 1) * modes(n, [330, 540, 870, 1320], [0.07, 0.06, 0.04, 0.03], [1, 0.8, 0.6, 0.4], rng, tk)
    return reverb(y, rng, 0.5, 0.15, 300, 5000, 0.02)


def g_padlock(n, rng, v):
    y = 0.25 * _scrape(n, rng, 0.006, 0.09, 1500, 7000)
    for k in range(4):
        y += 0.15 * click_metal(n, rng, 0.02 + 0.018 * k, 3600, 0.003, 1.0, 0.3)  # pins
    tc = 0.13
    y += 1.0 * click_metal(n, rng, tc, 1500, 0.014) + 0.6 * thunk(n, rng, tc, 520, 0.012, 1.0, 1.0, 0.3)
    y += 0.5 * modes(n, [3150, 4420, 5900], [0.05, 0.035, 0.02], [1, 0.7, 0.4], rng, tc + 0.002)
    y += 0.35 * click_metal(n, rng, tc + 0.09, 2100, 0.012)
    return y


def g_truck_starter(n, rng, v):
    t = T(n)
    spd = np.interp(t, [0, 0.06, 0.25, 0.9, 1.5, 2.0, 2.3, 2.42], [0, 0, 1.0, 0.92, 0.72, 0.46, 0.2, 0.0])
    spd = lp(spd, 6, 1) * (1 + 0.04 * wander(n, rng, 2.5))
    spd = np.clip(spd, 0, None)
    stroke = phase(6.2 * spd)
    load = (0.5 + 0.5 * np.cos(stroke)) ** 2  # compression strokes load the starter
    f = 430.0 * spd * (1 - 0.16 * load)
    ph = phase(f)
    whine = np.sin(ph) + 0.6 * np.sin(2 * ph + 0.4) + 0.35 * np.sin(3 * ph) + 0.2 * np.sin(5 * ph) \
        + 0.3 * np.sin(0.5 * ph)
    gear = np.sin(phase(f * 3.7)) * 0.25 + np.sin(phase(f * 6.3)) * 0.12
    act = np.clip(spd * 6, 0, 1) * (0.35 + 0.65 * np.clip(spd, 0, 1))
    brush = bn(n, rng, 900, 4500, 1) * (0.5 + 0.8 * load) * act
    rum = bn(n, rng, 40, 260, 2) * (0.3 + 1.2 * load) * act
    chug = np.sin(phase(52 + 30 * spd)) * load ** 2 * act
    y = (0.45 * whine + gear) * act * (0.75 + 0.25 * (1 - load)) + 0.22 * brush + 0.5 * rum + 0.6 * chug
    y = formfilt(y, [(180, 1.2, 0.8), (650, 1.5, 1.0), (1800, 2.0, 0.5)], 0.15)
    y = sat(y, 1.8)
    y /= np.max(np.abs(y))
    y += 0.8 * click_metal(n, rng, 0.03, 900, 0.02) + 0.9 * thunk(n, rng, 0.03, 140, 0.04)  # solenoid in
    for tk, g in ((2.52, 0.75), (2.68, 0.5)):  # dead-battery clicks
        y += g * click_metal(n, rng, tk, 1000, 0.016) + 0.7 * g * thunk(n, rng, tk, 160, 0.03)
    return lp(y, 6000, 1)


def g_furniture_drag(n, rng, v):
    push = bump(n, 0.02, 1.02, 0.25, 0.5) + 0.9 * bump(n, 1.15, 0.98, 0.3, 0.5)
    rate = [(0.02, 14), (0.3, 30), (0.8, 24), (1.04, 12), (1.15, 16), (1.5, 34), (2.0, 20), (2.13, 12)]
    amp = [(0.02, 0.8), (0.3, 1.0), (1.0, 0.7), (1.04, 0.0), (1.15, 0.9), (1.6, 1.0), (2.13, 0.3)]
    imp = stickslip(n, rng, rate, amp, 0.25, 0.4)
    ir = body_ir(rng, [68, 112, 175, 260, 390, 610, 940], [0.05, 0.045, 0.035, 0.025, 0.018, 0.012, 0.008],
                 [0.9, 1, 0.9, 0.7, 0.5, 0.3, 0.15], 0.3, 300, 3000, 0.006)
    jud = conv(imp, ir)[:n]
    stut = lp(np.minimum(imp * 3, 1.0), 40, 1)
    stut = stut / (np.max(stut) + 1e-9)
    scr = filt(white(n, rng), lambda f: g_bp(f, 180, 3200, 1) * (0.5 + g_res(f, 480, 2) + 0.6 * g_res(f, 1250, 2.5)),
               circ=True)
    scr = unit(scr) * push * (0.35 + 2.5 * stut)
    y = nrm(jud) + 0.28 * scr / (np.max(np.abs(scr)) + 1e-9) * 2.0
    for _ in range(5):  # contents rattling
        y += 0.06 * thunk(n, rng, rng.uniform(0.1, 2.0), rng.uniform(350, 800), 0.015, 1.0, 1.0)
    return reverb(y, rng, 0.4, 0.2, 100, 3000, 0.01)


# =============================================================================
# The creature
# =============================================================================
def _wingbeat(m, rng, speed=1.0, pitch=1.0):
    t = T(m)
    att, dec = 0.075 / speed, 0.22 / speed
    t0 = 0.03
    tr = np.maximum(t - t0, 0)
    f = (50 + 62 * np.exp(-tr / (0.12 / speed))) * pitch
    whump = np.sin(phase(f)) * ad_at(m, t0, att, dec)
    rum = bn(m, rng, 45 * pitch, 150 * pitch, 3) * ad_at(m, t0 - 0.01, att * 1.2, dec * 1.3)
    flut = 1 + 0.6 * np.sin(TAU * rng.uniform(34, 50) * t + rng.uniform(0, TAU)) * np.exp(-tr / 0.22)
    flap = filt(white(m, rng), lambda fq: g_bp(fq, 150, 1600, 2) * (0.5 + g_res(fq, 380, 1.5) + 0.5 * g_res(fq, 900, 2)),
                circ=True)
    flap = unit(flap) * ad_at(m, t0 - 0.02, 0.035 / speed, 0.12 / speed) * flut
    snap = bn(m, rng, 200, 800, 2) * ad_at(m, t0 + 0.02 / speed, 0.004, 0.022)
    air = bn(m, rng, 700, 3500, 1) * ad_at(m, t0 - 0.02, 0.07 / speed, 0.10 / speed)
    imp = stickslip(m, rng, [(t0, 70), (t0 + 0.25 / speed, 25)], [(t0, 1.0), (t0 + 0.25 / speed, 0.1)], 0.3, 0.4)
    creak = filt(imp, lambda fq: g_res(fq, 300, 2.5) + 0.7 * g_res(fq, 640, 3) + 0.3 * g_res(fq, 1300, 3),
                 minphase=True)
    y = 1.0 * whump + 0.5 * rum + 0.42 * flap + 0.28 * snap + 0.06 * air + 0.20 * nrm(creak)
    return sat(y, 1.5)


def g_wing_thud(n, rng, v):
    speed = (1.0, 0.88, 1.12)[v - 1]
    pitch = (1.0, 0.92, 1.08)[v - 1]
    return _wingbeat(n, rng, speed, pitch)


def g_wing_flurry(n, rng, v):
    y = np.zeros(n)
    times = (0.02, 0.66, 1.16, 1.55, 1.86)
    for k, tk in enumerate(times):
        sp = 1.0 + 0.16 * k
        y += (1.0 - 0.07 * k) * np.concatenate([np.zeros(N(tk)), _wingbeat(n - N(tk), rng, sp, 1.0 + 0.03 * k)])
    y += 0.05 * bn(n, rng, 300, 2500, 1) * bump(n, 0.0, 2.35, 0.6)  # disturbed air
    return y


def g_roof_thump(n, rng, v):
    t0 = 0.008
    f0 = (68, 77)[v - 1]
    y = 1.2 * thunk(n, rng, t0, f0, 0.18, 1.0, 0.4, 1.0)
    y += 0.7 * bn(n, rng, 45, 190, 2) * ad_at(n, t0, 0.004, 0.14)
    y += 0.6 * modes(n, np.array([148, 236, 372, 540]) * (1 + 0.04 * rng.standard_normal(4)),
                     [0.10, 0.08, 0.05, 0.035], [1, 0.8, 0.5, 0.3], rng, t0)
    y += 0.5 * nburst(n, rng, t0, 200, 3000, 0.0008, 0.012)
    if v == 2:  # second, lighter impact: it shifts its weight
        y += 0.45 * thunk(n, rng, t0 + 0.21, 86, 0.12, 1.0, 0.3, 1.0)
    for _ in range(9):  # rafters and sheathing rattle
        tk = t0 + 0.03 + rng.exponential(0.09)
        y += rng.uniform(0.06, 0.2) * np.exp(-tk / 0.25) * thunk(n, rng, tk, rng.uniform(180, 520), 0.02, 1.0, 0.9)
    y = lp(y, 2400, 2, minphase=True)
    m = N(0.02)
    for _ in range(7):  # dust and grit ticking down
        tk = rng.uniform(0.25, 1.05)
        fc = rng.uniform(2500, 7000)
        put(y, bn(m, rng, fc * 0.7, fc * 1.4, 2) * ad_at(m, 0.0, 0.0003, rng.uniform(0.001, 0.003)), tk,
            0.035 * rng.random())
    return reverb(y, rng, 0.55, 0.3, 80, 2500, 0.012)


def g_claws(n, rng, v):
    y = np.zeros(n)
    dur = (1.25, 1.18)[v - 1]
    for c in range((3, 4)[v - 1]):
        c0 = 0.012 + c * rng.uniform(0.025, 0.06)
        r0 = rng.uniform(30, 55)
        if v == 1:
            rate = [(c0, r0), (c0 + 0.4, r0 * 1.5), (c0 + 0.9, r0 * 1.1), (c0 + dur, r0 * 0.6)]
            amp = [(c0, 0.5), (c0 + 0.3, 1.0), (c0 + 0.9, 0.8), (c0 + dur, 0.1)]
        else:
            rate = [(c0, r0 * 1.3), (c0 + 0.35, r0 * 0.7), (c0 + 0.5, r0 * 0.4), (c0 + 0.6, r0 * 1.6),
                    (c0 + dur, r0 * 0.9)]
            amp = [(c0, 0.8), (c0 + 0.4, 0.6), (c0 + 0.5, 0.15), (c0 + 0.62, 1.0), (c0 + dur, 0.1)]
        imp = stickslip(n, rng, rate, amp, 0.3, 0.5)
        fc = rng.uniform(2200, 4200)
        ir = body_ir(rng, [fc * 0.28, fc * 0.55, fc, fc * 1.6, fc * 2.3], [0.006, 0.004, 0.0025, 0.0015, 0.001],
                     [0.5, 0.7, 1.0, 0.7, 0.4], 0.8, 1500, 9000, 0.0012)
        tr = conv(imp, ir)[:n]
        fr = bn(n, rng, 1500, 8000, 1) * lp(np.minimum(imp * 2, 1), 60, 1) * 4
        y += rng.uniform(0.6, 1.0) * (nrm(tr) + 0.15 * fr)
        y += 0.3 * thunk(n, rng, c0, rng.uniform(500, 900), 0.008, 1.0, 1.0, 0.3)  # claw tip sets down
    wood = filt(y, lambda f: g_res(f, 330, 4) + 0.7 * g_res(f, 610, 5) + 0.4 * g_res(f, 980, 5))
    y = y + 0.9 * wood / (np.max(np.abs(wood)) + 1e-9) * np.max(np.abs(y))
    return reverb(y, rng, 0.3, 0.12, 300, 6000, 0.008)


def g_window_slam(n, rng, v):
    t0 = 0.008
    t = T(n)
    y = 1.2 * thunk(n, rng, t0, 104, 0.09, 1.0, 0.5, 1.0)
    y += 0.8 * modes(n, [196, 351, 522, 790], [0.07, 0.05, 0.035, 0.02], [1, 0.9, 0.6, 0.35], rng, t0)
    y += 0.9 * nburst(n, rng, t0, 250, 6000, 0.0005, 0.010)
    y += 0.5 * bn(n, rng, 60, 300, 2) * ad_at(n, t0, 0.004, 0.08)  # body weight
    # the pane buzzing against its putty: decaying contact train
    rate = [(t0, 170), (t0 + 0.15, 120), (t0 + 0.55, 70)]
    amp = [(t0, 1.0), (t0 + 0.1, 0.6), (t0 + 0.55, 0.0)]
    imp = stickslip(n, rng, rate, amp, 0.12, 0.5)
    ir = body_ir(rng, [1900, 2750, 3900, 5300, 7200], [0.012, 0.010, 0.008, 0.005, 0.003], [0.7, 1, 0.8, 0.5, 0.3],
                 0.15, 3000, 10000, 0.001)
    ratl = conv(imp, ir)[:n]
    y += 0.30 * nrm(ratl)
    y += 0.5 * np.sin(TAU * 212 * t + 1.0) * ad_at(n, t0, 0.003, 0.14) * 0.6  # pane fundamental
    for tk, g in ((t0 + 0.11, 0.2), (t0 + 0.19, 0.1)):  # sash knocks back
        y += g * thunk(n, rng, tk, 240, 0.02, 1.0, 0.8)
    return reverb(y, rng, 0.5, 0.25, 150, 5000, 0.01)


def g_screech_far(n, rng, v):
    t = T(n)
    f0 = np.interp(t, [0, 0.15, 0.45, 1.3, 2.1, 2.5], [780, 960, 920, 660, 500, 440])
    f0 = f0 * (1 + 0.012 * np.sin(TAU * 6.3 * t + 0.6 * np.sin(TAU * 0.9 * t)) + 0.01 * wander(n, rng, 9))
    env = np.interp(t, [0, 0.03, 0.22, 0.9, 1.7, 2.25, 2.45], [0, 0, 0.9, 1.0, 0.7, 0.25, 0.0])
    ph = phase(f0)
    idx = 1.2 + 1.4 * env + 0.6 * wander(n, rng, 5)
    x = np.zeros(n)
    for ratio, a, mr in ((1.0, 1.0, 0.37), (1.374, 0.7, 0.51), (1.93, 0.5, 0.29), (2.41, 0.3, 0.63)):
        x += a * np.sin(ratio * ph + idx * np.sin(mr * ph + rng.uniform(0, TAU)))
    x *= env * (1 + 0.25 * wander(n, rng, 17))
    x += 0.2 * bn(n, rng, 700, 2500, 1) * env ** 2
    x = formfilt(x, [(850, 2, 1.0), (1500, 3, 0.6), (2300, 4, 0.25)], 0.05)
    # valley smear: mostly wet, long dark decay, two discrete hillside echoes
    m = N(2.4)
    tm = T(m)
    ir = bn(m, rng, 300, 3200, 1) * np.exp(-6.91 * tm / 1.6) + 1.2 * bn(m, rng, 250, 1200, 1) * np.exp(-6.91 * tm / 2.6)
    ir[:N(0.01)] *= np.linspace(0, 1, N(0.01))
    ir /= np.sqrt(np.sum(ir ** 2))
    wet = conv(x, ir)[:n]
    y = 0.5 * x + 1.0 * wet * (np.std(x[x != 0]) / (np.std(wet) + 1e-9)) * 0.8
    put(y, lp(x, 1500, 1), 0.41, 0.22)
    put(y, lp(x, 1000, 1), 0.83, 0.12)
    y = filt(y, lambda f: g_hp(f, 250, 2) * g_lp(f, 2600, 2))
    return y * np.clip((n / SR - t) / 0.5, 0, 1)


def g_screech_near(n, rng, v):
    t = T(n)
    env = np.interp(t, [0, 0.008, 0.07, 0.5, 1.3, 1.9, 2.3, 2.56], [0, 0, 0.75, 0.9, 1.0, 0.85, 0.35, 0.0])
    f0 = np.interp(t, [0, 0.25, 1.1, 1.7, 2.2, 2.6], [290, 520, 640, 560, 330, 215])
    f0 = f0 * (1 + 0.035 * wander(n, rng, 12) + 0.02 * wander(n, rng, 70))
    ph = phase(f0)
    sub = np.sin(0.5 * ph + 1.5 * np.sin(0.25 * ph))
    car = np.sin(ph + 2.6 * sub + 1.1 * np.sin(2.41 * ph + 0.4))
    car += 0.55 * np.sin(0.5 * ph + 1.8 * np.sin(1.5 * ph))
    upper = 0.40 * np.sin(2.76 * ph + 3.0 * sub) + 0.28 * np.sin(4.13 * ph + 2.0 * np.sin(1.5 * ph)) \
        + 0.15 * np.sin(6.3 * ph + 2.5 * sub)
    amph = phase(56.0 * (1 + 0.3 * wander(n, rng, 4)))
    am = (0.5 + 0.5 * np.sin(amph + 0.8 * np.sin(0.5 * amph))) ** 1.4
    am = 0.3 + 0.7 * am
    hiss = filt(white(n, rng), lambda f: g_bp(f, 1300, 5500, 1), circ=True)
    x = (car + upper) * am + 0.45 * unit(hiss) * am ** 2
    x = formfilt(x, [(480, 2.5, 1.0), (1250, 3.5, 0.9), (2500, 4.5, 0.55), (3800, 5, 0.22)], 0.12)
    x = sat(unit(x) * env ** 0.5, 3.5) * env ** 0.6 * (0.85 + 0.15 * am)
    gurg = bn(n, rng, 150, 700, 2) * (0.5 + 0.5 * np.sin(phase(31.0 * (1 + 0.2 * wander(n, rng, 3))))) ** 3
    x = x + 0.22 * gurg * np.interp(t, [0, 1.6, 2.2, 2.58], [0.2, 0.3, 1.0, 0.0]) * np.max(np.abs(x))
    x = filt(x, lambda f: g_hp(f, 160, 2) * g_lp(f, 5200, 2))
    return reverb(x, rng, 0.5, 0.12, 200, 4000, 0.012)


def g_moth_chitter(n, rng, v):
    y = np.zeros(n)
    if v == 1:
        bursts = [(0.02, 0.34, 28, 75), (0.46, 0.22, 60, 110), (0.78, 0.5, 90, 30), (1.42, 0.40, 35, 95)]
    else:
        bursts = [(0.02, 0.18, 80, 100), (0.28, 0.16, 70, 110), (0.58, 0.62, 24, 85), (1.33, 0.14, 100, 100),
                  (1.55, 0.3, 90, 26)]
    for b0, d, r0, r1 in bursts:
        _chitter_burst(y, rng, b0, d, r0, r1, rng.uniform(0.6, 1.0), False)
    y = nrm(y)
    y = y + 0.6 * formfilt(y, [(900, 4, 1.0), (1700, 5, 0.6)])  # hollow throat behind the clicks
    env = bump(n, 0.0, 1.9, 0.35, 0.7) * (1 + 0.4 * wander(n, rng, 2.5))
    br = filt(white(n, rng), lambda f: g_bp(f, 280, 1700, 2) * (0.4 + g_res(f, 520, 2) + 0.5 * g_res(f, 1100, 3)),
              circ=True)
    y += 0.07 * unit(br) * np.maximum(env, 0) * np.max(np.abs(y)) * 2.5
    return y


# =============================================================================
# Animals
# =============================================================================
def g_dog_bark(n, rng, v):
    hi = (350, 310, 385)[v - 1]
    t = T(n)
    t0 = 0.008
    f0 = np.interp(t, [0, t0, t0 + 0.035, t0 + 0.12, t0 + 0.26, 0.5], [hi * 0.7, hi * 0.75, hi, hi * 0.85, hi * 0.5, hi * 0.45])
    f0 = f0 * (1 + 0.05 * wander(n, rng, 45))
    src, ph = harm(f0, 40, 0.8, 8000)
    src *= 1 + 0.55 * np.sin(0.5 * ph + 1.0)
    src = unit(src) + 0.7 * bn(n, rng, 150, 6000, 1)
    y = formfilt(src, [(520, 2.5, 1.0), (1220, 3.5, 0.85), (2500, 5, 0.35), (3600, 6, 0.15)], 0.03)
    hold = (0.085, 0.11, 0.07)[v - 1]
    env = ad_at(n, t0, 0.018, 0.055, hold)
    y = sat(unit(y) * env, 3.0)
    y += 0.15 * bn(n, rng, 300, 3000, 1) * ad_at(n, t0, 0.006, 0.02) * np.max(np.abs(y))
    return reverb(y, rng, 0.35, 0.10, 200, 4000, 0.03)


def g_dog_whine(n, rng, v):
    t = T(n)
    if v == 1:
        f0 = np.interp(t, [0, 0.38, 0.62, 1.12, 1.2], [620, 1060, 1010, 650, 610])
        env = np.interp(t, [0, 0.01, 0.15, 0.6, 1.0, 1.17], [0, 0, 0.8, 1.0, 0.5, 0.0])
    else:
        f0 = np.interp(t, [0, 0.2, 0.45, 0.6, 0.85, 1.2], [700, 960, 1100, 880, 990, 600])
        env = np.interp(t, [0, 0.01, 0.12, 0.45, 0.6, 0.8, 1.17], [0, 0, 0.9, 1.0, 0.5, 0.85, 0.0])
    vib = 1 + 0.014 * np.sin(TAU * 7.5 * t) * np.clip(t / 0.6, 0, 1) + 0.008 * wander(n, rng, 14)
    src, _ = harm(f0 * vib, 9, 1.9, 9000)
    src = unit(src) * (1 + 0.15 * wander(n, rng, 25)) + 0.06 * bn(n, rng, 1500, 7000, 1)
    y = formfilt(src, [(950, 3, 1.0), (1750, 4, 0.7), (3200, 5, 0.25)], 0.05)
    return reverb(unit(y) * lp(env, 30, 1), rng, 0.3, 0.08, 300, 4000, 0.02)


def _cow(n, rng, f_pts, env_pts, morph_pts, rough=0.0, breath=0.05, open_f=None, drive=1.5):
    t = T(n)
    ft, fv = zip(*f_pts)
    f0 = np.interp(t, ft, fv) * (1 + 0.012 * wander(n, rng, 5) + 0.008 * wander(n, rng, 35))
    src, ph = harm(f0, 70, 1.05, 7000)
    src *= 1 + 0.08 * wander(n, rng, 30)
    if rough:
        src *= 1 + rough * np.sin(0.5 * ph + 0.7) + 0.4 * rough * wander(n, rng, 40)
    src = unit(src) + breath * colored(n, rng, -3, 200, 6000)
    closed = [(235, 3.5, 1.0), (980, 5, 0.10), (2300, 6, 0.04)]
    opened = open_f or [(390, 3.0, 1.0), (870, 4, 0.65), (2350, 6, 0.20), (3300, 7, 0.08)]
    a = formfilt(src, closed, 0.01)
    b = formfilt(src, opened, 0.02)
    mt, mv = zip(*morph_pts)
    w = np.interp(t, mt, mv)
    et, ev = zip(*env_pts)
    env = lp(np.interp(t, et, ev), 20, 1)
    y = (unit(a) * (1 - w) * 0.8 + unit(b) * w) * env
    return sat(y, drive)


def g_cow_moo(n, rng, v):
    base = (104, 96, 118)[v - 1]
    if v == 2:
        f = [(0, base * 0.9), (0.4, base), (1.2, base * 1.22), (1.8, base * 1.02), (2.2, base * 0.85)]
        mo = [(0, 0), (0.35, 0.15), (0.8, 1.0), (1.6, 0.9), (2.05, 0.2), (2.2, 0)]
    else:
        f = [(0, base * 0.88), (0.3, base), (0.9, base * 1.3), (1.5, base * 1.25), (2.0, base * 0.95), (2.2, base * 0.82)]
        mo = [(0, 0), (0.25, 0.1), (0.6, 1.0), (1.5, 1.0), (1.95, 0.3), (2.2, 0)]
    env = [(0, 0), (0.01, 0), (0.22, 0.6), (0.8, 1.0), (1.5, 0.9), (1.95, 0.4), (2.17, 0)]
    y = _cow(n, rng, f, env, mo, rough=0.05 * v, breath=0.05)
    return reverb(y, rng, 0.5, 0.10, 150, 3000, 0.03)


def g_cow_panic(n, rng, v):
    base = (165, 150)[v - 1]
    f = [(0, base), (0.15, base * 1.3), (0.6, base * 1.62), (1.0, base * 1.5), (1.4, base * 1.05), (1.6, base * 0.9)]
    mo = [(0, 0.2), (0.12, 1.0), (1.3, 1.0), (1.6, 0.4)]
    env = [(0, 0), (0.008, 0), (0.09, 0.9), (0.6, 1.0), (1.1, 0.9), (1.4, 0.5), (1.57, 0)]
    y = _cow(n, rng, f, env, mo, rough=0.5 + 0.15 * v, breath=0.15,
             open_f=[(560, 2.5, 1.0), (1250, 3.5, 0.8), (2650, 5, 0.4), (3600, 6, 0.18)], drive=3.5)
    return reverb(y, rng, 0.5, 0.12, 150, 3500, 0.03)


def g_chicken_cluck(n, rng, v):
    y = np.zeros(n)
    plan = {1: [(0.008, 0.10, 560, 1.0), (0.20, 0.12, 610, 0.9)],
            2: [(0.008, 0.085, 520, 0.9), (0.15, 0.085, 540, 0.8), (0.30, 0.12, 640, 1.0)],
            3: [(0.008, 0.12, 600, 1.0), (0.27, 0.10, 520, 0.7)],
            4: [(0.008, 0.07, 500, 0.8), (0.12, 0.07, 520, 0.85), (0.235, 0.07, 530, 0.9), (0.35, 0.11, 650, 1.0)]}[v]
    for t0, d, hi, g in plan:
        c = _chicken(rng, d, [(0, hi * 0.6), (0.25, hi), (0.6, hi * 0.9), (1, hi * 0.5)],
                     rough=rng.uniform(0.1, 0.25), noise=0.12)
        put(y, c, t0, g)
    return y


def g_owl(n, rng, v):
    t = T(n)
    x = np.zeros(n)
    # "who cooks for you-all": four short hoots, last one slurring down
    for t0, d, f_a, f_b, g in ((0.06, 0.22, 545, 520, 0.8), (0.40, 0.17, 560, 535, 0.9), (0.66, 0.14, 550, 530, 0.7),
                               (0.90, 0.20, 570, 540, 1.0), (1.22, 0.55, 585, 400, 0.95)):
        m = N(d)
        u = np.arange(m) / m
        f = f_a + (f_b - f_a) * u ** (2.2 if d > 0.4 else 1.0)
        f = f * (1 + 0.006 * np.sin(TAU * 11 * u * d))
        ph = phase(f)
        e = np.sin(np.pi * np.clip(u, 0, 1) ** 0.7) ** 1.2
        h = (np.sin(ph) + 0.22 * np.sin(2 * ph + 0.5) + 0.06 * np.sin(3 * ph)) * e
        h += 0.05 * bn(m, rng, 400, 1500, 1) * e
        put(x, h, t0, g)
    m = N(1.6)
    tm = T(m)
    ir = bn(m, rng, 250, 2200, 1) * np.exp(-6.91 * tm / 1.5)
    ir[:N(0.01)] *= np.linspace(0, 1, N(0.01))
    ir /= np.sqrt(np.sum(ir ** 2))
    wet = conv(x, ir)[:n]
    y = 0.5 * x + 0.8 * wet * (np.max(np.abs(x)) / (np.max(np.abs(wet)) + 1e-9)) * 0.6
    y = filt(y, lambda f: g_hp(f, 200, 2) * g_lp(f, 1700, 2))
    return y * np.clip((n / SR - t) / 0.4, 0, 1)


# =============================================================================
# Stings, tape, music-ish
# =============================================================================
def g_sting_jump(n, rng, v):
    t = T(n)
    t0 = 0.006
    tr = np.maximum(t - t0, 0)
    hit_ = 1.2 * white(n, rng) * ad_at(n, t0, 0.0003, 0.012) + bn(n, rng, 150, 6000, 1) * ad_at(n, t0, 0.001, 0.07)
    hit_ += 0.7 * thunk(n, rng, t0, 82, 0.10, 1.0, 0.6, 1.0)
    if v == 1:
        part = [233.1, 311.1 * 1.03, 466.2, 659.3 * 0.985, 932.3, 1244.5 * 1.02, 1568.0, 1975.5 * 1.03, 2793.8, 3520.0]
        sdec, sub0, sub1, subt = 0.55, 124.0, 41.0, 0.35
    else:
        part = [277.2, 392.0 * 0.98, 554.4 * 1.02, 830.6, 1108.7 * 0.97, 1661.2, 2217.5 * 1.02, 2960.0, 3729.3, 4435.0]
        sdec, sub0, sub1, subt = 0.42, 104.0, 45.0, 0.22
    scr = np.zeros(n)
    for i, f in enumerate(part):
        fm = f * (1 + 0.012 * wander(n, rng, 13) + 0.006 * np.sin(TAU * rng.uniform(4, 9) * t))
        ph = phase(fm)
        tone = np.sin(ph + 1.5 * np.sin(1.41 * ph)) * np.maximum(0, 1 + 0.7 * wander(n, rng, 22))
        # bowed-metal: noise forced through the same narrow band
        bow = filt(white(n, rng), lambda fq, f=f: g_res(fq, f, 60), circ=True)
        bow = unit(bow) * np.maximum(0, 1 + 0.8 * wander(n, rng, 30))
        d = sdec * (1.0 + 0.6 * rng.random()) * (part[0] / f) ** 0.25
        scr += (i + 1) ** -0.35 * (0.6 * tone + 0.8 * bow) * ad_at(n, t0, 0.004, d)
    scrape = bn(n, rng, 1800, 7000, 1) * np.maximum(0, wander(n, rng, 45)) ** 2 * ad_at(n, t0, 0.01, 0.22)
    f = sub1 + (sub0 - sub1) * np.exp(-tr / subt)
    subd = np.sin(phase(f * (t >= t0))) * ad_at(n, t0, 0.004, 0.75)
    subd += 0.25 * np.sin(2 * phase(f * (t >= t0)) + 0.5) * ad_at(n, t0, 0.004, 0.4)
    x = 1.5 * nrm(hit_) + 0.95 * nrm(scr) + 0.3 * scrape + 0.38 * subd
    x = sat(x, 2.0)
    y = reverb(x, rng, 1.6, 0.18, 150, 6000, 0.02)
    return y * np.clip((n / SR - t) / 0.6, 0, 1) ** 1.5


def g_sting_low_boom(n, rng, v):
    t = T(n)
    t0 = 0.008
    tr = np.maximum(t - t0, 0)
    f = 41 + 50 * np.exp(-tr / 0.28)
    ph = phase(f * (t >= t0))
    sub = (np.sin(ph) + 0.4 * np.sin(2 * ph + 0.4) + 0.15 * np.sin(3 * ph)) * ad_at(n, t0, 0.006, 1.0)
    thump = bn(n, rng, 45, 220, 2) * ad_at(n, t0, 0.004, 0.25)
    knock = bn(n, rng, 100, 1200, 1) * ad_at(n, t0, 0.002, 0.035)
    rum = colored(n, rng, -5, 38, 150) * ad_at(n, t0, 0.15, 1.1) * (1 + 0.3 * wander(n, rng, 2))
    x = sub + 0.8 * thump + 0.5 * knock + 0.45 * rum
    x = sat(x, 2.0)
    y = reverb(x, rng, 2.4, 0.3, 60, 900, 0.03, dark_rt=3.0)
    return y * np.clip((n / SR - t) / 1.2, 0, 1) ** 1.5


def g_sting_reveal(n, rng, v):
    t = T(n)
    tc = 9.0
    rise = np.clip(t / tc, 0, 1)
    env = (np.exp(3.6 * rise) - 1) / (np.exp(3.6) - 1)
    x = np.zeros(n)
    for f, a in ((55.0, 1.0), (110.0, 0.9), (116.54, 0.8), (155.56, 0.7), (164.81, 0.6), (220.0, 0.55),
                 (233.08, 0.5), (311.13, 0.45), (329.63, 0.4), (466.16, 0.3), (622.25, 0.22), (659.25, 0.18),
                 (932.33, 0.12)):
        gl = 2 ** ((rng.uniform(0.3, 2.2) * rise ** 2) / 12.0)  # each voice creeps upward by its own amount
        fr = f * gl * (1 + 0.004 * wander(n, rng, 3))
        ph = phase(fr) + rng.uniform(0, TAU)
        tone = np.sin(ph) + 0.3 * np.sin(2 * ph) + 0.12 * np.sin(3 * ph)
        x += a * tone * (0.6 + 0.4 * np.tanh(wander(n, rng, 0.6)))
    trem = 1 + 0.35 * rise * np.sin(phase(3.0 + 9.0 * rise ** 2))
    dark = bn(n, rng, 80, 600, 1)
    bright = bn(n, rng, 800, 6000, 1)
    nz = dark * (1 - rise) + 0.35 * bright * rise ** 3 + 0.6 * dark * rise
    x = (nrm(x) * trem + 0.28 * nz) * env
    x = sat(x, 2.2)
    cut = np.exp(-np.maximum(t - tc, 0.0) / 0.008)
    x = x * cut
    wet = reverb(x, rng, 1.8, 1.0, 150, 3000, 0.02) - x
    y = x + 0.10 * wet * np.where(t < tc, 1.0, 0.45)  # the cut leaves only a faint ghost of the room
    y += 0.002 * colored(n, rng, -6, 30, 400)
    return y * np.clip((n / SR - t) / 0.8, 0, 1)


def g_tape_glitch(n, rng, v):
    t = T(n)
    hiss = colored(n, rng, -2, 500, 8000)
    if v == 1:  # head-switch buzz burst
        ph = TAU * 59.94 * t
        bz = buzz(ph, 2, 60, 1, 0.3)
        gate = ((wander(n, rng, 30) > -0.2) & (t > 0.01) & (t < 0.36)).astype(float)
        gate = lp(gate, 400, 1)
        y = nrm(bz) * gate + 0.25 * hiss * (0.3 + gate) + 0.5 * white(n, rng) * ad_at(n, 0.012, 0.001, 0.02)
    elif v == 2:  # dropout with wow
        wow = 1 + 0.06 * np.sin(TAU * 9 * t) * np.exp(-t / 0.2) + 0.03 * wander(n, rng, 20)
        ph = phase(120.0 * wow)
        tone = np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.4 * np.sin(phase(880.0 * wow)) * 0.5
        drop = np.ones(n)
        for a, b in ((0.09, 0.17), (0.215, 0.235), (0.28, 0.33)):
            drop *= 1 - np.clip((t - a) / 0.003, 0, 1) * np.clip((b - t) / 0.003, 0, 1)
        y = (0.6 * hiss + 0.5 * tone) * (0.08 + drop)
        for a in (0.09, 0.17, 0.28, 0.33):
            y += 1.5 * white(n, rng) * ad_at(n, a, 0.0005, 0.004)
    else:  # tracking squeal
        f = np.interp(t, [0, 0.05, 0.14, 0.2, 0.3, 0.4], [1800, 5200, 2600, 6100, 3300, 900])
        f = f * (1 + 0.05 * wander(n, rng, 60))
        sq = np.sin(phase(f)) * (0.6 + 0.4 * np.sign(np.sin(TAU * 59.94 * t)))
        ph = TAU * 59.94 * t
        bz = nrm(buzz(ph, 3, 50))
        y = 0.8 * sq * bump(n, 0.008, 0.37, 0.3, 0.5) + 0.3 * bz * bump(n, 0.0, 0.4, 0.5, 0.4) + 0.3 * hiss
    y = filt(y, lambda f: g_hp(f, 80, 1) * g_lp(f, 7500, 2))
    return sat(y, 2.0)


def g_end_tone(n, rng, v):
    t = T(n)
    L = n / SR
    wow = 1 + 0.0012 * wander(n, rng, 0.8)
    x = np.zeros(n)
    # D minor, slowly re-voicing: (freq, gain, swell centre s, swell width s)
    voices = [(73.42, 0.9, 9.0, 40.0), (110.0, 0.7, 8.0, 30.0), (146.83, 0.8, 5.0, 16.0), (174.61, 0.7, 6.0, 12.0),
              (220.0, 0.55, 9.0, 13.0), (261.63, 0.35, 11.5, 9.0), (329.63, 0.28, 14.0, 10.0), (349.23, 0.3, 8.5, 7.0),
              (293.66, 0.4, 15.5, 11.0), (440.0, 0.14, 12.5, 8.0), (146.83, 0.6, 16.5, 12.0)]
    for f, a, c, w in voices:
        e = np.exp(-0.5 * ((t - c) / (w / 2.355)) ** 2) * (1 + 0.15 * wander(n, rng, 0.25))
        x += a * e * _pad_voice(n, rng, f, wow, False, (1.0, 0.3, 0.12, 0.05, 0.02))
    x = lp(x, 1100, 1)
    x += 0.012 * colored(n, rng, -4, 200, 5000) * np.max(np.abs(x))
    y = reverb(x, rng, 3.0, 0.5, 120, 2500, 0.03)
    env = np.clip(t / 1.6, 0, 1) ** 1.2 * np.clip((L - 0.3 - t) / 7.5, 0, 1) ** 1.2
    return y * env


# =============================================================================
# Sound list: id, seconds, generator, description, level (dBFS peak or RMS)
# =============================================================================
L_ = dict(loop=True)
reg("amb_crickets_loop", 20, g_crickets, "sparse late-October crickets with faint katydid wash", rms=-31, **L_)
reg("amb_wind_loop", 20, g_wind_loop, "low steady night wind over open fields", rms=-23, **L_)
reg("amb_corn_rustle_loop", 10, g_corn, "dry corn leaves rustling in swells", rms=-27, **L_)
reg("amb_fridge_hum_loop", 6, g_fridge, "old refrigerator hum with compressor rattle", rms=-27, **L_)
reg("amb_tv_static_loop", 6, g_tv_static, "analog TV static with faint whine and flutter", rms=-24, **L_)
reg("amb_radio_static_loop", 8, g_radio_static, "handheld radio static with crackles and pops", rms=-24, **L_)
reg("amb_radio_whine_loop", 8, g_radio_whine, "heterodyne tuning whine over static (creature close)", rms=-22, **L_)
reg("amb_room_tone_loop", 10, g_room_tone, "near-silent interior room tone", rms=-44, **L_)
reg("amb_creek_loop", 10, g_creek, "small creek babble", rms=-26, **L_)
reg("amb_dread_drone_loop", 16, g_dread_drone, "very low beating sub drone", rms=-22, **L_)
reg("amb_moth_presence_loop", 10, g_moth_presence, "unnatural sub pulse with chitter and leathery movement",
    rms=-21, **L_)
reg("amb_heartbeat_loop", 3.2, g_heartbeat, "four soft lub-dub heartbeats at 75 bpm", rms=-20, **L_)
reg("amb_cattle_shuffle_loop", 8, g_cattle, "cattle in stalls: stamps, chain clinks, snorts", rms=-25, **L_)
reg("amb_chicken_panic_loop", 5, g_chicken_panic, "hens in panic: squawks and wing flutter", rms=-17, **L_)
reg("amb_dog_growl_loop", 4, g_dog_growl, "low rough dog growl", rms=-19, **L_)
reg("amb_title_hum_loop", 12, g_title_hum, "VHS hum bed with mournful two-note pad (title)", rms=-26, **L_)
reg("breath_calm_loop", 6, g_breath_calm, "quiet calm breathing, two cycles", rms=-32, **L_)
reg("breath_hard_loop", 4, g_breath_hard, "winded breathing after a sprint, three cycles", rms=-23, **L_)
reg("breath_shaky_loop", 6, g_breath_shaky, "frightened shaky breathing with tremor", rms=-29, **L_)

reg("breath_held_release", 1.5, g_breath_release, "gasp and exhale after holding breath", peak=-10)
reg_n("amb_wind_gust", 2, 5, g_wind_gust, "wind gust rising and falling", peak=-8)
reg_n("creak_wood", 4, [1.2, 1.8, 2.4, 1.5], g_creak_wood, "old house timber creak", peak=-10)
reg_n("drip", 3, 0.6, g_drip, "single cellar water drip", peak=-12)
reg_n("step_wood", 5, 0.35, g_step_wood, "footstep on wood floor", peak=-9)
reg_n("step_grass", 5, 0.35, g_step_grass, "footstep on grass", peak=-13)
reg_n("step_gravel", 5, 0.35, g_step_gravel, "footstep on gravel", peak=-9)
reg_n("step_concrete", 5, 0.35, g_step_concrete, "footstep on concrete", peak=-9)
reg_n("step_dirt", 5, 0.35, g_step_dirt, "footstep on barn dirt and straw", peak=-12)
reg_n("door_open", 2, 1.6, g_door_open, "interior door latch click and hinge creak", peak=-8)
reg_n("door_close", 2, 0.7, g_door_close, "interior door shutting, thud and latch", peak=-5)
reg("door_locked", 0.6, g_door_locked, "locked door handle rattle", peak=-7)
reg("door_knock_soft", 1.0, g_knock, "three quiet knuckle knocks on wood", peak=-12)
reg("drawer_open", 0.7, g_drawer_open, "wooden drawer sliding open to its stop", peak=-10)
reg("drawer_close", 0.5, g_drawer_close, "wooden drawer pushed shut", peak=-8)
reg("switch_click", 0.15, g_switch, "wall light switch", peak=-10)
reg("breaker_clunk", 1.2, g_breaker, "main breaker thrown, hum cutting out", peak=-4)
reg("power_down", 2.5, g_power_down, "house power dying, whir pitching down", peak=-7)
reg("power_up_surge", 2.0, g_power_up, "power returning: relay, hum surge, ballast buzz", peak=-7)
reg("pickup_generic", 0.3, g_pickup, "soft item pickup", peak=-13)
reg("pickup_keys", 0.6, g_keys, "key ring jingle", peak=-10)
reg("flashlight_click", 0.12, g_flashlight, "flashlight button", peak=-12)
reg("cloth_rustle", 0.7, g_cloth, "laundry pulled off a line", peak=-12)
reg("feed_pour", 1.8, g_feed_pour, "grain poured into a metal trough", peak=-8)
reg("bucket_metal", 0.6, g_bucket, "metal pail set down", peak=-5)
reg("phone_buzz", 0.9, g_phone_buzz, "phone vibrating twice on wood", peak=-10)
reg("radio_squelch", 0.4, g_squelch, "radio squelch burst and cut", peak=-8)
reg("radio_click", 0.1, g_radio_click, "radio push-to-talk click", peak=-12)
reg("shotgun_blast", 2.8, g_shotgun_blast, "12-gauge blast with long tail", peak=-1)
reg("shotgun_dry_click", 0.2, g_dry_click, "shotgun firing pin on empty chamber", peak=-9)
reg("shotgun_pump", 0.6, g_pump, "shotgun pump racked back and forward", peak=-5)
reg("shell_load", 0.4, g_shell_load, "shell pushed into the magazine", peak=-9)
reg("glass_break", 1.8, g_glass_break, "window pane smashing, shards falling", peak=-2)
reg("glass_tinkle", 0.9, g_glass_tinkle, "glass shards settling", peak=-9)
reg("object_fall_wood", 0.6, g_object_fall, "heavy object dropped on a wood floor", peak=-4)
reg("can_clatter", 1.0, g_can, "tin can knocked over, bouncing", peak=-6)
reg("chain_rattle", 1.0, g_chain, "gate chain rattle", peak=-6)
reg("gate_creak", 1.8, g_gate_creak, "rusty metal farm gate swinging", peak=-7)
reg("padlock_open", 0.4, g_padlock, "padlock unlocked, shackle popping", peak=-9)
reg("truck_starter_fail", 3.0, g_truck_starter, "pickup starter cranking weakly and dying", peak=-5)
reg("furniture_drag", 2.2, g_furniture_drag, "heavy dresser dragged over a wood floor", peak=-6)
reg_n("wing_thud", 3, 0.9, g_wing_thud, "one huge slow leathery wingbeat", peak=-3)
reg("wing_flurry", 2.4, g_wing_flurry, "five accelerating heavy wingbeats (takeoff)", peak=-3)
reg_n("roof_thump", 2, 1.2, g_roof_thump, "something heavy landing on the roof", peak=-2.5)
reg_n("claws_wood", 2, 1.4, g_claws, "slow claws dragging across wood", peak=-8)
reg("window_slam", 1.0, g_window_slam, "large body hitting a window frame, glass rattling", peak=-2)
reg("screech_far", 3.5, g_screech_far, "distant descending shriek across the valley", peak=-10)
reg("screech_near", 2.6, g_screech_near, "close, low, tearing screech", peak=-3)
reg_n("moth_chitter", 2, 2.0, g_moth_chitter, "dry insectile chittering with breathy undertone", peak=-9)
reg_n("dog_bark", 3, 0.5, g_dog_bark, "farm dog bark", peak=-3)
reg_n("dog_whine", 2, 1.2, g_dog_whine, "anxious dog whine", peak=-11)
reg_n("cow_moo", 3, 2.2, g_cow_moo, "cow lowing", peak=-6)
reg_n("cow_panic", 2, 1.6, g_cow_panic, "distressed cow bellow", peak=-4)
reg_n("chicken_cluck", 4, 0.5, g_chicken_cluck, "hen clucks", peak=-10)
reg("owl_hoot", 2.5, g_owl, "distant barred-owl hoots", peak=-16)
reg_n("sting_jump", 2, 2.5, g_sting_jump, "hard horror hit with metallic scrape and sub drop", peak=-1.5)
reg("sting_low_boom", 4.0, g_sting_low_boom, "deep sub boom with long tail", peak=-2)
reg("sting_reveal_swell", 10.0, g_sting_reveal, "rising dissonant swell cutting to near-silence", peak=-3)
reg_n("tape_glitch", 3, 0.4, g_tape_glitch, "VHS tracking glitch", peak=-9)
reg("end_tone", 20.0, g_end_tone, "solemn slow minor pad fading out (ending card)", peak=-10)


# =============================================================================
# Rendering, encoding, verification
# =============================================================================
def render(sid):
    """Synthesize one sound -> float array in [-1, 1], final level applied."""
    s = SOUNDS[sid]
    n = N(s["seconds"])
    rng = np.random.default_rng([zlib.crc32(sid.encode("ascii")), 0x4A52])
    x = np.asarray(s["fn"](n, rng, s["v"]), dtype=np.float64)
    if len(x) != n:
        if s["loop"]:
            raise ValueError("%s: loop generator returned %d samples, wanted %d" % (sid, len(x), n))
        x = np.concatenate([x, np.zeros(max(0, n - len(x)))])[:n]
    if not np.all(np.isfinite(x)):
        raise ValueError("%s: non-finite samples" % sid)
    if s["loop"]:
        x = hp(x, 18.0, 2, circ=True)  # periodic DC / subsonic removal keeps the loop seamless
        x = x - np.mean(x)
        x *= db(s["rms"]) / np.sqrt(np.mean(x ** 2))
        cap = db(-3.0)
        p = np.max(np.abs(x))
        if p > cap:
            x *= cap / p
    else:
        x = hp(x, 16.0, 2)  # subsonic / DC removal without offsetting the silent parts
        x = fade(x, 0.005, 0.015)
        x *= db(s["peak"]) / np.max(np.abs(x))
    return x


def write_wav(path, x):
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def encode(wav, ogg):
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", wav, "-map_metadata", "-1",
                    "-fflags", "+bitexact", "-flags:a", "+bitexact", "-ac", "1", "-ar", str(SR),
                    "-c:a", "libvorbis", "-q:a", "5", ogg], check=True)


def decode(ogg):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", ogg, "-f", "f32le", "-ac", "1",
                        "-ar", str(SR), "-"], check=True, stdout=subprocess.PIPE)
    return np.frombuffer(r.stdout, dtype="<f4").astype(np.float64)


def ogg_samples(path):
    """Stream length in samples: granule position of the last Ogg page.

    This is what a Vorbis player honours. (ffmpeg's raw decode of a file whose
    audio fits in one page can come out a block short or long, so the page
    header is the reference for duration.)
    """
    with open(path, "rb") as fh:
        d = fh.read()
    i, last = 0, 0
    while i + 27 <= len(d) and d[i:i + 4] == b"OggS":
        gp = struct.unpack_from("<q", d, i + 6)[0]
        nseg = d[i + 26]
        if gp >= 0:
            last = gp
        i += 27 + nseg + sum(d[i + 27:i + 27 + nseg])
    return last


def seam(x):
    """Loop seam jump relative to the largest ordinary sample-to-sample step."""
    return abs(x[0] - x[-1]) / (np.max(np.abs(np.diff(x))) + 1e-12)


def _job(args):
    sid, tmpdir = args
    x = render(sid)
    wav = os.path.join(tmpdir, sid + ".wav")
    ogg = os.path.join(OUT_DIR, sid + ".ogg")
    want = np.max(np.abs(x))
    for _ in range(4):
        write_wav(wav, x)
        encode(wav, ogg)
        # Lossy coding can overshoot on hard transients: keep the decoded peak at the intended level.
        got = np.max(np.abs(decode(ogg)))
        if got <= want * db(0.3):
            break
        x = x * (want / got)
    os.remove(wav)
    return sid, (seam(x) if SOUNDS[sid]["loop"] else None)


def check(sid, src_seam=None):
    """Verify the encoded file. Returns (row dict, list of problems)."""
    s = SOUNDS[sid]
    path = os.path.join(OUT_DIR, sid + ".ogg")
    probs = []
    if not os.path.isfile(path):
        return dict(id=sid, seconds=0.0, peak=float("nan"), rms=float("nan"), kb=0.0, seam=None), ["missing"]
    y = decode(path)
    if len(y) == 0 or not np.all(np.isfinite(y)):
        return dict(id=sid, seconds=0.0, peak=float("nan"), rms=float("nan"), kb=0.0, seam=None), ["undecodable/NaN"]
    nsamp = ogg_samples(path)
    y = y[:nsamp]
    secs = nsamp / SR
    peak = float(np.max(np.abs(y)))
    rms = float(np.sqrt(np.mean(y ** 2)))
    if rms < db(-70):
        probs.append("silent")
    if abs(secs - s["seconds"]) > 0.10 * s["seconds"]:
        probs.append("duration %.3f vs %.3f" % (secs, s["seconds"]))
    if peak > 1.0:
        probs.append("peak %.3f > 1.0" % peak)
    if abs(float(np.mean(y))) > 0.002:
        probs.append("DC offset %.4f" % np.mean(y))
    sm = None
    if s["loop"]:
        sm = seam(y)
        if len(y) != N(s["seconds"]) or nsamp != N(s["seconds"]):
            probs.append("loop length %d/%d != %d samples" % (len(y), nsamp, N(s["seconds"])))
        if sm > 1.0 or (src_seam is not None and src_seam > 1.0):
            probs.append("loop seam discontinuity (%.2fx max step)" % max(sm, src_seam or 0))
    return dict(id=sid, seconds=secs, peak=20 * np.log10(peak + 1e-12), rms=20 * np.log10(rms + 1e-12),
                kb=os.path.getsize(path) / 1024.0, seam=sm), probs


def write_manifest():
    man = {}
    for sid, s in SOUNDS.items():
        man[sid] = {"file": sid + ".ogg", "loop": bool(s["loop"]), "seconds": round(N(s["seconds"]) / SR, 3),
                    "source": "procedural", "desc": s["desc"]}
    with open(os.path.join(OUT_DIR, "manifest.json"), "w") as fh:
        json.dump(man, fh, indent=2)
        fh.write("\n")


def main(argv):
    flags = [a for a in argv if a.startswith("--")]
    ids = [a for a in argv if not a.startswith("--")]
    if "--list" in flags:
        print("\n".join(SOUNDS))
        return 0
    bad = [i for i in ids if i not in SOUNDS]
    if bad:
        print("unknown sound id(s): " + ", ".join(bad), file=sys.stderr)
        return 2
    ids = ids or list(SOUNDS)
    os.makedirs(OUT_DIR, exist_ok=True)
    seams = {}
    if "--check" not in flags:
        if shutil.which("ffmpeg") is None:
            print("ffmpeg not found on PATH", file=sys.stderr)
            return 2
        tmpdir = tempfile.mkdtemp(prefix="harlan_audio_")
        try:
            jobs = [(i, tmpdir) for i in ids]
            workers = max(1, min(len(jobs), os.cpu_count() or 1))
            if workers > 1:
                with multiprocessing.Pool(workers) as pool:
                    for sid, sm in pool.imap_unordered(_job, jobs):
                        seams[sid] = sm
            else:
                for j in jobs:
                    sid, sm = _job(j)
                    seams[sid] = sm
        finally:
            shutil.rmtree(tmpdir, ignore_errors=True)
        write_manifest()
    print("%-26s %8s %8s %8s %7s %s" % ("id", "seconds", "peak dB", "RMS dB", "kB", "loop seam"))
    failures = 0
    total_kb = 0.0
    for sid in ids:
        row, probs = check(sid, seams.get(sid))
        total_kb += row["kb"]
        sm = "" if row["seam"] is None else "%.2fx" % row["seam"]
        print("%-26s %8.3f %8.1f %8.1f %7.1f %s%s" % (sid, row["seconds"], row["peak"], row["rms"], row["kb"], sm,
                                                      ("   <-- " + "; ".join(probs)) if probs else ""))
        failures += bool(probs)
    print("%d file(s), %.2f MB, %d problem(s)" % (len(ids), total_kb / 1024.0, failures))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
