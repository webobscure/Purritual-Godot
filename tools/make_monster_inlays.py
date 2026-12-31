"""Bake the boss armour masks from original vector marks (Python + Pillow).

R is recessed metal relief, G selects the metal inlay, B carries the light.
The three strips wrap the body plates, tapered horns and narrow trim.
Each quarter turn centres a motif on a cardinal axis of the swept mesh.
"""
from pathlib import Path
from math import sin, cos, pi
from random import Random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[1] / "assets/models/great_one/inlays"
SIZE = 1024
BASE = (148, 0, 0)
CUT = (26, 0, 0)
GILT = (190, 245, 0)
RIM = (228, 145, 0)
FIRE = (222, 40, 255)


def stroke(draw, path, width, colour):
    draw.line(path, fill=CUT, width=width + 9, joint="curve")
    draw.line(path, fill=colour, width=width, joint="curve")


def kite(draw, x, y, a, b, fill):
    path = [(x, y-b), (x+a, y), (x, y+b), (x-a, y)]
    draw.polygon(path, fill=fill)
    draw.line(path + [path[0]], fill=GILT, width=6, joint="curve")


def arc(cx, cy, rx, ry, start=0, end=2*pi):
    return [(cx+rx*cos(t), cy+ry*sin(t)) for t in
            [start+(end-start)*i/64 for i in range(65)]]


def inferno(d, x):
    # Broken basalt with a hot, branching seam below the brass frame.
    for s in (-1, 1):
        stroke(d, [(x+s*104, 85), (x+s*84, 191), (x+s*111, 254),
                   (x+s*50, 392), (x, 451)], 13, GILT)
        d.polygon([(x+s*6, 369), (x+s*66, 264), (x+s*56, 149),
                   (x+s*32, 235), (x, 258)], (70, 0, 0))
        stroke(d, [(x+s*9, 304), (x+s*43, 251), (x+s*32, 204),
                   (x+s*63, 117)], 7, (205, 0, 185))
        stroke(d, [(x+s*78, 312), (x+s*97, 287), (x+s*128, 292)], 5, RIM)
    kite(d, x, 246, 32, 107, CUT)
    kite(d, x, 242, 17, 63, FIRE)


def oracle(d, x):
    # The lid, iris and suspended jewel repeat the third eye.
    for r in (91, 109):
        stroke(d, arc(x, 210, r, r*1.23), 6, GILT)
    for s in (-1, 1):
        stroke(d, arc(x, 210, 83, s*47, 0, pi), 10, GILT)
        stroke(d, [(x+92*s, 305), (x, 420), (x-92*s, 305)], 6, RIM)
    for i in range(8):
        t = i*pi/4
        kite(d, x+100*cos(t), 210+123*sin(t), 7, 11, FIRE)
    kite(d, x, 210, 21, 43, FIRE)
    kite(d, x, 359, 16, 29, GILT)


def briar(d, x):
    # Leaf blades alternate along a forked vein.
    for s in (-1, 1):
        for j in range(3):
            y = 131 + 93*j + 19*s
            leaf = [(x, y+80), (x+51*s, y+63), (x+91*s, y+34),
                    (x+116*s, y-43), (x+65*s, y-3), (x+35*s, y+2)]
            d.polygon(leaf, fill=(68, 0, 0))
            stroke(d, leaf[:4], 9, GILT)
            d.line([(x+20*s, y+53), (x+63*s, y+27), (x+94*s, y-8)],
                   fill=(211, 60, 153), width=7)
    stroke(d, [(x, 428), (x, 204)], 9, GILT)
    kite(d, x, 139, 25, 68, FIRE)


def tiger(d, x):
    # Tapered, broken stripes, with a pair of opposed saber tips.
    for s in (-1, 1):
        for j in range(4):
            y = 95+83*j+16*s
            p = [(x+s*128, y), (x+s*78, y+23), (x+s*66, y+45),
                 (x+s*(12 if j % 2 else 32), y+96), (x+s*108, y+51),
                 (x+s*128, y+58)]
            d.polygon(p, fill=CUT)
            d.line(p[0:4], width=6, fill=RIM)
        stroke(d, [(x+s*36, 118), (x+s*12, 187), (x+s*7, 289)], 10, FIRE)
    kite(d, x, 371, 15, 40, CUT)


