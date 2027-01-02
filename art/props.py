#!/usr/bin/env python3
"""Every furniture and fitting model. Front faces Blender -Y (Godot +Z), floor at Z=0.
Run: python art/props.py [names...]"""
import math
import random
import sys

from common import *

R = random.Random(404)


def bed():
    p = []
    for x in (-0.55, 0.55):
        for y, h in ((1.04, 1.15), (-1.04, 0.62)):
            p.append(box((0.08, 0.08, h), (x, y, h / 2), "wood_dark", 0.015))
            p.append(ball(0.052, (x, y, h + 0.03), "wood_dark"))
    for y, z0, n in ((1.04, 0.55, 7), (-1.04, 0.36, 7)):
        top = 1.05 if y > 0 else 0.56
        p.append(box((1.06, 0.05, 0.07), (0, y, top), "wood_dark"))
        p.append(box((1.06, 0.05, 0.07), (0, y, 0.32), "wood_dark"))
        for i in range(n):
            x = -0.45 + i * 0.15
            p.append(box((0.045, 0.025, top - 0.34), (x, y, (top + 0.34) / 2), "wood_dark", 0.006))
    for x in (-0.55, 0.55):
        p.append(box((0.05, 2.08, 0.14), (x, 0, 0.30), "wood_dark"))
    p.append(box((1.06, 2.02, 0.19), (0, 0, 0.44), "linen", 0.07, segs=3))
    join(p, "Frame")
    soft = []
    soft.append(box((0.62, 0.36, 0.12), (0.02, 0.74, 0.59), "linen", 0.055, rot=(0, 0, 0.08), segs=3))

    def fold(u, v):
        edge = max(abs(u - 0.5) * 2 - 0.82, 0) / 0.18
        wr = 0.018 * math.sin(u * 21 + v * 9) * math.sin(v * 17 - u * 5) + 0.012 * math.sin(u * 47 + v * 31)
        ridge = 0.075 * math.exp(-((v - 0.86 - 0.06 * math.sin(u * 7)) / 0.06) ** 2)
        return (edge * 0.05 * (1 if u > 0.5 else -1), 0, wr + ridge - edge * edge * 0.24)

    soft.append(sheet(1.12, 1.42, (0, -0.30, 0.565), "blanket", 28, 36, fold))
    join(soft, "Bedding")


def wardrobe():
    p = [box((1.22, 0.04, 2.08), (0, 0.33, 1.08), "wood_dark")]
    for x in (-0.59, 0.59):
        p.append(box((0.05, 0.68, 2.1), (x, 0, 1.07), "wood_dark"))
        for y in (-0.31, 0.31):
            p.append(box((0.07, 0.07, 0.1), (x, y, 0.05), "wood_dark", 0.015))
    p.append(box((1.22, 0.70, 0.06), (0, 0, 0.11), "wood_dark"))
    p.append(box((1.30, 0.76, 0.07), (0, 0, 2.15), "wood_dark", 0.02))
    p.append(box((1.24, 0.72, 0.05), (0, 0, 2.21), "wood_dark", 0.012))
    p.append(tube([(-0.55, 0.05, 1.85), (0.55, 0.05, 1.85)], 0.012, "brass"))
    for i in range(3):
        x = -0.34 + i * 0.3
        p.append(tube([(x, 0.05, 1.85), (x, 0.05, 1.78), (x - 0.09, 0.05, 1.72), (x + 0.09, 0.05, 1.72), (x, 0.05, 1.78)], 0.006, "metal_black"))
    join(p, "Body")
    for side, name in ((-1, "DoorL"), (1, "DoorR")):
        cx = side * 0.285
        d = []
        for x in (cx - 0.25, cx + 0.25):
            d.append(box((0.065, 0.035, 1.95), (x, -0.355, 1.11), "wood_dark"))
        for z, h in ((0.19, 0.10), (0.88, 0.09), (2.04, 0.10)):
            d.append(box((0.47, 0.035, h), (cx, -0.355, z), "wood_dark"))
        d.append(box((0.45, 0.016, 0.62), (cx, -0.345, 0.54), "wood_dark", 0.004))
        d.append(box((0.33, 0.012, 0.48), (cx, -0.362, 0.54), "wood_dark", 0.01))
        # louvres: you can see out between them while hiding
        for i in range(14):
            d.append(box((0.45, 0.016, 0.062), (cx, -0.355, 0.97 + i * 0.076), "wood_dark", 0.004, rot=(0.66, 0, 0)))
        d.append(ball(0.022, (cx - side * 0.21, -0.39, 1.12), "brass"))
        d.append(box((0.028, 0.008, 0.09), (cx - side * 0.21, -0.376, 1.12), "brass", 0.003))
        join(d, name, (side * 0.57, -0.355, 0))


