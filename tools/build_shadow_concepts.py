"""
SHADOW CREATURE CONCEPTS — Stage D13-A2 (grounded dark fantasy). NOT production models.

Run headless:
    blender --background --python tools/build_shadow_concepts.py

Three static, posed redesigns of the Shadow Creature (the horde's melee chaser,
scripts/enemy/enemy_registry.gd), after the D13-A review asked for believable, unsettling
monsters instead of cartoon ones:

  shadow_hollow    A. THE HOLLOW    thin hunched humanoid: long clawed arms, bent legs,
                                    a ridge of spine, a small head under a brow, slit eyes
  shadow_feral     B. THE FERAL     low four-limbed predator: long forelimbs, heavy hind
                                    legs, an elongated skull, chitin down one side
  shadow_wretched  C. THE WRETCHED  a failed ritual: twisted spine, one shoulder high and
                                    one low, one arm dragging, bone breaking through

How the bodies are made: each is ONE connected skin, grown by Blender's Skin modifier from
an anatomical skeleton of points with radii (thick at the muscles, knobbly at the joints,
thin at the tendons), smoothed by subdivision, roughened by two layers of noise
displacement (lumps, then grain), and reduced by a collapse decimation to a real-time
budget. Claws, spines, plates and brows are separate tapered sweeps in a bone/chitin
material; the eyes are small and recessed. The body carries a vertex-colour attribute
(darker low down and in noise valleys, lighter on surfaces that face the sky) that the
game material multiplies.

Materials are named by role (SC_Flesh, SC_Chitin, SC_Claw, SC_Eye); the Godot view
(scripts/dev/enemy_concept_view.gd) replaces them with one shared game material per role.
Blender is +Z up, the creature faces -Y; the glTF exporter converts to +Y up.
"""

import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import meshkit as mk

COLLECTION = "GEN_ShadowConcepts"
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASE = os.path.join(HERE, "assets/models/enemy_concepts")
SOURCE_PATH = os.path.join(BASE, "source/shadow_concepts.blend")
EXPORT_DIR = os.path.join(BASE, "export")

ROLES = {"Flesh": "2a2630", "Chitin": "4a4338", "Claw": "16130f", "Eye": "ff4a3d"}


def V(x, y, z):
    return Vector((x, y, z))


def material(role):
    h = ROLES[role]
    col = tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)) + (1.0,)
    return mk.material(f"SC_{role}", col, 0.8, emission=col if role == "Eye" else None,
                       emission_strength=2.0 if role == "Eye" else 0.0, srgb=True)


class Skeleton:
    """Points with radii joined into a tree; the Skin modifier grows one surface over it."""

    def __init__(self):
        self.pts = []
        self.rad = []
        self.edges = []

    def node(self, p, r, parent=None):
        self.pts.append(Vector(p))
        self.rad.append(r if isinstance(r, tuple) else (r, r))
        i = len(self.pts) - 1
        if parent is not None:
            self.edges.append((parent, i))
        return i

    def chain(self, parent, pts, radii, step=0.045):
        """From node `parent` through `pts` with `radii` (one per point), with in-between
        nodes every `step` metres so the skin follows the curve and the taper smoothly."""
        prev = parent
        a = self.pts[parent]
        ra = self.rad[parent][0]
        out = []
        for p, r in zip(pts, radii):
            p = Vector(p)
            n = max(1, int((p - a).length / step))
            for k in range(1, n + 1):
                t = k / n
                prev = self.node(a.lerp(p, t), ra + (r - ra) * t, prev)
            out.append(prev)
            a, ra = p, r
        return out

    def fingers(self, parent, fwd, count, spread, length, r, curl=0.5):
        """`count` fingers grown from node `parent` (the knuckles) along `fwd`, fanned
        `spread` metres apart, each in two joints that curl down by `curl`. Returns, per
        finger, (tip, direction) for its claw."""
        k = self.pts[parent]
        f = fwd.normalized()
        across = f.cross(V(0, 0, 1))
        if across.length < 1e-3:
            across = V(1, 0, 0)
        across.normalize()
        out = []
        for i in range(count):
            off = (i - (count - 1) / 2) * spread
            p1 = k + across * off + f * length * 0.55
            d2 = (f + V(0, 0, -curl)).normalized()
            p2 = p1 + across * off * 0.3 + d2 * length * 0.45
            self.chain(parent, [p1, p2], [r, r * 0.72], step=0.02)
            out.append((p2, (d2 + V(0, 0, -curl * 0.6)).normalized()))
        return out

    def mirror_chain(self, parent, pts, radii, step=0.045):
        """The same chain on both sides (x and -x); returns (right, left) end nodes."""
        r = self.chain(parent, pts, radii, step)
        l = self.chain(parent, [V(-p[0], p[1], p[2]) for p in pts], radii, step)
        return r, l


