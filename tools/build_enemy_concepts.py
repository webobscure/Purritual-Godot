"""
ENEMY CONCEPTS — Stage D13-A visual exploration. NOT production models.

Run headless:
    blender --background --python tools/build_enemy_concepts.py

Twelve static blockouts: three visual directions for the four regular enemies that exist
in the code (scripts/enemy/enemy_registry.gd). Nothing in the game loads them; the dev
preview (scenes/dev/enemy_concepts_preview.tscn) and its test do.

  imp_*   A. IMPISH DEMONS      mischievous imps: big heads, horns, glowing eyes
  ab_*    B. RITUAL ABERRATIONS corrupted ritual energy: floating, asymmetric, sigils
  min_*   C. CURSED MINIONS     servants of a rival cult: sacks, robes, mittens, a bell

  *_shadow  Shadow Creature   melee chaser (wind-up, one blow in an arc)    ~1.15 m
  *_fast    Fast Shadow       lunger (aimed line, 3.5 m dash)               low and long
  *_caster  Skeleton Cultist  ranged (keeps 6.8 m, staff orb swells, shoots) ~1.35 m
  *_thief   Tiny Demon        cat thief (grabs loose cats, knocks carried)  ~0.7 m

Built like the cultist (tools/build_cultist_proto.py) and with tools/meshkit.py: lofted
ring sections and swept tubes, one subdivision on the organic volumes, one object per
material after a merge. Every material is named by its ROLE (EC_Skin, EC_Bone, ...); the
Godot view replaces each with one shared game material per role, so a crowd batches
(docs/art/PURRITUAL_ART_DIRECTION.md: shared materials, no light per enemy). Blender is +Z
up and the enemies face -Y; the glTF exporter converts to +Y up.
"""

import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import meshkit as mk

COLLECTION = "GEN_EnemyConcepts"
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASE = os.path.join(HERE, "assets/models/enemy_concepts")
SOURCE_PATH = os.path.join(BASE, "source/enemy_concepts.blend")
EXPORT_DIR = os.path.join(BASE, "export")

# Role colours, for viewers of the GLB; the game's materials come from the Godot view.
ROLES = {
    "Skin": "2a1f45", "SkinDeep": "18122b", "Red": "a82640", "Bone": "cdbf9c",
    "Cloth": "261d33", "Burlap": "6a5338", "Horn": "3a2c4a", "Metal": "7d7280",
    "Ember": "ff8a2b", "Core": "b86bff", "Teal": "64ffcf",
    "EyeHostile": "ff4f6d", "EyeTeal": "64ffcf", "EyeAmber": "ffc85c",
}
GLOWING = {"Ember", "Core", "Teal", "EyeHostile", "EyeTeal", "EyeAmber"}


def V(x, y, z):
    return Vector((x, y, z))