def table():
    p = [box((1.22, 0.72, 0.045), (0, 0, 0.775), "wood_dark", 0.012)]
    for y in (-0.3, 0.3):
        p.append(box((1.06, 0.025, 0.09), (0, y, 0.705), "wood_dark"))
    for x in (-0.53, 0.53):
        p.append(box((0.025, 0.56, 0.09), (x, 0, 0.705), "wood_dark"))
        for y in (-0.29, 0.29):
            p.append(lathe([(0.0, 0), (0.026, 0), (0.033, 0.03), (0.022, 0.09), (0.036, 0.35), (0.028, 0.55), (0.038, 0.60), (0.038, 0.66)], (x, y, 0), "wood_dark", 12))
            p.append(box((0.07, 0.07, 0.11), (x, y, 0.70), "wood_dark"))
    p.append(cyl(0.035, 0.008, (0.38, 0.14, 0.802), "porcelain"))
    p.append(lathe([(0.0, 0), (0.028, 0), (0.034, 0.085), (0.029, 0.085), (0.025, 0.012), (0.0, 0.012)], (-0.42, -0.14, 0.80), "porcelain"))
    join(p, "Table")


def chair():
    p = [box((0.45, 0.44, 0.04), (0, 0, 0.46), "wood_old", 0.012)]
    for x in (-0.19, 0.19):
        p.append(box((0.04, 0.04, 0.45), (x, -0.18, 0.225), "wood_old"))
        p.append(box((0.042, 0.042, 1.0), (x, 0.2, 0.5), "wood_old", rot=(-0.05, 0, 0)))
        p.append(box((0.02, 0.36, 0.025), (x, 0, 0.16), "wood_old"))
    p.append(box((0.40, 0.025, 0.09), (0, 0.225, 0.92), "wood_old", 0.01))
    for x in (-0.09, 0, 0.09):
        p.append(box((0.045, 0.015, 0.36), (x, 0.215, 0.68), "wood_old", 0.004))
    join(p, "Chair")


def nightstand():
    p = [box((0.56, 0.46, 0.04), (0, 0, 0.66), "wood_dark", 0.012),
         box((0.50, 0.02, 0.50), (0, 0.19, 0.39), "wood_dark")]
    for x in (-0.24, 0.24):
        p.append(box((0.03, 0.40, 0.50), (x, 0, 0.39), "wood_dark"))
        for y in (-0.18, 0.18):
            p.append(box((0.045, 0.045, 0.15), (x, y, 0.075), "wood_dark", 0.012))
    for z in (0.15, 0.42):
        p.append(box((0.48, 0.40, 0.025), (0, 0, z), "wood_dark"))
    p.append(box((0.44, 0.015, 0.22), (0, -0.19, 0.29), "wood_dark", 0.006))
    join(p, "Body")
    d = [box((0.44, 0.022, 0.17), (0, -0.212, 0.54), "wood_dark", 0.008),
         box((0.40, 0.36, 0.012), (0, -0.02, 0.475), "wood_old"),
         box((0.012, 0.36, 0.10), (-0.195, -0.02, 0.52), "wood_old"),
         box((0.012, 0.36, 0.10), (0.195, -0.02, 0.52), "wood_old"),
         box((0.40, 0.012, 0.10), (0, 0.155, 0.52), "wood_old"),
         tube([(-0.06, -0.224, 0.54), (-0.06, -0.248, 0.54), (0.06, -0.248, 0.54), (0.06, -0.224, 0.54)], 0.007, "brass")]
    join(d, "Drawer", (0, -0.2, 0.54))


def safe():
    p = [box((0.78, 0.05, 0.78), (0, 0.27, 0.43), "metal_black", 0.012)]
    for x in (-0.365, 0.365):
        p.append(box((0.07, 0.58, 0.78), (x, 0, 0.43), "metal_black", 0.018))
    for z in (0.075, 0.785):
        p.append(box((0.68, 0.58, 0.07), (0, 0, z), "metal_black", 0.018))
    p.append(box((0.64, 0.50, 0.02), (0, 0.01, 0.42), "metal_rust"))
    for x in (-0.3, 0.3):
        for y in (-0.22, 0.22):
            p.append(cyl(0.04, 0.05, (x, y, 0.02), "metal_black"))
    join(p, "Body")
    d = [box((0.65, 0.07, 0.63), (0, -0.265, 0.43), "metal_black", 0.016)]
    d.append(box((0.55, 0.012, 0.53), (0, -0.303, 0.43), "metal_green", 0.008))
    d.append(box((0.19, 0.022, 0.25), (-0.11, -0.315, 0.47), "metal_black", 0.008))
    for i in range(3):
        for j in range(4):
            d.append(box((0.038, 0.016, 0.032), (-0.165 + i * 0.055, -0.33, 0.39 + j * 0.043), "porcelain", 0.006))
    d.append(box((0.13, 0.005, 0.035), (-0.11, -0.328, 0.58), "green_glow", 0.002))
    d.append(cyl(0.085, 0.03, (0.14, -0.32, 0.45), "brass", 24, rot=(math.pi / 2, 0, 0)))
    for a in range(3):
        t = a * math.tau / 3
        d.append(tube([(0.14, -0.345, 0.45), (0.14 + 0.13 * math.cos(t), -0.345, 0.45 + 0.13 * math.sin(t))], 0.012, "brass"))
    for z in (0.22, 0.64):
        d.append(cyl(0.022, 0.09, (-0.325, -0.29, z), "metal_rust"))
    join(d, "SafeDoor", (-0.325, -0.29, 0))


