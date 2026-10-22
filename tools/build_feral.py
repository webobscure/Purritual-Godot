"""
THE FERAL — Stage D13-A3 creature art quality pass, refined in D13-A4. NOT a production
model.

Run headless:
    blender --background --python tools/build_feral.py

One creature, the Feral from D13-A2 (tools/build_shadow_concepts.py), rebuilt for anatomy:
an emaciated, diseased quadruped predator (hyena / starved wolf), Blender +Z up, facing -Y.

Why not the Skin modifier any more: it grows one round tube per edge of a point skeleton,
so every limb comes out cylindrical and every joint a ball, whatever the radii (the D13-A2
review: "tube-like limbs"). Here the body is assembled like a sculptor's armature instead:

  bones      skull (cranium, sagittal crest, muzzle, nasal ridge, brow ridges, zygomatic
             arches), mandibles, cervical and dorsal spinous processes, ribs and sternum,
             scapulae with their spines, pelvis (ilium wings, ischial tuberosities), and
             limb bones with flattened condyles, an olecranon, a patella, a calcaneus
  muscles    flat spindles laid over them: neck, scapular, triceps, biceps, forearm flexors
             and extensors, gluteals, quadriceps, hamstrings, gastrocnemius, masseters,
             sternocleidomastoid cords
  tendons    thin strands: Achilles, the flexors behind the metatarsus and wrist
  skin       a lean torso and neck envelope that the ribs, spine, hips and shoulder blades
             press through, skin folds at the neck and flank

Each part is a path (Catmull-Rom) with its own elliptical, sometimes lobed, section that
changes along it — not a cylinder. The parts are not meshes: each is a signed distance
field, and they are combined with SMOOTH unions (each part its own blend radius: wide for
the skin envelope, narrower for muscle over bone, tight for ribs and processes), so
muscle flows into bone and bone presses up under skin the way tissue does — a plain
voxel remesh of separate meshes only welds them, and the first try of this pass showed
every muscle as a separate sausage. Eye sockets and the mouth cavity are smooth
subtractions. The field is sampled on a 2.5 mm grid in numpy, written as an OpenVDB level
set and turned into a mesh by Blender's Volume to Mesh; then relaxed lightly and given a
fine skin-noise displacement. Teeth, claws and the small recessed eyes stay separate
meshes (their own materials).

The surface carries a colour attribute: dusty grey-brown above, darker beneath, uneven
mottling, a cavity term (darker in folds, paler on bone ridges), the mouth's dark interior
and a few pale scars (also pressed in). The game material uses it as albedo.

D13-A4 kept the body, the hind legs and the proportions, and reworked three things:
  head       squared skull planes (a rounded-square muzzle, flat maxillary sides pressed in
             by a facial fossa), a crisp nasal bridge between two grooves, a flattened
             nose with cut nostrils, thin cheekbone arches standing off a temporal fossa,
             a hard brow over a deep socket, a mandible with an angular process,
             one cheek sheet from jaw to hinge, retracted lips over dark gums, more and
             more irregular teeth (tilted, curved, crowded, missing, broken)
  forelimbs  no smoothing envelope over the forearm any more: a pointed olecranon and
             epicondyles at the elbow, a bowed radius, flexor and extensor bellies high
             on the forearm running out into separate tendons, a knobbly carpus with the
             accessory carpal standing out behind, an angled pastern, a flat metacarpus
             with tendons on its back and knuckles at its end, arched toes, a dewclaw
  readability pale, anatomical bone accents (skin worn thin over bone): the spinous
             processes over the withers, the scapular spines, the ilium wings, and the
             skull's crest, brow, nasal bridge and cheekbones — raised a little and
             painted bone-cream in the colour attribute, no emission

The A3 version of this script is kept with the D13-A3 evidence (outside the repository);
its exports stay beside these for comparison.

Exports:
  assets/models/enemy_concepts/export/feral_a4.glb      the quality model
  assets/models/enemy_concepts/export/feral_a4_lod.glb  a decimated cut, for the
                                                        optimisation estimate only
"""

import math
import os
import random
import sys

import bpy
import numpy as np
import openvdb
import bmesh
from mathutils import Vector, noise
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import meshkit as mk

COLLECTION = "GEN_FeralA4"
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASE = os.path.join(HERE, "assets/models/enemy_concepts")
SOURCE_PATH = os.path.join(BASE, "source/feral_a4.blend")
EXPORT_PATH = os.path.join(BASE, "export/feral_a4.glb")
LOD_PATH = os.path.join(BASE, "export/feral_a4_lod.glb")
VOXEL = 0.0025
QUALITY_TRIS = 140000
LOD_TRIS = 12000

FWD = Vector((0, -1, 0))
UP = Vector((0, 0, 1))


def V(x, y, z):
    return Vector((x, y, z))


def lerp(a, b, t):
    return a + (b - a) * t


# --------------------------------------------------------------------------------------
# Geometry
# --------------------------------------------------------------------------------------

def catmull(ctrl, per=6):
    """A smooth path through the control points, `per` samples per span; with the
    parameter of each sample along the control polygon (for radius interpolation)."""
    if len(ctrl) == 2:
        return [ctrl[0].lerp(ctrl[1], k / per) for k in range(per + 1)], [k / per for k in range(per + 1)]
    pts, ts = [], []
    p = [ctrl[0] * 2 - ctrl[1]] + list(ctrl) + [ctrl[-1] * 2 - ctrl[-2]]
    n = len(ctrl) - 1
    for i in range(n):
        p0, p1, p2, p3 = p[i], p[i + 1], p[i + 2], p[i + 3]
        for k in range(per if i < n - 1 else per + 1):
            t = k / per
            t2, t3 = t * t, t * t * t
            q = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
            pts.append(q)
            ts.append((i + t) / n)
    return pts, ts


def interp(vals, t):
    n = len(vals) - 1
    x = t * n
    i = min(int(x), n - 1)
    return lerp(vals[i], vals[i + 1], x - i)


# Blend radius by part kind: how far a part melts into what it joins.
BLEND = {"torso": 0.022, "neck": 0.02, "tail": 0.01, "fold": 0.006, "process": 0.006, "rib": 0.006,
         "sternum": 0.01, "cervical": 0.006, "toe": 0.004, "toe pad": 0.004, "pad": 0.006, "claw": 0.0,
         "nose": 0.006, "nasal": 0.006, "brow": 0.007, "zygomatic": 0.007, "sagittal crest": 0.006,
         "ear": 0.004, "lip": 0.008, "mandible": 0.006, "cut": 0.006, "mouth": 0.004,
         "limb": 0.016, "limb lower": 0.01, "zygomatic": 0.01, "masseter": 0.012}
MUSCLE_K = 0.018
BONE_K = 0.008