class Model:
    """One concept: parts collected by material, cleaned, merged per material, exported."""

    def __init__(self, coll, name):
        self.coll = coll
        self.name = name
        self.objs = []

    def _obj(self, mat, bm, subd):
        me = bpy.data.meshes.new(f"EC_{self.name}_{mat}_{len(self.objs)}")
        bm.to_mesh(me)
        bm.free()
        obj = bpy.data.objects.new(me.name, me)
        self.coll.objects.link(obj)
        obj.data.materials.append(material(mat))
        if subd > 0:
            m = obj.modifiers.new("Subsurf", "SUBSURF")
            m.levels = subd
            m.render_levels = subd
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.modifier_apply(modifier=m.name)
        self.objs.append(obj)
        return obj

    # --- primitives -------------------------------------------------------------------

    def ell(self, mat, c, r, rings=8, seg=12, subd=0):
        bm = bmesh.new()
        res = bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
        for v in res["verts"]:
            v.co = Vector((v.co.x * r[0], v.co.y * r[1], v.co.z * r[2])) + c
        return self._obj(mat, bm, subd)

    def pair_ell(self, mat, c, r, **kw):
        for s in (-1, 1):
            self.ell(mat, V(c.x * s, c.y, c.z), r, **kw)

    def vloft(self, mat, sections, ring=16, subd=1, x=0.0, y=0.0):
        """Vertical loft: sections (z, radius_x, radius_y[, dy])."""
        bm = bmesh.new()
        secs = [(V(x, y + (s[3] if len(s) > 3 else 0.0), s[0]), s[1], s[2]) for s in sections]
        mk.loft(bm, secs, axis="z", ring_count=ring)
        return self._obj(mat, bm, subd)

    def hloft(self, mat, sections, ring=14, subd=1):
        """Lengthwise loft along Y: sections (y, half_width_x, half_height_z, z)."""
        bm = bmesh.new()
        secs = [(V(0.0, s[0], s[3]), s[1], s[2]) for s in sections]
        mk.loft(bm, secs, axis="y", ring_count=ring)
        return self._obj(mat, bm, subd)

    def tube(self, mat, pts, radii, ring=8, closed=False, subd=0, flat=1.0):
        """A round tube along `pts`, its radius per point; `flat` squashes the section."""
        bm = bmesh.new()
        n = len(pts)
        rr = radii if isinstance(radii, list) else [radii] * n
        frames = _frames(pts)
        rings = []
        for i, p in enumerate(pts):
            t, nn, b = frames[i]
            rings.append([bm.verts.new(p + b * math.cos(math.tau * k / ring) * rr[i]
                                       + nn * math.sin(math.tau * k / ring) * rr[i] * flat) for k in range(ring)])
        pairs = list(zip(rings[:-1], rings[1:]))
        if closed:
            pairs.append((rings[-1], rings[0]))
        for ra, rb in pairs:
            for k in range(ring):
                j = (k + 1) % ring
                bm.faces.new((ra[k], ra[j], rb[j], rb[k]))
        if not closed:
            mk.cap(bm, list(reversed(rings[0])), pts[0])
            mk.cap(bm, rings[-1], pts[-1])
        return self._obj(mat, bm, subd)

    def pair_tube(self, mat, pts, radii, **kw):
        for s in (-1, 1):
            self.tube(mat, [V(p.x * s, p.y, p.z) for p in pts], radii, **kw)

    def circle(self, mat, centre, radius, thickness, axis="z", tilt=0.0, ring=6, count=24):
        """A closed ring (halo, collar, rope) around `centre`, in the plane normal to `axis`."""
        pts = []
        for k in range(count):
            a = math.tau * k / count
            if axis == "z":
                p = V(math.cos(a) * radius, math.sin(a) * radius, math.sin(a) * radius * math.tan(tilt))
            else:   # around Y: a collar round a lengthwise body
                p = V(math.cos(a) * radius, 0.0, math.sin(a) * radius)
            pts.append(centre + p)
        return self.tube(mat, pts, thickness, ring=ring, closed=True)

    # --- finish -----------------------------------------------------------------------

    def finish(self):
        mk.cleanup(self.objs)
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
            m.name = f"EC_{self.name}_{name.replace('EC_', '')}"
            m.data.name = m.name
            merged.append(m)
        self.objs = merged
        tris = 0
        pts = []
        for o in merged:
            o.data.calc_loop_triangles()
            tris += len(o.data.loop_triangles)
            pts += [o.matrix_world @ v.co for v in o.data.vertices]
        lo = min(p.z for p in pts)
        hi = max(p.z for p in pts)
        ys = [p.y for p in pts]
        xs = [abs(p.x) for p in pts]
        print(f"CONCEPT {self.name:<12} tris {tris:5d}  height {hi:.2f} (from {lo:+.2f})  "
              f"length {max(ys) - min(ys):.2f}  width {2 * max(xs):.2f}  parts {len(merged)}")
        bpy.ops.object.select_all(action="DESELECT")
        for o in merged:
            o.select_set(True)
        path = os.path.join(EXPORT_DIR, f"{self.name}.glb")
        bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", use_selection=True, export_apply=True,
            export_yup=True, export_animations=False, export_skins=False, export_morph=False,
            export_cameras=False, export_lights=False)
        return tris


def _frames(points):
    tangents = []
    for i in range(len(points)):
        a = points[max(i - 1, 0)]
        b = points[min(i + 1, len(points) - 1)]
        tangents.append((b - a).normalized())
    n = tangents[0].cross(V(0, 0, 1)).cross(tangents[0])
    if n.length < 1e-6:
        n = tangents[0].cross(V(1, 0, 0))
    n.normalize()
    out = []
    for i, t in enumerate(tangents):
        if i > 0:
            n = n - t * n.dot(t)
            if n.length < 1e-6:
                n = t.orthogonal()
            n.normalize()
        out.append((t, n, t.cross(n).normalized()))
    return out


