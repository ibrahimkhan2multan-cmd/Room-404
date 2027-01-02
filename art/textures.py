#!/usr/bin/env python3
"""Generates every texture in assets/textures. All original, all tileable.
Run: python art/textures.py   (needs numpy, scipy, pillow)"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures")
S = 512


def rng(seed):
    return np.random.default_rng(seed)


def noise(seed, scale=8.0, beta=2.2, size=S, stretch=(1.0, 1.0)):
    """Periodic fractal noise in 0..1. scale: features across the tile."""
    r = rng(seed).standard_normal((size, size))
    fy = np.fft.fftfreq(size)[:, None] * size * stretch[1]
    fx = np.fft.fftfreq(size)[None, :] * size * stretch[0]
    f = np.sqrt(fx * fx + fy * fy)
    filt = 1.0 / (1.0 + (f / scale) ** beta)
    out = np.real(np.fft.ifft2(np.fft.fft2(r) * filt))
    lo, hi = np.percentile(out, [0.5, 99.5])
    return np.clip((out - lo) / (hi - lo), 0, 1)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cracks(seed, cells, width=1.2, size=S):
    pts = rng(seed).random((cells, 2)) * size
    tree = cKDTree(pts, boxsize=size)
    y, x = np.mgrid[0:size, 0:size].astype(float)
    wobble = (noise(seed + 1, 24, size=size) - 0.5) * 14
    wob2 = (noise(seed + 2, 24, size=size) - 0.5) * 14
    q = np.stack([(x + wobble) % size, (y + wob2) % size], -1)
    d, _ = tree.query(q, k=2)
    return 1 - smooth(0, width, d[..., 1] - d[..., 0])


def mix(a, b, t):
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    return a + (b - a) * t[..., None]


def rgb(c, size=S):
    return np.ones((size, size, 3)) * np.array(c, float)


def save(name, albedo, height=None, rough=None, strength=3.0):
    Image.fromarray(np.clip(albedo * 255, 0, 255).astype(np.uint8)).save(f"{OUT}/{name}_a.jpg", quality=90)
    if height is not None:
        h = gaussian_filter(height, 0.6, mode="wrap")
        dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
        dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
        n = np.stack([-dx, dy, np.ones_like(h)], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(f"{OUT}/{name}_n.png", optimize=True)
    if rough is not None:
        Image.fromarray(np.clip(rough * 255, 0, 255).astype(np.uint8)).resize((256, 256), Image.LANCZOS).save(f"{OUT}/{name}_r.jpg", quality=88)


def stains(albedo, seed, color, amount=0.55, ring=True):
    n = noise(seed, 3.0, 2.6) + (noise(seed + 900, 28, 1.6) - 0.5) * 0.28
    blot = smooth(1.04 - amount, 1.04 - amount + 0.30, n)
    out = mix(albedo, color, blot * 0.42 * (0.6 + 0.8 * noise(seed + 901, 12)).clip(0, 1))
    if ring:
        edge = blot * (1 - smooth(1.06 - amount, 1.12 - amount, n))
        out = mix(out, np.array(color) * 0.6, edge * 0.45)
    return out


def damask():
    """A repeating ornamental motif, drawn with curves."""
    img = Image.new("L", (128, 192), 0)
    d = ImageDraw.Draw(img)
    cx, cy = 64, 96
    for sx in (-1, 1):
        for k, (rx, ry, ox, oy) in enumerate([(14, 34, 0, -28), (24, 12, 22, 4), (12, 22, 16, 34), (8, 8, 34, -30)]):
            d.ellipse([cx + sx * ox - rx, cy + oy - ry, cx + sx * ox + rx, cy + oy + ry], outline=255, width=4)
    d.ellipse([cx - 9, cy - 9, cx + 9, cy + 9], fill=255)
    d.polygon([(cx, cy + 40), (cx - 12, cy + 70), (cx, cy + 62), (cx + 12, cy + 70)], fill=255)
    tile = np.array(img.filter(ImageFilter.GaussianBlur(0.8)), float) / 255
    half = np.roll(np.roll(tile, 64, 1), 96, 0)
    big = np.tile(np.maximum(tile, half * 0.8), (3, 4))[:S, :S]
    return np.array(Image.fromarray((np.tile(np.maximum(tile, half * .8), (1, 1)) * 255).astype(np.uint8)).resize((128, 192))).astype(float) / 255, big


def wallpaper():
    _, motif = damask()
    motif = np.array(Image.fromarray((motif * 255).astype(np.uint8)).resize((S, S)), float) / 255
    # build an exactly periodic version: 4 x 2 repeats
    tile = Image.fromarray((np.array(damask()[0]) * 255).astype(np.uint8)).resize((128, 256))
    motif = np.tile(np.array(tile, float) / 255, (2, 4))
    x = np.arange(S)[None, :] * np.ones((S, 1))
    stripe = smooth(0.35, 0.65, 0.5 + 0.5 * np.cos(x / 128 * 2 * np.pi))
    base = mix((0.43, 0.39, 0.30), (0.37, 0.34, 0.27), stripe)
    base = mix(base, (0.27, 0.24, 0.17), motif * 0.75 * (0.4 + noise(3, 10)))
    fibre = noise(4, 200, 1.2) - 0.5
    base += fibre[..., None] * 0.07
    base = stains(base, 5, (0.30, 0.21, 0.10), 0.42)
    # drips running down
    drip = smooth(0.62, 0.95, noise(6, 14, 2.4, stretch=(0.5, 7.0))) * noise(7, 3)
    base = mix(base, (0.16, 0.11, 0.06), drip * 0.8)
    # torn patches showing plaster
    n = noise(8, 4.0, 2.4) + (noise(9, 40) - 0.5) * 0.18
    tear = smooth(0.80, 0.815, n)
    plaster = rgb((0.50, 0.47, 0.41)) + (noise(10, 60, 1.6)[..., None] - 0.5) * 0.18
    base = mix(base, plaster, tear)
    lip = smooth(0.775, 0.80, n) * (1 - tear)
    base = mix(base, (0.62, 0.57, 0.45), lip * 0.7)
    base *= 1 - 0.35 * smooth(0.55, 0.9, noise(11, 2.0))[..., None]
    height = 0.5 + fibre * 0.15 + motif * 0.06 - tear * 0.25 + lip * 0.35
    rough = 0.9 - tear * 0.0 - drip * 0.25
    save("wallpaper", base, height, rough, 2.5)


def plaster(name, color, seed, dirt, crack_cells):
    base = rgb(color) + (noise(seed, 90, 1.5)[..., None] - 0.5) * 0.10
    base = stains(base, seed + 1, (0.33, 0.25, 0.14), dirt)
    c = cracks(seed + 2, crack_cells, 1.6) * smooth(0.45, 0.7, noise(seed + 3, 3))
    base = mix(base, (0.10, 0.08, 0.06), c * 0.85)
    base *= 1 - 0.30 * smooth(0.5, 0.95, noise(seed + 4, 2.0))[..., None]
    height = 0.5 + (noise(seed + 5, 40, 2.0) - 0.5) * 0.35 - c * 0.5
    save(name, base, height, 0.92 + 0 * height, 3.0)


def wood_floor():
    n_planks = 8
    pw = S // n_planks
    y, x = np.mgrid[0:S, 0:S]
    plank = x // pw
    r = rng(21)
    tone = r.uniform(0.75, 1.15, n_planks)[plank]
    shift = r.integers(0, S, n_planks)[plank]
    grain = noise(22, 36, 1.8, stretch=(0.35, 9.0))
    grain = grain[(y + shift) % S, x]
    rings = 0.5 + 0.5 * np.sin(grain * 38)
    base = mix((0.19, 0.105, 0.055), (0.34, 0.20, 0.10), grain * 0.7 + rings * 0.3) * tone[..., None]
    base += (noise(23, 180, 1.2)[..., None] - 0.5) * 0.05
    gap = np.maximum((x % pw < 2), (((y + shift) % (S // 2)) < 2)).astype(float)
    nails = (((x % pw - 8) ** 2 + ((y + shift) % (S // 2) - 9) ** 2) < 7).astype(float)
    base = mix(base, (0.02, 0.012, 0.008), gap)
    base = mix(base, (0.07, 0.06, 0.05), nails)
    wear = smooth(0.55, 0.85, noise(24, 4))
    base = mix(base, base * 1.35 + 0.03, wear * 0.45)
    scratch = smooth(0.86, 0.95, noise(25, 80, 1.4, stretch=(6.0, 0.5))) * wear
    base = mix(base, (0.45, 0.32, 0.20), scratch * 0.5)
    base = stains(base, 26, (0.05, 0.03, 0.015), 0.33, False)
    height = 0.6 + grain * 0.12 - gap * 0.6 - scratch * 0.1
    rough = 0.45 + wear * 0.3 + gap * 0.4 + noise(27, 12) * 0.15
    save("floor_wood", base, height, rough, 2.5)


def wood(name, dark, light, seed, gloss):
    grain = noise(seed, 30, 1.9, stretch=(8.0, 0.35))
    rings = 0.5 + 0.5 * np.sin(grain * 30 + noise(seed + 1, 3) * 6)
    base = mix(dark, light, grain * 0.55 + rings * 0.45)
    pores = smooth(0.68, 0.9, noise(seed + 2, 160, 1.3, stretch=(2.0, 0.7)))
    base = mix(base, np.array(dark) * 0.5, pores * 0.6)
    base *= 1 - 0.3 * smooth(0.55, 0.9, noise(seed + 3, 3))[..., None]
    chips = smooth(0.90, 0.93, noise(seed + 4, 14, 2.0))
    base = mix(base, (0.42, 0.30, 0.19), chips * 0.7)
    height = 0.5 + grain * 0.2 - pores * 0.15 - chips * 0.2
    save(name, base, height, gloss + noise(seed + 5, 8) * 0.2 + chips * 0.3, 2.0)


def metal(name, color, seed, rust, rough_base):
    base = rgb(color) + (noise(seed, 200, 1.1, stretch=(0.2, 6.0))[..., None] - 0.5) * 0.08
    n = noise(seed + 1, 5, 2.0) + (noise(seed + 2, 60) - 0.5) * 0.3
    r = smooth(1 - rust, 1 - rust + 0.2, n)
    rustcol = mix((0.28, 0.12, 0.04), (0.45, 0.24, 0.09), noise(seed + 3, 40))
    base = base * (1 - r[..., None]) + rustcol * r[..., None]
    scratch = smooth(0.9, 0.97, noise(seed + 4, 90, 1.3, stretch=(0.4, 6.0)))
    base = mix(base, (0.62, 0.60, 0.57), scratch * 0.4)
    height = 0.5 + r * (noise(seed + 5, 120, 1.0) - 0.5) * 0.8 - scratch * 0.1
    save(name, base, height, rough_base + r * 0.45 - scratch * 0.1, 2.0)


def fabric(name, color, seed, weave, dirt, pattern=False):
    y, x = np.mgrid[0:S, 0:S]
    w = (np.sin(x * np.pi / 2) * np.sin(y * np.pi / 2)) * 0.5 + (noise(seed, 180, 1.0) - 0.5)
    base = rgb(color) * (1 + w[..., None] * weave)
    if pattern:
        check = ((x // 64 + y // 64) % 2).astype(float)
        base = mix(base, np.array(color) * 0.6, check * 0.5)
    base = stains(base, seed + 1, (0.22, 0.14, 0.07), dirt)
    height = 0.5 + w * 0.15 + (noise(seed + 2, 10, 2.4) - 0.5) * 0.5
    save(name, base, height, 0.98 + 0 * w, 2.0)


def tiles():
    y, x = np.mgrid[0:S, 0:S]
    t = S // 8
    check = (((x // t) + (y // t)) % 2).astype(float)
    base = mix((0.52, 0.50, 0.44), (0.13, 0.15, 0.15), check)
    grout = np.maximum((x % t < 3), (y % t < 3)).astype(float)
    base += (noise(41, 60)[..., None] - 0.5) * 0.08
    base = mix(base, (0.10, 0.08, 0.06), grout)
    base = stains(base, 42, (0.22, 0.15, 0.08), 0.45)
    c = cracks(43, 26, 1.6) * smooth(0.55, 0.75, noise(44, 3))
    base = mix(base, (0.05, 0.04, 0.03), c)
    height = 0.6 - grout * 0.4 - c * 0.4
    save("tiles", base, height, 0.3 + grout * 0.6 + noise(45, 6) * 0.3, 3.0)


def concrete():
    base = rgb((0.34, 0.33, 0.31)) + (noise(51, 100, 1.4)[..., None] - 0.5) * 0.22
    base = stains(base, 52, (0.18, 0.15, 0.10), 0.5)
    c = cracks(53, 14, 2.0) * smooth(0.5, 0.7, noise(54, 3))
    base = mix(base, (0.07, 0.06, 0.05), c)
    pits = smooth(0.78, 0.9, noise(55, 120, 1.2))
    base = mix(base, (0.12, 0.11, 0.10), pits * 0.6)
    save("concrete", base, 0.5 + noise(56, 30) * 0.3 - c * 0.4 - pits * 0.2, 0.93 + 0 * c, 3.0)


def porcelain():
    base = rgb((0.72, 0.71, 0.66)) + (noise(61, 4)[..., None] - 0.5) * 0.10
    base = stains(base, 62, (0.40, 0.29, 0.13), 0.38)
    c = cracks(63, 20, 1.0) * smooth(0.6, 0.8, noise(64, 4))
    base = mix(base, (0.18, 0.13, 0.08), c)
    save("porcelain", base, None, 0.18 + noise(65, 8) * 0.25)


def rug():
    y, x = np.mgrid[0:S, 0:S].astype(float)
    u, v = x / S - 0.5, y / S - 0.5
    d = np.maximum(np.abs(u), np.abs(v))
    base = rgb((0.24, 0.06, 0.05))
    base = mix(base, (0.34, 0.25, 0.13), ((d > 0.40) & (d < 0.455)).astype(float))
    base = mix(base, (0.07, 0.07, 0.11), ((d > 0.33) & (d < 0.39)).astype(float))
    diamond = np.abs(u) * 1.4 + np.abs(v)
    base = mix(base, (0.33, 0.23, 0.12), ((np.sin(diamond * 62) > 0.4) & (diamond < 0.32)).astype(float))
    base = mix(base, (0.07, 0.07, 0.11), ((diamond < 0.09)).astype(float))
    pile = noise(71, 200, 0.8) - 0.5
    base *= 1 + pile[..., None] * 0.6
    base = stains(base, 72, (0.06, 0.02, 0.015), 0.4, False)
    base = mix(base, (0.28, 0.24, 0.20), smooth(0.75, 0.9, noise(73, 5)) * 0.6)
    save("rug", base, 0.5 + pile * 0.4, 0.98 + 0 * pile, 1.5)


def paper():
    base = rgb((0.74, 0.68, 0.53)) + (noise(81, 90, 1.3)[..., None] - 0.5) * 0.12
    base = stains(base, 82, (0.45, 0.31, 0.14), 0.4)
    img = Image.fromarray((base * 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    r = rng(83)
    for line in range(10, 24):
        px = 60
        yy = line * 20
        while px < 440 - r.integers(0, 90):
            w = int(r.integers(14, 52))
            pts = [(px + i, yy + int(r.normal(0, 3))) for i in range(0, w, 4)]
            d.line(pts, fill=(48, 36, 30), width=2)
            px += w + 10
    save("paper", np.array(img, float) / 255)


def portraits():
    """Four original, faceless family portraits in one atlas."""
    atlas = Image.new("RGB", (S, S))
    r = rng(91)
    for i in range(4):
        base = (noise(92 + i, 5, 2.0, 256)[..., None] * 0.14 + np.array([0.12, 0.09, 0.07]))
        img = Image.fromarray((base * 255).astype(np.uint8))
        d = ImageDraw.Draw(img)
        cx = 128 + int(r.integers(-14, 14))
        skin = (int(150 + r.integers(-25, 25)), 122, 98)
        cloth = [(48, 38, 44), (30, 44, 40), (58, 30, 26), (40, 40, 48)][i]
        d.ellipse([cx - 82, 168, cx + 82, 330], fill=cloth)
        d.rectangle([cx - 18, 130, cx + 18, 184], fill=skin)
        d.ellipse([cx - 40, 62, cx + 40, 160], fill=skin)
        d.pieslice([cx - 48, 50, cx + 48, 140], 180, 360, fill=(34, 24, 18))
        img = img.filter(ImageFilter.GaussianBlur(3.0))
        a = np.array(img, float) / 255
        yy, xx = np.mgrid[0:256, 0:256]
        shade = np.clip(1.15 - ((xx - cx + 34) / 92.0) ** 2 * 0.5 - ((yy - 100) / 150.0) ** 2, 0.15, 1.1)
        a = a * shade[..., None] * (0.75 + 0.5 * noise(120 + i, 22, 1.6, 256)[..., None])
        grey = a.mean(-1, keepdims=True)
        a = (grey * 0.7 + a * 0.3) * np.array([1.12, 0.96, 0.74])
        # the faces have been scratched out
        sc = Image.new("L", (256, 256), 0)
        ds = ImageDraw.Draw(sc)
        for _ in range(70):
            x0, y0 = cx + r.integers(-30, 30), 108 + r.integers(-36, 36)
            ds.line([(x0, y0), (x0 + r.integers(-40, 40), y0 + r.integers(-18, 18))], fill=int(r.integers(120, 255)), width=1)
        s = np.array(sc, float) / 255
        a = mix(a, (0.72, 0.67, 0.54), s * 0.75)
        a += (noise(96 + i, 90, 1.2, 256)[..., None] - 0.5) * 0.16
        atlas.paste(Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8)), ((i % 2) * 256, (i // 2) * 256))
    save("portraits", np.array(atlas, float) / 255)


def grime():
    """Alpha decals placed on walls: handprints, drips, scratch tallies, mould."""
    atlas = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    r = rng(101)

    def hand(d, x, y, s, col):
        d.ellipse([x - 22 * s, y - 14 * s, x + 22 * s, y + 34 * s], fill=col)
        for k, (ang, ln) in enumerate([(-58, 40), (-20, 58), (0, 64), (18, 58), (38, 44)]):
            a = np.radians(ang)
            x0, y0 = x + np.sin(a) * 18 * s, y - np.cos(a) * 6 * s
            x1, y1 = x0 + np.sin(a) * ln * s, y0 - np.cos(a) * ln * s
            d.line([(x0, y0), (x1, y1)], fill=col, width=int(11 * s))
            d.ellipse([x1 - 6 * s, y1 - 6 * s, x1 + 6 * s, y1 + 6 * s], fill=col)

    cells = [Image.new("RGBA", (256, 256), (0, 0, 0, 0)) for _ in range(4)]
    d = ImageDraw.Draw(cells[0])
    hand(d, 90, 110, 1.0, (82, 8, 6, 225))
    hand(d, 176, 150, 0.85, (70, 8, 6, 190))
    for x0 in (80, 96, 170):
        d.line([(x0, 140), (x0 + r.integers(-6, 6), 240)], fill=(70, 6, 5, 150), width=4)
    d = ImageDraw.Draw(cells[1])
    for _ in range(16):
        x0 = int(r.integers(30, 226))
        ln = int(r.integers(40, 200))
        d.line([(x0, 8), (x0 + int(r.integers(-4, 4)), 8 + ln)], fill=(38, 6, 4, int(r.integers(130, 230))), width=int(r.integers(2, 8)))
        d.ellipse([x0 - 5, ln, x0 + 5, ln + 12], fill=(38, 6, 4, 210))
    d.ellipse([20, -40, 236, 40], fill=(40, 6, 4, 220))
    d = ImageDraw.Draw(cells[2])
    for row in range(4):
        for g in range(4):
            x0, y0 = 24 + g * 56, 30 + row * 55
            for k in range(4):
                d.line([(x0 + k * 9, y0), (x0 + k * 9 + int(r.integers(-4, 4)), y0 + 34)], fill=(216, 205, 180, 210), width=2)
            d.line([(x0 - 6, y0 + 28), (x0 + 34, y0 + 6)], fill=(216, 205, 180, 210), width=2)
    yy, xx = np.mgrid[0:256, 0:256]
    fall = np.clip(1 - np.hypot(xx - 128, yy - 128) / 126, 0, 1)
    m = smooth(0.42, 0.75, noise(102, 14, 2.0, 256) * 0.5 + fall * 0.75)
    mould = np.zeros((256, 256, 4))
    mould[..., :3] = np.array([24, 30, 18])
    mould[..., 3] = m * 210 * (0.5 + noise(103, 50, 1.4, 256))
    cells[3] = Image.fromarray(np.clip(mould, 0, 255).astype(np.uint8), "RGBA")
    for i, c in enumerate(cells):
        atlas.paste(c, ((i % 2) * 256, (i // 2) * 256))
    atlas.save(f"{OUT}/grime.png", optimize=True)


def skin():
    """Normal map only: pores, wrinkles and raised veins for the creature."""
    wr = cracks(131, 260, 3.0) * 0.6
    veins = 1 - smooth(0.0, 0.10, np.abs(noise(132, 6, 2.0) - 0.5))
    h = 0.5 + noise(133, 70, 1.6) * 0.25 - wr * 0.25 + veins * 0.22
    keep = gaussian_filter(h, 0.6, mode="wrap")
    dx = (np.roll(keep, -1, 1) - np.roll(keep, 1, 1)) * 3.0
    dy = (np.roll(keep, -1, 0) - np.roll(keep, 1, 0)) * 3.0
    n = np.stack([-dx, dy, np.ones_like(keep)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(f"{OUT}/skin_n.png", optimize=True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    wallpaper()
    plaster("plaster_wall", (0.47, 0.49, 0.41), 111, 0.48, 9)
    plaster("ceiling", (0.55, 0.53, 0.47), 121, 0.40, 12)
    plaster("dado", (0.17, 0.25, 0.22), 131, 0.40, 16)
    wood_floor()
    wood("wood_dark", (0.075, 0.038, 0.02), (0.23, 0.125, 0.06), 141, 0.42)
    wood("wood_door", (0.13, 0.045, 0.03), (0.30, 0.12, 0.07), 151, 0.38)
    wood("wood_old", (0.20, 0.15, 0.10), (0.40, 0.31, 0.21), 161, 0.65)
    metal("metal_rust", (0.30, 0.31, 0.31), 171, 0.42, 0.45)
    metal("metal_green", (0.16, 0.23, 0.20), 181, 0.22, 0.40)
    metal("metal_black", (0.07, 0.07, 0.075), 191, 0.14, 0.38)
    metal("brass", (0.62, 0.47, 0.18), 201, 0.10, 0.28)
    fabric("linen", (0.58, 0.55, 0.47), 211, 0.14, 0.42)
    fabric("blanket", (0.20, 0.24, 0.29), 221, 0.30, 0.38, True)
    fabric("curtain", (0.22, 0.05, 0.05), 231, 0.22, 0.30)
    fabric("cloth_dark", (0.10, 0.095, 0.09), 241, 0.35, 0.35)
    tiles()
    concrete()
    porcelain()
    rug()
    paper()
    portraits()
    grime()
    skin()
    print("textures done", sum(os.path.getsize(f"{OUT}/{f}") for f in os.listdir(OUT)) // 1024, "KB")