class Creature:
    def __init__(self, coll, name):
        self.coll = coll
        self.name = name
        self.objs = []

    def _link(self, me, role):
        o = bpy.data.objects.new(me.name, me)
        self.coll.objects.link(o)
        o.data.materials.append(material(role))
        self.objs.append(o)
        return o

    def _select(self, o):
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o

    def body(self, sk, target_tris, lumps=0.026, grain=0.012, seed=0.0):
        me = bpy.data.meshes.new(f"SC_{self.name}_Body")
        me.from_pydata([tuple(p) for p in sk.pts], sk.edges, [])
        o = self._link(me, "Flesh")
        skin = o.modifiers.new("Skin", "SKIN")
        skin.branch_smoothing = 0.6
        skin.use_smooth_shade = True
        for i, d in enumerate(me.skin_vertices[0].data):
            d.radius = sk.rad[i]
            d.use_root = i == 0
        sub = o.modifiers.new("Subsurf", "SUBSURF")
        sub.levels = 2
        for name, scale, strength in (("lumps", 0.04, lumps), ("grain", 0.014, grain)):
            tex = bpy.data.textures.new(f"SC_{self.name}_{name}", "CLOUDS")
            tex.noise_scale = scale
            tex.noise_depth = 2
            d = o.modifiers.new(name, "DISPLACE")
            d.texture = tex
            d.texture_coords = "LOCAL"
            d.strength = strength
            d.mid_level = 0.5
        self._select(o)
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
        o.data.calc_loop_triangles()
        tris = len(o.data.loop_triangles)
        if tris > target_tris:
            dec = o.modifiers.new("Decimate", "DECIMATE")
            dec.ratio = target_tris / tris
            bpy.ops.object.modifier_apply(modifier=dec.name)
        self._paint(o, seed)
        return o

    def _paint(self, o, seed):
        """Flesh tone variation as a 0..1 multiplier: darker low and in noise valleys,
        lighter where the surface faces the sky (the moon catches backs and shoulders)."""
        me = o.data
        attr = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
        me.color_attributes.active_color = attr
        hi = max(v.co.z for v in me.vertices) or 1.0
        for v in me.vertices:
            n1 = noise.noise(v.co * 7.0 + V(seed, 0, 0))
            n2 = noise.noise(v.co * 23.0 + V(0, seed, 0))
            up = max(0.0, v.normal.z)
            k = 0.40 + 0.26 * min(1.0, v.co.z / hi) + 0.30 * up + 0.18 * n1 + 0.08 * n2
            k = max(0.18, min(1.0, k))
            attr.data[v.index].color = (k, k, k, 1.0)

    def spike(self, role, pts, radii, ring=7):
        """A tapered, curved horn, claw or spine along `pts`."""
        bm = bmesh.new()
        rings = []
        for i, p in enumerate(pts):
            a = pts[max(i - 1, 0)]
            b = pts[min(i + 1, len(pts) - 1)]
            t = (b - a).normalized()
            n = t.cross(V(0, 0, 1)) if abs(t.z) < 0.95 else t.cross(V(1, 0, 0))
            n.normalize()
            bn = t.cross(n).normalized()
            rings.append([bm.verts.new(p + (n * math.cos(math.tau * k / ring) + bn * math.sin(math.tau * k / ring)) * radii[i])
                          for k in range(ring)])
        for ra, rb in zip(rings[:-1], rings[1:]):
            for k in range(ring):
                j = (k + 1) % ring
                bm.faces.new((ra[k], ra[j], rb[j], rb[k]))
        mk.cap(bm, list(reversed(rings[0])), pts[0])
        mk.cap(bm, rings[-1], pts[-1])
        me = bpy.data.meshes.new(f"SC_{self.name}_{role}_{len(self.objs)}")
        bm.to_mesh(me)
        bm.free()
        return self._link(me, role)

    def curve(self, role, a, b, bend, r0, r1, n=5):
        """A spike from a to b bowed by `bend` (a vector), radius r0 -> r1."""
        pts = []
        for k in range(n):
            t = k / (n - 1)
            pts.append(a.lerp(b, t) + bend * math.sin(math.pi * t))
        return self.spike(role, pts, [r0 + (r1 - r0) * (k / (n - 1)) ** 0.8 for k in range(n)])

    def plate(self, role, c, r, rot_z=0.0):
        """A chitin plate or bony growth: a flattened, slightly irregular ellipsoid."""
        bm = bmesh.new()
        res = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=1.0)
        cz, sz = math.cos(rot_z), math.sin(rot_z)
        for v in res["verts"]:
            p = V(v.co.x * r[0], v.co.y * r[1], v.co.z * r[2])
            p.z += 0.15 * r[2] * noise.noise(v.co * 3.0)
            v.co = V(p.x * cz - p.y * sz, p.x * sz + p.y * cz, p.z) + c
        me = bpy.data.meshes.new(f"SC_{self.name}_{role}_{len(self.objs)}")
        bm.to_mesh(me)
        bm.free()
        return self._link(me, role)

    def eye(self, c, r):
        return self.plate("Eye", c, r)

    def claws(self, hand, forward, down, spread, count=3, length=0.13, r=0.012, side=1.0):
        """`count` claws from a hand, fanned across `spread` metres, curling down."""
        f = forward.normalized()
        across = V(1, 0, 0) * side
        for i in range(count):
            off = (i - (count - 1) / 2) * spread
            a = hand + across * off + f * 0.02
            b = a + f * length + V(0, 0, -down) + across * off * 0.6
            self.curve("Claw", a, b, V(0, 0, -0.025) + f * 0.01, r, 0.0015)

    def tip_claws(self, tips, length, r):
        """A hooked claw out of each fingertip (from Skeleton.fingers)."""
        for tip, d in tips:
            a = tip - d * r * 1.2
            self.curve("Claw", a, tip + d * length, V(0, 0, -length * 0.25), r, 0.0015)

    def finish(self):
        for o in self.objs:
            self._select(o)
            if not o.data.color_attributes:
                attr = o.data.color_attributes.new("Col", "BYTE_COLOR", "POINT")
                for d in attr.data:
                    d.color = (1, 1, 1, 1)
            bpy.ops.object.shade_smooth()
        groups = {}
        for o in self.objs:
            groups.setdefault(o.data.materials[0].name, []).append(o)
        merged = []
        for name, parts in groups.items():
            bpy.ops.object.select_all(action="DESELECT")
            for o in parts:
                o.select_set(True)
            bpy.context.view_layer.objects.active = parts[0]
            if len(parts) > 1:
                bpy.ops.object.join()
            m = bpy.context.view_layer.objects.active
            m.name = f"SC_{self.name}_{name.replace('SC_', '')}"
            m.data.name = m.name
            merged.append(m)
        self.objs = merged
        tris = 0
        pts = []
        per = []
        for o in merged:
            o.data.calc_loop_triangles()
            t = len(o.data.loop_triangles)
            per.append(f"{o.name.split('_')[-1]} {t}")
            tris += t
            pts += [o.matrix_world @ v.co for v in o.data.vertices]
        lo = min(p.z for p in pts)
        hi = max(p.z for p in pts)
        ys = [p.y for p in pts]
        xs = [p.x for p in pts]
        print(f"SHADOW {self.name:<16} tris {tris:5d} ({', '.join(per)})  height {hi:.2f} (from {lo:+.2f})  "
              f"length {max(ys) - min(ys):.2f}  width {max(xs) - min(xs):.2f}")
        bpy.ops.object.select_all(action="DESELECT")
        for o in merged:
            o.select_set(True)
        bpy.ops.export_scene.gltf(
            filepath=os.path.join(EXPORT_DIR, f"{self.name}.glb"), export_format="GLB",
            use_selection=True, export_apply=True, export_yup=True, export_animations=False,
            export_skins=False, export_morph=False, export_vertex_color="ACTIVE",
            export_cameras=False, export_lights=False)
        return tris