def door():
    f = []
    for x in (-0.64, 0.64):
        f.append(box((0.09, 0.26, 2.24), (x, 0, 1.12), "wood_dark", 0.012))
        for y in (-0.14, 0.14):
            f.append(box((0.13, 0.025, 2.28), (x, y, 1.14), "wood_dark", 0.009))
            f.append(box((0.15, 0.035, 0.16), (x, y, 0.08), "wood_dark", 0.006))
    f.append(box((1.36, 0.26, 0.09), (0, 0, 2.25), "wood_dark", 0.012))
    for y in (-0.14, 0.14):
        f.append(box((1.46, 0.03, 0.14), (0, y, 2.26), "wood_dark", 0.012))
        f.append(box((1.52, 0.05, 0.035), (0, y, 2.345), "wood_dark", 0.012))
    f.append(box((1.19, 0.2, 0.012), (0, 0, 0.006), "wood_old", 0.003))
    join(f, "Frame")
    d = [box((1.17, 0.05, 2.18), (0, 0, 1.105), "wood_door", 0.006)]
    for face in (-1, 1):
        for z, h in ((0.42, 0.56), (1.14, 0.62), (1.79, 0.46)):
            for x in (-0.27, 0.27):
                d.append(box((0.40, 0.016, h), (x, face * 0.030, z), "wood_door", 0.016))
                d.append(box((0.28, 0.018, h - 0.13), (x, face * 0.040, z), "wood_door", 0.02))
        d.append(box((0.075, 0.012, 0.19), (0.47, face * 0.032, 1.03), "brass", 0.004))
        d.append(cyl(0.016, 0.06, (0.47, face * 0.06, 1.06), "brass", rot=(math.pi / 2, 0, 0)))
        d.append(ball(0.036, (0.47, face * 0.10, 1.06), "brass"))
        d.append(cyl(0.007, 0.014, (0.47, face * 0.038, 0.975), "black", rot=(math.pi / 2, 0, 0)))
        d.append(box((0.22, 0.008, 0.10), (0, face * 0.042, 1.55), "brass", 0.003))
    for z in (0.3, 1.1, 1.95):
        d.append(cyl(0.014, 0.11, (-0.585, -0.028, z), "metal_rust"))
    join(d, "Panel", (-0.59, 0, 0))


def fusebox():
    p = [box((0.56, 0.04, 0.78), (0, 0.09, 1.4), "metal_green", 0.01)]
    for x in (-0.27, 0.27):
        p.append(box((0.03, 0.12, 0.78), (x, 0.03, 1.4), "metal_green"))
    for z in (1.02, 1.78):
        p.append(box((0.56, 0.12, 0.03), (0, 0.03, z), "metal_green"))
    for i, x in enumerate((-0.17, -0.06, 0.05)):
        p.append(box((0.085, 0.05, 0.13), (x, 0.045, 1.60), "porcelain", 0.012))
        if i < 2:
            p.append(cyl(0.026, 0.07, (x, 0.005, 1.60), "linen", rot=(math.pi / 2, 0, 0)))
    p.append(box((0.09, 0.05, 0.22), (0.17, 0.05, 1.30), "metal_black"))
    for k in range(5):
        x = -0.2 + k * 0.09
        p.append(tube([(x, 0.06, 1.52), (x + 0.02, 0.03, 1.34), (x - 0.03, 0.05, 1.18), (x, 0.08, 1.05)], 0.008, "plastic_red" if k % 2 else "metal_black"))
    p.append(tube([(0.12, 0.05, 1.79), (0.12, 0.08, 2.2), (0.12, 0.08, 3.0)], 0.03, "metal_rust"))
    join(p, "Body")
    join([cyl(0.028, 0.09, (0.05, 0.0, 1.60), "linen", rot=(math.pi / 2, 0, 0)),
          cyl(0.031, 0.02, (0.05, -0.04, 1.60), "brass", rot=(math.pi / 2, 0, 0))], "FuseIn")
    join([tube([(0.17, 0.02, 1.30), (0.17, -0.09, 1.40)], 0.014, "metal_rust"),
          box((0.11, 0.035, 0.05), (0.17, -0.095, 1.41), "plastic_red", 0.015)], "Lever", (0.17, 0.02, 1.30))
    c = [box((0.55, 0.022, 0.77), (0, -0.045, 1.4), "metal_green", 0.008),
         box((0.34, 0.006, 0.11), (0, -0.06, 1.65), "paper", 0.002),
         box((0.025, 0.035, 0.07), (0.22, -0.065, 1.38), "metal_black")]
    join(c, "Cover", (-0.275, -0.045, 1.4))


def fuse():
    join([cyl(0.026, 0.13, (0, 0, 0.028), "linen", 16, rot=(0, math.pi / 2, 0)),
          cyl(0.030, 0.028, (-0.062, 0, 0.028), "brass", 16, rot=(0, math.pi / 2, 0)),
          cyl(0.030, 0.028, (0.062, 0, 0.028), "brass", 16, rot=(0, math.pi / 2, 0))], "Fuse")