def material(role):
    name = f"EC_{role}"
    hexcol = ROLES[role]
    col = tuple(int(hexcol[i:i + 2], 16) / 255.0 for i in (0, 2, 4)) + (1.0,)
    return mk.material(name, col, 0.8, emission=col if role in GLOWING else None,
                       emission_strength=2.0 if role in GLOWING else 0.0, srgb=True)


# --------------------------------------------------------------------------------------
# A. IMPISH DEMONS
# --------------------------------------------------------------------------------------

def imp_shadow(m):
    """Gloom Imp — the horde's melee chaser: a pot-bellied imp with a head too big for it."""
    m.vloft("Skin", [(0.05, 0.22, 0.20), (0.18, 0.31, 0.28), (0.36, 0.33, 0.30), (0.52, 0.27, 0.25), (0.64, 0.17, 0.16)])
    m.ell("Skin", V(0, -0.03, 0.84), (0.31, 0.28, 0.27), rings=10, seg=16, subd=1)
    m.pair_tube("Horn", [V(0.15, 0.0, 1.02), V(0.25, 0.04, 1.13), V(0.27, 0.11, 1.22), V(0.23, 0.17, 1.28)], [0.06, 0.045, 0.025, 0.006])
    m.pair_ell("EyeHostile", V(0.115, -0.27, 0.87), (0.07, 0.03, 0.055))
    m.tube("Core", [V(-0.1, -0.285, 0.73), V(0.0, -0.305, 0.70), V(0.1, -0.285, 0.73)], 0.013)
    m.pair_tube("Skin", [V(0.28, -0.02, 0.50), V(0.38, -0.08, 0.38), V(0.40, -0.14, 0.28)], [0.07, 0.06, 0.055])
    m.pair_ell("Skin", V(0.40, -0.15, 0.24), (0.075, 0.075, 0.065))
    m.pair_ell("Horn", V(0.13, -0.05, 0.045), (0.10, 0.13, 0.05))
    m.tube("Skin", [V(0, 0.27, 0.2), V(0, 0.42, 0.17), V(0, 0.55, 0.27), V(0, 0.58, 0.4)], [0.05, 0.035, 0.025, 0.015])
    m.ell("Horn", V(0, 0.58, 0.46), (0.07, 0.02, 0.08))
    m.ell("Core", V(0, -0.305, 0.36), (0.08, 0.02, 0.08))


def imp_fast(m):
    """Skitter Imp — the lunger: low and long, horns swept back like a held breath."""
    m.hloft("SkinDeep", [(-0.32, 0.12, 0.12, 0.40), (-0.18, 0.18, 0.17, 0.40), (0.0, 0.20, 0.18, 0.38), (0.2, 0.16, 0.15, 0.36), (0.36, 0.10, 0.10, 0.34)])
    m.ell("SkinDeep", V(0, -0.47, 0.44), (0.17, 0.2, 0.15), rings=10, seg=14, subd=1)
    m.pair_tube("Horn", [V(0.08, -0.5, 0.55), V(0.12, -0.38, 0.63), V(0.13, -0.22, 0.66), V(0.12, -0.08, 0.64)], [0.045, 0.035, 0.02, 0.005])
    m.pair_ell("EyeTeal", V(0.09, -0.635, 0.47), (0.055, 0.022, 0.035))
    for y0, y1 in ((-0.25, -0.38), (0.2, 0.26)):
        m.pair_tube("SkinDeep", [V(0.14, y0, 0.36), V(0.23, (y0 + y1) * 0.5, 0.2), V(0.2, y1, 0.03)], [0.05, 0.045, 0.04])
    m.tube("SkinDeep", [V(0, 0.4, 0.34), V(0, 0.65, 0.3), V(0, 0.88, 0.22), V(0, 1.0, 0.12)], [0.06, 0.04, 0.025, 0.01])
    m.ell("Horn", V(0, 1.04, 0.1), (0.06, 0.07, 0.02))
    for y in (-0.15, 0.0, 0.15):
        m.tube("Horn", [V(0, y, 0.53), V(0, y + 0.07, 0.63)], [0.03, 0.003])