# --------------------------------------------------------------------------------------
# A. THE HOLLOW
# --------------------------------------------------------------------------------------

def hollow(c):
    sk = Skeleton()
    pelvis = sk.node(V(0, 0.05, 0.62), 0.085)
    # The spine bows up and forward into a hunch; the head hangs below the shoulders.
    back = sk.chain(pelvis, [V(0, 0.07, 0.72), V(0, 0.03, 0.84), V(0, -0.05, 0.95), V(0, -0.14, 0.99)],
                    [0.075, 0.08, 0.095, 0.085])
    chest = back[-1]
    head = sk.chain(chest, [V(0, -0.24, 0.99), V(0, -0.32, 0.955), V(0, -0.40, 0.925), V(0, -0.47, 0.895)],
                    [0.04, 0.055, 0.07, 0.042], step=0.03)
    # Shoulders, uneven: the right (-x) rides higher and further forward.
    sh_l = sk.chain(chest, [V(0.17, -0.14, 0.965)], [0.055])[-1]
    sh_r = sk.chain(chest, [V(-0.17, -0.16, 0.995)], [0.055])[-1]
    # Long arms: thin upper arm, knobbly elbow, a wrist like a tendon, a long narrow hand.
    # deltoid, a lean bicep, a knobbly elbow, a ropy forearm, a tendon-thin wrist, a long
    # bony hand and its knuckles
    arm_l = sk.chain(sh_l, [V(0.21, -0.13, 0.9), V(0.245, -0.1, 0.8), V(0.28, -0.06, 0.69), V(0.285, -0.1, 0.6),
                    V(0.275, -0.17, 0.47), V(0.27, -0.22, 0.39), V(0.27, -0.26, 0.34)],
             [0.052, 0.042, 0.036, 0.037, 0.021, 0.036, 0.03], step=0.03)
    arm_r = sk.chain(sh_r, [V(-0.215, -0.15, 0.93), V(-0.255, -0.12, 0.83), V(-0.3, -0.08, 0.72), V(-0.31, -0.12, 0.63),
                    V(-0.31, -0.2, 0.51), V(-0.31, -0.26, 0.44), V(-0.31, -0.31, 0.39)],
             [0.052, 0.042, 0.036, 0.037, 0.021, 0.036, 0.03], step=0.03)
    # Legs: a lean thigh, a sharp knee, a long shin back to a raised heel (digitigrade).
    hands = sk.fingers(arm_l[-1], V(0, -0.6, -1), 3, 0.024, 0.11, 0.014, curl=0.7) \
        + sk.fingers(arm_r[-1], V(0, -0.7, -1), 3, 0.024, 0.11, 0.014, curl=0.7)
    feet = []
    for s in (1, -1):
        hip = sk.chain(pelvis, [V(0.09 * s, 0.05, 0.6)], [0.065])[-1]
        leg = sk.chain(hip, [V(0.12 * s, -0.04, 0.48), V(0.14 * s, -0.11, 0.36), V(0.135 * s, -0.07, 0.29),
                       V(0.13 * s, -0.02, 0.22), V(0.12 * s, 0.09, 0.09), V(0.12 * s, 0.0, 0.035),
                       V(0.12 * s, -0.09, 0.025)],
                 [0.066, 0.042, 0.04, 0.026, 0.028, 0.034, 0.024], step=0.03)
        feet += sk.fingers(leg[-1], V(0, -1, 0), 2, 0.03, 0.05, 0.012, curl=0.2)
    c.body(sk, 5600, seed=1.0)
    # Hands: three long claws each, curling at the ground.
    c.tip_claws(hands, 0.07, 0.012)
    c.tip_claws(feet, 0.035, 0.009)
    # The spine stands out down the hunch: a row of hooked processes, largest at the hump.
    for i, (y, z, size) in enumerate([(0.09, 0.70, 0.05), (0.07, 0.78, 0.065), (0.04, 0.86, 0.08),
                                      (0.0, 0.93, 0.09), (-0.06, 0.99, 0.08), (-0.12, 1.03, 0.06)]):
        base = V(0.005 * (i % 2), y + 0.06, z + 0.04)
        c.curve("Chitin", base, base + V(0, 0.05 + size * 0.4, size), V(0, 0.02, 0), 0.016, 0.002)
    # A heavy brow hides the face; one horn is broken short.
    c.curve("Chitin", V(-0.07, -0.44, 0.955), V(0.07, -0.44, 0.955), V(0, -0.03, 0.01), 0.018, 0.016)
    c.curve("Chitin", V(0.04, -0.37, 0.985), V(0.09, -0.26, 1.08), V(0.02, 0, 0.02), 0.022, 0.003)
    c.curve("Chitin", V(-0.04, -0.37, 0.985), V(-0.065, -0.32, 1.02), V(0, 0, 0.005), 0.022, 0.012)
    c.eye(V(0.034, -0.462, 0.925), (0.028, 0.009, 0.01))
    c.eye(V(-0.034, -0.462, 0.921), (0.026, 0.009, 0.009))
    # Ribs pressing through the narrow chest.
    for s in (1, -1):
        for k in range(3):
            z = 0.9 - k * 0.06
            c.curve("Chitin", V(0.04 * s, -0.17 + k * 0.01, z), V(0.08 * s, -0.08, z - 0.03), V(0.015 * s, -0.015, 0), 0.008, 0.005)