def key():
    pts = [(-0.05 + 0.028 * math.cos(i * math.tau / 14), 0.028 * math.sin(i * math.tau / 14), 0.008) for i in range(15)]
    p = [tube(pts, 0.007, "brass"), tube([(-0.022, 0, 0.008), (0.075, 0, 0.008)], 0.007, "brass")]
    for x, l in ((0.066, 0.022), (0.048, 0.015)):
        p.append(box((0.009, l, 0.008), (x, -l / 2, 0.008), "brass", 0.001))
    p.append(tube([(-0.07, 0, 0.008), (-0.10, 0.03, 0.004), (-0.12, 0.035, 0.004)], 0.0025, "metal_black"))
    p.append(box((0.075, 0.042, 0.005), (-0.15, 0.04, 0.004), "paper", 0.002, rot=(0, 0, -0.3)))
    join(p, "Key")


def recorder():
    p = [box((0.30, 0.20, 0.065), (0, 0, 0.033), "metal_black", 0.012),
         box((0.27, 0.12, 0.008), (0, 0.025, 0.068), "metal_rust", 0.003),
         box((0.09, 0.035, 0.006), (0, -0.015, 0.072), "paper", 0.001)]
    for i in range(5):
        p.append(box((0.035, 0.028, 0.016), (-0.10 + i * 0.043, -0.078, 0.07), "porcelain" if i else "plastic_red", 0.004))
    for i in range(7):
        p.append(box((0.12, 0.004, 0.004), (0, 0.092 - i * 0.008, 0.069), "black", 0.001))
    p.append(cyl(0.008, 0.008, (0.115, -0.045, 0.069), "red_glow", 8))
    join(p, "Body")
    for x, name in ((-0.072, "ReelL"), (0.072, "ReelR")):
        r = [cyl(0.048, 0.008, (x, 0.018, 0.077), "porcelain", 20), cyl(0.038, 0.010, (x, 0.018, 0.078), "black", 20)]
        for a in range(3):
            r.append(box((0.07, 0.008, 0.004), (x, 0.018, 0.085), "porcelain", 0.001, rot=(0, 0, a * math.pi / 3)))
        join(r, name, (x, 0.018, 0.077))