def moon(d, x):
    for s in (-1, 1):
        stroke(d, [(x, 430), (x+s*87, 292), (x+s*112, 142)], 7, GILT)
        stroke(d, [(x, 398), (x+s*67, 282), (x+s*88, 194)], 6, RIM)
    d.polygon(arc(x, 196, 74, 109), fill=GILT)
    d.polygon(arc(x, 155, 70, 99), fill=(52, 0, 0))
    kite(d, x, 163, 24, 76, FIRE)
    for s in (-1, 1):
        kite(d, x+44*s, 163, 8, 15, GILT)
    kite(d, x, 343, 10, 22, FIRE)


def bake(name, emblem):
    sheet = Image.new("RGB", (SIZE, SIZE), BASE)
    d = ImageDraw.Draw(sheet)
    for x in range(0, SIZE+1, 256):
        emblem(d, x)
        # Horn points. The wide mark is at the root and splits into thin lines.
        for s in (-1, 1):
            p = [(x+s*106, 532), (x+s*93, 623), (x+s*50, 680), (x, 737)]
            d.polygon(p + [(x+s*23, 589)], fill=(77, 0, 0))
            stroke(d, p, 9, GILT)
            d.polygon([(x+s*1, 689), (x+s*16, 606), (x, 559)], fill=(161, 21, 146))
        # Longitudinal fluting runs along the edges of the smaller plates.
        stroke(d, [(x-103, 797), (x-75, 920), (x, 995), (x+75, 920),
                   (x+103, 797)], 12, RIM)
        kite(d, x, 895, 34, 79, CUT)
        kite(d, x, 895, 14, 53, (208, 18, 123))
    for y, w in [(34, 24), (60, 6), (452, 6), (478, 24), (539, 16),
                 (748, 12), (795, 17), (1002, 10)]:
        stroke(d, [(0, y), (SIZE, y)], w, GILT)
    for x in range(0, SIZE+1, 64):
        for y in (34, 478):
            d.ellipse((x-6, y-6, x+6, y+6), fill=CUT)
    # A lip and a shadow at engraved boundaries stay legible in lower mip levels.
    r, g, b = sheet.split()
    soft = r.filter(ImageFilter.GaussianBlur(6))
    relief = ImageChops.add(r, ImageChops.subtract(r, soft, offset=128), offset=-128)
    halo = b.filter(ImageFilter.GaussianBlur(13))
    Image.merge("RGB", (relief, g, ImageChops.add(b, halo, 1.15))).save(OUT / (name+".png"))


def grain():
    # Tileable layered tarnish, narrow scratches, and a chipped-edge mask.
    rng = Random(37)
    def noise(n):
        seed = Image.frombytes("L", (n, n), rng.randbytes(n*n))
        pad = Image.new("L", (n+4, n+4))
        for x in (-n, 0, n):
            for y in (-n, 0, n):
                pad.paste(seed, (x+2, y+2))
        return pad.resize((512, 512), Image.Resampling.BICUBIC, box=(2, 2, n+2, n+2))

    tarnish = noise(6)
    for n, weight in [(15, .41), (32, .33), (64, .25), (128, .18), (512, .15)]:
        tarnish = Image.blend(tarnish, noise(n), weight)
    scars = Image.new("L", (512, 512))
    d = ImageDraw.Draw(scars)
    for i in range(185):
        x, y = rng.randrange(512), rng.randrange(512)
        length = rng.randrange(8, 74)
        a = rng.choice([.42, 1.65, 2.45]) + rng.uniform(-.22, .22)
        p = [(x, y), (x+cos(a)*length, y+sin(a)*length),
             (x+cos(a)*length*.3-2*sin(a), y+sin(a)*length*.3+2*cos(a))]
        shade = rng.randrange(50, 246)
        for u in (-512, 0, 512):
            for v in (-512, 0, 512):
                d.polygon([(xx+u, yy+v) for xx, yy in p], fill=shade)
    Image.merge("RGB", (tarnish, scars, Image.blend(noise(24), noise(140), .44))).save(OUT / "wear.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    grain()
    for boss, mark in [("great_one", inferno), ("veiled_oracle", oracle),
                       ("briar_regent", briar), ("bengal_huntress", tiger),
                       ("lunar_guardian", moon)]:
        bake(boss, mark)
