#!/usr/bin/env python3
"""Generate the project's original procedural textures into assets/textures/gen/.

Everything here is drawn by this script (PIL + numpy): wallpaper, calendar, June's
drawings, mail, newspaper, photos, rugs, labels, corn, trees, grass, claw marks, etc.
Deterministic. Usage: python3 tools/gen_textures.py
"""
import math, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "textures", "gen")
os.makedirs(OUT, exist_ok=True)
FONT_DIR = "/usr/share/fonts/truetype/"


def font(size, name="dejavu/DejaVuSerif-Bold.ttf"):
    try:
        return ImageFont.truetype(FONT_DIR + name, size)
    except Exception:
        return ImageFont.load_default()


def noise_img(w, h, lo, hi, seed, blur=0.0):
    rng = np.random.default_rng(seed)
    a = rng.uniform(lo, hi, (h, w)).astype(np.float32)
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "L")
    if blur > 0:
        im = im.filter(ImageFilter.GaussianBlur(blur))
    return im


def age(im, seed, strength=0.12):
    """Yellowing, blotches and grain so nothing looks freshly printed."""
    w, h = im.size
    base = im.convert("RGB")
    blot = noise_img(w, h, 0, 255, seed, blur=max(w, h) / 14).convert("L")
    tint = Image.new("RGB", (w, h), (150, 120, 70))
    base = Image.composite(tint, base, blot.point(lambda v: int(max(0, v - 110) * strength * 4)))
    grain = noise_img(w, h, 110, 146, seed + 1)
    base = ImageChops.multiply(base, Image.merge("RGB", [grain.point(lambda v: min(255, v * 2))] * 3))
    return base


def save(im, name):
    p = os.path.join(OUT, name)
    if name.endswith(".jpg"):
        im.convert("RGB").save(p, "JPEG", quality=88)
    else:
        im.save(p)
    return p


def wobble_line(d, pts, fill, width, rng, jitter=1.5):
    """Hand-drawn looking polyline."""
    out = []
    for i in range(len(pts) - 1):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        n = max(2, int(math.hypot(x1 - x0, y1 - y0) / 6))
        for k in range(n):
            t = k / n
            out.append((x0 + (x1 - x0) * t + rng.uniform(-jitter, jitter),
                        y0 + (y1 - y0) * t + rng.uniform(-jitter, jitter)))
    out.append(pts[-1])
    d.line(out, fill=fill, width=width, joint="curve")


def crayon_fill(d, box, fill, rng, step=5, width=3):
    """Scribbled crayon hatching inside a box."""
    x0, y0, x1, y1 = box
    y = y0
    while y < y1:
        wobble_line(d, [(x0 + rng.uniform(-3, 3), y), (x1 + rng.uniform(-3, 3), y + rng.uniform(-4, 4))],
                    fill, width, rng, 2.0)
        y += step


# ----------------------------------------------------------------------------- wallpaper