# --------------------------------------------------------------------------------------
# B. THE FERAL
# --------------------------------------------------------------------------------------

def feral(c):
    sk = Skeleton()
    pelvis = sk.node(V(0, 0.36, 0.5), 0.1)
    # Back rises from narrow hips to a deep chest carried high on long forelimbs.
    spine = sk.chain(pelvis, [V(0, 0.2, 0.55), V(0, 0.02, 0.6), V(0, -0.17, 0.6)], [0.1, 0.115, 0.125])
    chest = spine[-1]
    # A long neck held low and an elongated skull, the jaw out ahead.
    sk.chain(chest, [V(0, -0.32, 0.6), V(0, -0.42, 0.575), V(0, -0.5, 0.55), V(0, -0.6, 0.52), V(0, -0.7, 0.485),
                     V(0, -0.78, 0.455)], [0.07, 0.06, 0.07, 0.06, 0.04, 0.022], step=0.03)
    paws = []
    for s in (1, -1):
        sh = sk.chain(chest, [V(0.12 * s, -0.17, 0.58)], [0.07])[-1]
        # Forelimb: shoulder blade, upper arm back to the elbow, a long forearm down and
        # forward to the wrist, a splayed hand.
        fore = sk.chain(sh, [V(0.16 * s, -0.15, 0.51), V(0.17 * s, -0.11, 0.42), V(0.19 * s, -0.05, 0.32), V(0.185 * s, -0.11, 0.25),
                      V(0.18 * s, -0.2, 0.15), V(0.17 * s, -0.27, 0.07), V(0.17 * s, -0.32, 0.03)],
                 [0.068, 0.056, 0.044, 0.046, 0.03, 0.026, 0.038], step=0.03)
        paws.append(sk.fingers(fore[-1], V(0, -1, -0.1), 3, 0.026, 0.07, 0.014, curl=0.35))
        hip = sk.chain(pelvis, [V(0.12 * s, 0.38, 0.48)], [0.085])[-1]
        # Hind leg: a heavy thigh forward to the knee, a long shank back to a high hock,
        # then down to the foot.
        hind = sk.chain(hip, [V(0.155 * s, 0.32, 0.4), V(0.18 * s, 0.2, 0.28), V(0.175 * s, 0.27, 0.23), V(0.17 * s, 0.38, 0.17),
                       V(0.17 * s, 0.46, 0.12), V(0.16 * s, 0.38, 0.035), V(0.16 * s, 0.3, 0.025)],
                 [0.098, 0.058, 0.05, 0.034, 0.03, 0.034, 0.025], step=0.03)
        paws.append(sk.fingers(hind[-1], V(0, -1, 0), 2, 0.026, 0.05, 0.013, curl=0.2))
    sk.chain(pelvis, [V(0, 0.5, 0.49), V(0, 0.66, 0.43), V(0, 0.8, 0.34), V(0, 0.9, 0.26)], [0.06, 0.04, 0.025, 0.008])
    c.body(sk, 5600, lumps=0.024, seed=2.0)
    # Jaw and teeth.
    c.curve("Chitin", V(0, -0.5, 0.5), V(0, -0.76, 0.42), V(0, 0, -0.025), 0.03, 0.012)
    for s in (1, -1):
        for k in range(3):
            y = -0.62 - k * 0.05
            c.curve("Claw", V(0.025 * s, y, 0.455 - k * 0.012), V(0.027 * s, y - 0.01, 0.42 - k * 0.012), V(0, 0, 0), 0.007, 0.001)

    for p in paws:
        c.tip_claws(p, 0.045, 0.011)
    # Chitin down the LEFT side of the back only: overlapping plates, then three hooked
    # spines over the right shoulder — the asymmetric back.
    for k, (y, z) in enumerate([(0.32, 0.6), (0.2, 0.645), (0.07, 0.69), (-0.06, 0.71), (-0.18, 0.7)]):
        c.plate("Chitin", V(0.05, y, z), (0.07, 0.07, 0.022), rot_z=0.3 * (k % 2) - 0.15)
        c.curve("Chitin", V(0.05, y + 0.04, z + 0.01), V(0.06, y - 0.07, z + 0.05), V(0, 0, 0.012), 0.016, 0.003)
    for k, (y, h) in enumerate([(-0.12, 0.13), (-0.2, 0.17), (-0.28, 0.11)]):
        a = V(-0.07, y, 0.68)
        c.curve("Chitin", a, a + V(-0.05, 0.08, h), V(0, 0.03, 0), 0.02, 0.002)
    # Vertebrae along the neck; slit eyes set back on the skull.
    for k in range(3):
        a = V(0, -0.3 - k * 0.08, 0.66 - k * 0.02)
        c.curve("Chitin", a, a + V(0, 0.03, 0.045), V(0, 0, 0), 0.014, 0.002)
    c.eye(V(0.052, -0.57, 0.56), (0.008, 0.02, 0.006))
    c.eye(V(-0.052, -0.57, 0.56), (0.008, 0.02, 0.006))