class Builder:
    def __init__(self, coll):
        self.coll = coll
        self.prims = []          # the fused body, as distance-field primitives
        self.extras = {}         # role -> [objects], kept separate meshes

    def _k(self, name):
        if name in BLEND:
            return BLEND[name]
        bones = ("scapula", "scapular spine", "humerus", "olecranon", "radius", "pisiform", "metacarpus", "femur",
                 "patella", "tibia", "calcaneus", "metatarsus", "ilium", "ischium", "cranium", "occipital", "muzzle")
        return BONE_K if name in bones else MUSCLE_K

    def _obj(self, bm, name, role=None):
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(name, me)
        self.coll.objects.link(o)
        if role is None:
            self.parts.append(o)
        else:
            self.extras.setdefault(role, []).append(o)
        return o

    def loft(self, ctrl, rx, ry, up=UP, ring=14, per=6, shape=0.0, lobes=3, role=None, name="part", k=None, accent=0.0,
             phase=0.0, reach=0.0045):
        """A tube along the spline through `ctrl`, its section an ellipse rx x ry (rx across
        the frame's side, ry along `up` projected off the path), optionally lobed
        (`shape` > 0: a triangular-ish bone section). Capped at both ends."""
        ctrl = [Vector(c) for c in ctrl]
        pts, ts = catmull(ctrl, per)
        if role is None:
            segs = []
            for i in range(len(pts) - 1):
                a, b = pts[i], pts[i + 1]
                if (b - a).length < 1e-6:
                    continue
                t = (b - a).normalized()
                u = up if isinstance(up, Vector) else Vector(up)
                n = u - t * u.dot(t)
                if n.length < 1e-5:
                    n = t.orthogonal()
                n.normalize()
                segs.append((a, b, t, n, t.cross(n).normalized(), interp(rx, ts[i]), interp(ry, ts[i]),
                             interp(rx, ts[i + 1]), interp(ry, ts[i + 1])))
            self.prims.append({"kind": "segs", "segs": segs, "k": self._k(name) if k is None else k,
                               "cut": name in ("cut", "mouth"), "accent": accent, "shape": shape, "lobes": lobes,
                               "phase": phase, "reach": reach})
            return None
        bm = bmesh.new()
        rings = []
        for i, p in enumerate(pts):
            a = pts[max(i - 1, 0)]
            b = pts[min(i + 1, len(pts) - 1)]
            t = (b - a).normalized()
            u = up if isinstance(up, Vector) else Vector(up)
            n = u - t * u.dot(t)
            if n.length < 1e-5:
                n = t.orthogonal()
            n.normalize()
            side = t.cross(n).normalized()
            r1 = interp(rx, ts[i])
            r2 = interp(ry, ts[i])
            verts = []
            for k in range(ring):
                ang = math.tau * k / ring
                f = 1.0 + shape * math.cos(lobes * (ang - phase))
                verts.append(bm.verts.new(p + side * math.cos(ang) * r1 * f + n * math.sin(ang) * r2 * f))
            rings.append(verts)
        for ra, rb in zip(rings[:-1], rings[1:]):
            for k in range(ring):
                j = (k + 1) % ring
                bm.faces.new((ra[k], ra[j], rb[j], rb[k]))
        mk.cap(bm, list(reversed(rings[0])), pts[0])
        mk.cap(bm, rings[-1], pts[-1])
        return self._obj(bm, name, role)

    def blob(self, c, r, role=None, name="blob", k=None, accent=0.0, reach=0.0045):
        if role is None:
            self.prims.append({"kind": "ellipsoid", "c": Vector(c), "r": Vector(r), "k": self._k(name) if k is None else k,
                               "cut": name in ("cut", "mouth"), "accent": accent, "reach": reach})
            return None
        bm = bmesh.new()
        res = bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=9, radius=1.0)
        for v in res["verts"]:
            v.co = V(v.co.x * r[0], v.co.y * r[1], v.co.z * r[2]) + Vector(c)
        return self._obj(bm, name, role)

    def both(self, fn, *args, **kw):
        """Builds a bilateral part twice: x as given, then mirrored."""
        for s in (1, -1):
            fn(s, *args, **kw)


# --------------------------------------------------------------------------------------
# Anatomy
# --------------------------------------------------------------------------------------

# Torso envelope: y, centre z, half-width, half-height. A sloping back (withers high, hips
# low), a deep keel of a chest, a waist tucked up hard behind the ribs.
TORSO = [
    (0.50, 0.535, 0.028, 0.028), (0.43, 0.535, 0.066, 0.062), (0.37, 0.535, 0.08, 0.068),
    (0.29, 0.565, 0.055, 0.048), (0.19, 0.575, 0.058, 0.062), (0.09, 0.572, 0.076, 0.105),
    (-0.01, 0.576, 0.084, 0.135), (-0.11, 0.586, 0.086, 0.148), (-0.2, 0.572, 0.078, 0.13),
    (-0.27, 0.54, 0.055, 0.085),
]


def torso_at(y):
    rows = TORSO
    for a, b in zip(rows[:-1], rows[1:]):
        if b[0] <= y <= a[0]:
            t = (a[0] - y) / (a[0] - b[0])
            return tuple(lerp(a[i], b[i], t) for i in range(1, 4))
    return rows[-1][1:]


def body(b):
    b.loft([V(0, r[0], r[1]) for r in TORSO], [r[2] for r in TORSO], [r[3] for r in TORSO], ring=20, per=4, name="torso")
    # Spinous processes: a row of blades down the back, tall over the withers (the hump).
    for i in range(24):
        y = 0.46 - i * 0.03
        cz, rx, ry = torso_at(y)
        hump = math.exp(-((y + 0.1) / 0.12) ** 2)
        h = 0.012 + 0.022 * hump
        # D13-A4: over the withers the processes stand a little prouder and the skin over
        # them is worn to bone — the pale line the gameplay camera picks out.
        withers = math.exp(-((y + 0.06) / 0.17) ** 2)
        b.blob(V(0, y, cz + ry - 0.004 + h * 0.4 + 0.003 * withers), (0.0075, 0.011, h + 0.004 * withers), name="process",
               accent=0.35 + 0.65 * withers, reach=0.0045 + 0.007 * withers)
    # Ribs, eight pairs; they stand a couple of mm proud of the envelope.
    for i in range(8):
        y0 = -0.19 + i * 0.031
        cz, rx, ry = torso_at(y0)
        w = rx + 0.002
        short = i >= 8
        for s in (1, -1):
            pts = [V(s * 0.012, y0 + 0.02, cz + ry - 0.016), V(s * w * 0.8, y0 + 0.006, cz + ry * 0.6),
                   V(s * w, y0 - 0.004, cz + ry * 0.05), V(s * w * 0.86, y0 - 0.018, cz - ry * 0.55)]
            if not short:
                pts.append(V(s * 0.02, y0 - 0.04, cz - ry + 0.012))
            b.loft(pts, [0.005] * len(pts), [0.0095] * len(pts), up=V(0, 1, 0), ring=8, per=4, name="rib")
    b.loft([V(0, -0.29, 0.49), V(0, -0.17, 0.445), V(0, -0.02, 0.446), V(0, 0.06, 0.47)], [0.012, 0.016, 0.014, 0.008],
           [0.012, 0.014, 0.012, 0.008], ring=10, name="sternum")
    # Pelvis: ilium wings, ischial tuberosities, the sacrum ridge under the processes.
    for s in (1, -1):
        b.loft([V(s * 0.035, 0.28, 0.6), V(s * 0.075, 0.33, 0.578), V(s * 0.085, 0.38, 0.538), V(s * 0.075, 0.43, 0.5)],
               [0.012, 0.014, 0.012, 0.01], [0.02, 0.026, 0.02, 0.014], ring=10, name="ilium", accent=0.6)
        b.blob(V(s * 0.055, 0.475, 0.49), (0.017, 0.02, 0.022), name="ischium")
    # Skin folds: where the neck meets the chest, and along the flank.
    for s in (1, -1):
        b.loft([V(s * 0.06, -0.25, 0.63), V(s * 0.068, -0.215, 0.565), V(s * 0.055, -0.205, 0.5)], [0.005] * 3, [0.006] * 3,
               ring=8, name="fold")
        b.loft([V(s * 0.074, 0.11, 0.615), V(s * 0.072, 0.15, 0.55), V(s * 0.06, 0.17, 0.52)], [0.004] * 3, [0.005] * 3,
               ring=8, name="fold")
    # Tail: thin and ragged, hanging.
    b.loft([V(0, 0.48, 0.548), V(0, 0.55, 0.515), V(0, 0.61, 0.445), V(0, 0.64, 0.37), V(0, 0.648, 0.3)],
           [0.026, 0.02, 0.014, 0.01, 0.005], [0.024, 0.018, 0.013, 0.009, 0.005], up=FWD, ring=10, name="tail")