def wallpaper():
    s = 512
    im = Image.new("RGB", (s, s), (176, 170, 140))
    d = ImageDraw.Draw(im)
    for x in range(0, s, 64):
        d.rectangle([x, 0, x + 26, s], fill=(168, 163, 132))
        d.line([(x + 30, 0), (x + 30, s)], fill=(150, 140, 110), width=1)
        d.line([(x + 60, 0), (x + 60, s)], fill=(150, 140, 110), width=1)
    for gy in range(0, s, 64):
        for gx in range(0, s, 64):
            cx, cy = gx + 45, gy + 32 + (32 if (gx // 64) % 2 else 0)
            for a in range(0, 360, 60):
                r = math.radians(a)
                px, py = cx + math.cos(r) * 7, (cy + math.sin(r) * 7) % s
                d.ellipse([px - 3, py - 3, px + 3, py + 3], fill=(140, 110, 96))
            d.ellipse([cx - 2, cy % s - 2, cx + 2, cy % s + 2], fill=(120, 120, 80))
    im = im.filter(ImageFilter.GaussianBlur(0.6))
    im = age(im, 7, 0.10)
    os.makedirs(os.path.join(ROOT, "assets", "textures", "wallpaper"), exist_ok=True)
    im.save(os.path.join(ROOT, "assets", "textures", "wallpaper", "color.jpg"), "JPEG", quality=88)


# ----------------------------------------------------------------------------- calendar

def calendar():
    w, h = 512, 704
    im = Image.new("RGB", (w, h), (236, 230, 214))
    d = ImageDraw.Draw(im)
    # picture: autumn hills
    for y in range(0, 260):
        t = y / 260
        d.line([(0, y), (w, y)], fill=(int(190 - 60 * t), int(170 - 40 * t), int(140 - 50 * t)))
    rng = random.Random(3)
    for layer, col in enumerate([(120, 78, 40), (96, 60, 34), (70, 50, 30)]):
        pts = [(0, 260)]
        for x in range(0, w + 1, 32):
            pts.append((x, 150 + layer * 34 + rng.uniform(-18, 18)))
        pts.append((w, 260))
        d.polygon(pts, fill=col)
    d.rectangle([330, 176, 372, 214], fill=(120, 30, 24))      # a little barn
    d.polygon([(326, 176), (351, 158), (376, 176)], fill=(60, 50, 44))
    d.rectangle([0, 260, w, 320], fill=(92, 34, 26))
    d.text((w // 2, 290), "OCTOBER", font=font(40), fill=(240, 232, 214), anchor="mm")
    days = ["S", "M", "T", "W", "T", "F", "S"]
    cw, ch, top = w / 7, 60, 356
    for i, n in enumerate(days):
        d.text((cw * (i + 0.5), 338), n, font=font(16, "dejavu/DejaVuSans-Bold.ttf"), fill=(90, 80, 70), anchor="mm")
    start = 2   # October 1st falls on a Tuesday, so the 26th is a Saturday
    pen = (30, 40, 110)
    for day in range(1, 32):
        idx = start + day - 1
        cx, cy = (idx % 7) * cw, top + (idx // 7) * ch
        d.rectangle([cx, cy, cx + cw, cy + ch], outline=(170, 160, 145))
        d.text((cx + 6, cy + 4), str(day), font=font(17, "dejavu/DejaVuSans.ttf"), fill=(60, 55, 50))
        if day < 26:
            wobble_line(d, [(cx + 14, cy + 22), (cx + cw - 12, cy + ch - 8)], pen, 2, rng, 1.2)
        if day == 26:
            d.ellipse([cx + 4, cy + 4, cx + cw - 4, cy + ch - 4], outline=(170, 30, 30), width=3)
    small = font(11, "dejavu/DejaVuSans-Oblique.ttf")
    def note(day, text):
        idx = start + day - 1
        d.text(((idx % 7) * cw + 5, top + (idx // 7) * ch + 40), text, font=small, fill=pen)
    note(19, "ELI HOME")
    note(8, "vet 2pm")
    note(26, "last 40 ac.")
    note(31, "June party")
    im = age(im, 11, 0.08)
    save(im, "calendar.jpg")


# ----------------------------------------------------------------------------- June's drawings

def paper(seed, w=420, h=320):
    im = Image.new("RGB", (w, h), (238, 234, 222))
    return im, ImageDraw.Draw(im), random.Random(seed)


def stick(d, x, y, hgt, col, rng, skirt=False):
    r = hgt * 0.14
    d.ellipse([x - r, y - hgt, x + r, y - hgt + 2 * r], outline=col, width=3)
    wobble_line(d, [(x, y - hgt + 2 * r), (x, y - hgt * 0.35)], col, 3, rng)
    wobble_line(d, [(x - hgt * 0.2, y - hgt * 0.6), (x + hgt * 0.2, y - hgt * 0.6)], col, 3, rng)
    wobble_line(d, [(x, y - hgt * 0.35), (x - hgt * 0.16, y)], col, 3, rng)
    wobble_line(d, [(x, y - hgt * 0.35), (x + hgt * 0.16, y)], col, 3, rng)
    if skirt:
        d.polygon([(x, y - hgt * 0.5), (x - hgt * 0.2, y - hgt * 0.2), (x + hgt * 0.2, y - hgt * 0.2)], outline=col)


def drawing_family():
    im, d, rng = paper(21)
    crayon_fill(d, (0, 250, 420, 320), (70, 140, 60), rng, 6)
    d.ellipse([340, 14, 396, 70], outline=(230, 180, 30), width=5)
    for a in range(0, 360, 40):
        r = math.radians(a)
        wobble_line(d, [(368 + math.cos(r) * 34, 42 + math.sin(r) * 34), (368 + math.cos(r) * 48, 42 + math.sin(r) * 48)], (230, 180, 30), 3, rng)
    wobble_line(d, [(30, 250), (30, 150), (150, 150), (150, 250)], (120, 80, 50), 4, rng)
    wobble_line(d, [(20, 150), (90, 96), (160, 150)], (160, 40, 40), 4, rng)
    d.rectangle([76, 200, 104, 250], outline=(120, 80, 50), width=3)
    d.rectangle([44, 170, 70, 194], outline=(60, 90, 170), width=3)
    stick(d, 200, 252, 96, (40, 60, 150), rng)
    stick(d, 250, 252, 88, (170, 50, 110), rng, True)
    stick(d, 298, 252, 84, (40, 130, 70), rng)
    stick(d, 338, 252, 54, (200, 90, 30), rng, True)
    d.ellipse([360, 228, 398, 250], outline=(110, 80, 50), width=3)     # Duke
    d.ellipse([392, 216, 412, 234], outline=(110, 80, 50), width=3)
    f = font(18, "dejavu/DejaVuSans-Bold.ttf")
    for (tx, name) in [(182, "DAD"), (232, "MOM"), (286, "ELI"), (324, "ME")]:
        d.text((tx, 262), name, font=f, fill=(60, 60, 60))
    d.text((360, 262), "DUKE", font=f, fill=(60, 60, 60))
    save(age(im, 22, 0.05), "drawing_family.jpg")


def drawing_barn():
    im, d, rng = paper(31)
    crayon_fill(d, (0, 240, 420, 320), (90, 140, 60), rng, 6)
    crayon_fill(d, (120, 120, 300, 240), (180, 40, 36), rng, 5, 4)
    wobble_line(d, [(110, 120), (160, 70), (260, 70), (310, 120)], (90, 60, 50), 5, rng)
    d.rectangle([186, 170, 234, 240], outline=(250, 240, 230), width=4)
    wobble_line(d, [(186, 170), (234, 240)], (250, 240, 230), 3, rng)
    wobble_line(d, [(234, 170), (186, 240)], (250, 240, 230), 3, rng)
    for cx in (50, 350):
        d.ellipse([cx - 30, 216, cx + 30, 250], outline=(40, 40, 40), width=3)
        d.ellipse([cx + 22, 204, cx + 46, 226], outline=(40, 40, 40), width=3)
        for lx in (-18, -6, 8, 20):
            wobble_line(d, [(cx + lx, 248), (cx + lx, 268)], (40, 40, 40), 3, rng)
    d.text((150, 280), "OUR COWS", font=font(20, "dejavu/DejaVuSans-Bold.ttf"), fill=(60, 60, 60))
    save(age(im, 32, 0.05), "drawing_barn.jpg")


def drawing_tall_man():
    """June's drawing of the thing at her window."""
    im, d, rng = paper(41)
    crayon_fill(d, (0, 0, 420, 250), (40, 44, 80), rng, 5, 4)          # night
    crayon_fill(d, (0, 250, 420, 320), (50, 70, 44), rng, 6)
    # her window, small and yellow
    d.rectangle([40, 120, 110, 200], fill=(236, 210, 110), outline=(90, 70, 40), width=4)
    wobble_line(d, [(75, 120), (75, 200)], (90, 70, 40), 3, rng)
    wobble_line(d, [(40, 160), (110, 160)], (90, 70, 40), 3, rng)
    # the tall man: heavy grey-black scribble, far too tall, two red dots
    for _ in range(90):
        x = rng.gauss(270, 22)
        y0 = rng.uniform(40, 120)
        wobble_line(d, [(x, y0), (x + rng.uniform(-14, 14), rng.uniform(200, 262))], (26, 24, 24), 3, rng, 3.0)
    for _ in range(40):
        wobble_line(d, [(270 + rng.uniform(-10, 10), 70), (270 + rng.choice([-1, 1]) * rng.uniform(40, 80), rng.uniform(90, 230))],
                    (40, 36, 36), 3, rng, 3.0)
    for ex in (258, 282):
        d.ellipse([ex - 8, 54, ex + 8, 70], fill=(214, 24, 20))
    d.text((180, 276), "HE WAS LOOKING", font=font(18, "dejavu/DejaVuSans-Bold.ttf"), fill=(230, 226, 214))
    save(age(im, 42, 0.05), "drawing_tall_man.jpg")


def drawing_bird():
    im, d, rng = paper(51)
    crayon_fill(d, (0, 240, 420, 320), (150, 130, 60), rng, 6)          # corn
    for x in range(10, 420, 22):
        wobble_line(d, [(x, 320), (x + rng.uniform(-4, 4), 228)], (120, 104, 40), 3, rng)
    d.ellipse([300, 20, 370, 90], outline=(200, 200, 190), width=5)     # moon
    # wide dark wings across the page
    for _ in range(70):
        s = rng.choice([-1, 1])
        wobble_line(d, [(200, 130 + rng.uniform(-8, 8)), (200 + s * rng.uniform(60, 170), 110 + rng.uniform(-40, 46))],
                    (30, 28, 28), 3, rng, 3.0)
    for ex in (192, 208):
        d.ellipse([ex - 6, 120, ex + 6, 132], fill=(214, 24, 20))
    d.text((120, 286), "BIG BIRD ON THE SILO", font=font(17, "dejavu/DejaVuSans-Bold.ttf"), fill=(50, 50, 50))
    save(age(im, 52, 0.05), "drawing_bird.jpg")


# ----------------------------------------------------------------------------- paper goods

def greek(d, box, rng, line_h=7, col=(60, 60, 60), gap=3):
    x0, y0, x1, y1 = box
    y = y0
    while y < y1:
        x = x0
        while x < x1 - 6:
            wl = rng.uniform(8, 34)
            d.line([(x, y), (min(x + wl, x1), y)], fill=col, width=max(1, line_h // 3))
            x += wl + gap
        y += line_h


def mail():
    rng = random.Random(61)
    for i, (stamp_col, due) in enumerate([((120, 40, 40), False), ((40, 70, 120), True), ((60, 100, 60), False)]):
        im = Image.new("RGB", (400, 190), (232, 228, 216))
        d = ImageDraw.Draw(im)
        d.rectangle([2, 2, 397, 187], outline=(190, 186, 170), width=2)
        greek(d, (22, 20, 150, 50), rng, 8, (90, 90, 90))
        greek(d, (150, 90, 320, 138), rng, 10, (40, 40, 60))
        d.rectangle([330, 16, 380, 66], fill=stamp_col, outline=(230, 226, 214), width=3)
        if due:
            st = Image.new("RGBA", (220, 56), (0, 0, 0, 0))
            ds = ImageDraw.Draw(st)
            ds.rectangle([2, 2, 217, 53], outline=(170, 30, 30, 220), width=4)
            ds.text((110, 28), "PAST DUE", font=font(30, "dejavu/DejaVuSans-Bold.ttf"), fill=(170, 30, 30, 220), anchor="mm")
            st = st.rotate(-9, expand=True)
            im.paste(st, (20, 80), st)
        save(age(im, 62 + i, 0.07), f"mail_{i + 1}.jpg")


def newspaper():
    rng = random.Random(71)
    im = Image.new("RGB", (512, 700), (214, 208, 190))
    d = ImageDraw.Draw(im)
    d.text((256, 40), "The Calder County Ledger", font=font(30), fill=(30, 30, 30), anchor="mm")
    d.line([(20, 66), (492, 66)], fill=(30, 30, 30), width=3)
    greek(d, (24, 72, 488, 80), rng, 5, (70, 70, 70))
    d.text((24, 92), "LIVESTOCK LOSSES", font=font(34), fill=(24, 24, 24))
    d.text((24, 132), "PUZZLE CALDER FARMERS", font=font(30), fill=(24, 24, 24))
    d.text((24, 172), "Third herd spooked this month; sheriff blames coyotes", font=font(13, "dejavu/DejaVuSerif.ttf"), fill=(50, 50, 50))
    # photo block: a dark field with a silo
    d.rectangle([24, 200, 300, 390], fill=(70, 70, 68))
    d.rectangle([24, 330, 300, 390], fill=(46, 46, 44))
    d.rectangle([210, 240, 240, 334], fill=(34, 34, 34))
    d.ellipse([210, 228, 240, 252], fill=(34, 34, 34))
    for (cx, cw) in [(312, 176), (24, 132), (166, 134), (312, 176)]:
        pass
    greek(d, (312, 200, 488, 390), rng, 7, (60, 60, 60))
    greek(d, (24, 404, 160, 680), rng, 7, (60, 60, 60))
    greek(d, (176, 404, 324, 680), rng, 7, (60, 60, 60))
    d.text((340, 404), "RADIO TOWER", font=font(15), fill=(30, 30, 30))
    d.text((340, 424), "OUTAGE CONTINUES", font=font(13), fill=(30, 30, 30))
    greek(d, (340, 448, 488, 680), rng, 7, (60, 60, 60))
    im = im.filter(ImageFilter.GaussianBlur(0.4))
    save(age(im, 72, 0.14), "newspaper.jpg")


def photos():
    rng = random.Random(81)
    for i in range(3):
        im = Image.new("RGB", (320, 240), (150, 130, 100))
        d = ImageDraw.Draw(im)
        d.rectangle([0, 0, 320, 130], fill=(176, 166, 140))
        d.rectangle([0, 130, 320, 240], fill=(104, 96, 66))
        if i == 0:      # family in front of the house
            d.rectangle([30, 50, 170, 150], fill=(206, 200, 184))
            d.polygon([(20, 50), (100, 10), (180, 50)], fill=(80, 70, 64))
            for k, (x, hh) in enumerate([(200, 80), (226, 74), (252, 70), (274, 46)]):
                d.ellipse([x - 7, 150 - hh, x + 7, 164 - hh], fill=(60, 50, 44))
                d.rectangle([x - 8, 164 - hh, x + 8, 156], fill=(60 + k * 14, 50 + k * 8, 60))
        elif i == 1:    # barn and silo
            d.rectangle([60, 60, 200, 150], fill=(130, 44, 36))
            d.polygon([(50, 60), (90, 26), (170, 26), (210, 60)], fill=(70, 62, 58))
            d.rectangle([226, 30, 262, 150], fill=(150, 150, 146))
            d.ellipse([226, 16, 262, 46], fill=(120, 120, 118))
        else:           # kid and dog
            d.ellipse([130, 70, 160, 100], fill=(70, 56, 46))
            d.rectangle([128, 100, 162, 170], fill=(170, 80, 50))
            d.ellipse([176, 140, 236, 172], fill=(96, 70, 44))
            d.ellipse([226, 126, 254, 152], fill=(96, 70, 44))
        im = im.filter(ImageFilter.GaussianBlur(1.4))
        grain = noise_img(320, 240, 96, 160, 82 + i)
        im = ImageChops.multiply(im, Image.merge("RGB", [grain.point(lambda v: min(255, v * 2))] * 3))
        save(age(im, 90 + i, 0.2), f"photo_{i + 1}.jpg")


def books():
    rng = random.Random(101)
    im = Image.new("RGB", (512, 128), (30, 24, 20))
    d = ImageDraw.Draw(im)
    x = 0
    while x < 512:
        w = rng.randint(14, 34)
        col = rng.choice([(110, 36, 30), (40, 60, 80), (60, 80, 50), (130, 110, 70), (70, 50, 80), (40, 40, 44), (150, 130, 100)])
        top = rng.randint(4, 26)
        d.rectangle([x, top, x + w - 2, 128], fill=col)
        d.rectangle([x + 3, top + 14, x + w - 5, top + 18], fill=(210, 190, 130))
        d.rectangle([x + 3, 100, x + w - 5, 104], fill=(210, 190, 130))
        x += w
    save(age(im, 102, 0.1), "books.jpg")


def rug():
    s = 512
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cols = [(110, 40, 36), (60, 66, 90), (150, 130, 96), (80, 50, 40), (40, 70, 60)]
    n = 22
    for i in range(n):
        t = i / n
        d.ellipse([s * 0.02 + t * s * 0.46, s * 0.14 + t * s * 0.35, s * 0.98 - t * s * 0.46, s * 0.86 - t * s * 0.35],
                  fill=cols[i % len(cols)] + (255,))
    rgb = age(im.convert("RGB"), 111, 0.12)
    rgb.putalpha(im.split()[3])
    save(rgb, "rug.png")


def quilt():
    rng = random.Random(121)
    s = 512
    im = Image.new("RGB", (s, s), (200, 190, 170))
    d = ImageDraw.Draw(im)
    cols = [(150, 60, 56), (70, 90, 120), (190, 170, 120), (90, 110, 80), (210, 200, 184), (120, 80, 100)]
    c = 64
    for y in range(0, s, c):
        for x in range(0, s, c):
            a, b = rng.sample(cols, 2)
            d.rectangle([x, y, x + c, y + c], fill=a)
            if rng.random() < 0.5:
                d.polygon([(x, y), (x + c, y), (x, y + c)], fill=b)
            else:
                d.polygon([(x + c, y), (x + c, y + c), (x, y + c)], fill=b)
            d.rectangle([x, y, x + c, y + c], outline=(230, 224, 210), width=2)
    save(age(im, 122, 0.1), "quilt.jpg")


def curtain():
    s = 256
    im = Image.new("RGB", (s, s), (196, 186, 160))
    d = ImageDraw.Draw(im)
    for x in range(0, s, 16):
        shade = 12 * math.sin(x / s * math.pi * 8)
        d.rectangle([x, 0, x + 16, s], fill=(int(196 + shade), int(186 + shade), int(160 + shade)))
    for y in range(8, s, 32):
        for x in range(8, s, 32):
            d.ellipse([x - 3, y - 3, x + 3, y + 3], fill=(150, 90, 80))
    save(age(im.filter(ImageFilter.GaussianBlur(0.8)), 131, 0.1), "curtain.jpg")


def clock_face():
    s = 256
    im = Image.new("RGB", (s, s), (226, 220, 200))
    d = ImageDraw.Draw(im)
    d.ellipse([4, 4, s - 4, s - 4], outline=(40, 34, 30), width=8)
    f = font(22)
    for i in range(1, 13):
        a = math.radians(i * 30)
        d.text((s / 2 + math.sin(a) * 96, s / 2 - math.cos(a) * 96), str(i), font=f, fill=(30, 30, 30), anchor="mm")
    # stopped at 9:14 — the minute the power failed
    for (ang, ln, wd) in [(math.radians(277), 58, 7), (math.radians(84), 88, 4)]:
        d.line([(s / 2, s / 2), (s / 2 + math.sin(ang) * ln, s / 2 - math.cos(ang) * ln)], fill=(20, 20, 20), width=wd)
    d.ellipse([s / 2 - 6, s / 2 - 6, s / 2 + 6, s / 2 + 6], fill=(20, 20, 20))
    save(age(im, 141, 0.08), "clock.jpg")


def notes():
    rng = random.Random(151)
    texts = [["CALL BILL", "re: N. FENCE", "(again)"], ["Eli —", "pie in fridge", "love, Mom"], ["FEED STORE", "closes 5", "SAT"]]
    for i, lines in enumerate(texts):
        im = Image.new("RGB", (200, 200), [(236, 220, 120), (226, 226, 214), (180, 214, 220)][i])
        d = ImageDraw.Draw(im)
        f = font(24, "dejavu/DejaVuSans-Oblique.ttf")
        for k, t in enumerate(lines):
            d.text((16 + rng.uniform(-3, 3), 30 + k * 46), t, font=f, fill=(30, 36, 90))
        save(age(im.rotate(rng.uniform(-2, 2), fillcolor=im.getpixel((2, 2))), 152 + i, 0.06), f"note_{i + 1}.jpg")


def feed_label():
    im = Image.new("RGB", (256, 384), (196, 176, 130))
    d = ImageDraw.Draw(im)
    d.rectangle([14, 30, 242, 150], fill=(150, 40, 32))
    d.text((128, 70), "LAYER", font=font(46), fill=(240, 230, 200), anchor="mm")
    d.text((128, 118), "PELLETS", font=font(34), fill=(240, 230, 200), anchor="mm")
    d.ellipse([84, 180, 172, 268], outline=(90, 60, 40), width=5)
    d.polygon([(172, 216), (196, 224), (172, 234)], fill=(200, 130, 40))
    d.ellipse([140, 204, 152, 216], fill=(40, 30, 24))
    d.text((128, 310), "16% PROTEIN", font=font(22), fill=(70, 50, 36), anchor="mm")
    d.text((128, 346), "NET WT 50 LB", font=font(20), fill=(70, 50, 36), anchor="mm")
    save(age(im, 161, 0.14), "feed_bag.jpg")


def mailbox_name():
    im = Image.new("RGB", (256, 96), (70, 74, 76))
    d = ImageDraw.Draw(im)
    d.text((128, 48), "HARLAN", font=font(44, "dejavu/DejaVuSans-Bold.ttf"), fill=(214, 210, 196), anchor="mm")
    save(age(im, 171, 0.25), "mailbox.jpg")


def road_sign():
    im = Image.new("RGB", (384, 96), (30, 84, 50))
    d = ImageDraw.Draw(im)
    d.rectangle([4, 4, 379, 91], outline=(226, 226, 214), width=4)
    d.text((192, 48), "HARLAN RD", font=font(46, "dejavu/DejaVuSans-Bold.ttf"), fill=(226, 226, 214), anchor="mm")
    save(age(im, 181, 0.12), "road_sign.jpg")


# ----------------------------------------------------------------------------- vegetation (alpha)

def corn():
    rng = random.Random(201)
    w, h = 512, 1024
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    stalk = (132, 118, 72, 255)
    cx = w // 2

    def sx(y):
        return cx + math.sin(y / 140.0) * 9

    d.line([(sx(y), y) for y in range(h, 50, -10)], fill=stalk, width=13)
    for y in range(120, h, 86):                                  # nodes
        d.ellipse([sx(y) - 9, y - 5, sx(y) + 9, y + 5], fill=(112, 98, 60, 255))
    # long narrow blades, alternating sides, arching up and then drooping
    side = 1
    for y in range(h - 110, 110, -72):
        side = -side
        if rng.random() < 0.1:
            continue
        ln = rng.uniform(150, 235)
        rise = rng.uniform(40, 95)
        droop = rng.uniform(90, 230)
        wid = rng.uniform(15, 24)
        col = rng.choice([(150, 134, 80), (126, 112, 66), (108, 100, 58), (160, 146, 94), (118, 96, 56)])
        top, bot, mid = [], [], []
        for k in range(17):
            t = k / 16
            x = sx(y) + side * ln * t
            yy = y - rise * math.sin(t * math.pi * 0.55) + droop * t * t
            half = wid * math.sin(min(t * 1.25 + 0.08, 1.0) * math.pi) ** 0.8 * 0.5 + 1.0
            top.append((x, yy - half))
            bot.append((x, yy + half))
            mid.append((x, yy))
        d.polygon(top + bot[::-1], fill=col + (255,))
        d.line(mid, fill=(min(col[0] + 34, 255), min(col[1] + 30, 255), min(col[2] + 22, 255), 255), width=2)
    d.ellipse([cx + 6, 470, cx + 44, 610], fill=(150, 128, 70, 255))           # an ear left on the stalk
    d.line([(cx + 26, 470), (cx + 40, 430), (cx + 52, 446)], fill=(96, 74, 44, 255), width=4)   # dry silk
    for k in range(9):                                                            # tassel
        a = math.radians(-90 + (k - 4) * 14)
        d.line([(sx(60), 60), (sx(60) + math.cos(a) * 62, 60 + math.sin(a) * 62)], fill=(140, 122, 80, 255), width=4)
    arr = np.array(im).astype(np.float32)
    rs = np.random.default_rng(202)
    shade = np.repeat(np.repeat(rs.uniform(0.74, 1.08, (h // 4, w // 4, 1)), 4, axis=0), 4, axis=1)
    arr[..., :3] *= shade
    im = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")
    save(im, "corn.png")
    # stubble: a few cut stalks
    st = Image.new("RGBA", (256, 128), (0, 0, 0, 0))
    ds = ImageDraw.Draw(st)
    for k in range(7):
        x = 20 + k * 34 + rng.uniform(-8, 8)
        hh = rng.uniform(30, 86)
        ds.line([(x, 128), (x + rng.uniform(-10, 10), 128 - hh)], fill=(150, 130, 80, 255), width=rng.choice([5, 6, 7]))
    for k in range(5):
        x = rng.uniform(10, 240)
        ds.line([(x, 124), (x + rng.uniform(-50, 50), 110 + rng.uniform(-6, 10))], fill=(140, 124, 76, 255), width=4)
    save(st, "stubble.png")


def branch(d, x, y, ang, ln, wd, rng, depth, col, leaves):
    if depth == 0 or ln < 4:
        if leaves and rng.random() < leaves:
            for _ in range(3):
                lx, ly = x + rng.uniform(-10, 10), y + rng.uniform(-10, 10)
                c = rng.choice([(46, 30, 14, 255), (60, 36, 12, 255), (34, 30, 16, 255)])
                d.ellipse([lx - 4, ly - 3, lx + 4, ly + 3], fill=c)
        return
    x2 = x + math.cos(ang) * ln
    y2 = y + math.sin(ang) * ln
    d.line([(x, y), (x2, y2)], fill=col, width=max(1, int(wd)))
    n = 2 if rng.random() < 0.75 else 3
    for _ in range(n):
        branch(d, x2, y2, ang + rng.uniform(-0.6, 0.6), ln * rng.uniform(0.62, 0.8), wd * 0.68, rng, depth - 1, col, leaves)


def trees():
    # autumn hardwoods: mostly bare, ragged clumps of dead leaves still hanging on
    for i, (seed, leaves, spread, limbs) in enumerate([(301, 0.55, 0.0, 5), (302, 0.3, 0.2, 5), (303, 0.75, -0.1, 6)]):
        rng = random.Random(seed)
        s = 512
        im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        col = (26, 20, 16, 255)
        d.line([(s / 2, s), (s / 2 + spread * 20, s * 0.62)], fill=col, width=20)
        for k in range(limbs):
            branch(d, s / 2 + spread * 20, s * (0.66 - k * 0.03), -math.pi / 2 + rng.uniform(-1.0, 1.0) + spread,
                   s * 0.19, 13, rng, 8, col, leaves)
        save(im, f"tree_{i + 1}.png")
    # a conifer
    rng = random.Random(310)
    s = 512
    im = Image.new("RGBA", (256, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.line([(128, s), (128, 30)], fill=(24, 18, 14, 255), width=10)
    for y in range(40, s - 50, 7):
        half = 10 + (y - 40) * 0.24 + rng.uniform(-12, 12)
        for side in (-1, 1):
            d.line([(128, y), (128 + side * half, y + 18 + rng.uniform(-4, 8))], fill=(14, 22, 16, 255), width=8)
    save(im, "tree_pine.png")


def treeline():
    # a wall of woods as one dark silhouette; wraps horizontally
    rng = random.Random(350)
    w, h = 1024, 256
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    body = (9, 12, 11, 255)

    def wrap(fn, x, *a):
        for ox in (-w, 0, w):
            fn(x + ox, *a)

    d.rectangle([0, int(h * 0.55), w, h], fill=body)

    def crown(x, top, rad):
        for _ in range(7):
            cx = x + rng.uniform(-rad, rad) * 0.7
            cy = top + rng.uniform(0, rad)
            r = rad * rng.uniform(0.4, 0.75)
            d.ellipse([cx - r, cy - r * 0.8, cx + r, cy + r * 0.8], fill=body)
        d.rectangle([x - rad * 0.5, top + rad * 0.6, x + rad * 0.5, h], fill=body)

    def pine(x, top, half):
        d.polygon([(x, top), (x - half, h * 0.75), (x + half, h * 0.75)], fill=(7, 11, 10, 255))
        for y in range(int(top), int(h * 0.75), 9):
            hw = half * (y - top) / (h * 0.75 - top) + rng.uniform(0, 6)
            d.line([(x - hw, y + 5), (x + hw, y + 5)], fill=(7, 11, 10, 255), width=3)

    def bare(x, top):
        d.line([(x, h * 0.6), (x, top + 30)], fill=body, width=5)
        for _ in range(3):
            branch(d, x, top + 40 + rng.uniform(0, 30), -math.pi / 2 + rng.uniform(-0.8, 0.8), 34, 4, rng, 6, body, 0.0)

    x = 0
    while x < w:
        r = rng.random()
        if r < 0.5:
            wrap(crown, x, rng.uniform(30, 90), rng.uniform(26, 48))
        elif r < 0.8:
            wrap(pine, x, rng.uniform(8, 70), rng.uniform(16, 30))
        else:
            wrap(bare, x, rng.uniform(10, 60))
        x += rng.uniform(14, 34)
    save(im, "treeline.png")


def chicken_wire():
    # hexagonal netting, tiles in both directions
    s = 256
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    col = (150, 152, 150, 235)
    cw, ch = s / 4, s / 4
    for row in range(-1, 9):
        for c in range(-1, 6):
            x0 = c * cw + (cw / 2 if row % 2 else 0)
            y0 = row * ch / 2
            pts = [(x0, y0), (x0 + cw / 2, y0 + ch * 0.18), (x0 + cw / 2, y0 + ch * 0.5), (x0, y0 + ch * 0.68)]
            d.line(pts[:3], fill=col, width=2)
            d.line([(x0 + cw / 2, y0 + ch * 0.18), (x0 + cw, y0)], fill=col, width=2)
    save(im, "chicken_wire.png")


def grass_tuft():
    rng = random.Random(401)
    im = Image.new("RGBA", (256, 128), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for k in range(90):
        x = rng.uniform(6, 250)
        hh = rng.uniform(30, 120)
        bend = rng.uniform(-26, 26)
        col = rng.choice([(96, 100, 52, 255), (120, 112, 60, 255), (74, 86, 44, 255), (140, 124, 70, 255)])
        d.line([(x, 128), (x + bend * 0.4, 128 - hh * 0.6), (x + bend, 128 - hh)], fill=col, width=2)
    save(im, "grass_tuft.png")


def claw_marks():
    rng = random.Random(501)
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for k in range(4):
        x = 60 + k * 40 + rng.uniform(-6, 6)
        pts = [(x + math.sin(t / 30.0) * 6 + t * 0.16, 20 + t) for t in range(0, 216, 12)]
        d.line(pts, fill=(16, 10, 6, 235), width=rng.choice([5, 6, 7]))
        d.line([(p[0] + 3, p[1]) for p in pts], fill=(200, 180, 140, 150), width=2)
    save(im.filter(ImageFilter.GaussianBlur(0.7)), "claws.png")


def down_tuft():
    rng = random.Random(601)
    im = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for k in range(120):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(8, 56)
        d.line([(64, 64), (64 + math.cos(a) * r, 64 + math.sin(a) * r)], fill=(96, 90, 84, 150), width=1)
    save(im.filter(ImageFilter.GaussianBlur(0.8)), "down.png")


def window_grime():
    s = 256
    a = noise_img(s, s, 0, 255, 701, blur=18)
    edge = Image.new("L", (s, s), 0)
    de = ImageDraw.Draw(edge)
    for i in range(40):
        de.rectangle([i, i, s - i, s - i], outline=int(120 * (1 - i / 40)))
    alpha = ImageChops.add(a.point(lambda v: max(0, v - 150)), edge)
    im = Image.merge("RGBA", [Image.new("L", (s, s), 150), Image.new("L", (s, s), 156), Image.new("L", (s, s), 150), alpha])
    save(im, "grime.png")


def main():
    for fn in (wallpaper, calendar, drawing_family, drawing_barn, drawing_tall_man, drawing_bird, mail,
               newspaper, photos, books, rug, quilt, curtain, clock_face, notes, feed_label, mailbox_name,
               road_sign, corn, trees, treeline, chicken_wire, grass_tuft, claw_marks, down_tuft, window_grime):
        fn()
        print("generated", fn.__name__)


if __name__ == "__main__":
    main()
