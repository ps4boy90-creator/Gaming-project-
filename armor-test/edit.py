"""Cut the rendered frames into the finished clip: moves, titles, sound.

    python3 edit.py            # -> m7_vs_level3.mp4 (1920x1080, 24 fps)

Needs the frames from scene.py, plus pillow, numpy and ffmpeg.
"""
import math
import os
import random
import subprocess
import wave

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
F = os.path.join(HERE, "frames")
W, H, FPS = 1920, 1080, 24
INK, DIM, ACC, RED = (238, 240, 244), (176, 184, 196), (229, 178, 60), (236, 92, 72)
FONT = "/usr/share/fonts/opentype/inter/Inter-%s.otf"
_fonts = {}


def font(weight, size):
    key = (weight, int(size))
    if key not in _fonts:
        try:
            _fonts[key] = ImageFont.truetype(FONT % weight, int(size))
        except OSError:
            _fonts[key] = ImageFont.load_default(int(size))
    return _fonts[key]


_cache = {}


def load(name):
    if name not in _cache:
        _cache[name] = Image.open(os.path.join(F, name + ".png")).convert("RGB").resize((W, H), Image.LANCZOS)
    return _cache[name]


def ease(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def zoom(img, z, cx=0.5, cy=0.5, dx=0.0, dy=0.0):
    w, h = W / z, H / z
    x0 = min(max(cx * W - w / 2 + dx, 0), W - w)
    y0 = min(max(cy * H - h / 2 + dy, 0), H - h)
    return img.resize((W, H), Image.BICUBIC, box=(x0, y0, x0 + w, y0 + h))


class Layer:
    """Text overlay with per-item fade-in."""

    def __init__(self):
        self.im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def text(self, xy, s, weight, size, col, a=1.0, anchor="ls"):
        if a <= 0:
            return
        self.d.text((xy[0] + 2, xy[1] + 2), s, font=font(weight, size), fill=(0, 0, 0, int(150 * a)), anchor=anchor)
        self.d.text(xy, s, font=font(weight, size), fill=(*col, int(255 * a)), anchor=anchor)

    def bar(self, box, col, a=1.0):
        if a > 0:
            self.d.rectangle(box, fill=(*col, int(255 * a)))

    def line(self, pts, col, a=1.0, width=2):
        if a > 0:
            self.d.line(pts, fill=(*col, int(255 * a)), width=width)

    def onto(self, img):
        return Image.alpha_composite(img.convert("RGBA"), self.im).convert("RGB")


def shade(img, box, strength=0.55):
    """Darken a soft-edged region so text reads over busy picture."""
    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).rectangle(box, fill=int(255 * strength))
    m = m.filter(ImageFilter.GaussianBlur(60))
    return Image.composite(Image.new("RGB", (W, H), (4, 6, 10)), img, m)


def fade(img, a):
    return img if a >= 1 else Image.blend(Image.new("RGB", (W, H), (0, 0, 0)), img, max(0.0, a))


def appear(f, start, dur=10):
    return ease((f - start) / dur)


# ---------------------------------------------------------------- shots
S_WIDE, S_SHOOT, S_FLIGHT, S_IMPACT, S_HOLD, S_RESULT, END = 0, 84, 132, 204, 282, 330, 474
FIRE = 118            # frame the shot breaks
T_HIT = 24            # contact frame inside the impact sequence (see scene.py)
random.seed(3)
STREAKS = [(random.uniform(0, H), random.uniform(120, 620), random.uniform(60, 150), random.uniform(0.15, 0.6),
            random.uniform(0, W)) for _ in range(70)]


def shot_wide(f):
    t = f / (S_SHOOT - S_WIDE)
    img = zoom(load("wide"), 1.0 + 0.07 * ease(t), 0.55, 0.5)
    img = shade(shade(img, (40, 40, 760, 250)), (1080, 620, 1900, 860), 0.5)
    L = Layer()
    a = appear(f, 8)
    L.bar((70, 78, 76, 206), ACC, a)
    L.text((96, 118), "SIG M7", "Bold", 60, INK, a)
    L.text((96, 162), "6.8×51mm  ·  135 gr full metal jacket", "Medium", 27, INK, a)
    L.text((96, 200), "13 in barrel  ·  about 790 m/s (2,600 ft/s)", "Medium", 24, DIM, a)
    a = appear(f, 30)
    L.bar((1110, 668, 1116, 770), ACC, a)
    L.text((1136, 706), "NIJ LEVEL III PLATE", "Bold", 40, INK, a)
    L.text((1136, 744), "certified to stop 7.62×51 M80 at 847 m/s", "Medium", 24, DIM, a)
    a = appear(f, 48)
    L.text((W / 2, 1010), "15 m  ·  the NIJ rifle test distance", "Medium", 24, DIM, a, "ms")
    return fade(L.onto(img), appear(f, 0, 14))