def imp_caster(m):
    """Hex Imp — the shooter: a lanky imp in a ragged skirt, a bone mask, ram horns, a staff."""
    m.vloft("Cloth", [(0.02, 0.30, 0.28), (0.25, 0.26, 0.24), (0.5, 0.21, 0.19), (0.64, 0.19, 0.17)])
    m.vloft("Skin", [(0.6, 0.18, 0.16), (0.76, 0.21, 0.17), (0.9, 0.16, 0.15)])
    m.ell("Skin", V(0, -0.01, 1.04), (0.2, 0.19, 0.18), rings=10, seg=14, subd=1)
    m.ell("Bone", V(0, -0.12, 1.03), (0.17, 0.09, 0.15), rings=8, seg=12, subd=1)
    m.pair_tube("Horn", [V(0.12, 0.0, 1.16), V(0.24, 0.03, 1.24), V(0.32, 0.09, 1.21), V(0.33, 0.13, 1.11), V(0.28, 0.1, 1.04)],
                [0.055, 0.045, 0.035, 0.025, 0.01])
    m.pair_ell("EyeTeal", V(0.07, -0.205, 1.05), (0.04, 0.02, 0.03))
    m.tube("Skin", [V(0.18, -0.02, 0.85), V(0.29, -0.1, 0.86)], 0.05)
    m.ell("Skin", V(0.3, -0.12, 0.86), (0.065, 0.06, 0.06))
    m.tube("Skin", [V(-0.18, 0.0, 0.84), V(-0.26, -0.04, 0.66)], 0.05)
    m.ell("Skin", V(-0.27, -0.05, 0.62), (0.06, 0.06, 0.06))
    m.tube("Horn", [V(0.3, -0.12, 0.02), V(0.3, -0.12, 1.33)], 0.025)
    m.ell("Teal", V(0.3, -0.12, 1.41), (0.09, 0.09, 0.09))
    m.tube("Skin", [V(0, 0.2, 0.3), V(0, 0.4, 0.12), V(0, 0.48, 0.06)], [0.04, 0.025, 0.012])


def imp_thief(m):
    """Snatch Imp — the cat thief: a red imp, all head and hands, an empty sack on its back."""
    m.vloft("Red", [(0.05, 0.14, 0.13), (0.16, 0.18, 0.16), (0.3, 0.17, 0.15), (0.38, 0.12, 0.11)])
    m.ell("Red", V(0, -0.02, 0.53), (0.22, 0.2, 0.19), rings=10, seg=14, subd=1)
    m.pair_tube("Ember", [V(0.11, 0.0, 0.68), V(0.17, 0.02, 0.77), V(0.18, 0.05, 0.85)], [0.045, 0.03, 0.006])
    m.pair_ell("EyeAmber", V(0.085, -0.19, 0.56), (0.055, 0.025, 0.045))
    m.pair_tube("Red", [V(0.17, -0.02, 0.33), V(0.28, -0.12, 0.26), V(0.3, -0.2, 0.2)], 0.04)
    m.pair_ell("Red", V(0.31, -0.25, 0.19), (0.1, 0.09, 0.07), rings=8, seg=12)
    m.ell("Burlap", V(0, 0.2, 0.32), (0.16, 0.12, 0.18), rings=10, seg=14)
    m.tube("Burlap", [V(0, 0.17, 0.48), V(0, 0.13, 0.56)], [0.05, 0.03])
    m.pair_ell("Horn", V(0.08, -0.03, 0.035), (0.07, 0.09, 0.04))
    m.tube("Red", [V(0, 0.12, 0.12), V(0, 0.3, 0.1), V(0, 0.38, 0.2)], [0.03, 0.02, 0.012])


# --------------------------------------------------------------------------------------
# B. RITUAL ABERRATIONS
# --------------------------------------------------------------------------------------