def forelimb(s, b):
    X = lambda x: s * x  # noqa: E731
    # Shoulder blade, flat against the ribcage, its spine standing out (a pale accent).
    b.loft([V(X(0.058), -0.05, 0.722), V(X(0.08), -0.12, 0.668), V(X(0.097), -0.2, 0.572), V(X(0.106), -0.24, 0.52)],
           [0.006, 0.007, 0.008, 0.013], [0.045, 0.05, 0.034, 0.022], up=FWD, ring=10, name="scapula")
    b.loft([V(X(0.074), -0.075, 0.716), V(X(0.101), -0.17, 0.607), V(X(0.11), -0.22, 0.547)], [0.005, 0.0055, 0.0075],
           [0.006, 0.008, 0.011], up=FWD, ring=8, name="scapular spine", accent=1.0, reach=0.008)
    # The upper arm's mass as one envelope; the muscles below only shape it. The forearm
    # no longer has one (D13-A4): it smoothed bone, bellies and tendons into a tube.
    b.loft([V(X(0.1), -0.2, 0.56), V(X(0.112), -0.175, 0.48), V(X(0.12), -0.13, 0.4), V(X(0.122), -0.098, 0.36)],
           [0.026, 0.032, 0.026, 0.017], [0.046, 0.05, 0.04, 0.023], up=FWD, ring=14, name="limb")
    b.loft([V(X(0.07), -0.05, 0.7), V(X(0.088), -0.14, 0.635), V(X(0.108), -0.215, 0.525), V(X(0.116), -0.215, 0.43)],
           [0.005, 0.011, 0.015, 0.006], [0.018, 0.034, 0.028, 0.01], up=FWD, ring=12, name="deltoid")
    b.loft([V(X(0.108), -0.25, 0.5), V(X(0.12), -0.175, 0.41), V(X(0.124), -0.112, 0.345)], [0.021, 0.013, 0.019],
           [0.024, 0.014, 0.02], up=FWD, ring=12, shape=0.08, name="humerus")
    b.loft([V(X(0.088), -0.1, 0.6), V(X(0.114), -0.082, 0.48), V(X(0.126), -0.07, 0.395), V(X(0.128), -0.064, 0.37)],
           [0.008, 0.02, 0.014, 0.005], [0.018, 0.04, 0.024, 0.007], up=FWD, ring=12, name="triceps")
    b.loft([V(X(0.122), -0.262, 0.47), V(X(0.128), -0.2, 0.4), V(X(0.13), -0.145, 0.33)], [0.006, 0.012, 0.004],
           [0.008, 0.016, 0.005], up=FWD, ring=10, name="biceps")
    # Elbow: the olecranon pointing back and up past the joint, an epicondyle either side.
    b.loft([V(X(0.126), -0.098, 0.335), V(X(0.128), -0.07, 0.365), V(X(0.128), -0.055, 0.388)], [0.011, 0.008, 0.0045],
           [0.012, 0.009, 0.005], up=FWD, ring=10, name="olecranon", k=0.004)
    b.blob(V(X(0.138), -0.105, 0.345), (0.007, 0.011, 0.01), name="epicondyle", k=0.004)
    b.blob(V(X(0.112), -0.108, 0.345), (0.006, 0.01, 0.009), name="epicondyle", k=0.004)
    # Forearm: the radius bowed forward, triangular; the flexor belly high behind it and
    # the extensor belly high in front, each running out into tendons that stay separate
    # from the bone down to the wrist.
    b.loft([V(X(0.124), -0.112, 0.33), V(X(0.123), -0.134, 0.24), V(X(0.121), -0.142, 0.16), V(X(0.12), -0.14, 0.115)],
           [0.014, 0.0095, 0.0085, 0.011], [0.016, 0.011, 0.0095, 0.012], up=FWD, ring=12, shape=0.14, phase=math.pi / 2,
           name="radius", k=0.005)
    b.loft([V(X(0.128), -0.094, 0.33), V(X(0.127), -0.104, 0.27), V(X(0.124), -0.114, 0.2), V(X(0.122), -0.119, 0.17)],
           [0.009, 0.012, 0.007, 0.0035], [0.011, 0.016, 0.009, 0.004], up=FWD, ring=10, name="flexors", k=0.008)
    for dx, r in ((-0.003, 0.0027), (0.004, 0.0023)):
        b.loft([V(X(0.123 + dx), -0.117, 0.19), V(X(0.122 + dx), -0.122, 0.15), V(X(0.121 + dx), -0.126, 0.115)],
               [r, r, r * 1.2], [r, r, r * 1.2], up=FWD, ring=8, name="tendon", k=0.004)
    b.loft([V(X(0.13), -0.134, 0.32), V(X(0.13), -0.148, 0.27), V(X(0.126), -0.153, 0.215)], [0.006, 0.009, 0.0035],
           [0.007, 0.01, 0.004], up=FWD, ring=8, name="extensor", k=0.006)
    b.loft([V(X(0.125), -0.153, 0.22), V(X(0.122), -0.152, 0.16), V(X(0.121), -0.152, 0.115)], [0.0026] * 3, [0.0026] * 3,
           up=FWD, ring=8, name="tendon", k=0.003)
    # Wrist: the carpus a little wider and flatter than the arm above it, the accessory
    # carpal standing out behind; the pastern angled forward.
    b.blob(V(X(0.12), -0.141, 0.103), (0.015, 0.011, 0.012), name="carpus", k=0.005)
    b.blob(V(X(0.121), -0.122, 0.104), (0.006, 0.01, 0.009), name="pisiform", k=0.003)
    # Metacarpus: flat and wide, tendons along its back, knuckles at its end.
    b.loft([V(X(0.12), -0.146, 0.094), V(X(0.12), -0.176, 0.055), V(X(0.12), -0.196, 0.034)], [0.014, 0.0145, 0.018],
           [0.0085, 0.0075, 0.008], up=FWD, ring=12, name="metacarpus", k=0.004)
    for dx in (-0.006, 0.006):
        b.loft([V(X(0.12 + dx), -0.137, 0.09), V(X(0.12 + dx), -0.166, 0.052), V(X(0.12 + dx), -0.184, 0.03)], [0.0024] * 3,
               [0.0024] * 3, up=FWD, ring=8, name="tendon", k=0.002)
    b.blob(V(X(0.12), -0.198, 0.012), (0.021, 0.015, 0.009), name="pad")
    for d in (-0.02, -0.0068, 0.0068, 0.02):
        x = X(0.12 + d)
        x2 = X(0.12 + d * 1.3)
        b.blob(V(x, -0.198, 0.034), (0.0068, 0.007, 0.0062), name="knuckle", k=0.002)
        # Arched toes: up over the knuckle, down to the toe pad.
        b.loft([V(x, -0.199, 0.032), V(x2, -0.211, 0.03), V(x2, -0.224, 0.018), V(x2, -0.231, 0.01)],
               [0.0062, 0.0065, 0.0058, 0.0048], [0.0062, 0.0062, 0.0055, 0.0045], up=FWD, ring=8, per=4, name="toe", k=0.002)
        b.blob(V(x2, -0.228, 0.006), (0.0068, 0.0082, 0.0052), name="toe pad")
        tip = V(x2, -0.234, 0.013)
        b.loft([tip, tip + V(0, -0.012, -0.001), tip + V(0, -0.023, -0.011)], [0.0038, 0.0029, 0.0005],
               [0.0046, 0.0035, 0.0005], up=FWD, ring=8, per=4, role="Talon", name="claw")
    # The dewclaw, high on the inside of the wrist.
    dew = V(X(0.106), -0.152, 0.07)
    b.loft([dew + V(X(0.004), 0.006, 0.004), dew], [0.004, 0.0045], [0.004, 0.0045], up=FWD, ring=8, name="toe", k=0.002)
    b.loft([dew, dew + V(0, -0.008, -0.004), dew + V(0, -0.012, -0.012)], [0.0026, 0.002, 0.0004], [0.003, 0.0022, 0.0004],
           up=FWD, ring=8, per=3, role="Talon", name="claw")