def shot_shooter(f):
    g = f + S_SHOOT
    t = f / (S_FLIGHT - S_SHOOT)
    k = g - FIRE
    dx = dy = 0.0
    if 0 <= k < 7:
        amp = 22 * math.exp(-k / 2.0)
        dx, dy = -amp, amp * 0.35 * (-1) ** k
    img = zoom(load("shooter_flash" if k in (0, 1) else "shooter"), 1.03 + 0.05 * ease(t), 0.52, 0.48, dx, dy)
    if k == 0:
        img = Image.blend(img, Image.new("RGB", (W, H), (255, 214, 170)), 0.05)
    return img


def shot_flight(f):
    n = S_IMPACT - S_FLIGHT
    base = load("flight")
    img = zoom(base, 1.0 + 0.04 * ease(f / n), 0.5, 0.5, dx=6 * math.sin(f * 0.9), dy=3 * math.sin(f * 1.7))
    st = Image.new("RGB", (W, H), (0, 0, 0))
    d = ImageDraw.Draw(st)
    for y, ln, sp, al, x0 in STREAKS:
        x = (x0 - sp * f) % (W + ln) - ln
        c = int(255 * al * 0.35)
        d.line([(x, y), (x + ln, y)], fill=(c, c, int(c * 1.15)), width=2)
    st = st.filter(ImageFilter.GaussianBlur(1.2))
    mask = img.convert("L").point(lambda v: 255 if v > 34 else 0).filter(ImageFilter.GaussianBlur(4))
    st = Image.composite(Image.new("RGB", (W, H), (0, 0, 0)), st, mask)      # keep streaks off the bullet
    img = ImageChops.add(img, st)
    img = shade(img, (40, 760, 1100, 1040), 0.5)
    L = Layer()
    a = appear(f, 6)
    L.bar((70, 846, 76, 986), ACC, a)
    L.text((96, 900), "≈ 790 m/s", "Bold", 68, INK, a)
    L.text((96, 944), "2,750 J at the muzzle", "Medium", 28, INK, a)
    a = appear(f, 24)
    L.text((96, 982), "about 20% less energy than the 7.62 M80 the plate is rated for", "Medium", 24, DIM, a)
    L.text((W - 80, 96), "slowed about 10,000×", "Medium", 22, DIM, appear(f, 6), "rs")
    return L.onto(img)


def shot_impact(f):
    n_seq = S_HOLD - S_IMPACT
    if f < n_seq:
        img = load(f"impact_{f:03d}")
    else:
        img = zoom(load(f"impact_{n_seq - 1:03d}"), 1.0 + 0.05 * ease((f - n_seq) / (S_RESULT - S_HOLD)), 0.62, 0.5)
    L = Layer()
    # layer call-outs while the bullet closes in
    a = appear(f, 2, 8) * (1 - appear(f, T_HIT - 4, 5))
    px = lambda mm: 960 + (mm + 46) * (1920 / 144.0)          # mm from the plate's back face -> pixels
    for (x0, x1, name, y, anchor) in ((-13, -10, "anti-spall coating", 150, "rs"), (-10, -3, "steel core", 96, "ms"),
                                      (0, 14, "carrier", 150, "ms"), (22.4, 22.4, "body", 96, "rs")):
        xm = px((x0 + x1) / 2)
        L.line([(xm, y + 12), (xm, 250)], DIM, a)
        L.text((xm + (6 if anchor == "rs" else 0), y), name, "Medium", 24, INK, a, anchor)
    k = f - T_HIT
    if k >= 0:
        img = shade(img, (40, 700, 1000, 1040), 0.6 * appear(f, T_HIT + 10, 8))
        if k < 5:
            img = Image.blend(img, Image.new("RGB", (W, H), (255, 220, 180)), 0.22 * math.exp(-k / 1.5))
        a = appear(f, T_HIT + 12, 6)
        L.bar((70, 812, 76, 968), RED, a)
        L.text((96, 880), "STOPPED", "Bold", 88, INK, a)
        L.text((96, 926), "the lead-core bullet shatters on the steel", "Medium", 28, INK, a)
        L.text((96, 964), "fragments spray sideways — nothing gets through", "Medium", 24, DIM, appear(f, T_HIT + 22, 8))
    return L.onto(img)


def shot_result(f):
    n = END - S_RESULT
    img = zoom(load("result"), 1.0 + 0.06 * ease(f / n), 0.5, 0.45)
    img = shade(img, (0, 560, W, H), 0.78)
    L = Layer()
    a = appear(f, 6)
    L.bar((70, 676, 76, 800), ACC, a)
    L.text((96, 706), "VERDICT", "Bold", 26, ACC, a)
    L.text((96, 762), "A Level III steel plate should stop the 6.8×51 FMJ", "Bold", 46, INK, a)
    L.text((96, 800), "Estimate from comparable tests — no direct test of this bullet on a Level III plate is published.",
           "Medium", 23, DIM, appear(f, 18))
    a = appear(f, 58)
    L.bar((70, 858, 76, 950), RED, a)
    L.text((96, 890), "The Army's combat round is a different story", "Bold", 32, INK, a)
    L.text((96, 928), "Steel-tipped XM1186 at about 950 m/s went through a certified Level III steel plate in "
                      "independent testing.", "Medium", 23, DIM, a)
    L.text((96, 1024), "Sources: NIJ Standard 0101.06  ·  SIG Sauer load data  ·  Buffman R.A.N.G.E. plate tests",
           "Medium", 19, DIM, appear(f, 70))
    return fade(L.onto(img), 1 - appear(f, n - 12, 12))