def ab_shadow(m):
    """Sigil Wisp — a drop of the ritual gone wrong: floats on a hem of tendrils, one big eye,
    a broken sigil ring round its middle."""
    m.vloft("Skin", [(0.2, 0.06, 0.06), (0.32, 0.2, 0.19), (0.5, 0.31, 0.29), (0.72, 0.32, 0.3), (0.9, 0.25, 0.23), (1.0, 0.12, 0.11), (1.05, 0.02, 0.02)])
    for k in range(5):
        a = math.tau * k / 5 + 0.3
        c, s = math.cos(a), math.sin(a)
        m.tube("Skin", [V(c * 0.2, s * 0.19, 0.36), V(c * 0.29, s * 0.27, 0.2), V(c * 0.24, s * 0.24, 0.05)], [0.07, 0.045, 0.01])
    m.circle("Core", V(0, 0, 0.6), 0.42, 0.02, tilt=0.18)
    m.ell("EyeHostile", V(0, -0.3, 0.78), (0.1, 0.03, 0.08))
    m.ell("EyeHostile", V(0.15, -0.255, 0.92), (0.045, 0.022, 0.038))
    m.pair_tube("Horn", [V(0.12, 0.0, 1.0), V(0.21, 0.02, 1.18)], [0.06, 0.004])


def ab_fast(m):
    """Rune Streak — a long low eel of shadow that hovers; three shards ride its back."""
    m.hloft("SkinDeep", [(-0.56, 0.1, 0.09, 0.33), (-0.42, 0.16, 0.13, 0.35), (-0.2, 0.18, 0.15, 0.35), (0.1, 0.15, 0.13, 0.31),
                         (0.4, 0.1, 0.09, 0.27), (0.7, 0.05, 0.05, 0.21), (0.95, 0.012, 0.012, 0.16)])
    for i, y in enumerate((-0.3, -0.05, 0.2)):
        m.tube("Core", [V(0, y, 0.52), V(0, y + 0.04, 0.72 - 0.05 * i)], [0.05, 0.004])
    m.pair_ell("EyeTeal", V(0.08, -0.585, 0.37), (0.045, 0.02, 0.03))
    m.pair_tube("SkinDeep", [V(0.14, -0.25, 0.27), V(0.2, -0.15, 0.12), V(0.17, 0.0, 0.05)], [0.05, 0.03, 0.006])


def ab_caster(m):
    """Spire — a floating stack of ritual stone around one eye; the shot gathers at its tip."""
    m.circle("Core", V(0, 0, 0.12), 0.25, 0.025)
    m.vloft("Skin", [(0.3, 0.12, 0.12), (0.45, 0.2, 0.2), (0.6, 0.14, 0.14)], ring=8, subd=0)
    m.vloft("Skin", [(0.68, 0.1, 0.1), (0.85, 0.23, 0.22), (1.02, 0.12, 0.12)], ring=10, subd=1)
    m.ell("EyeTeal", V(0, -0.215, 0.86), (0.075, 0.03, 0.06))
    m.tube("Horn", [V(0, 0, 1.08), V(0, 0, 1.32)], [0.09, 0.005], ring=6)
    m.ell("Teal", V(0, 0, 1.42), (0.08, 0.08, 0.08))
    for k in range(3):
        a = math.tau * k / 3 + 0.5
        m.ell("Bone", V(math.cos(a) * 0.36, math.sin(a) * 0.36, 0.86), (0.06, 0.06, 0.11))


def ab_thief(m):
    """Grasp — a hand that walks on its fingers, an eye on its back: what reaches for cats."""
    m.ell("Red", V(0, 0, 0.34), (0.2, 0.17, 0.12), rings=8, seg=14, subd=1)
    for x in (-0.15, -0.05, 0.05, 0.15):
        m.tube("Red", [V(x, -0.12, 0.32), V(x * 1.2, -0.28, 0.22), V(x * 1.3, -0.34, 0.04)], [0.045, 0.04, 0.03])
        m.ell("Horn", V(x * 1.3, -0.36, 0.025), (0.03, 0.04, 0.025))
    m.tube("Red", [V(0.2, 0.05, 0.38), V(0.3, 0.12, 0.5), V(0.32, 0.1, 0.62)], [0.05, 0.04, 0.03])
    m.tube("Red", [V(0, 0.15, 0.34), V(0, 0.32, 0.3), V(0, 0.45, 0.22)], [0.11, 0.08, 0.03])
    m.circle("Ember", V(0, 0.22, 0.33), 0.1, 0.018, axis="y")
    m.ell("EyeAmber", V(0, -0.02, 0.465), (0.08, 0.06, 0.035))
    m.pair_tube("Ember", [V(0.1, 0.06, 0.44), V(0.12, 0.09, 0.54)], [0.03, 0.003])