def hindlimb(s, b):
    X = lambda x: s * x  # noqa: E731
    b.loft([V(X(0.04), 0.29, 0.6), V(X(0.08), 0.37, 0.555), V(X(0.1), 0.41, 0.48)], [0.01, 0.022, 0.009],
           [0.02, 0.036, 0.014], up=FWD, ring=12, name="gluteal")
    b.loft([V(X(0.07), 0.37, 0.56), V(X(0.1), 0.36, 0.47), V(X(0.118), 0.31, 0.38), V(X(0.126), 0.275, 0.31)],
           [0.036, 0.038, 0.029, 0.019], [0.07, 0.068, 0.05, 0.026], up=FWD, ring=14, name="limb")
    b.loft([V(X(0.127), 0.28, 0.3), V(X(0.127), 0.33, 0.252), V(X(0.124), 0.4, 0.2), V(X(0.122), 0.45, 0.17)],
           [0.018, 0.016, 0.0105, 0.0095], [0.025, 0.027, 0.015, 0.012], up=FWD, ring=12, name="limb lower")
    b.loft([V(X(0.098), 0.372, 0.48), V(X(0.118), 0.312, 0.39), V(X(0.13), 0.262, 0.31)], [0.022, 0.013, 0.02],
           [0.024, 0.014, 0.022], up=FWD, ring=12, shape=0.08, name="femur")
    b.loft([V(X(0.078), 0.325, 0.56), V(X(0.114), 0.282, 0.45), V(X(0.13), 0.246, 0.34), V(X(0.131), 0.236, 0.31)],
           [0.01, 0.024, 0.017, 0.007], [0.018, 0.036, 0.026, 0.009], up=FWD, ring=12, name="quadriceps")
    b.loft([V(X(0.054), 0.472, 0.5), V(X(0.098), 0.425, 0.42), V(X(0.124), 0.362, 0.33), V(X(0.13), 0.302, 0.272)],
           [0.01, 0.026, 0.02, 0.007], [0.016, 0.042, 0.03, 0.009], up=FWD, ring=12, name="hamstrings")
    b.blob(V(X(0.133), 0.24, 0.312), (0.011, 0.009, 0.015), name="patella")
    b.loft([V(X(0.13), 0.262, 0.3), V(X(0.128), 0.362, 0.23), V(X(0.125), 0.46, 0.165)], [0.018, 0.0095, 0.015],
           [0.018, 0.012, 0.017], up=FWD, ring=12, shape=0.13, name="tibia")
    b.loft([V(X(0.131), 0.302, 0.29), V(X(0.131), 0.352, 0.25), V(X(0.128), 0.402, 0.215), V(X(0.125), 0.432, 0.2)],
           [0.009, 0.017, 0.01, 0.004], [0.013, 0.023, 0.012, 0.005], up=FWD, ring=10, name="gastrocnemius")
    b.loft([V(X(0.125), 0.432, 0.2), V(X(0.122), 0.482, 0.19), V(X(0.12), 0.505, 0.19)], [0.0045, 0.004, 0.005],
           [0.005, 0.0045, 0.006], up=FWD, ring=8, name="achilles")
    b.loft([V(X(0.122), 0.46, 0.158), V(X(0.12), 0.507, 0.19)], [0.011, 0.008], [0.012, 0.009], up=FWD, ring=10, name="calcaneus")
    b.loft([V(X(0.122), 0.47, 0.158), V(X(0.12), 0.432, 0.08), V(X(0.118), 0.41, 0.034)], [0.015, 0.0095, 0.015],
           [0.015, 0.009, 0.011], up=FWD, ring=12, shape=0.06, name="metatarsus")
    b.loft([V(X(0.12), 0.482, 0.148), V(X(0.118), 0.452, 0.07), V(X(0.117), 0.432, 0.034)], [0.0045] * 3, [0.005] * 3,
           up=FWD, ring=8, name="plantar tendon")
    b.blob(V(X(0.118), 0.398, 0.012), (0.021, 0.019, 0.01), name="pad")
    for d in (-0.019, -0.006, 0.006, 0.019):
        x = X(0.118 + d)
        x2 = X(0.118 + d * 1.3)
        b.loft([V(x, 0.41, 0.03), V(x2, 0.388, 0.022), V(x2, 0.374, 0.014)], [0.008, 0.0085, 0.0062], [0.008, 0.008, 0.0056],
               up=FWD, ring=8, per=4, name="toe")
        b.blob(V(x2, 0.376, 0.007), (0.0075, 0.009, 0.0058), name="toe pad")
        tip = V(x2, 0.369, 0.015)
        b.loft([tip, tip + V(0, -0.012, -0.002), tip + V(0, -0.022, -0.011)], [0.0038, 0.003, 0.0006],
               [0.0045, 0.0034, 0.0006], up=FWD, ring=8, per=4, role="Talon", name="claw")