def frame(g):
    if g < S_SHOOT:
        return shot_wide(g)
    if g < S_FLIGHT:
        return shot_shooter(g - S_SHOOT)
    if g < S_IMPACT:
        return shot_flight(g - S_FLIGHT)
    if g < S_RESULT:
        return shot_impact(g - S_IMPACT)
    return shot_result(g - S_RESULT)


# ---------------------------------------------------------------- sound (synthesised)
SR = 48000


def band(noise, lo, hi):
    spec = np.fft.rfft(noise)
    fr = np.fft.rfftfreq(len(noise), 1 / SR)
    spec[(fr < lo) | (fr > hi)] = 0
    return np.fft.irfft(spec, len(noise))


def soundtrack(path):
    n = int(END / FPS * SR)
    t = np.arange(n) / SR
    rng = np.random.default_rng(5)
    out = band(rng.standard_normal(n), 40, 400) * 0.012                      # room tone

    def add(sig, at):
        i = int(at * SR)
        j = min(n, i + len(sig))
        out[i:j] += sig[: j - i]

    # the shot: crack + low thump (suppressed)
    m = int(0.9 * SR)
    tt = np.arange(m) / SR
    shot = band(rng.standard_normal(m), 300, 9000) * np.exp(-tt / 0.035) * 0.9
    shot += band(rng.standard_normal(m), 60, 900) * np.exp(-tt / 0.16) * 0.55
    shot += np.sin(2 * np.pi * 62 * tt) * np.exp(-tt / 0.12) * 0.8
    add(shot, FIRE / FPS)
    # flight: slow whoosh
    m = int((S_IMPACT - S_FLIGHT) / FPS * SR)
    tt = np.arange(m) / SR
    env = np.sin(np.pi * tt / tt[-1]) ** 1.5
    add(band(rng.standard_normal(m), 120, 1400) * env * 0.16 + np.sin(2 * np.pi * 48 * tt) * env * 0.10, S_FLIGHT / FPS)
    # impact in slow motion: low hit + pitched-down plate ring + fragment hiss
    m = int(3.2 * SR)
    tt = np.arange(m) / SR
    hit = np.sin(2 * np.pi * 44 * tt) * np.exp(-tt / 0.35) * 0.9
    for fq, dec, amp in ((212, 1.5, 0.22), (455, 1.1, 0.16), (731, 0.8, 0.11), (1180, 0.5, 0.07)):
        hit += np.sin(2 * np.pi * fq * tt) * np.exp(-tt / dec) * amp
    hit += band(rng.standard_normal(m), 500, 7000) * np.exp(-tt / 0.3) * 0.3
    add(hit, (S_IMPACT + T_HIT) / FPS)
    # verdict: soft low swell
    m = int(2.5 * SR)
    tt = np.arange(m) / SR
    add((np.sin(2 * np.pi * 55 * tt) + 0.5 * np.sin(2 * np.pi * 110 * tt)) * np.sin(np.pi * tt / tt[-1]) ** 2 * 0.12,
        S_RESULT / FPS)
    out *= np.minimum(1, np.minimum(t / 0.4, (t[-1] - t) / 0.5))
    out = np.tanh(out * 1.4) * 0.8
    pcm = (np.stack([out, out], 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


if __name__ == "__main__":
    import sys
    if len(sys.argv) > 1 and sys.argv[1] == "--proof":          # a few stills to check the layout
        os.makedirs(os.path.join(HERE, "proof"), exist_ok=True)
        for g in [int(v) for v in sys.argv[2].split(",")]:
            frame(g).save(os.path.join(HERE, "proof", f"f{g:03d}.jpg"), quality=88)
        sys.exit()
    wav = os.path.join(HERE, "soundtrack.wav")
    soundtrack(wav)
    out = os.path.join(HERE, "m7_vs_level3.mp4")
    ff = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
                           "-r", str(FPS), "-i", "-", "-i", wav, "-c:v", "libx264", "-preset", "slow", "-crf", "17",
                           "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-shortest", "-movflags", "+faststart",
                           out], stdin=subprocess.PIPE)
    for g in range(END):
        ff.stdin.write(frame(g).tobytes())
    ff.stdin.close()
    ff.wait()
    os.remove(wav)
    print("[video]", out, f"{END / FPS:.1f} s")