# --------------------------------------------------------------------------------------
# C. CURSED MINIONS
# --------------------------------------------------------------------------------------

def min_shadow(m):
    """Sack Servant — a rival cult's errand-body: a tied grain sack with a stitched grin."""
    m.vloft("Burlap", [(0.05, 0.24, 0.22), (0.2, 0.32, 0.3), (0.45, 0.33, 0.31), (0.7, 0.28, 0.26), (0.85, 0.17, 0.16), (0.93, 0.08, 0.08)])
    m.tube("Burlap", [V(0, 0, 0.92), V(0, 0, 1.0), V(0, 0.02, 1.1)], [0.04, 0.1, 0.02])
    m.circle("Cloth", V(0, 0, 0.93), 0.085, 0.02)
    m.pair_ell("EyeHostile", V(0.11, -0.285, 0.66), (0.06, 0.025, 0.05))
    m.tube("Cloth", [V(-0.12, -0.31, 0.5), V(0, -0.325, 0.47), V(0.12, -0.31, 0.5)], 0.013)
    for x in (-0.08, 0.0, 0.08):
        m.tube("Cloth", [V(x, -0.33, 0.44), V(x, -0.33, 0.53)], 0.008, ring=5)
    m.pair_tube("Burlap", [V(0.3, -0.02, 0.45), V(0.4, -0.06, 0.32)], 0.06)
    m.pair_ell("Cloth", V(0.41, -0.07, 0.28), (0.07, 0.07, 0.06))
    m.pair_ell("Cloth", V(0.12, -0.06, 0.04), (0.09, 0.12, 0.05))


def min_fast(m):
    """Errand Hound — a minion that runs on all fours, a collar and a bell at its throat."""
    m.hloft("SkinDeep", [(-0.3, 0.12, 0.12, 0.42), (-0.15, 0.17, 0.16, 0.42), (0.05, 0.17, 0.16, 0.4), (0.25, 0.13, 0.13, 0.38), (0.36, 0.08, 0.08, 0.38)])
    m.ell("SkinDeep", V(0, -0.46, 0.48), (0.15, 0.19, 0.14), rings=10, seg=14, subd=1)
    m.pair_tube("SkinDeep", [V(0.08, -0.45, 0.58), V(0.17, -0.3, 0.66), V(0.22, -0.15, 0.68)], [0.04, 0.025, 0.004])
    m.circle("Cloth", V(0, -0.33, 0.45), 0.14, 0.025, axis="y")
    m.ell("Metal", V(0, -0.37, 0.29), (0.045, 0.045, 0.045))
    m.pair_ell("EyeTeal", V(0.07, -0.625, 0.5), (0.045, 0.02, 0.03))
    m.ell("Cloth", V(0, 0.0, 0.58), (0.2, 0.3, 0.03), rings=6, seg=12)
    for y0, y1 in ((-0.22, -0.34), (0.2, 0.26)):
        m.pair_tube("SkinDeep", [V(0.13, y0, 0.38), V(0.2, (y0 + y1) * 0.5, 0.2), V(0.18, y1, 0.03)], [0.045, 0.04, 0.035])
    m.tube("SkinDeep", [V(0, 0.38, 0.4), V(0, 0.6, 0.45), V(0, 0.75, 0.42)], [0.04, 0.025, 0.006])