# The head's main lines, for the teeth: (y, centre z, half-width, half-height) of the
# muzzle, and (y, centre z, half-height) of the mandible.
# The head's main lines, for the teeth: (y, centre z, half-width, half-height) of the
# muzzle, and (y, centre z, half-height) of the mandible.
MUZZLE = [(-0.545, 0.632, 0.04, 0.039), (-0.59, 0.619, 0.034, 0.034), (-0.635, 0.604, 0.029, 0.029),
          (-0.67, 0.593, 0.024, 0.024), (-0.69, 0.589, 0.019, 0.02)]
JAW = [(-0.535, 0.541, 0.021), (-0.59, 0.531, 0.018), (-0.64, 0.524, 0.015), (-0.668, 0.521, 0.012)]
HEAD_K = 0.004


def _table(rows, y):
    for a, b in zip(rows[:-1], rows[1:]):
        if b[0] <= y <= a[0]:
            t = (a[0] - y) / (a[0] - b[0])
            return tuple(lerp(a[i], b[i], t) for i in range(1, len(a)))
    return rows[0][1:] if y > rows[0][0] else rows[-1][1:]


def neck_and_head(b):
    # A thick, hyena neck: the envelope, the dorsal mass from withers to occiput, the
    # throat.
    b.loft([V(0, -0.19, 0.635), V(0, -0.29, 0.632), V(0, -0.37, 0.625), V(0, -0.43, 0.618)], [0.072, 0.058, 0.05, 0.042],
           [0.11, 0.085, 0.07, 0.06], ring=16, name="neck")
    b.loft([V(0, -0.11, 0.735), V(0, -0.24, 0.71), V(0, -0.35, 0.69), V(0, -0.44, 0.672)], [0.028, 0.034, 0.03, 0.02],
           [0.02, 0.026, 0.022, 0.015], ring=12, name="neck dorsal")
    for i in range(5):
        y = -0.22 - i * 0.045
        b.blob(V(0, y, 0.715 - i * 0.008), (0.006, 0.012, 0.01), name="cervical")
    b.loft([V(0, -0.465, 0.566), V(0, -0.38, 0.555), V(0, -0.29, 0.5)], [0.014, 0.015, 0.013], [0.013, 0.014, 0.013], ring=10,
           name="throat")
    # --- Skull (D13-A4): bone forms with tight blends, so planes and edges survive.
    # Cranium, narrowing hard behind the eyes (the postorbital constriction).
    b.loft([V(0, -0.425, 0.64), V(0, -0.468, 0.65), V(0, -0.505, 0.65), V(0, -0.535, 0.645)], [0.036, 0.044, 0.04, 0.03],
           [0.04, 0.048, 0.045, 0.038], ring=16, name="cranium", k=0.006)
    b.loft([V(0, -0.43, 0.677), V(0, -0.47, 0.698), V(0, -0.515, 0.695), V(0, -0.55, 0.68)], [0.0032] * 4,
           [0.007, 0.011, 0.01, 0.005], ring=8, name="sagittal crest", k=0.003, accent=0.6)
    b.blob(V(0, -0.425, 0.646), (0.034, 0.011, 0.031), name="occipital", k=HEAD_K)
    # Under the jaw: the floor between the mandibles, and the skin from the jaw's angle
    # into the throat, so the open jaw hangs from the head instead of standing off it.
    b.loft([V(0, -0.48, 0.548), V(0, -0.55, 0.536), V(0, -0.62, 0.526)], [0.028, 0.024, 0.014], [0.012, 0.011, 0.008],
           ring=12, name="jaw floor", k=0.008)
    b.loft([V(0, -0.41, 0.585), V(0, -0.46, 0.578), V(0, -0.49, 0.575)], [0.04, 0.046, 0.04], [0.032, 0.028, 0.022],
           ring=14, name="jaw skin", k=0.012)
    # Muzzle: a rounded square in section (flat sides, flat top), tight to the skull.
    b.loft([V(0, r[0], r[1]) for r in MUZZLE], [r[2] for r in MUZZLE], [r[3] for r in MUZZLE], ring=16, shape=0.11, lobes=4,
           phase=math.pi / 4, name="muzzle", k=HEAD_K)
    # Nasal bridge: a narrow ridge between two grooves, from the brow to the nose.
    b.loft([V(0, -0.555, 0.672), V(0, -0.61, 0.652), V(0, -0.66, 0.63), V(0, -0.69, 0.613)], [0.0085, 0.008, 0.007, 0.006],
           [0.006, 0.006, 0.0055, 0.005], ring=8, name="nasal", k=0.003, accent=0.35)
    for s in (1, -1):
        b.loft([V(s * 0.014, -0.575, 0.668), V(s * 0.016, -0.63, 0.645), V(s * 0.014, -0.675, 0.622)], [0.0035] * 3,
               [0.0035] * 3, up=V(s, 0, 1), ring=8, name="cut", k=0.002)
    # Nose: flat and blunt, the nostrils cut into it.
    b.blob(V(0, -0.697, 0.594), (0.015, 0.01, 0.012), name="nose", k=HEAD_K)
    for s in (1, -1):
        b.blob(V(s * 0.0065, -0.705, 0.592), (0.003, 0.004, 0.0028), name="cut", k=0.0015)
    for s in (1, -1):
        # The face's side pressed in under the eye: the maxilla reads as a flat plane.
        b.blob(V(s * 0.045, -0.615, 0.6), (0.012, 0.028, 0.014), name="cut", k=0.006)
        # Brow: a hard ridge over the socket.
        b.loft([V(s * 0.02, -0.53, 0.677), V(s * 0.035, -0.551, 0.671), V(s * 0.043, -0.572, 0.658)], [0.006, 0.0065, 0.0055],
               [0.0045, 0.005, 0.004], up=FWD, ring=8, name="brow", k=0.004, accent=0.3)
        # Cheekbone: a thin plate standing off the skull, the temporal fossa behind and
        # above it; it runs back to the jaw's hinge.
        b.loft([V(s * 0.038, -0.588, 0.616), V(s * 0.051, -0.55, 0.612), V(s * 0.053, -0.507, 0.606), V(s * 0.043, -0.476, 0.597)],
               [0.0045, 0.005, 0.005, 0.0055], [0.009, 0.01, 0.009, 0.008], up=UP, ring=8, name="zygomatic", k=0.005)
        b.blob(V(s * 0.036, -0.505, 0.636), (0.008, 0.024, 0.01), name="cut", k=0.004)
        # Muscle: a lean temporalis in the fossa, a masseter under the arch.
        b.loft([V(s * 0.03, -0.45, 0.673), V(s * 0.037, -0.49, 0.662)], [0.008, 0.007], [0.014, 0.012], up=FWD, ring=10,
               name="temporalis", k=0.006)
        b.loft([V(s * 0.045, -0.552, 0.6), V(s * 0.044, -0.53, 0.574), V(s * 0.04, -0.51, 0.55), V(s * 0.04, -0.49, 0.556)],
               [0.014, 0.016, 0.014, 0.012], [0.026, 0.028, 0.022, 0.018], up=FWD, ring=10, name="masseter", k=0.012)
        # Mandible: ramus down from the hinge (its coronoid process hidden under the
        # cheekbone, as in life) and the angular process hooked back at its foot; the body forward to a
        # square chin; a hollow above its lower edge.
        jaw = [V(s * 0.044, -0.47, 0.594), V(s * 0.046, -0.487, 0.554)]
        for i, r in enumerate(JAW):
            jaw.append(V(s * (0.041 - i * 0.0095), r[0], r[1]))
        b.loft(jaw, [0.008, 0.012, 0.01, 0.009, 0.008, 0.0075], [0.012, 0.02, 0.019, 0.016, 0.013, 0.011], up=UP, ring=10,
               name="mandible", k=0.003)
        b.blob(V(s * 0.045, -0.47, 0.547), (0.005, 0.01, 0.006), name="angular", k=0.003)
        b.loft([V(s * 0.029, -0.662, 0.514), V(s * 0.037, -0.59, 0.52), V(s * 0.042, -0.535, 0.531)], [0.0024] * 3, [0.0024] * 3,
               up=UP, ring=8, name="mandible", k=0.005, accent=0.25)
        # Lips drawn back off the teeth: a thin rolled edge, rising to the corner.
        # The cheek: one sheet of lip and skin from the upper jaw's edge at the corner of
        # the mouth back to the hinge, so nothing hangs free between jaw and skull.
        b.loft([V(s * 0.035, -0.568, 0.592), V(s * 0.04, -0.53, 0.588), V(s * 0.044, -0.495, 0.585), V(s * 0.044, -0.47, 0.58)],
               [0.006, 0.01, 0.013, 0.014], [0.008, 0.016, 0.022, 0.024], up=FWD, ring=10, name="lip", k=0.01)
        # Ears: short, rounded, laid back; one torn.
        b.loft([V(s * 0.032, -0.462, 0.684), V(s * 0.05, -0.44, 0.712), V(s * 0.06, -0.425, 0.73)], [0.005, 0.0045, 0.004],
               [0.018, 0.02, 0.012], up=FWD, ring=10, name="ear")
        # Eye sockets: deep, under the brow.
        b.blob(V(s * 0.047, -0.568, 0.645), (0.019, 0.017, 0.015), name="cut", k=0.004)
    b.blob(V(0.058, -0.428, 0.73), (0.01, 0.012, 0.012), name="cut")
    b.loft([V(0, -0.655, 0.553), V(0, -0.6, 0.558), V(0, -0.54, 0.564)], [0.012, 0.019, 0.017], [0.008, 0.011, 0.011],
           ring=10, name="mouth")