# --------------------------------------------------------------------------------------
# C. THE WRETCHED
# --------------------------------------------------------------------------------------

def wretched(c):
    sk = Skeleton()
    pelvis = sk.node(V(0.03, 0.05, 0.6), 0.095)
    # The spine twists to the creature's right and folds forward under a lump of growth.
    back = sk.chain(pelvis, [V(0.01, 0.05, 0.72), V(-0.03, 0.02, 0.84), V(-0.06, -0.04, 0.95), V(-0.06, -0.1, 1.01)],
                    [0.09, 0.1, 0.115, 0.1])
    top = back[-1]
    hump = sk.chain(back[2], [V(-0.12, 0.04, 1.02)], [0.09])[-1]
    # The head lolls to the side, small and low on a thick neck.
    sk.chain(top, [V(-0.09, -0.19, 1.06), V(-0.13, -0.26, 1.05), V(-0.16, -0.33, 1.02)], [0.055, 0.075, 0.05], step=0.03)
    # Right (-x) shoulder heaved high and swollen; left low and narrow.
    sh_r = sk.chain(top, [V(-0.22, -0.08, 1.09)], [0.085])[-1]
    sh_l = sk.chain(top, [V(0.15, -0.12, 0.9)], [0.055])[-1]
    # The left arm hangs too long and drags its knuckles; the right is short, withered,
    # held up against the chest.
    long_arm = sk.chain(sh_l, [V(0.2, -0.12, 0.84), V(0.25, -0.11, 0.74), V(0.31, -0.09, 0.6), V(0.32, -0.13, 0.5),
                    V(0.325, -0.2, 0.34), V(0.33, -0.27, 0.18), V(0.33, -0.31, 0.1), V(0.33, -0.33, 0.06)],
             [0.05, 0.046, 0.04, 0.044, 0.034, 0.026, 0.046, 0.04], step=0.03)
    short_arm = sk.chain(sh_r, [V(-0.3, -0.06, 0.99), V(-0.34, -0.04, 0.88), V(-0.28, -0.16, 0.87), V(-0.21, -0.22, 0.88)],
             [0.055, 0.042, 0.032, 0.034], step=0.03)
    # Legs of two lengths: the right more bent, the stance off balance.
    hl = sk.chain(pelvis, [V(0.12, 0.06, 0.58)], [0.07])[-1]
    leg_l = sk.chain(hl, [V(0.15, -0.02, 0.46), V(0.16, -0.08, 0.33), V(0.14, 0.0, 0.2), V(0.13, 0.06, 0.08), V(0.13, -0.08, 0.03)],
             [0.06, 0.042, 0.032, 0.03, 0.035], step=0.035)
    hr = sk.chain(pelvis, [V(-0.07, 0.06, 0.56)], [0.07])[-1]
    leg_r = sk.chain(hr, [V(-0.13, -0.03, 0.46), V(-0.18, -0.12, 0.36), V(-0.17, -0.02, 0.22), V(-0.15, 0.07, 0.1), V(-0.15, -0.06, 0.03)],
             [0.06, 0.045, 0.034, 0.03, 0.035], step=0.035)
    big = sk.fingers(long_arm[-1], V(0, -1, -0.15), 4, 0.026, 0.12, 0.015, curl=0.3)
    small = sk.fingers(short_arm[-1], V(0.6, -1, -0.4), 3, 0.018, 0.06, 0.01, curl=0.8)
    toes = sk.fingers(leg_l[-1], V(0, -1, 0), 2, 0.03, 0.05, 0.012, curl=0.2) \
        + sk.fingers(leg_r[-1], V(0, -1, 0), 2, 0.03, 0.05, 0.012, curl=0.2)
    c.body(sk, 6000, lumps=0.026, seed=3.0)
    # Bone breaking through: from the swollen shoulder, down the spine, out of the long
    # forearm; exposed ribs on the low side.
    for a, d, r in [(V(-0.25, -0.05, 1.15), V(-0.08, 0.04, 0.16), 0.03), (V(-0.2, 0.0, 1.16), V(0.0, 0.08, 0.13), 0.026),
                    (V(-0.28, -0.1, 1.1), V(-0.12, -0.02, 0.06), 0.022), (V(-0.12, 0.1, 1.06), V(-0.02, 0.12, 0.1), 0.028),
                    (V(-0.04, 0.09, 0.92), V(0.0, 0.11, 0.06), 0.02), (V(0.34, -0.1, 0.52), V(0.09, 0.05, 0.02), 0.016)]:
        c.curve("Chitin", a, a + d, V(0, 0, 0.015), r, 0.002)
    c.plate("Chitin", V(-0.13, 0.08, 1.02), (0.07, 0.06, 0.05))
    for k in range(4):
        z = 0.88 - k * 0.055
        c.curve("Chitin", V(0.06, -0.15 + k * 0.01, z), V(0.12, -0.02, z - 0.02), V(0.035, -0.04, 0), 0.01, 0.006)
    c.tip_claws(big, 0.075, 0.013)
    c.tip_claws(small, 0.035, 0.008)
    c.tip_claws(toes, 0.035, 0.009)
    # Small, uneven eyes, and a third one where it should not be.
    c.eye(V(-0.13, -0.335, 1.06), (0.014, 0.008, 0.01))
    c.eye(V(-0.195, -0.31, 1.05), (0.009, 0.007, 0.007))
    c.eye(V(-0.165, -0.33, 1.1), (0.006, 0.006, 0.005))


CONCEPTS = {"shadow_hollow": hollow, "shadow_feral": feral, "shadow_wretched": wretched}


def main():
    os.makedirs(EXPORT_DIR, exist_ok=True)
    os.makedirs(os.path.dirname(SOURCE_PATH), exist_ok=True)
    root = mk.scene_setup(COLLECTION)
    for i, (name, build) in enumerate(CONCEPTS.items()):
        coll = bpy.data.collections.new(f"SC_{name}")
        root.children.link(coll)
        c = Creature(coll, name)
        build(c)
        c.finish()
        for o in c.objs:
            o.location.x = i * 1.5
    bpy.ops.wm.save_as_mainfile(filepath=SOURCE_PATH)
    print(f"SHADOW_CONCEPTS_OK {len(CONCEPTS)} -> {EXPORT_DIR}")


if __name__ == "__main__":
    main()