def min_caster(m):
    """Bone Acolyte — the rival cult's skeleton servant: dark robe, dog-skull mask, a lantern staff."""
    m.vloft("Cloth", [(0.02, 0.30, 0.28), (0.3, 0.25, 0.23), (0.6, 0.2, 0.18), (0.85, 0.17, 0.15), (0.95, 0.12, 0.11)])
    m.circle("Burlap", V(0, 0, 0.6), 0.2, 0.02)
    m.ell("Cloth", V(0, 0.04, 0.92), (0.23, 0.2, 0.08))
    m.ell("Bone", V(0, -0.02, 1.08), (0.16, 0.18, 0.16), rings=10, seg=14, subd=1)
    m.ell("Bone", V(0, -0.2, 1.03), (0.08, 0.12, 0.07), subd=1)
    m.pair_tube("Bone", [V(0.1, 0.02, 1.18), V(0.15, 0.06, 1.3)], [0.035, 0.004])
    m.pair_ell("EyeTeal", V(0.07, -0.16, 1.12), (0.035, 0.02, 0.03))
    m.tube("Bone", [V(0.17, -0.02, 0.84), V(0.29, -0.1, 0.86)], 0.03)
    m.tube("Bone", [V(-0.17, 0.0, 0.84), V(-0.24, -0.04, 0.64)], 0.03)
    m.tube("Horn", [V(0.3, -0.12, 0.02), V(0.3, -0.12, 1.3)], 0.025)
    m.tube("Metal", [V(0.3, -0.12, 1.31), V(0.3, -0.12, 1.36)], [0.06, 0.03])
    m.ell("Teal", V(0.3, -0.12, 1.43), (0.08, 0.08, 0.08))


def min_thief(m):
    """Pickpocket — a little red minion in a knitted cap, big mittens and an empty sack."""
    m.vloft("Cloth", [(0.06, 0.15, 0.14), (0.2, 0.18, 0.16), (0.34, 0.15, 0.14), (0.4, 0.1, 0.1)])
    m.ell("Red", V(0, -0.02, 0.52), (0.19, 0.18, 0.17), rings=10, seg=14, subd=1)
    m.vloft("Burlap", [(0.6, 0.19, 0.18), (0.7, 0.14, 0.13), (0.78, 0.05, 0.05)])
    m.ell("Burlap", V(0, 0.02, 0.81), (0.045, 0.045, 0.045))
    m.pair_tube("Ember", [V(0.12, 0.0, 0.64), V(0.19, 0.02, 0.73)], [0.035, 0.004])
    m.pair_ell("EyeAmber", V(0.08, -0.18, 0.54), (0.05, 0.022, 0.04))
    m.pair_tube("Red", [V(0.16, -0.02, 0.32), V(0.26, -0.12, 0.25), V(0.29, -0.16, 0.22)], 0.035)
    m.pair_ell("Burlap", V(0.3, -0.19, 0.21), (0.1, 0.09, 0.08), rings=8, seg=12)
    m.ell("Burlap", V(-0.14, 0.17, 0.48), (0.18, 0.14, 0.15), rings=10, seg=14)
    m.tube("Burlap", [V(-0.06, 0.12, 0.6), V(0.05, 0.05, 0.62)], [0.04, 0.03])
    m.pair_ell("Cloth", V(0.08, -0.03, 0.035), (0.07, 0.09, 0.04))


CONCEPTS = {
    "imp_shadow": imp_shadow, "imp_fast": imp_fast, "imp_caster": imp_caster, "imp_thief": imp_thief,
    "ab_shadow": ab_shadow, "ab_fast": ab_fast, "ab_caster": ab_caster, "ab_thief": ab_thief,
    "min_shadow": min_shadow, "min_fast": min_fast, "min_caster": min_caster, "min_thief": min_thief,
}


def main():
    os.makedirs(EXPORT_DIR, exist_ok=True)
    os.makedirs(os.path.dirname(SOURCE_PATH), exist_ok=True)
    root = mk.scene_setup(COLLECTION)
    total = {}
    for i, (name, build) in enumerate(CONCEPTS.items()):
        coll = bpy.data.collections.new(f"EC_{name}")
        root.children.link(coll)
        m = Model(coll, name)
        build(m)
        total[name] = m.finish()
        # Laid out in a row in the .blend, for a look in Blender; each GLB is at the origin.
        for o in m.objs:
            o.location.x = (i % 4) * 1.4
            o.location.y = (i // 4) * 1.8
    bpy.ops.wm.save_as_mainfile(filepath=SOURCE_PATH)
    print(f"ENEMY_CONCEPTS_OK {len(total)} models, tris {min(total.values())}-{max(total.values())} -> {EXPORT_DIR}")


if __name__ == "__main__":
    main()