def teeth(b, rng):
    """Irregular teeth on both jaws: small crowded incisors, long curved canines, premolars
    of uneven size and lean with gaps, a heavy carnassial; some missing, one broken."""
    def tooth(a, direction, length, r, curl):
        lean = V(rng.uniform(-0.25, 0.25), rng.uniform(-0.2, 0.2), 0)
        d = (direction + lean * 0.6).normalized()
        tip = a + d * length
        mid = a.lerp(tip, 0.5) + V(0, curl, 0) * length
        b.loft([a, mid, tip], [r, r * 0.72, 0.0005], [r * 1.15, r * 0.8, 0.0005], up=FWD, ring=7, per=3, role="Tooth",
               name="tooth")

    for s in (1, -1):
        upper = [(-0.682, 0.004, 0.006), (-0.684, 0.009, 0.008), (-0.686, 0.015, 0.007), (-0.668, 0.0, 0.027),
                 (-0.648, 0.0, 0.008), (-0.633, 0.0, 0.006), (-0.615, 0.0, 0.011), (-0.596, 0.0, 0.009), (-0.575, 0.0, 0.017)]
        gone = {(1, 5), (-1, 4), (-1, 1)}
        for i, (y, x0, length) in enumerate(upper):
            if (s, i) in gone:
                continue
            cz, rx, ry = _table(MUZZLE, y)
            x = s * (x0 if x0 > 0 else rx - 0.006)
            if s < 0 and i == 6:
                length *= 0.4                                   # broken
            r = 0.0044 if length > 0.02 else (0.0036 if length > 0.012 else 0.0028)
            tooth(V(x, y, cz - ry + 0.007), V(0, 0, -1), length * rng.uniform(0.8, 1.15), r, 0.12 if length > 0.02 else 0.0)
        lower = [(-0.664, 0.004, 0.006), (-0.664, 0.01, 0.007), (-0.65, 0.0, 0.021), (-0.63, 0.0, 0.007), (-0.612, 0.0, 0.01),
                 (-0.592, 0.0, 0.008), (-0.572, 0.0, 0.013)]
        gone = {(1, 4), (-1, 1)}
        for i, (y, x0, length) in enumerate(lower):
            if (s, i) in gone:
                continue
            cz, ry = _table(JAW, y)
            hw = 0.041 - (0.041 - 0.0125) * ((-0.535 - y) / 0.133)
            x = s * (x0 if x0 > 0 else max(0.008, hw - 0.0045))
            r = 0.004 if length > 0.015 else 0.0028
            tooth(V(x, y, cz + ry - 0.007), V(0, 0.1, 1).normalized(), length * rng.uniform(0.8, 1.15), r,
                  -0.1 if length > 0.015 else 0.0)


# --------------------------------------------------------------------------------------
# Surface
# --------------------------------------------------------------------------------------

def select_only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def _bounds(prim):
    if prim["kind"] == "ellipsoid":
        r = max(prim["r"])
        return prim["c"] - Vector((r, r, r)), prim["c"] + Vector((r, r, r))
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for a, b, t, n, sd, rx0, ry0, rx1, ry1 in prim["segs"]:
        r = max(rx0, ry0, rx1, ry1)
        for p in (a, b):
            lo = Vector((min(lo.x, p.x - r), min(lo.y, p.y - r), min(lo.z, p.z - r)))
            hi = Vector((max(hi.x, p.x + r), max(hi.y, p.y + r), max(hi.z, p.z + r)))
    return lo, hi


def _prim_field(prim, P):
    """Signed distance (approximate, in metres) of one primitive at points P (N, 3)."""
    if prim["kind"] == "ellipsoid":
        r = np.array(prim["r"], dtype=np.float32)
        q = (P - np.array(prim["c"], dtype=np.float32)) / r
        return (np.sqrt((q * q).sum(1)) - 1.0) * r.min()
    d = np.full(P.shape[0], 1e3, dtype=np.float32)
    for a, b, t, n, sd, rx0, ry0, rx1, ry1 in prim["segs"]:
        a_ = np.array(a, dtype=np.float32)
        t_ = np.array(t, dtype=np.float32)
        L = (b - a).length
        qa = P - a_
        s_ = qa @ t_
        h = np.clip(s_ / L, 0.0, 1.0)
        rx = rx0 + (rx1 - rx0) * h
        ry = ry0 + (ry1 - ry0) * h
        w = qa - np.outer(h * L, t_)
        u = (w @ np.array(sd, dtype=np.float32)) / rx
        v = (w @ np.array(n, dtype=np.float32)) / ry
        if prim.get("shape", 0.0) != 0.0:
            ang = np.arctan2(v, u)
            f = 1.0 + prim["shape"] * np.cos(prim["lobes"] * (ang - prim.get("phase", 0.0)))
            u = u / f
            v = v / f
        e = (s_ - h * L) / (0.5 * (rx + ry))
        d = np.minimum(d, (np.sqrt(u * u + v * v + e * e) - 1.0) * np.minimum(rx, ry))
    return d