def note():
    def curl(u, v):
        return (0, 0, 0.004 * math.sin(u * 7) * math.sin(v * 5) + 0.018 * max(u - 0.8, 0) * max(v - 0.7, 0) * 12)
    ob = sheet(0.21, 0.29, (0, 0, 0.003), "paper", 8, 10, curl)
    for li, loop in enumerate(ob.data.loops):
        k = loop.vertex_index
        ob.data.uv_layers[0].data[li].uv = ((k % 9) / 8, (k // 9) / 10)
    join([ob], "Note")


def pendant():
    """Hangs from the ceiling: origin at the ceiling."""
    p = [cyl(0.055, 0.025, (0, 0, -0.012), "metal_black"),
         tube([(0, 0, 0), (0.008, 0.004, -0.14), (0, 0, -0.26)], 0.006, "metal_black"),
         lathe([(0.03, -0.25), (0.06, -0.27), (0.20, -0.37), (0.21, -0.385), (0.19, -0.385), (0.055, -0.295), (0.0, -0.285)], (0, 0, 0), "metal_green", 24),
         cyl(0.02, 0.04, (0, 0, -0.31), "brass")]
    join(p, "Fixture")
    join([ball(0.042, (0, 0, -0.355), "bulb")], "Bulb")


def corridor_light():
    p = [box((1.0, 0.18, 0.05), (0, 0, -0.025), "metal_rust", 0.012)]
    for x in (-0.47, 0.47):
        p.append(box((0.04, 0.14, 0.09), (x, 0, -0.085), "porcelain", 0.008))
    for y in (-0.07, 0.07):
        p.append(tube([(-0.47, y, -0.125), (0.47, y, -0.125)], 0.004, "metal_black"))
    for x in (-0.3, 0.0, 0.3):
        p.append(tube([(x, -0.07, -0.05), (x, -0.07, -0.125), (x, 0.07, -0.125), (x, 0.07, -0.05)], 0.004, "metal_black"))
    join(p, "Fixture")
    join([tube([(-0.45, y, -0.085), (0.45, y, -0.085)], 0.018, "bulb") for y in (-0.035, 0.035)], "Bulb")


def radiator():
    p = []
    for i in range(10):
        x = -0.405 + i * 0.09
        for y in (-0.035, 0.035):
            p.append(cyl(0.022, 0.52, (x, y, 0.40), "metal_rust", 10))
        for z in (0.14, 0.66):
            p.append(box((0.06, 0.12, 0.07), (x, 0, z), "metal_rust", 0.028, segs=2))
    for z in (0.14, 0.66):
        p.append(tube([(-0.45, 0, z), (0.45, 0, z)], 0.022, "metal_rust"))
    p.append(tube([(0.45, 0, 0.14), (0.52, 0, 0.14), (0.52, 0.04, 0.0)], 0.016, "metal_rust"))
    p.append(cyl(0.035, 0.02, (-0.47, 0, 0.66), "brass", rot=(0, math.pi / 2, 0)))
    for x in (-0.405, 0.405):
        p.append(box((0.03, 0.07, 0.10), (x, 0, 0.05), "metal_rust"))
    join(p, "Radiator")


def pipes():
    p = [tube([(0, 0, 0), (0, 0, 3.0)], 0.055, "metal_rust", 12), tube([(0.16, 0, 0), (0.16, 0, 3.0)], 0.028, "metal_green"),
         tube([(0.16, 0, 2.62), (0.55, 0, 2.62), (0.55, 0, 3.0)], 0.022, "metal_green")]
    for z in (0.35, 1.45, 2.5):
        p.append(cyl(0.068, 0.05, (0, 0, z), "metal_black"))
    p.append(cyl(0.07, 0.012, (0.16, -0.07, 1.2), "plastic_red", 14, rot=(math.pi / 2, 0, 0)))
    p.append(tube([(0.16, -0.07, 1.2), (0.16, 0, 1.2)], 0.01, "metal_black"))
    join(p, "Pipes")


def bathtub():
    w, d = 1.6, 0.74
    p = []

    def shell(inset, z):
        pts = []
        for i in range(32):
            t = math.tau * i / 32
            c, s = math.cos(t), math.sin(t)
            pts.append((math.copysign(abs(c) ** 0.45, c) * (w / 2 - inset), math.copysign(abs(s) ** 0.6, s) * (d / 2 - inset), z))
        return pts

    bm = bmesh.new()
    rings = [shell(0.16, 0.13), shell(0.07, 0.2), shell(0.02, 0.45), shell(-0.02, 0.6), shell(0.0, 0.63),
             shell(0.06, 0.62), shell(0.09, 0.45), shell(0.14, 0.24), shell(0.3, 0.21)]
    vr = [[bm.verts.new(v) for v in r] for r in rings]
    for a, b in zip(vr, vr[1:]):
        for i in range(32):
            bm.faces.new((a[i], a[(i + 1) % 32], b[(i + 1) % 32], b[i]))
    bm.faces.new(vr[0][::-1])
    bm.faces.new(vr[-1])
    from common import _obj
    ob = _obj("tub", bm, "porcelain", True)
    box_uv(ob, 1.2)
    p.append(ob)
    for x in (-0.6, 0.6):
        for y in (-0.24, 0.24):
            p.append(lathe([(0.0, 0), (0.045, 0.0), (0.025, 0.05), (0.04, 0.12), (0.06, 0.17)], (x, y, 0), "brass", 10))
    p.append(tube([(-0.83, 0, 0.45), (-0.83, 0, 0.78), (-0.66, 0, 0.78), (-0.66, 0, 0.71)], 0.02, "brass"))
    for y in (-0.09, 0.09):
        p.append(cyl(0.025, 0.035, (-0.83, y, 0.74), "brass"))
    p.append(sheet(1.2, 0.42, (0, 0, 0.30), "black", 2, 2, lambda u, v: (0, 0, 0)))
    join(p, "Tub")


def sink():
    p = [lathe([(0.0, 0.72), (0.11, 0.73), (0.24, 0.82), (0.27, 0.87), (0.24, 0.875), (0.20, 0.84), (0.10, 0.79), (0.0, 0.785)], (0, 0, 0), "porcelain", 24),
         box((0.5, 0.14, 0.05), (0, 0.22, 0.86), "porcelain", 0.015),
         lathe([(0.10, 0), (0.09, 0.04), (0.055, 0.12), (0.05, 0.6), (0.11, 0.74)], (0, 0.04, 0), "porcelain", 16),
         tube([(0, 0.24, 0.88), (0, 0.24, 0.99), (0, 0.11, 0.99), (0, 0.11, 0.95)], 0.016, "brass"),
         box((0.52, 0.03, 0.66), (0, 0.29, 1.48), "wood_dark", 0.01),
         box((0.44, 0.008, 0.58), (0, 0.27, 1.48), "mirror", 0.002)]
    for x in (-0.11, 0.11):
        p.append(cyl(0.022, 0.035, (x, 0.23, 0.90), "brass"))
    for a, b in (((-0.18, 1.70), (0.02, 1.49)), ((0.02, 1.49), (0.19, 1.57)), ((0.02, 1.49), (-0.05, 1.24))):
        p.append(tube([(a[0], 0.264, a[1]), (b[0], 0.264, b[1])], 0.0022, "porcelain"))
    join(p, "Sink")


def toilet():
    p = [lathe([(0.11, 0), (0.12, 0.05), (0.09, 0.16), (0.13, 0.30), (0.20, 0.40), (0.215, 0.42), (0.17, 0.425), (0.12, 0.34), (0.0, 0.30)], (0, -0.06, 0), "porcelain", 24),
         lathe([(0.17, 0.425), (0.225, 0.43), (0.22, 0.455), (0.17, 0.455), (0.17, 0.43)], (0, -0.06, 0), "wood_dark", 24),
         box((0.46, 0.18, 0.36), (0, 0.22, 0.62), "porcelain", 0.035, segs=2),
         box((0.49, 0.21, 0.035), (0, 0.22, 0.815), "porcelain", 0.012),
         box((0.12, 0.2, 0.3), (0, 0.13, 0.28), "porcelain", 0.04, segs=2),
         tube([(-0.2, 0.12, 0.72), (-0.26, 0.10, 0.72)], 0.008, "brass")]
    join(p, "Toilet")


def sofa():
    p = [box((1.9, 0.82, 0.24), (0, 0, 0.24), "cloth_dark", 0.05, segs=2),
         box((1.9, 0.22, 0.62), (0, 0.32, 0.66), "cloth_dark", 0.09, rot=(-0.12, 0, 0), segs=3)]
    for x in (-0.87, 0.87):
        p.append(box((0.22, 0.86, 0.36), (x, 0, 0.50), "cloth_dark", 0.09, segs=3))
    for i, x in enumerate((-0.50, 0.0, 0.50)):
        p.append(box((0.49, 0.60, 0.15), (x, -0.09, 0.43 - (0.02 if i == 1 else 0)), "curtain", 0.065, rot=(0, 0.03 * (i - 1), 0), segs=3))
    p.append(box((0.34, 0.12, 0.30), (-0.55, 0.12, 0.66), "linen", 0.055, rot=(-0.3, 0.2, 0.2), segs=3))
    for x in (-0.86, 0.86):
        for y in (-0.33, 0.33):
            p.append(cyl(0.035, 0.12, (x, y, 0.06), "wood_dark", r2=0.05))
    join(p, "Sofa")


def bookshelf():
    p = [box((1.0, 0.02, 1.9), (0, 0.155, 0.96), "wood_dark")]
    for x in (-0.5, 0.5):
        p.append(box((0.04, 0.33, 1.94), (x, 0, 0.97), "wood_dark", 0.01))
    for z in (0.06, 0.52, 0.98, 1.44, 1.90):
        p.append(box((0.98, 0.32, 0.03), (0, 0, z), "wood_dark"))
    p.append(box((1.1, 0.37, 0.05), (0, 0, 1.955), "wood_dark", 0.015))
    for z in (0.075, 0.535, 0.995, 1.455):
        x = -0.45
        while x < 0.4:
            w = R.uniform(0.025, 0.06)
            h = R.uniform(0.22, 0.36)
            if R.random() < 0.14:
                x += R.uniform(0.06, 0.16)
                continue
            tilt = R.uniform(-0.04, 0.04) if R.random() < 0.85 else R.choice((-0.22, 0.22))
            p.append(box((w, R.uniform(0.18, 0.24), h), (x + w / 2, -0.01, z + h / 2), "book_" + R.choice("abcd"), 0.004, rot=(0, tilt, 0)))
            x += w + 0.004
    join(p, "Shelf")


def cardboard_box():
    p = [box((0.5, 0.42, 0.36), (0, 0, 0.18), "cardboard", 0.012),
         box((0.5, 0.008, 0.19), (0, -0.25, 0.40), "cardboard", 0.002, rot=(1.0, 0, 0)),
         box((0.5, 0.19, 0.008), (0, 0.13, 0.364), "cardboard", 0.002),
         box((0.07, 0.425, 0.004), (0.04, 0, 0.368), "paper", 0.001)]
    join(p, "Box")


def tv():
    p = [box((0.6, 0.42, 0.46), (0, 0.02, 0.25), "wood_dark", 0.035, segs=2),
         box((0.44, 0.02, 0.35), (-0.05, -0.195, 0.26), "metal_black", 0.008),
         box((0.39, 0.012, 0.30), (-0.05, -0.21, 0.26), "screen", 0.05, segs=3)]
    for z in (0.34, 0.24):
        p.append(cyl(0.028, 0.03, (0.235, -0.205, z), "porcelain", rot=(math.pi / 2, 0, 0)))
    for i in range(5):
        p.append(box((0.07, 0.008, 0.006), (0.235, -0.19, 0.09 + i * 0.018), "black", 0.001))
    p += [tube([(0, 0.05, 0.48), (-0.18, 0.08, 0.82)], 0.005, "metal_rust"), tube([(0, 0.05, 0.48), (0.22, 0.02, 0.76)], 0.005, "metal_rust")]
    for x in (-0.24, 0.24):
        p.append(box((0.05, 0.3, 0.025), (x, 0.02, 0.012), "metal_black"))
    join(p, "TV")


def clock():
    """Wall clock stopped at 4:04. Origin at its centre."""
    p = [cyl(0.19, 0.06, (0, 0, 0), "wood_dark", 32, rot=(math.pi / 2, 0, 0)),
         cyl(0.155, 0.01, (0, -0.033, 0), "porcelain", 32, rot=(math.pi / 2, 0, 0))]
    for i in range(12):
        t = i * math.tau / 12
        p.append(box((0.008, 0.004, 0.026), (0.128 * math.sin(t), -0.04, 0.128 * math.cos(t)), "black", 0.001, rot=(0, t, 0)))
    for length, width, t in ((0.085, 0.012, math.tau * 4.07 / 12), (0.125, 0.007, math.tau * 4 / 60)):
        p.append(box((width, 0.004, length), (length / 2 * math.sin(t), -0.045, length / 2 * math.cos(t)), "black", 0.001, rot=(0, t, 0)))
    join(p, "Clock")


def phone():
    p = [box((0.22, 0.2, 0.075), (0, 0, 0.038), "metal_black", 0.03, segs=3),
         cyl(0.062, 0.014, (0, -0.025, 0.088), "brass", 20, rot=(0.35, 0, 0))]
    for i in range(9):
        t = i * math.tau / 11 - 0.6
        p.append(cyl(0.010, 0.006, (0.042 * math.cos(t), -0.025 + 0.040 * math.sin(t), 0.097 + 0.015 * math.sin(t)), "black", 8, rot=(0.35, 0, 0)))
    p += [tube([(-0.11, 0.05, 0.12), (-0.08, 0.05, 0.15), (0.08, 0.05, 0.15), (0.11, 0.05, 0.12)], 0.018, "metal_black"),
          ball(0.036, (-0.11, 0.05, 0.11), "metal_black", (1, 1, 0.65)), ball(0.036, (0.11, 0.05, 0.11), "metal_black", (1, 1, 0.65))]
    for x in (-0.05, 0.05):
        p.append(box((0.02, 0.04, 0.035), (x, 0.05, 0.085), "brass", 0.006))
    p.append(tube([(-0.11, 0.05, 0.09), (-0.17, 0.03, 0.01), (-0.14, -0.07, 0.006), (-0.19, -0.11, 0.006)], 0.005, "black"))
    join(p, "Phone")


def picture():
    """A framed portrait; origin at the back, centre."""
    p = []
    for x in (-0.2, 0.2):
        p.append(box((0.05, 0.04, 0.55), (x, -0.02, 0), "wood_dark", 0.014))
    for z in (-0.25, 0.25):
        p.append(box((0.35, 0.04, 0.05), (0, -0.02, z), "wood_dark", 0.014))
    join(p, "Frame")
    canvas = sheet(0.36, 0.46, (0, 0, 0), "portrait", 1, 1, lambda u, v: (0, 0, 0))
    canvas.data.transform(Matrix.Translation((0, -0.012, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    for li, loop in enumerate(canvas.data.loops):
        k = loop.vertex_index
        canvas.data.uv_layers[0].data[li].uv = (k % 2, k // 2)
    join([canvas], "Canvas")


def window():
    """A boarded window with moonlight behind; origin at the wall, bottom centre of the glass."""
    p = [box((1.1, 0.02, 1.2), (0, 0.0, 0.6), "black", 0)]
    join(p, "Recess")
    join([box((1.04, 0.008, 1.14), (0, -0.014, 0.6), "glass_night", 0)], "Glass")
    f = []
    for x in (-0.55, 0, 0.55):
        f.append(box((0.07 if x else 0.04, 0.07, 1.27), (x, -0.035, 0.6), "wood_old", 0.012))
    for z in (0, 0.62, 1.2):
        f.append(box((1.17, 0.07, 0.07 if z != 0.62 else 0.04), (0, -0.035, z), "wood_old", 0.012))
    f.append(box((1.32, 0.16, 0.05), (0, -0.075, -0.04), "wood_old", 0.012))
    for z, t in ((0.30, 0.09), (0.83, -0.14), (1.02, 0.05)):
        f.append(box((1.36, 0.028, 0.14), (0, -0.09, z), "wood_old", 0.006, rot=(0, t, 0)))
        for x in (-0.6, 0.6):
            f.append(cyl(0.012, 0.012, (x, -0.11, z - x * math.tan(t)), "metal_black", 8, rot=(math.pi / 2, 0, 0)))
    join(f, "Frame")


def curtain():
    def wave(u, v):
        ragged = 0.11 * max(0, math.sin(u * 17) * math.sin(u * 5.3)) if v < 0.05 else 0
        return (0, 0, 0.055 * math.sin(u * 34) * (1.1 - v * 0.6) + ragged)
    ob = sheet(0.55, 1.75, (0, 0, 0), "curtain", 30, 10, wave)
    ob.data.transform(Matrix.Translation((0, 0, 0.87)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    join([ob, tube([(-0.34, 0, 1.77), (0.34, 0, 1.77)], 0.014, "brass")], "Curtain")


def debris():
    p = []
    for i in range(40):
        s = R.uniform(0.04, 0.2)
        x, y = R.gauss(0, 0.35), R.gauss(0, 0.28)
        m = R.choice(("concrete", "concrete", "wood_old"))
        size = (s * 2.6, s * 0.3, s * 0.12) if m == "wood_old" else (s, s * R.uniform(0.6, 1.1), s * R.uniform(0.25, 0.6))
        p.append(box(size, (x, y, size[2] / 2 + max(0, 0.18 - math.hypot(x, y) * 0.3) * R.random()), m, s * 0.12, rot=(R.uniform(-0.4, 0.4), R.uniform(-0.4, 0.4), R.uniform(0, 6.3))))
    join(p, "Debris")


def stairs():
    """A collapsed flight going up toward +Y."""
    p = []
    for i in range(7):
        w = 1.4 - (0.5 if i > 4 else 0)
        p.append(box((w, 0.30, 0.06), (0, i * 0.28, 0.17 + i * 0.19), "concrete", 0.012))
        p.append(box((w, 0.05, 0.19), (0, i * 0.28 - 0.12, 0.09 + i * 0.19), "concrete", 0.006))
    for x in (-0.66, -0.3, 0.3):
        p.append(box((0.09, 2.2, 0.16), (x, 0.82, 0.55), "concrete", 0.02, rot=(0.6, 0, 0)))
    for i in range(0, 7, 1):
        p.append(tube([(-0.68, i * 0.28, 0.2 + i * 0.19), (-0.68, i * 0.28, 1.05 + i * 0.19)], 0.012, "metal_black"))
    p.append(tube([(-0.68, -0.1, 0.98), (-0.68, 1.68, 2.19)], 0.03, "wood_dark"))
    for k in range(6):
        x = -0.4 + k * 0.17
        p.append(tube([(x, 1.85, 1.3), (x + R.uniform(-0.1, 0.1), 2.15, 1.3 + R.uniform(-0.35, 0.25))], 0.008, "metal_rust"))
    join(p, "Stairs")


def teddy():
    p = [ball(0.085, (0, 0, 0.09), "fur", (1, 0.85, 1.1)), ball(0.065, (0.012, -0.01, 0.23), "fur"),
         ball(0.028, (0.015, -0.07, 0.215), "linen", (1, 0.8, 0.8))]
    for x in (-0.05, 0.06):
        p.append(ball(0.026, (x, 0, 0.29), "fur", (1, 0.6, 1)))
        p.append(tube([(x * 1.2, -0.02, 0.05), (x * 2.2, -0.13, 0.03)], 0.03, "fur"))
    p.append(tube([(-0.07, -0.01, 0.14), (-0.13, -0.06, 0.07)], 0.026, "fur"))
    p.append(ball(0.011, (-0.01, -0.068, 0.248), "black"))
    p.append(tube([(0.028, -0.064, 0.238), (0.048, -0.064, 0.256)], 0.003, "black"))
    join(p, "Teddy")


def bottles():
    p = []
    for x, y, lay in ((0, 0, False), (0.14, 0.05, False), (-0.05, -0.16, True), (0.2, -0.12, True)):
        prof = [(0, 0), (0.037, 0.003), (0.04, 0.02), (0.04, 0.16), (0.015, 0.21), (0.014, 0.27), (0.018, 0.272)]
        ob = lathe(prof, (0, 0, 0), R.choice(("book_b", "metal_green", "brass")), 14)
        m = Matrix.Translation((x, y, 0.04 if lay else 0)) @ (Matrix.Rotation(math.pi / 2, 4, "Y") @ Matrix.Rotation(R.uniform(0, 3), 4, "X") if lay else Matrix.Identity(4))
        ob.data.transform(m)
        p.append(ob)
    join(p, "Bottles")


def switch_plate():
    join([box((0.09, 0.015, 0.13), (0, -0.008, 0), "porcelain", 0.006), box((0.022, 0.025, 0.045), (0, -0.022, 0.008), "metal_black", 0.005, rot=(0.4, 0, 0))], "Switch")


def rug():
    def fray(u, v):
        return (0, 0, 0.006 * math.sin(u * 9) * math.sin(v * 7) * (1 if min(u, v, 1 - u, 1 - v) < 0.15 else 0.3))
    ob = sheet(1.9, 1.3, (0, 0, 0.01), "curtain", 16, 12, fray)
    ob.data.materials[0] = bpy.data.materials.get("rug") or bpy.data.materials.new("rug")
    for li, loop in enumerate(ob.data.loops):
        k = loop.vertex_index
        ob.data.uv_layers[0].data[li].uv = ((k % 17) / 16, (k // 17) / 12)
    join([ob], "Rug")


ALL = [bed, wardrobe, table, chair, nightstand, safe, door, fusebox, fuse, key, recorder, note, pendant, corridor_light,
       radiator, pipes, bathtub, sink, toilet, sofa, bookshelf, cardboard_box, tv, clock, phone, picture, window,
       curtain, debris, stairs, teddy, bottles, switch_plate, rug]
# hung on walls or ceilings, or lying flat: no floor plane in the shadow bake
NO_FLOOR = {"pendant", "corridor_light", "clock", "picture", "window", "curtain", "switch_plate", "fusebox"}

if __name__ == "__main__":
    want = sys.argv[1:]
    for f in ALL:
        if want and f.__name__ not in want:
            continue
        reset()
        random.seed(hash(f.__name__) % 1000)
        f()
        export(f.__name__, ao=f.__name__ not in ("note", "rug"), floor=f.__name__ not in NO_FLOOR,
               longest=0.4 if f.__name__ in ("bed", "sofa", "debris", "bookshelf") else 0.25)
