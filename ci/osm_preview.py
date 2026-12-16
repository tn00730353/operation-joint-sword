#!/usr/bin/env python3
"""Render the generated tiles to PNGs so the data can be checked by eye."""
import json, os, struct, sys, math
from PIL import Image, ImageDraw

D = sys.argv[1]
OUT = sys.argv[2]
os.makedirs(OUT, exist_ok=True)
meta = json.load(open(os.path.join(D, "meta.json")))
T = meta["tile"]; Q = meta["q"]; M = meta["mask"]

def read_tile(tx, tz):
    b = open(os.path.join(D, "t_%d_%d.bin" % (tx, tz)), "rb").read()
    o = 4
    nr, nl, nb, ns = struct.unpack_from("<IIII", b, o); o += 16
    mask = b[o:o + M * M // 8]; o += M * M // 8
    cx, cz = (tx + 0.5) * T, (tz + 0.5) * T
    def pts():
        nonlocal o
        n, = struct.unpack_from("<H", b, o); o += 2
        r = []
        for _ in range(n):
            x, z = struct.unpack_from("<hh", b, o); o += 4
            r.append((cx + x / Q, cz + z / Q))
        return r
    def s8():
        nonlocal o
        n = b[o]; o += 1
        s = b[o:o + n].decode("utf-8", "replace"); o += n
        return s
    roads, rails, blds, sts = [], [], [], []
    for _ in range(nr):
        c, lanes, br = struct.unpack_from("<BBB", b, o); o += 3
        nm = s8(); roads.append((c, lanes, nm, pts()))
    for _ in range(nl):
        k, br, tu = struct.unpack_from("<BBB", b, o); o += 3
        nm = s8(); rails.append((k, nm, pts()))
    for _ in range(nb):
        hh, est, ox, oz, hx, hz, yaw = struct.unpack_from("<HBhhHHh", b, o); o += 13
        blds.append((hh / 10.0, pts()))
    for _ in range(ns):
        k, x, z = struct.unpack_from("<Bhh", b, o); o += 5
        sts.append((k, s8(), cx + x / Q, cz + z / Q))
    return mask, roads, rails, blds, sts

RAILC = [(40, 90, 200), (230, 120, 20), (220, 20, 50), (40, 170, 90)]
ROADC = [(250, 190, 60), (250, 210, 90), (240, 230, 150), (230, 230, 210), (210, 210, 210), (190, 190, 190), (170, 170, 170), (140, 140, 140)]

def render(cx, cz, half, px, fn):
    s = px / (2 * half)
    im = Image.new("RGB", (px, px), (30, 60, 90))
    d = ImageDraw.Draw(im)
    def P(x, z):
        return ((x - cx + half) * s, (z - cz + half) * s)
    t0 = (math.floor((cx - half) / T), math.floor((cz - half) / T))
    t1 = (math.floor((cx + half) / T), math.floor((cz + half) / T))
    have = set(tuple(t) for t in meta["tiles"])
    data = {}
    for tx in range(t0[0], t1[0] + 1):
        for tz in range(t0[1], t1[1] + 1):
            if (tx, tz) in have:
                data[(tx, tz)] = read_tile(tx, tz)
    for (tx, tz), (mask, *_r) in data.items():
        cell = T / M
        for j in range(M):
            for i in range(M):
                bit = mask[(j * M + i) // 8] >> (7 - (j * M + i) % 8) & 1
                if bit:
                    x = tx * T + i * cell; z = tz * T + j * cell
                    d.rectangle([P(x, z), P(x + cell, z + cell)], fill=(46, 48, 46))
    for (_k, (mask, roads, rails, blds, sts)) in data.items():
        for hh, pts in blds:
            if len(pts) >= 3:
                v = int(min(255, 90 + hh * 2))
                d.polygon([P(*p) for p in pts], fill=(v, v - 10, v - 25))
    for (_k, (mask, roads, rails, blds, sts)) in data.items():
        for c, lanes, nm, pts in sorted(roads, key=lambda r: -r[0]):
            d.line([P(*p) for p in pts], fill=ROADC[c], width=max(1, int(lanes * 3.2 * s)))
        for k, nm, pts in rails:
            d.line([P(*p) for p in pts], fill=RAILC[k], width=max(2, int(4 * s)))
        for k, nm, x, z in sts:
            px_, pz_ = P(x, z)
            d.ellipse([px_ - 5, pz_ - 5, px_ + 5, pz_ + 5], fill=RAILC[k], outline=(255, 255, 255))
    d.ellipse([px / 2 - 6, px / 2 - 6, px / 2 + 6, px / 2 + 6], outline=(255, 0, 255), width=3)
    im.save(fn)

render(0, 0, 1500, 1500, os.path.join(OUT, "kaohsiung_3km.png"))
render(0, 0, 8000, 1600, os.path.join(OUT, "kaohsiung_16km.png"))

# Overview of Taiwan from overview.bin and the services
b = open(os.path.join(D, "overview.bin"), "rb").read()
n, = struct.unpack_from("<I", b, 4); o = 8
items = []
for _ in range(n):
    kind, c, m = struct.unpack_from("<BBI", b, o); o += 6
    xy = struct.unpack_from("<%df" % (2 * m), b, o); o += 8 * m
    items.append((kind, c, list(zip(xy[0::2], xy[1::2]))))
bx = meta["bounds"]
x0, z0, x1, z1 = bx[0] * T, bx[1] * T, (bx[2] + 1) * T, (bx[3] + 1) * T
W = 1400
s = W / (x1 - x0)
H = int((z1 - z0) * s)
im = Image.new("RGB", (W, H), (20, 40, 60))
d = ImageDraw.Draw(im)
P = lambda x, z: ((x - x0) * s, (z - z0) * s)
for kind, c, xy in items:
    if kind == 2:
        d.line([P(*p) for p in xy], fill=(200, 220, 240), width=1)
for kind, c, xy in items:
    if kind == 0:
        d.line([P(*p) for p in xy], fill=ROADC[c], width=1)
sv = json.load(open(os.path.join(D, "services.json")))["services"]
for v in sv:
    d.line([P(p[0], p[1]) for p in v["line"]], fill=RAILC[v["kind"]], width=3)
im.save(os.path.join(OUT, "taiwan_overview.png"))
print("preview done")