def build_field(prims):
    """All primitives into one distance field: smooth unions, then smooth subtractions."""
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for pr in prims:
        a, b = _bounds(pr)
        lo = Vector((min(lo.x, a.x), min(lo.y, a.y), min(lo.z, a.z)))
        hi = Vector((max(hi.x, b.x), max(hi.y, b.y), max(hi.z, b.z)))
    pad = 0.04
    lo -= Vector((pad, pad, pad))
    hi += Vector((pad, pad, pad))
    lo.z = max(lo.z, -0.01)
    dims = [int(math.ceil((hi[i] - lo[i]) / VOXEL)) + 1 for i in range(3)]
    field = np.full(dims, 1.0, dtype=np.float32)
    print(f"FERAL field {dims[0]}x{dims[1]}x{dims[2]} voxels of {VOXEL * 1000:.1f} mm, {len(prims)} primitives")
    for pr in sorted(prims, key=lambda q: q["cut"]):
        k = pr["k"]
        a, b = _bounds(pr)
        m = k + 3 * VOXEL
        i0 = [max(0, int((a[i] - m - lo[i]) / VOXEL)) for i in range(3)]
        i1 = [min(dims[i], int((b[i] + m - lo[i]) / VOXEL) + 2) for i in range(3)]
        if any(i1[i] <= i0[i] for i in range(3)):
            continue
        g = np.mgrid[i0[0]:i1[0], i0[1]:i1[1], i0[2]:i1[2]].astype(np.float32)
        P = (g.reshape(3, -1).T * VOXEL) + np.array(lo, dtype=np.float32)
        D = _prim_field(pr, P).reshape(i1[0] - i0[0], i1[1] - i0[1], i1[2] - i0[2])
        G = field[i0[0]:i1[0], i0[1]:i1[1], i0[2]:i1[2]]
        if pr["cut"]:
            h = np.clip(0.5 - 0.5 * (G + D) / k, 0.0, 1.0)
            G = G * (1 - h) + (-D) * h + k * h * (1 - h)
        elif k > 0:
            h = np.clip(0.5 + 0.5 * (D - G) / k, 0.0, 1.0)
            G = D * (1 - h) + G * h - k * h * (1 - h)
        else:
            G = np.minimum(G, D)
        field[i0[0]:i1[0], i0[1]:i1[1], i0[2]:i1[2]] = G
    # The ground: nothing below it.
    zs = np.arange(dims[2], dtype=np.float32) * VOXEL + lo.z
    field = np.maximum(field, -zs[None, None, :])
    return field, lo


def fuse(coll, prims):
    """The distance field into one closed, lightly relaxed and textured skin."""
    field, lo = build_field(prims)
    band = 4 * VOXEL
    grid = openvdb.FloatGrid(-band)
    grid.copyFromArray(np.clip(-field, -band, band).astype(np.float32))
    grid.name = "density"
    grid.transform = openvdb.createLinearTransform(voxelSize=VOXEL)
    path = os.path.join(os.path.dirname(SOURCE_PATH), "feral_a4_field.vdb")
    openvdb.write(path, grids=[grid])
    bpy.ops.object.volume_import(filepath=path, align="WORLD", location=(0, 0, 0))
    vol = bpy.context.active_object
    me = bpy.data.meshes.new("FR_Feral_Hide")
    o = bpy.data.objects.new("FR_Feral_Hide", me)
    coll.objects.link(o)
    vm = o.modifiers.new("Field", "VOLUME_TO_MESH")
    vm.object = vol
    vm.grid_name = "density"
    vm.threshold = 0.0
    vm.resolution_mode = "GRID"
    select_only(o)
    bpy.ops.object.modifier_apply(modifier=vm.name)
    bpy.data.objects.remove(vol, do_unlink=True)
    os.remove(path)
    o.data.transform(__import__("mathutils").Matrix.Translation(lo))
    sm = o.modifiers.new("Relax", "SMOOTH")
    sm.factor = 0.5
    sm.iterations = 2
    tex = bpy.data.textures.new("FR_skin", "STUCCI")
    tex.noise_scale = 0.012
    tex.turbulence = 3.0
    d = o.modifiers.new("Skin", "DISPLACE")
    d.texture = tex
    d.texture_coords = "LOCAL"
    d.strength = 0.0012
    d.mid_level = 0.5
    tex2 = bpy.data.textures.new("FR_lumps", "CLOUDS")
    tex2.noise_scale = 0.05
    d2 = o.modifiers.new("Lumps", "DISPLACE")
    d2.texture = tex2
    d2.texture_coords = "LOCAL"
    d2.strength = 0.003
    d2.mid_level = 0.5
    select_only(o)
    for m in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.quads_convert_to_tris(quad_method="BEAUTY", ngon_method="BEAUTY")
    bpy.ops.object.mode_set(mode="OBJECT")
    o.data.calc_loop_triangles()
    tris = len(o.data.loop_triangles)
    if tris > QUALITY_TRIS:
        dec = o.modifiers.new("Decimate", "DECIMATE")
        dec.ratio = QUALITY_TRIS / tris
        bpy.ops.object.modifier_apply(modifier=dec.name)
    bpy.ops.object.shade_smooth()
    return o


SCARS = [
    [V(0.088, -0.05, 0.64), V(0.094, 0.0, 0.6), V(0.092, 0.04, 0.55)],
    [V(-0.09, -0.12, 0.66), V(-0.096, -0.07, 0.6)],
    [V(0.04, 0.3, 0.6), V(0.08, 0.34, 0.57)],
    [V(-0.04, -0.585, 0.645), V(-0.034, -0.63, 0.628), V(-0.026, -0.665, 0.612)],
    [V(0.13, 0.28, 0.4), V(0.13, 0.31, 0.35)],
]


def _seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length


def srgb(c):
    return tuple(x ** 2.2 for x in c)


def accent_mask(o, prims):
    """0..1 per vertex: how much the skin there is worn thin over an accent bone."""
    P = np.array([v.co[:] for v in o.data.vertices], dtype=np.float32)
    mask = np.zeros(len(P), dtype=np.float32)
    for pr in prims:
        w = pr.get("accent", 0.0)
        if w <= 0.0:
            continue
        lo, hi = _bounds(pr)
        sel = np.all((P > np.array(lo) - 0.01) & (P < np.array(hi) + 0.01), axis=1)
        if not sel.any():
            continue
        d = _prim_field(pr, P[sel])
        reach = pr.get("reach", 0.0045)
        m = np.clip(1.0 - (d - 0.0015) / reach, 0.0, 1.0) * w
        mask[sel] = np.maximum(mask[sel], m)
    return mask


def paint(o, prims):
    """Pigment, cavity, mouth, gums, bone accents and scars into a colour attribute (linear)."""
    bone_mask = accent_mask(o, prims)
    me = o.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    # Cavity: how far each vertex sits below (or above) its neighbours, smoothed.
    cav = []
    for v in bm.verts:
        if not v.link_edges:
            cav.append(0.0)
            continue
        acc = 0.0
        for e in v.link_edges:
            w = e.other_vert(v)
            acc += (w.co - v.co).dot(v.normal)
        cav.append(acc / len(v.link_edges))
    for _ in range(3):
        nxt = []
        for v in bm.verts:
            if not v.link_edges:
                nxt.append(cav[v.index])
                continue
            s = cav[v.index]
            for e in v.link_edges:
                s += cav[e.other_vert(v).index]
            nxt.append(s / (len(v.link_edges) + 1))
        cav = nxt
    scale = sorted(abs(c) for c in cav)[int(len(cav) * 0.95)] or 1e-6
    dorsal = Vector((0.36, 0.33, 0.31))
    ventral = Vector((0.2, 0.18, 0.19))
    violet = Vector((0.27, 0.24, 0.3))
    spot = Vector((0.13, 0.115, 0.11))
    scar = Vector((0.5, 0.4, 0.38))
    mouth = Vector((0.2, 0.055, 0.05))
    gum = Vector((0.24, 0.1, 0.1))
    bone = Vector((0.7, 0.64, 0.53))
    cols = []
    for v in bm.verts:
        p = v.co
        up = max(0.0, min(1.0, 0.5 + 0.7 * v.normal.z))
        c = ventral.lerp(dorsal, up)
        c = c.lerp(violet, max(0.0, min(1.0, 0.5 + 1.2 * noise.noise(p * 4.0))) * 0.55)
        n = noise.noise(p * 16.0 + V(3.1, 0, 0))
        if n > 0.28:
            c = c.lerp(spot, min(1.0, (n - 0.28) * 4.0) * 0.7)
        c *= 0.88 + 0.16 * noise.noise(p * 60.0)
        k = cav[v.index] / scale
        c *= max(0.45, min(1.3, 1.0 - 0.45 * k))
        # The mouth's interior only: inside the jaws, on surfaces turned in, not the lips.
        if p.y < -0.53 and abs(p.x) < 0.024 and 0.542 < p.z < 0.574 and abs(v.normal.x) < 0.7:
            c = c.lerp(mouth, 0.85)
        # Gums: the band round the tooth roots, where the lips are drawn back.
        if p.y < -0.555 and p.y > -0.69:
            cz, rx, ry = _table(MUZZLE, p.y)
            jz, jr = _table(JAW, p.y)
            if abs(p.z - (cz - ry)) < 0.006 or abs(p.z - (jz + jr)) < 0.005:
                c = c.lerp(gum, 0.6)
        # Bone accents: worn, dirty bone-cream, darker in its own pits.
        bm_w = float(bone_mask[v.index])
        if bm_w > 0.0:
            b = bone * (0.82 + 0.18 * noise.noise(p * 40.0)) * max(0.6, min(1.15, 1.0 - 0.35 * k))
            c = c.lerp(b, bm_w * (0.85 if v.normal.z > -0.2 else 0.4))
        for line in SCARS:
            d = min(_seg_dist(p, a, b) for a, b in zip(line[:-1], line[1:]))
            if d < 0.005:
                w = 1.0 - d / 0.005
                c = c.lerp(scar, 0.75 * w)
                v.co -= v.normal * 0.0012 * w
        cols.append(c)
    bm.to_mesh(me)
    bm.free()
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    me.color_attributes.active_color = attr
    for i, c in enumerate(cols):
        lin = srgb((min(c.x, 1.0), min(c.y, 1.0), min(c.z, 1.0)))
        attr.data[i].color = (lin[0], lin[1], lin[2], 1.0)


def material(role):
    cols = {"Hide": (0.3, 0.27, 0.27), "Tooth": (0.72, 0.66, 0.52), "Talon": (0.12, 0.1, 0.09), "EyeWet": (0.6, 0.12, 0.05)}
    c = srgb(cols[role]) + (1.0,)
    return mk.material(f"FR_{role}", c, 0.85 if role == "Hide" else 0.45,
                       emission=c if role == "EyeWet" else None, emission_strength=1.0 if role == "EyeWet" else 0.0)


def finish_extras(coll, b):
    objs = []
    for role, parts in b.extras.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        if len(parts) > 1:
            bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active
        o.name = f"FR_Feral_{role}"
        o.data.name = o.name
        o.data.materials.clear()
        o.data.materials.append(material(role))
        bpy.ops.object.shade_smooth()
        objs.append(o)
    return objs


def export(objs, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_animations=False, export_skins=False, export_morph=False,
                              export_vertex_color="ACTIVE", export_cameras=False, export_lights=False)


def stats(objs, label):
    tris = 0
    per = []
    pts = []
    for o in objs:
        o.data.calc_loop_triangles()
        t = len(o.data.loop_triangles)
        tris += t
        per.append(f"{o.name.split('_')[-1]} {t}")
        pts += [o.matrix_world @ v.co for v in o.data.vertices]
    print(f"FERAL {label}: tris {tris} ({', '.join(per)})  height {max(p.z for p in pts):.3f} (from {min(p.z for p in pts):+.3f})  "
          f"length {max(p.y for p in pts) - min(p.y for p in pts):.3f}  width {max(p.x for p in pts) - min(p.x for p in pts):.3f}")
    return tris


def main():
    rng = random.Random(13)
    os.makedirs(os.path.dirname(EXPORT_PATH), exist_ok=True)
    os.makedirs(os.path.dirname(SOURCE_PATH), exist_ok=True)
    coll = mk.scene_setup(COLLECTION)
    b = Builder(coll)
    body(b)
    b.both(forelimb, b)
    b.both(hindlimb, b)
    neck_and_head(b)
    teeth(b, rng)
    for s in (1, -1):
        b.blob(V(s * 0.036, -0.572, 0.646), (0.0058, 0.0055, 0.0048), role="EyeWet", name="eye")
    print(f"FERAL parts: {len(b.prims)} fused, {sum(len(v) for v in b.extras.values())} separate")
    hide = fuse(coll, b.prims)
    hide.data.materials.clear()
    hide.data.materials.append(material("Hide"))
    paint(hide, b.prims)
    objs = [hide] + finish_extras(coll, b)
    stats(objs, "quality")
    bpy.ops.wm.save_as_mainfile(filepath=SOURCE_PATH)
    export(objs, EXPORT_PATH)
    # The optimisation estimate: the same model collapsed to a game budget (no rebake).
    low = []
    for o in objs:
        c = o.copy()
        c.data = o.data.copy()
        c.name = o.name + "_LOD"
        coll.objects.link(c)
        select_only(c)
        c.data.calc_loop_triangles()
        share = len(c.data.loop_triangles) / max(1, sum(len(x.data.loop_triangles) for x in objs))
        target = max(60, int(LOD_TRIS * share * (1.0 if o is hide else 2.5)))
        dec = c.modifiers.new("Decimate", "DECIMATE")
        dec.ratio = min(1.0, target / max(1, len(c.data.loop_triangles)))
        bpy.ops.object.modifier_apply(modifier=dec.name)
        low.append(c)
    stats(low, "lod")
    export(low, LOD_PATH)
    print("FERAL_A4_OK")


if __name__ == "__main__":
    main()
