"""
THE GREAT ONE — procedural source model for PURRITUAL 3D.

Run headless:
    blender --background --python tools/build_great_one.py

The reference is a real cat: a cream and apricot longhair Scottish Fold, photographed by
the project's owner. In priority order, what the model has to get right:

  1. the sitting silhouette — a pear: a wide, fluffy base, narrowing to the chest
  2. the mane — a collar of fur wider than the head above it, so the face sits in a frame
  3. a round, wide head with a short, flat face
  4. ears folded forward and down, almost lost in the fur: bumps, never triangles
  5. big round copper-amber eyes, a small pink nose, permanently unimpressed
  6. an enormous plume of a tail, lying on the ground and curling round the body
  7. pale cream fur, near white on the chest, ruff, muzzle and paws; warm apricot on the
     back, crown and outer haunches — apricot, not ginger

The pipeline is shared with the common cat through `meshkit.py`: one lofted, connected
mesh with every limb extruded out of it, loops turned along each limb, limb membership
recorded per vertex, bone-heat weights with topology-based corrections, gates that fail
the build, and a shape freeze.

Scale: Scale.size_table() says great_one_height_m 4.6 and the 2D bodyRadius is 3 m, so
the model is built in metres at that size. Blender is +Z up and the boss faces -Y, the
same convention as the common cat; the glTF exporter converts to Godot's +Y up, and the
Godot model script turns it to face -Z exactly as CatModelView does.

L/R in bone names follow the common cat's convention: L is Blender -X. The striking paw
is FrontR, which after the turn lands on the same side as the placeholder's paw.
"""

import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import meshkit as mk

# --------------------------------------------------------------------------------------
# Configuration
# --------------------------------------------------------------------------------------

COLLECTION = "GEN_GreatOne"
OBJECT_PREFIX = "GreatOne"
MODEL_VERSION = "v1"

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASE = os.path.join(HERE, "assets/models/great_one")
SOURCE_PATH = os.path.join(BASE, "source/great_one.blend")
EXPORT_PATH = os.path.join(BASE, "export/great_one.glb")
FREEZE_PATH = os.path.join(BASE, "source/SHAPE_FREEZE.json")
SHAPE_TOLERANCE_M = 1e-4

# 48 keeps a face about 0.26 m wide at the hips and 0.2 m at the chest, so a 3x3 patch is
# a leg-sized footprint. 32 made the legs out of 2x2 patches: square table legs.
RING = 48
MAX_INFLUENCES = 4
FPS = 24

HEIGHT = 4.6                # Scale.size_table great_one_height_m
GROUND_Z = 0.0

# Read from the game's palette, not copied from it — the same route as the common cat.
# sRGB there, converted to linear on the way into Blender (`srgb=True` on every material).
# Pupil and catchlight are plain near-black and white, not palette colours.
PALETTE_PATH = os.path.join(HERE, "scripts/core/palette.gd")
_PALETTE = mk.read_godot_colours(PALETTE_PATH, ["GREAT_ONE_BODY", "GREAT_ONE_ACCENT",
                                                "GREAT_ONE_MUZZLE", "GREAT_ONE_NOSE",
                                                "GREAT_ONE_EYES"])
CREAM = _PALETTE["GREAT_ONE_BODY"]
APRICOT = _PALETTE["GREAT_ONE_ACCENT"]
PALE = _PALETTE["GREAT_ONE_MUZZLE"]
NOSE = _PALETTE["GREAT_ONE_NOSE"]
AMBER = _PALETTE["GREAT_ONE_EYES"]
DARK = (0.05, 0.035, 0.03, 1.0)
WHITE = (1.0, 1.0, 1.0, 1.0)

# The body, bottom to top: (height, forward offset, half-width, half-depth, front bulge).
# Rings lie in the horizontal plane; -Y is the front. The fifth value stretches only the
# FRONT half of a ring.
#
#   base      flat on the ground, already wide
#   haunches  the widest point: fur and folded back legs
#   chest     narrows, and the ruff starts to push forward
#   RUFF      bulges forward under the chin and flares at the cheeks — in front and at
#             the sides only. A first attempt widened the whole ring and read as a
#             snowman's step running round the back.
#   head      round, narrower than the cheek flare below it, so it sits IN the mane
BODY_SECTIONS = [
    (0.00, 0.35, 1.40, 1.30, 1.00),
    (0.12, 0.35, 1.88, 1.75, 1.00),
    (0.40, 0.33, 2.10, 1.95, 1.00),
    (0.85, 0.27, 2.12, 1.95, 1.00),
    (1.35, 0.18, 1.95, 1.78, 1.02),
    (1.80, 0.08, 1.72, 1.58, 1.08),
    (2.15, 0.00, 1.60, 1.42, 1.25),      # ruff starts to push forward
    (2.45, -0.12, 1.58, 1.08, 1.50),     # back of the neck dips; the ruff does not
    (2.70, -0.28, 1.60, 0.88, 1.70),     # cheek flare, ruff furthest forward
    (2.95, -0.34, 1.54, 1.00, 1.45),
    (3.20, -0.38, 1.44, 1.10, 1.18),     # the back of the head bulges past the neck
    (3.40, -0.40, 1.30, 1.10, 1.08),     # eye line, the head's widest
    # The crown is a true circle (r 1.27 m about the eye line). The first head tapered
    # early into a dome and the whole boss read as a seal.
    (3.62, -0.40, 1.24, 1.07, 1.00),
    (3.88, -0.40, 1.16, 1.00, 1.00),
    (4.10, -0.40, 1.03, 0.89, 1.00),
    (4.30, -0.40, 0.85, 0.73, 1.00),
    (4.46, -0.40, 0.63, 0.55, 1.00),
    (4.58, -0.40, 0.20, 0.18, 1.00),
]
EYE_Z = 3.42
EYE_X = 0.50

# The strike happens off FrontR; both front legs are built the same.
FRONT_LEGS = [("FrontL", -0.52), ("FrontR", 0.52)]
# Below the ruff, so the legs come out from under it the way they do in the photos.
LEG_TOP_Z = 1.78

LIMB_IDS = {"FrontL": 1, "FrontR": 2, "Tail": 3, "EarL": 4, "EarR": 5, "Jaw": 6}
LEG_OF_ID = {LIMB_IDS[tag]: tag for tag, _x in FRONT_LEGS}


# --------------------------------------------------------------------------------------
# Body
# --------------------------------------------------------------------------------------

def _densify(sections, max_gap):
    """
    Adds sections on the straight segment between neighbours until none is further than
    `max_gap` apart. The loft already draws those straight segments, so the silhouette is
    unchanged; what changes is that faces come out roughly square, which is what lets a
    small patch be a round limb footprint. Learned on the common cat, whose long strip
    faces turned four-face leg patches into slabs.
    """
    out = [sections[0]]
    for a, b in zip(sections[:-1], sections[1:]):
        steps = max(1, int(math.ceil((b[0] - a[0]) / max_gap)))
        for k in range(1, steps + 1):
            t = k / float(steps)
            out.append(tuple(a[i] + (b[i] - a[i]) * t for i in range(len(a))))
    return out


def stage_body():
    bm = bmesh.new()
    sections = [(Vector((0.0, y, z)), rx, ry, front)
                for z, y, rx, ry, front in _densify(BODY_SECTIONS, 0.16)]
    mk.loft(bm, sections, axis="z", ring_count=RING)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def _front_surface_y(z):
    """Where the front of the body is at height z, from the section table."""
    for a, b in zip(BODY_SECTIONS[:-1], BODY_SECTIONS[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / max(b[0] - a[0], 1e-6)
            y, ry, front = (a[i] + (b[i] - a[i]) * t for i in (1, 3, 4))
            return y - ry * front
    last = BODY_SECTIONS[-1]
    return last[1] - last[3] * last[4]


# --------------------------------------------------------------------------------------
# Face
# --------------------------------------------------------------------------------------

def stage_muzzle(bm):
    """Short and flat: this is a Fold's face, not a long feline snout."""
    z = 3.18
    anchor = Vector((0.0, _front_surface_y(z), z))
    # Wide and low: a cat's muzzle is two whisker pads, not a snout. Nine faces and a
    # long push made a beak.
    faces = mk.faces_nearest(bm, anchor, 16, axis=1, sign=-1.0, min_dot=0.5)
    if not faces:
        print("  WARNING: no muzzle faces found")
        return []
    _end, centres = mk.extrude_chain(bm, faces, limb_id=LIMB_IDS["Jaw"], round_loops=True, steps=[
        (Vector((0.0, -0.08, -0.02)), 0.98),
        (Vector((0.0, -0.05, -0.02)), 0.80),
    ])
    return centres


def stage_ears(bm):
    """
    Folded: a short rise, then forward and down, shrinking fast. The result is a rounded
    flap lying on the skull — the single most identifying feature, and the one most
    easily ruined by making it a triangle.
    """
    joints = {}
    for side, tag in ((-1.0, "L"), (1.0, "R")):
        anchor = Vector((side * 0.60, -0.48, 4.12))
        faces = mk.faces_nearest(bm, anchor, 4, axis=2, sign=1.0, min_dot=0.35, side=side)
        if not faces:
            print("  WARNING: no ear faces found for %s" % tag)
            continue
        _end, joints[tag] = mk.extrude_chain(bm, faces, limb_id=LIMB_IDS["Ear" + tag],
                                             round_loops=True, steps=[
            (Vector((side * 0.03, 0.0, 0.08)), 1.00),
            (Vector((side * 0.04, -0.15, 0.00)), 0.78),
            (Vector((side * 0.02, -0.08, -0.08)), 0.46),
        ])
    return joints


# --------------------------------------------------------------------------------------
# Front legs — short, white, feathered; the right one strikes
# --------------------------------------------------------------------------------------

def leg_steps(drop):
    """
    Out of the chest, then down to the ground. Seven loops so the shoulder, elbow and
    wrist each have geometry on both sides to bend across — the strike bends all three.
    """
    # The vertical fractions sum to exactly 1.0. They first summed to 0.9 and the paws
    # stood 0.3 m off the ground.
    return [
        (Vector((0.0, -0.22, -0.04)), 1.04),            # 1 shoulder, out of the chest
        (Vector((0.0, -0.04, -drop * 0.22)), 0.97),     # 2 upper arm
        (Vector((0.0, 0.00, -drop * 0.20)), 0.95),      # 3 elbow
        (Vector((0.0, 0.00, -drop * 0.22)), 0.93),      # 4 forearm
        (Vector((0.0, 0.00, -drop * 0.22)), 0.93),      # 5 wrist
        (Vector((0.0, -0.10, -drop * 0.14)), 1.34),     # 6 paw, oversized and pale
    ]


def stage_legs(bm):
    joints = {}
    for tag, x in FRONT_LEGS:
        side = -1.0 if x < 0.0 else 1.0
        anchor = Vector((x, _front_surface_y(LEG_TOP_Z), LEG_TOP_Z))
        faces = mk.faces_nearest(bm, anchor, 12, axis=1, sign=-1.0, min_dot=0.45, side=side)
        if not faces:
            print("  WARNING: no leg faces found for %s" % tag)
            continue
        patch = {v for f in faces for v in f.verts}
        top = sum((v.co for v in patch), Vector((0.0, 0.0, 0.0))) / len(patch)
        # Measured from the patch the leg actually grows from, less the shoulder's own
        # drop and half a paw, so the pad lands on the ground.
        # The paw loop tilts with its last step, so its low edge sits below its centre;
        # 0.18 m of clearance puts the pad, not the loop centre, on the ground.
        drop = (top.z - 0.04) - (GROUND_Z + 0.18)
        _end, joints[tag] = mk.extrude_chain(bm, faces, leg_steps(drop), limb_id=LIMB_IDS[tag],
                                             round_loops=True)
    return joints


# --------------------------------------------------------------------------------------
# Tail — the plume
# --------------------------------------------------------------------------------------

def tail_steps():
    """
    Out of the back, down onto the ground, then round the right flank toward the front.
    Thickest in the middle: a plume, not a rope.

    The plume is 1.3 m thick, so its centre has to ride at about its own radius. At
    first it ran at body-base height and dipped 0.3 m below the ground; grounding the
    model then lifted EVERYTHING by that much, and the boss hovered on its own tail.
    """
    return [
        (Vector((0.10, 0.55, 0.10)), 1.14),
        (Vector((0.45, 0.55, 0.06)), 1.18),
        (Vector((0.75, 0.25, 0.00)), 1.08),
        (Vector((0.60, -0.35, 0.00)), 1.00),
        (Vector((0.25, -0.70, 0.00)), 0.94),
        (Vector((0.00, -0.75, 0.02)), 0.86),
        (Vector((-0.10, -0.60, 0.04)), 0.62),
    ]


def stage_tail(bm):
    anchor = Vector((0.0, 0.28 + 1.92, 0.55))
    faces = mk.faces_nearest(bm, anchor, 16, axis=1, sign=1.0, min_dot=0.5)
    if not faces:
        print("  WARNING: no tail faces found")
        return []
    _end, centres = mk.extrude_chain(bm, faces, tail_steps(), limb_id=LIMB_IDS["Tail"],
                                     round_loops=True)
    return centres


def stage_finish_body(bm, coll):
    mesh = bpy.data.meshes.new(f"{OBJECT_PREFIX}_BodyMesh")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(mesh)
    bm.free()
    return mk.new_object("Body", mesh, coll, OBJECT_PREFIX)


# --------------------------------------------------------------------------------------
# Eyes, lids, nose — separate rigid parts
# --------------------------------------------------------------------------------------

def stage_face_parts(coll, muzzle):
    """
    Each eye is four parts: the amber eye, a dark pupil, a catchlight, and an upper LID
    of cream fur pushed down over the top third of it. The lid is the whole expression:
    without it the eyes read as surprised, with it they read as unimpressed.
    """
    objs = []

    def sphere(name, radius, location, scale, segments=20, rings=12):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings,
                                             radius=radius, location=location)
        obj = bpy.context.active_object
        obj.scale = scale
        mk.move_to(obj, coll, f"{OBJECT_PREFIX}_{name}")
        objs.append(obj)
        return obj

    face_y = _front_surface_y(EYE_Z)
    for side, tag in ((-1.0, "L"), (1.0, "R")):
        cx = side * EYE_X
        cy = face_y + 0.18
        # Big and round: in the photos the eyes are most of what the face is.
        sphere("Eye" + tag, 0.27, (cx, cy, EYE_Z), (1.0, 0.55, 1.0))
        sphere("Pupil" + tag, 0.15, (cx, cy - 0.125, EYE_Z - 0.01), (1.0, 0.45, 1.05))
        sphere("Catchlight" + tag, 0.045, (cx + side * 0.08, cy - 0.18, EYE_Z + 0.10),
               (1.0, 1.0, 1.0), segments=10, rings=6)
        # Upper lid: tilted down toward the nose, which is what makes it a scowl rather
        # than sleepiness.
        # Only the top quarter: the photos show round, open eyes. A deeper lid read as
        # angry, and the reference is unimpressed, not angry.
        lid = sphere("Lid" + tag, 0.30, (cx, cy - 0.02, EYE_Z + 0.21), (1.06, 0.62, 0.44))
        lid.rotation_euler = (0.0, side * math.radians(-14.0), 0.0)

    # On the muzzle's actual tip, read from the loop centres the extrusion recorded.
    tip = muzzle[-1] if muzzle else Vector((0.0, _front_surface_y(3.18) - 0.15, 3.18))
    sphere("Nose", 0.10, (tip.x, tip.y - 0.04, tip.z + 0.07), (1.3, 0.8, 0.75),
           segments=14, rings=8)
    return objs


FACE_BONES = {
    "EyeL": "Eye_L", "PupilL": "Eye_L", "CatchlightL": "Eye_L", "LidL": "Head",
    "EyeR": "Eye_R", "PupilR": "Eye_R", "CatchlightR": "Eye_R", "LidR": "Head",
    "Nose": "Jaw",
}


# --------------------------------------------------------------------------------------
# Materials and colouring
# --------------------------------------------------------------------------------------

def stage_materials():
    return {
        "cream": mk.material("Cream", CREAM, 0.92, prefix=OBJECT_PREFIX, srgb=True),
        "apricot": mk.material("Apricot", APRICOT, 0.92, prefix=OBJECT_PREFIX, srgb=True),
        "pale": mk.material("Pale", PALE, 0.94, prefix=OBJECT_PREFIX, srgb=True),
        "nose": mk.material("Nose", NOSE, 0.6, prefix=OBJECT_PREFIX, srgb=True),
        "eye": mk.material("Eye", AMBER, 0.2, emission=AMBER, emission_strength=0.6,
                           prefix=OBJECT_PREFIX, srgb=True),
        "pupil": mk.material("Pupil", DARK, 0.3, prefix=OBJECT_PREFIX, srgb=True),
        "spark": mk.material("Catchlight", WHITE, 0.05, emission=WHITE, emission_strength=1.5,
                             prefix=OBJECT_PREFIX, srgb=True),
    }


def stage_colour_body(body, mats):
    """
    Per-face colour, no texture (the model has no UVs). From the photos: near white on
    the chest, ruff, muzzle and paws; apricot on the back, the crown and the outside of
    the haunches; cream everywhere else. The tail is cream with an apricot top.
    """
    me = body.data
    me.materials.clear()
    for key in ("cream", "apricot", "pale"):
        me.materials.append(mats[key])
    limbs, _rings = mk.limb_of(body)

    for poly in me.polygons:
        c = poly.center
        n = poly.normal
        # A face where a limb meets the body has vertices from both; it belongs to
        # whichever owns most of them.
        ids = [limbs[i] for i in poly.vertices]
        limb = max(set(ids), key=ids.count)
        idx = 0
        if limb in (LIMB_IDS["FrontL"], LIMB_IDS["FrontR"], LIMB_IDS["Jaw"]):
            idx = 2
        elif limb == LIMB_IDS["Tail"]:
            idx = 1 if n.z > 0.55 else 0
        elif limb in (LIMB_IDS["EarL"], LIMB_IDS["EarR"]):
            idx = 1
        elif n.y < -0.45 and 1.3 < c.z < 3.0:
            idx = 2                                   # chest and ruff
        elif c.z > 3.88:
            # Crown: by height alone, so the edge runs along one ring loop of the head
            # (between the rows at z 3.82 and 3.94). It used to also need n.z > 0.45, and
            # the forehead's middle faces sit at exactly 0.45 while their neighbours sit
            # at 0.46 — the middle stayed cream two rows higher, a stepped notch.
            idx = 1                                   # crown
        elif n.y > 0.35 and 0.6 < c.z < 3.4:
            idx = 1                                   # back
        elif abs(n.x) > 0.75 and c.z < 1.3:
            idx = 1                                   # outer haunches
        poly.material_index = idx


def stage_colour_parts(objs, mats):
    for obj in objs:
        obj.data.materials.clear()
        n = obj.name
        if "Pupil" in n:
            key = "pupil"
        elif "Catchlight" in n:
            key = "spark"
        elif "Lid" in n:
            key = "cream"
        elif "Eye" in n:
            key = "eye"
        elif "Nose" in n:
            key = "nose"
        else:
            key = "cream"
        obj.data.materials.append(mats[key])


# --------------------------------------------------------------------------------------
# Armature
# --------------------------------------------------------------------------------------

ARM_NAME = OBJECT_PREFIX + "_Armature"
RIG_CHAIN = ["Root", "Hips", "Spine_01", "Spine_02", "Neck", "Head", "Jaw"]


def rig_layout(shift_z, joints):
    lift = Vector((0.0, 0.0, shift_z))

    def V(x, y, z):
        return Vector((x, y, z)) + lift

    def J(points):
        return [p + lift for p in points]

    bones = [
        ("Root", Vector((0.0, 0.0, 0.0)), V(0.0, 0.0, 0.6), None, False),
        ("Hips", V(0.0, 0.30, 0.30), V(0.0, 0.18, 1.20), "Root", True),
        ("Spine_01", V(0.0, 0.18, 1.20), V(0.0, 0.06, 1.85), "Hips", True),
        # The neck spans the ruff. A 0.4 m neck buried in the mane owned nothing — bone
        # heat gave all of it to the chest and the head on either side.
        ("Spine_02", V(0.0, 0.06, 1.85), V(0.0, -0.10, 2.40), "Spine_01", True),
        ("Neck", V(0.0, -0.10, 2.40), V(0.0, -0.34, 3.05), "Spine_02", True),
        ("Head", V(0.0, -0.34, 3.05), V(0.0, -0.40, 4.25), "Neck", True),
    ]

    jaw = J(joints["jaw"])
    bones.append(("Jaw", jaw[0], jaw[-1], "Head", True))
    for tag in ("L", "R"):
        ear = J(joints["ears"][tag])
        bones.append(("Ear_" + tag, ear[0], ear[-1], "Head", True))

    face_y = _front_surface_y(EYE_Z) + 0.18
    for side, tag in ((-1.0, "L"), (1.0, "R")):
        eye = V(side * EYE_X, face_y, EYE_Z)
        bones.append(("Eye_" + tag, eye, eye + Vector((0.0, -0.25, 0.0)), "Head", True))
        # Cheeks: the mane's flare. Their own bones so the mass can lag behind the head,
        # which is the cheapest way to sell weight on something this size.
        cheek = V(side * 0.85, -0.70, 2.75)
        bones.append(("Cheek_" + tag, cheek, cheek + Vector((side * 0.65, -0.10, -0.05)),
                      "Head", True))

    for tag, _x in FRONT_LEGS:
        leg = J(joints["legs"][tag])
        prefix = "Leg_" + tag
        # loops: 0 chest patch, 1 shoulder, 2 upper arm, 3 elbow, 4 forearm, 5 wrist, 6 paw
        bones.append((prefix + "_Upper", leg[0], leg[3], "Spine_02", True))
        bones.append((prefix + "_Lower", leg[3], leg[5], prefix + "_Upper", True))
        bones.append((prefix + "_Paw", leg[5], leg[6], prefix + "_Lower", True))

    # Where effects spawn on a strike. Non-deforming, a child of the paw so it follows
    # every clip, at the front of the pad rather than its centre.
    paw = J(joints["legs"]["FrontR"])
    tip = paw[6] + Vector((0.0, -0.32, -0.04))
    bones.append(("PawTip_R", tip, tip + Vector((0.0, -0.15, 0.0)), "Leg_FrontR_Paw", False))

    tail = J(joints["tail"])
    spans = ((0, 1), (1, 3), (3, 4), (4, 6), (6, 7))
    for i, (a, b) in enumerate(spans):
        name = "Tail_%02d" % (i + 1)
        parent = "Hips" if i == 0 else "Tail_%02d" % i
        bones.append((name, tail[a], tail[b], parent, True))
    return bones


# --------------------------------------------------------------------------------------
# Skinning
# --------------------------------------------------------------------------------------

def _rehome_limbs(obj):
    """
    Bone heat bleeds between neighbouring limbs. On this model the risk is a front leg's
    weight reaching the other leg across the chest, or the tail's reaching a leg where it
    curls past. Every vertex a limb grew keeps weights only from its own limb's bones and
    the body's — anything from another limb is moved to the nearest bone of its own.
    """
    limbs, _rings = mk.limb_of(obj)
    own_prefix = {LIMB_IDS["FrontL"]: "Leg_FrontL_", LIMB_IDS["FrontR"]: "Leg_FrontR_",
                  LIMB_IDS["Tail"]: "Tail_"}
    foreign_prefixes = ("Leg_FrontL_", "Leg_FrontR_", "Tail_")
    name_of = {vg.index: vg.name for vg in obj.vertex_groups}
    moved = 0
    for v in obj.data.vertices:
        own = own_prefix.get(limbs[v.index])
        if own is None:
            continue
        own_groups = [g for g in v.groups if name_of.get(g.group, "").startswith(own)]
        strays = [g for g in v.groups
                  if name_of.get(g.group, "").startswith(foreign_prefixes)
                  and not name_of.get(g.group, "").startswith(own)]
        if not strays:
            continue
        target = max(own_groups, key=lambda g: g.weight).group if own_groups else None
        spill = sum(g.weight for g in strays)
        for g in list(strays):
            obj.vertex_groups[g.group].remove([v.index])
        if target is not None:
            current = 0.0
            for g in v.groups:
                if g.group == target:
                    current = g.weight
            obj.vertex_groups[target].add([v.index], current + spill, "REPLACE")
        moved += 1
    return moved


PAW_LOOP_WEIGHTS = {5: 0.35, 6: 1.0}


def _assign_paws(obj):
    """Paw loop and pad from the loop tags, as on the common cat."""
    limbs, rings = mk.limb_of(obj)
    touched = 0
    for v in obj.data.vertices:
        tag = LEG_OF_ID.get(limbs[v.index])
        weight = PAW_LOOP_WEIGHTS.get(rings[v.index])
        if tag is None or weight is None:
            continue
        group_name = "Leg_%s_Paw" % tag
        group = obj.vertex_groups.get(group_name) or obj.vertex_groups.new(name=group_name)
        others = [(g.group, g.weight) for g in v.groups if g.group != group.index and g.weight > 0.0]
        total = sum(w for _i, w in others)
        if total > 1e-6:
            for index, old in others:
                obj.vertex_groups[index].add([v.index], old * (1.0 - weight) / total, "REPLACE")
        group.add([v.index], weight, "REPLACE")
        touched += 1
    return touched


TRUNK = ["Hips", "Spine_01", "Spine_02", "Neck", "Head"]


def _trunk_by_height(obj, layout):
    """
    Bone heat decides how much of each body vertex follows the trunk rather than a limb
    or a cheek; this then splits that trunk share among the spine bones smoothly by
    height, between the bones' midpoints.

    On a sitting body this deep, heat does not: Spine_02 runs 1.4 m behind the chest
    surface while the front legs' upper bones start ON it, so the legs took the chest,
    the neck took the ruff, and Spine_02 owned nothing at all. Twisting it in the windup
    would then have sheared the body at the joint instead of turning it.
    """
    ends = {name: (head, tail) for name, head, tail, _p, _d in layout}
    centres = [(name, (ends[name][0].z + ends[name][1].z) * 0.5) for name in TRUNK]
    limbs, _rings = mk.limb_of(obj)
    groups = {name: obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
              for name in TRUNK}
    index_to_trunk = {groups[name].index: name for name in TRUNK}

    def profile(z):
        if z <= centres[0][1]:
            return {centres[0][0]: 1.0}
        if z >= centres[-1][1]:
            return {centres[-1][0]: 1.0}
        for (a, za), (b, zb) in zip(centres[:-1], centres[1:]):
            if za <= z <= zb:
                t = (z - za) / max(zb - za, 1e-6)
                return {a: 1.0 - t, b: t}
        return {centres[-1][0]: 1.0}

    changed = 0
    for v in obj.data.vertices:
        if limbs[v.index] != mk.LIMB_BODY:
            continue
        share = sum(g.weight for g in v.groups if g.group in index_to_trunk)
        if share <= 1e-6:
            continue
        for name in TRUNK:
            groups[name].remove([v.index])
        for name, w in profile(v.co.z).items():
            if w > 1e-6:
                groups[name].add([v.index], share * w, "REPLACE")
        changed += 1
    return changed


def _ear_zone(obj):
    """
    Per side, the vertices an ear bone may weight: the ear itself (its extrusion's
    tagged loops) plus the one ring of skull vertices its base sits on. Found from the
    topology, so it is exact rather than a radius.
    """
    limbs, _rings = mk.limb_of(obj)
    zones = {}
    for side in ("L", "R"):
        ear_id = LIMB_IDS["Ear" + side]
        ear = {i for i, limb in enumerate(limbs) if limb == ear_id}
        base = set()
        for e in obj.data.edges:
            a, b = e.vertices
            if a in ear and b not in ear:
                base.add(b)
            elif b in ear and a not in ear:
                base.add(a)
        zones["Ear_" + side] = (ear, base)
    return zones


# How much of a base-ring vertex an ear may hold: enough for the base to bend with the
# ear, not so much that the skull around it is dragged.
EAR_BASE_MAX = 0.5


def _confine_face_bones(obj):
    """
    Two latent weighting faults the audit measured, fixed from the topology:

    * Ear_L/R held 142 body vertices each while an ear is 30. Bone heat had spread them
      over a broad patch of the crown, so turning an ear dragged the top of the skull.
      An ear bone now weights only its ear and, at most EAR_BASE_MAX, the ring of skull
      vertices the ear stands on.
    * Eye_L/R held 85 and 80 vertices of face skin. The eyes, pupils and catchlights are
      separate rigid objects bound to those bones; the skin around them is the head's. An
      eye bone now weights no body vertex at all.

    Whatever an ear or eye bone gives up goes to Head, the bone those regions belong to.
    """
    zones = _ear_zone(obj)
    head = obj.vertex_groups.get("Head") or obj.vertex_groups.new(name="Head")
    name_of = {vg.index: vg.name for vg in obj.vertex_groups}
    moved_ear = 0
    moved_eye = 0
    for v in obj.data.vertices:
        give = 0.0
        # Snapshot first: removing from v.groups while walking it shifts the elements
        # under the loop, and the first version of this pass edited the wrong groups.
        for index, weight in [(g.group, g.weight) for g in v.groups]:
            name = name_of.get(index, "")
            if weight <= 0.0:
                continue
            keep = weight
            if name in zones:
                ear, base = zones[name]
                if v.index in ear:
                    continue
                keep = min(weight, EAR_BASE_MAX) if v.index in base else 0.0
                if keep < weight:
                    moved_ear += 1
            elif name in ("Eye_L", "Eye_R"):
                keep = 0.0
                moved_eye += 1
            else:
                continue
            give += weight - keep
            if keep > 0.0:
                obj.vertex_groups[index].add([v.index], keep, "REPLACE")
            else:
                obj.vertex_groups[index].remove([v.index])
        if give > 0.0:
            # To Head when the vertex already has it or has room for it; otherwise to its
            # heaviest remaining group, so this pass never creates a fifth influence.
            groups = [(g.group, g.weight) for g in v.groups if g.weight > 0.0]
            has_head = any(index == head.index for index, _w in groups)
            if has_head or len(groups) < MAX_INFLUENCES:
                target = head.index
            else:
                target = max(groups, key=lambda item: item[1])[0]
            current = 0.0
            for index, weight in groups:
                if index == target:
                    current = weight
            obj.vertex_groups[target].add([v.index], current + give, "REPLACE")
    return moved_ear, moved_eye


def stage_skin(body, parts, arm, layout):
    heat = mk.heat_bind(body, arm)
    trunk = _trunk_by_height(body, layout)
    rehomed = _rehome_limbs(body)
    stripped = mk.enforce_sides(body, layout)
    paws = _assign_paws(body)
    ear_moved, eye_moved = _confine_face_bones(body)
    repaired = mk.repair_unweighted(body, layout)
    mk.tidy_weights(body, MAX_INFLUENCES)
    # Again after normalising: dropping a fifth influence and renormalising can lift an
    # ear's share of a base vertex back over EAR_BASE_MAX. Sums are preserved here.
    _confine_face_bones(body)
    for obj in parts:
        bone = FACE_BONES.get(obj.name[len(OBJECT_PREFIX) + 1:])
        if bone is None:
            print("  WARNING: no bone mapped for %s" % obj.name)
            continue
        mk.bind_rigid(obj, arm, bone)
    return [
        "weighting      %s" % ("bone heat" if heat else "distance fallback"),
        "corrections    %d trunk verts split by height, %d verts moved to their own limb,"
        " %d side-bleed verts stripped, %d paw verts weighted directly, %d repaired by distance"
        % (trunk, rehomed, stripped, paws, repaired),
        "face bones     %d skull verts released by the ears, %d face-skin verts released by"
        " the eyes" % (ear_moved, eye_moved),
    ]


def _face_bone_check(body):
    """Ear bones stay on their ear and its base ring; eye bones hold no body vertex."""
    def run():
        zones = _ear_zone(body)
        name_of = {vg.index: vg.name for vg in body.vertex_groups}
        failures = []
        stray = {"Ear_L": 0, "Ear_R": 0, "Eye_L": 0, "Eye_R": 0}
        for v in body.data.vertices:
            for g in v.groups:
                name = name_of.get(g.group, "")
                if g.weight <= 1e-4 or name not in stray:
                    continue
                if name in zones:
                    ear, base = zones[name]
                    if v.index in ear:
                        continue
                    if v.index in base and g.weight <= EAR_BASE_MAX + 1e-3:
                        continue
                stray[name] += 1
        for name, count in stray.items():
            if count:
                failures.append("%s weights %d body vertices outside its zone" % (name, count))
        return failures
    return run


def _limb_bleed_check(body):
    """Any weight from another limb's bones on a limb's own vertices fails the build."""
    def run():
        limbs, _rings = mk.limb_of(body)
        own_prefix = {LIMB_IDS["FrontL"]: "Leg_FrontL_", LIMB_IDS["FrontR"]: "Leg_FrontR_",
                      LIMB_IDS["Tail"]: "Tail_"}
        name_of = {vg.index: vg.name for vg in body.vertex_groups}
        counts = {}
        for v in body.data.vertices:
            own = own_prefix.get(limbs[v.index])
            if own is None:
                continue
            for g in v.groups:
                name = name_of.get(g.group, "")
                if g.weight > 1e-4 and name.startswith(("Leg_", "Tail_")) and not name.startswith(own):
                    counts[name] = counts.get(name, 0) + 1
        return ["%s weights %d vertices of another limb" % (n, c) for n, c in sorted(counts.items())]
    return run


# --------------------------------------------------------------------------------------
# Clips — one per BossModel state
# --------------------------------------------------------------------------------------
#
# The state names are BossModel's contract. Lengths are the gameplay numbers, so a clip
# played at its own length is already correct for phase 1; gameplay stretches the windup
# to the phase's telegraph through play_state(duration_ms), never by editing a clip.
#
# Only idle loops. Every other state is a one-shot that holds its last pose: a windup that
# looped would snap the paw back down just before the strike.

BREATH_S = 2.0 * math.pi / (0.0022 * 1000.0)     # Balance.BOSS_BREATH_RATE_PER_MS, ~2.856 s
TELEGRAPH_S = 0.950                                 # phase 1 telegraph_ms
RELEASE_S = 0.500                                   # PAW_RELEASE_MS
RECOVERY_S = 0.260                                  # PAW_RECOVERY_MS
HIT_S = 0.140                                       # BOSS_HIT_REACTION_MS
DEFEAT_S = 1.800                                    # BOSS_DEFEAT_COLLAPSE_MS


def f(seconds):
    return seconds * FPS


# The cocked pose, the contact pose and the follow-through, named once so the windup's
# last key, the release's first key and the recovery's first key cannot drift apart.
#
# Axes on the striking leg, measured rather than assumed: Upper X- lifts the paw forward
# and up toward the player; Upper Z- carries it outward (+X, its own side); Z+ carries it
# across the body. The first version had the strike going from inside to outside and
# ending HIGHER than it started — a pat in the air. A paw swipe is raised high and out,
# then raked across the front, low and forward, through the wedge the hitbox covers.
#
# The angles below were SOLVED, not tuned by eye: X and Z on the same bone interact, so
# hand-picked values kept landing the paw somewhere other than intended. A grid search
# over the striking leg's joints, run with the rest of each pose (the body twist, the
# lean) applied, for target paw positions — high and out for the cocked pose, across the
# front for contact — gave these. The paw tip travels 1.34 m between them; further
# across is out of reach for a leg that grows from the chest of a twisting body.
COCKED = [
    ("Leg_FrontR_Upper", "X", -80.0), ("Leg_FrontR_Upper", "Z", -65.0),
    ("Leg_FrontR_Lower", "X", 80.0), ("Leg_FrontR_Paw", "X", 30.0),
    ("Spine_02", "Y", -10.0), ("Spine_01", "X", -5.0), ("Neck", "X", -4.0),
    ("Ear_L", "X", -18.0), ("Ear_R", "X", -18.0),
    ("Tail_01", "Z", 6.0), ("Tail_02", "Z", 4.0),
]
CONTACT = [
    ("Leg_FrontR_Upper", "X", -30.0), ("Leg_FrontR_Upper", "Z", 45.0),
    ("Leg_FrontR_Lower", "X", 10.0), ("Leg_FrontR_Paw", "X", -18.0),
    ("Spine_02", "Y", 14.0), ("Spine_01", "X", 4.0), ("Neck", "X", 3.0),
    ("Ear_L", "X", -22.0), ("Ear_R", "X", -22.0),
    ("Tail_01", "Z", -14.0), ("Tail_02", "Z", -10.0),
]
FOLLOW = [
    ("Leg_FrontR_Upper", "X", -10.0), ("Leg_FrontR_Upper", "Z", 50.0),
    ("Leg_FrontR_Lower", "X", 0.0), ("Leg_FrontR_Paw", "X", -6.0),
    ("Spine_02", "Y", 9.0), ("Spine_01", "X", 2.0), ("Neck", "X", 2.0),
    ("Ear_L", "X", -12.0), ("Ear_R", "X", -12.0),
    ("Tail_01", "Z", -8.0), ("Tail_02", "Z", -6.0),
]
RELAXED = [
    ("Leg_FrontR_Upper", "X", 0.0), ("Leg_FrontR_Upper", "Z", 0.0),
    ("Leg_FrontR_Lower", "X", 0.0), ("Leg_FrontR_Paw", "X", 0.0),
    ("Spine_02", "Y", 0.0), ("Spine_01", "X", 0.0), ("Neck", "X", 0.0),
    ("Ear_L", "X", 0.0), ("Ear_R", "X", 0.0),
    ("Tail_01", "Z", 0.0), ("Tail_02", "Z", 0.0),
]

# --------------------------------------------------------------------------------------
# Chase — a heavy shuffle
# --------------------------------------------------------------------------------------
#
# A huge sitting cat with no hind legs shuffling after the player — not a walk. Judged
# from the game's own camera, which sees the boss from the front and above: a paw
# swinging forward and back is foreshortened to nothing there, and so is a vertical bob.
# What does read from that camera is the silhouette tilting, a paw rising on screen,
# and the head and tail arriving late. So the weight is made to SIT on each side (the
# roll lingers at its extremes instead of swinging through), the free paw lifts by
# folding at the elbow, the body drops onto each landing with a sharp bottom and a
# little squash, and the head and tail follow the body's roll a beat behind.
#
# In place: only rotations, a squash, and a vertical bob of Hips. The Hips bone leans
# 7.6 degrees, so the bob is split between its LOCY and LOCZ (0.991 and -0.132 of the
# rise) to come out exactly vertical. The boss's movement is GreatOne.drive(); this
# clip never feeds back into it. The cycle is slower than before (two steps in 1.17 s,
# not 1.0 s) — a slower cadence over the same ground speed is most of what "heavy" is.
#
# Axes measured on this rig: Hips Z+ rolls the body toward -X, putting the weight on the
# -X paw (FrontL); Leg Lower X+ folds the elbow and raises the paw; Spine/Neck Z tilt
# the chest and head the same way as the hips; Tail Z sweeps the tail along the ground;
# Cheek X+ lifts a cheek.

CHASE_FRAMES = 28
CHASE_ROLL = 7.0          # degrees; was 5, the lingering does more than the extra 2
CHASE_RISE = 0.05         # metres


def _signed_pow(x, p):
    return math.copysign(abs(x) ** p, x)


def _chase_roll(phase):
    return CHASE_ROLL * _signed_pow(math.cos(phase), 0.7)


def _chase_impact(phase):
    """1 at the moment the body drops onto a newly placed paw, 0 away from it."""
    return max(0.0, 1.0 - abs(math.cos(phase)) / 0.35) ** 2


def chase_keys():
    keys = []
    for frame in range(CHASE_FRAMES):
        phase = 2.0 * math.pi * frame / CHASE_FRAMES
        roll = _chase_roll(phase)
        rise = CHASE_RISE * abs(math.cos(phase))       # V-bottomed: lands hard, rounds over
        impact = _chase_impact(phase)
        late_impact = _chase_impact(phase - 0.35)
        # The free paw lifts as the weight arrives on the other one, a little ahead of it.
        lift_r = max(0.0, math.cos(phase + 0.35)) ** 1.5
        lift_l = max(0.0, -math.cos(phase + 0.35)) ** 1.5
        entries = [
            ("Hips", "Z", roll),
            ("Hips", "LOCY", 0.991 * rise), ("Hips", "LOCZ", -0.132 * rise),
            ("Spine_01", "X", 4.0),                       # leaning in, after the player
            ("Spine_01", "SCALEY", 1.0 - 0.025 * impact),
            ("Spine_01", "SCALEX", 1.0 + 0.012 * impact),
            ("Spine_01", "SCALEZ", 1.0 + 0.012 * impact),
            # The chest stays a little more upright than the hips; the head carries on
            # where the body WAS — 0.7 of the roll, 0.7 rad late.
            ("Spine_02", "Z", -0.25 * roll),
            ("Neck", "Z", 0.7 * _chase_roll(phase - 0.7) - 0.75 * roll),
            ("Neck", "X", 3.0 * late_impact - 1.0),       # a nod after each landing
            ("Leg_FrontR_Upper", "X", -16.0 * lift_r + 3.0 * lift_l),
            ("Leg_FrontR_Lower", "X", 32.0 * lift_r),
            ("Leg_FrontR_Paw", "X", 18.0 * lift_r),
            ("Leg_FrontL_Upper", "X", -16.0 * lift_l + 3.0 * lift_r),
            ("Leg_FrontL_Lower", "X", 32.0 * lift_l),
            ("Leg_FrontL_Paw", "X", 18.0 * lift_l),
            # A wave down the tail, each joint later than the last.
            ("Tail_01", "Z", 3.0 * math.cos(phase - 0.8)),
            ("Tail_02", "Z", 8.0 * math.cos(phase - 1.3)),
            ("Tail_03", "Z", 8.0 * math.cos(phase - 1.9)),
            ("Tail_04", "Z", 10.0 * math.cos(phase - 2.5)),
            # Cheeks: swing late with the roll, and drop a little after each landing.
            ("Cheek_L", "Z", 0.45 * _chase_roll(phase - 1.2)),
            ("Cheek_R", "Z", 0.45 * _chase_roll(phase - 1.2)),
            ("Cheek_L", "X", -4.0 * late_impact),
            ("Cheek_R", "X", -4.0 * late_impact),
        ]
        keys.append((frame, entries))
    return keys


CLIPS = {
    # A very large cat, bored. Breath at the 2D build's rate, the tail drifting, the
    # cheeks a beat behind the head.
    "idle": (f(BREATH_S), [
        (0, [("Spine_01", "SCALEX", 1.0), ("Spine_01", "SCALEZ", 1.0), ("Spine_01", "SCALEY", 1.0),
             ("Head", "Y", 0.0), ("Tail_03", "Z", 0.0), ("Tail_04", "Z", 0.0),
             ("Cheek_L", "Z", 0.0), ("Cheek_R", "Z", 0.0)]),
        (f(BREATH_S * 0.5), [("Spine_01", "SCALEX", 1.018), ("Spine_01", "SCALEZ", 1.018),
                             ("Spine_01", "SCALEY", 0.978),
                             ("Head", "Y", 3.0), ("Tail_03", "Z", 8.0), ("Tail_04", "Z", 12.0),
                             ("Cheek_L", "Z", -2.0), ("Cheek_R", "Z", 2.0)]),
    ]),
    # CHASE: a huge sitting cat with no hind legs shuffling after the player. Built by
    # chase_keys() above; see there.
    "chase": (CHASE_FRAMES, chase_keys()),
    # Ears flatten, the body twists away, the paw lifts and cocks. Held at the end: the
    # release starts from exactly this pose.
    "paw_swipe_windup": (f(TELEGRAPH_S), [
        (0, RELAXED),
        (f(TELEGRAPH_S * 0.55), [(b, c, v * 0.8) for b, c, v in COCKED]),
        (f(TELEGRAPH_S), COCKED),
    ], False),
    # Contact at 0.10 s, as in the placeholder and the 2D contract's frame 0.
    "paw_swipe_release": (f(RELEASE_S), [
        (0, COCKED),
        (f(0.10), CONTACT),
        (f(0.26), [(b, c, v * 1.12) for b, c, v in CONTACT]),
        (f(RELEASE_S), FOLLOW),
    ], False),
    "paw_swipe_recovery": (f(RECOVERY_S), [
        (0, FOLLOW),
        (f(RECOVERY_S), RELAXED),
    ], False),
    # 140 ms: a squash and a flinch.
    "hit": (f(HIT_S), [
        (0, [("Spine_01", "SCALEX", 1.0), ("Spine_01", "SCALEY", 1.0), ("Spine_01", "SCALEZ", 1.0),
             ("Head", "X", 0.0), ("Ear_L", "X", 0.0), ("Ear_R", "X", 0.0)]),
        (f(HIT_S * 0.4), [("Spine_01", "SCALEX", 1.06), ("Spine_01", "SCALEY", 0.92),
                          ("Spine_01", "SCALEZ", 1.06), ("Head", "X", 9.0),
                          ("Ear_L", "X", -26.0), ("Ear_R", "X", -26.0)]),
        (f(HIT_S), [("Spine_01", "SCALEX", 1.0), ("Spine_01", "SCALEY", 1.0),
                    ("Spine_01", "SCALEZ", 1.0), ("Head", "X", 0.0),
                    ("Ear_L", "X", 0.0), ("Ear_R", "X", 0.0)]),
    ], False),
    # 1800 ms: a heavy, slightly comic fall onto its side. Built below from curves, and
    # grounded by _ground_defeat() once the skin exists. Held at the end.
    "defeat": (f(DEFEAT_S), [], False),
}


# --------------------------------------------------------------------------------------
# Defeat — a sideways fall
# --------------------------------------------------------------------------------------
#
# The boss loses its balance, teeters, and goes over onto its side like a sack of flour:
# the body leads, the head, paws and tail come a beat behind, everything lands, bounces
# once, and lies still. Presentation only: the CharacterBody3D, its collider and every
# gameplay number stay where they are; only the skeleton moves.
#
# Axes, measured on this rig (tools: probe in Blender, not assumed):
#   Hips Z+       rolls the whole body toward -X (the side away from the tail)
#   Spine/Neck/Head Z+   tip the head further toward -X
#   Head X-       lifts the chin
#   Leg Upper X-  lifts a paw forward and up; FrontR Upper Z- carries its paw toward +X,
#                 which is UP once the body lies on its -X side
#   FrontL Upper Z-  tucks the underneath paw in during the fall
#   Tail_01/02 X+ lift the tail; it lies on the +X side, so it ends up on top
#   Tail_01 X- with Z+   drop it off that flank and swing it out, clear of the body
#   Tail_01 Z+    once the body is down, swings the tail back and DOWN off that top flank
#   Spine_01 SCALEX  the body's thickness, which is vertical once it lies on its side
#
# The resting pose is SOLVED on the deformed skin, not set by eye (scratch solver,
# measured against the ground the trunk lies on and against face-pair intersections
# between body regions, with the rest pose's own touching as the baseline):
#   head   Neck Z +13.5 and Head Z +9 beyond the first version: the head lay 0.41 m in
#          the air; 22.5 degrees more roll, split 60/40, puts its side on the ground
#   tail   it wraps the +X flank at rest, so after the fall it lay ON the body, 4 m up.
#          Spread down the chain (Tail_01 X 50, Y -22, Z 55; Tail_02 X -58, Y 20, Z 50;
#          Tail_03 X 53, Z 8; Tail_04 X 70) it comes down behind the haunch and the last
#          three joints rest at the rest pose's own height. All of it at the root alone
#          stretched the skin there 6x; spread out, 3.4x, inside the 4x gate
#   paws   the underneath paw lies on the ground in front, elbow and wrist a little
#          bent (Upper X -60, Z 40); the top paw cannot reach the ground without a
#          stiff, straight leg, so it lies stacked on the bottom one (Upper X -50, Z 45)
#
# Each channel is a list of (seconds, value, ease into that point). Times assume the
# 1.8 s collapse and are scaled to DEFEAT_S. The head is narrower than the haunches, so
# lying on its side the body's axis tilts head-down: the neck and head finish the roll
# that the hips alone cannot, and the head lands a beat after the body.

DEFEAT_CURVES = {
    # Teeter: a lean away, a lean toward, a catch — then over, accelerating.
    ("Hips", "Z"): [(0.0, 0.0, "io"), (0.15, -5.0, "out"), (0.32, 4.0, "io"), (0.44, -1.0, "io"),
                    (0.98, 92.0, "in"), (1.12, 84.0, "out"), (1.30, 90.0, "io"),
                    (1.45, 87.5, "io"), (1.62, 88.5, "io"), (1.80, 88.5, "io")],
    ("Spine_02", "Z"): [(0.0, 0.0, "io"), (0.15, 3.0, "io"), (0.32, -2.0, "io"), (0.70, -6.0, "io"),
                        (1.02, 8.0, "in"), (1.18, 2.0, "out"), (1.40, 6.0, "io"), (1.80, 6.0, "io")],
    ("Neck", "Z"): [(0.0, 0.0, "io"), (0.15, 4.0, "io"), (0.32, -3.0, "io"), (0.80, -14.0, "io"),
                    (1.05, 24.0, "in"), (1.20, 16.0, "out"), (1.40, 23.0, "io"), (1.80, 22.5, "io")],
    ("Head", "Z"): [(0.0, 0.0, "io"), (0.32, -2.0, "io"), (0.85, -10.0, "io"),
                    (1.08, 16.0, "in"), (1.22, 9.0, "out"), (1.42, 15.0, "io"), (1.80, 15.0, "io")],
    # Chin up in alarm as it teeters, then the head is just luggage.
    ("Head", "X"): [(0.0, 0.0, "io"), (0.22, -10.0, "out"), (0.60, -8.0, "io"),
                    (1.05, 6.0, "in"), (1.25, 2.0, "out"), (1.80, 3.0, "io")],
    ("Ear_L", "X"): [(0.0, 0.0, "io"), (0.18, -30.0, "out"), (1.02, -34.0, "io"),
                     (1.12, -24.0, "out"), (1.30, -30.0, "io"), (1.80, -30.0, "io")],
    ("Ear_R", "X"): [(0.0, 0.0, "io"), (0.18, -30.0, "out"), (1.02, -34.0, "io"),
                     (1.12, -24.0, "out"), (1.30, -30.0, "io"), (1.80, -30.0, "io")],
    ("Cheek_L", "Z"): [(0.0, 0.0, "io"), (0.98, 0.0, "io"), (1.04, -7.0, "out"),
                       (1.16, 4.0, "io"), (1.30, -1.0, "io"), (1.45, 0.0, "io"), (1.80, 0.0, "io")],
    ("Cheek_R", "Z"): [(0.0, 0.0, "io"), (0.98, 0.0, "io"), (1.04, 7.0, "out"),
                       (1.16, -4.0, "io"), (1.30, 1.0, "io"), (1.45, 0.0, "io"), (1.80, 0.0, "io")],
    # Contact squash: thinner across the body, which is now vertical; a little longer.
    ("Spine_01", "SCALEX"): [(0.0, 1.0, "io"), (0.96, 1.0, "io"), (1.02, 0.90, "in"),
                             (1.14, 1.03, "out"), (1.30, 1.0, "io"), (1.80, 1.0, "io")],
    ("Spine_01", "SCALEY"): [(0.0, 1.0, "io"), (0.96, 1.0, "io"), (1.02, 1.05, "in"),
                             (1.14, 0.99, "out"), (1.30, 1.0, "io"), (1.80, 1.0, "io")],
    ("Spine_01", "SCALEZ"): [(0.0, 1.0, "io"), (0.96, 1.0, "io"), (1.02, 1.04, "in"),
                             (1.14, 0.99, "out"), (1.30, 1.0, "io"), (1.80, 1.0, "io")],
    # Top paw (FrontR): "whoa" — up and flailing as it goes, sticks up stiff after the
    # landing, then gives up and flops over onto the bottom paw.
    ("Leg_FrontR_Upper", "X"): [(0.0, 0.0, "io"), (0.30, -35.0, "out"), (0.85, -60.0, "io"),
                                (1.02, -72.0, "io"), (1.45, -66.0, "io"), (1.62, -46.0, "in"),
                                (1.72, -52.0, "out"), (1.80, -50.0, "io")],
    ("Leg_FrontR_Upper", "Z"): [(0.0, 0.0, "io"), (0.30, -8.0, "out"), (0.85, -30.0, "io"),
                                (1.02, -48.0, "io"), (1.45, -44.0, "io"), (1.62, 38.0, "in"),
                                (1.72, 43.0, "out"), (1.80, 45.0, "io")],
    ("Leg_FrontR_Lower", "X"): [(0.0, 0.0, "io"), (0.30, 20.0, "out"), (0.85, 8.0, "io"),
                                (1.02, 0.0, "io"), (1.45, 4.0, "io"), (1.62, 33.0, "in"),
                                (1.80, 27.0, "io")],
    ("Leg_FrontR_Paw", "X"): [(0.0, 0.0, "io"), (0.30, 15.0, "out"), (1.02, 25.0, "io"),
                              (1.45, 20.0, "io"), (1.65, 26.0, "in"), (1.80, 21.0, "io")],
    # Underneath paw (FrontL): flails with the other, tucked in as the body comes down,
    # then slides out in front and lies there.
    ("Leg_FrontL_Upper", "X"): [(0.0, 0.0, "io"), (0.30, -30.0, "out"), (0.80, -45.0, "io"),
                                (1.02, -45.0, "io"), (1.30, -62.0, "out"), (1.80, -60.0, "io")],
    ("Leg_FrontL_Upper", "Z"): [(0.0, 0.0, "io"), (0.30, 6.0, "out"), (0.80, -12.0, "io"),
                                (1.02, 0.0, "io"), (1.30, 44.0, "out"), (1.80, 40.0, "io")],
    ("Leg_FrontL_Lower", "X"): [(0.0, 0.0, "io"), (0.30, 25.0, "out"), (1.02, 30.0, "io"),
                                (1.30, 22.0, "io"), (1.80, 25.0, "io")],
    ("Leg_FrontL_Paw", "X"): [(0.0, 0.0, "io"), (0.30, 15.0, "out"), (1.80, 20.0, "io")],
    # Tail: flung out and away from the flank as the body tips (lifting it would press it
    # into the flank it rests against — measured, 12 intersecting face pairs at the
    # landing), lashes on the landing, then slaps down off the top flank onto the ground
    # behind — and one last flick of the tip, the only sign of life, before it lies still.
    ("Tail_01", "X"): [(0.0, 0.0, "io"), (0.44, -6.0, "io"), (0.90, -14.0, "io"),
                       (1.06, -20.0, "out"), (1.28, 54.0, "in"), (1.40, 47.0, "out"), (1.80, 50.0, "io")],
    ("Tail_01", "Y"): [(0.0, 0.0, "io"), (1.06, 0.0, "io"), (1.28, -25.0, "in"),
                       (1.40, -20.0, "out"), (1.80, -22.0, "io")],
    ("Tail_01", "Z"): [(0.0, 0.0, "io"), (0.90, 8.0, "io"), (1.06, 15.0, "out"), (1.28, 60.0, "in"),
                       (1.40, 53.0, "out"), (1.80, 55.0, "io")],
    ("Tail_02", "X"): [(0.0, 0.0, "io"), (0.44, 4.0, "io"), (0.95, 8.0, "io"),
                       (1.12, 10.0, "out"), (1.32, -64.0, "in"), (1.44, -55.0, "out"), (1.80, -58.0, "io")],
    ("Tail_02", "Y"): [(0.0, 0.0, "io"), (1.12, 0.0, "io"), (1.32, 20.0, "in"), (1.80, 20.0, "io")],
    ("Tail_02", "Z"): [(0.0, 0.0, "io"), (1.12, 0.0, "io"), (1.32, 54.0, "in"), (1.80, 50.0, "io")],
    ("Tail_03", "X"): [(0.0, 0.0, "io"), (1.12, 0.0, "io"), (1.36, 53.0, "in"), (1.80, 53.0, "io")],
    ("Tail_03", "Z"): [(0.0, 0.0, "io"), (1.12, 0.0, "io"), (1.36, 8.0, "in"), (1.80, 8.0, "io")],
    ("Tail_04", "X"): [(0.0, 0.0, "io"), (1.12, 0.0, "io"), (1.36, 70.0, "in"), (1.80, 70.0, "io")],
    ("Tail_04", "Z"): [(0.0, 0.0, "io"), (1.45, -5.0, "io"), (1.58, 23.0, "out"),
                       (1.74, -5.0, "io"), (1.80, -5.0, "io")],
}

# Every bone another clip moves is keyed here too, at rest, so a defeat that lands in the
# middle of a swipe or a chase step cross-fades every one of them back rather than
# leaving one frozen where that clip left it.
DEFEAT_REST_CHANNELS = [
    ("Spine_01", "X"), ("Spine_02", "Y"), ("Head", "Y"), ("Neck", "X"),
]


def _ease(kind, u):
    if kind == "in":
        return u * u                       # accelerating: falling
    if kind == "out":
        return 1.0 - (1.0 - u) * (1.0 - u)  # decelerating: a rebound running out
    return u * u * (3.0 - 2.0 * u)          # in and out


def _sample_curve(points, seconds):
    scale = DEFEAT_S / 1.8
    if seconds <= points[0][0] * scale:
        return points[0][1]
    for (t0, v0, _e0), (t1, v1, e1) in zip(points, points[1:]):
        t0, t1 = t0 * scale, t1 * scale
        if seconds <= t1:
            u = (seconds - t0) / (t1 - t0) if t1 > t0 else 1.0
            return v0 + (v1 - v0) * _ease(e1, u)
    return points[-1][1]


def defeat_keys():
    """The defeat's keys, one per frame, before grounding (no Hips translation yet)."""
    length = f(DEFEAT_S)
    frames = [float(i) for i in range(int(length) + 1)]
    if frames[-1] < length:
        frames.append(length)
    keys = []
    for frame in frames:
        seconds = frame / FPS
        entries = [(bone, ch, _sample_curve(points, seconds))
                   for (bone, ch), points in DEFEAT_CURVES.items()]
        entries += [(bone, ch, 0.0) for bone, ch in DEFEAT_REST_CHANNELS]
        keys.append((frame, entries))
    return keys


def _ground_defeat(arm, body, keys):
    """
    Adds the Hips translation that keeps the falling body on the ground — not through it,
    not floating — and rolling rather than sliding: frame to frame, the point it is resting
    on stays put horizontally (it is the pivot), and the lowest point of the skin sits at
    ground height. Solved on the actual deformed skin, so it holds for this mesh and these
    weights; the clip it returns is in place (no root motion) and ends where the body lies.
    """
    deps = bpy.context.evaluated_depsgraph_get()
    groups = {g.index: g.name for g in body.vertex_groups}
    trunk = {"Hips", "Spine_01", "Spine_02", "Neck", "Head"}
    support = []
    for v in body.data.vertices:
        if v.groups:
            top = max(v.groups, key=lambda g: g.weight)
            if groups.get(top.group) in trunk:
                support.append(v.index)
    rest_axes = arm.data.bones["Hips"].matrix_local.to_3x3()
    out = []
    pivot_index = None
    pivot_x = 0.0
    for frame, entries in keys:
        _pose(arm, entries)
        deps.update()
        evaluated = body.evaluated_get(deps)
        mesh = evaluated.to_mesh()
        points = [body.matrix_world @ v.co for v in mesh.vertices]
        evaluated.to_mesh_clear()
        dx = 0.0 if pivot_index is None else pivot_x - points[pivot_index].x
        dz = -min(p.z for p in points)
        offset = Vector((dx, 0.0, dz))
        pivot_index = min(support, key=lambda i: points[i].z)
        pivot_x = points[pivot_index].x + dx
        loc = rest_axes.transposed() @ offset
        out.append((frame, entries + [("Hips", "LOCX", loc.x), ("Hips", "LOCY", loc.y),
                                      ("Hips", "LOCZ", loc.z)]))
    _pose(arm, [])
    print("  defeat grounded: %d keys, body ends %.2f m to the side, %.2f m up"
          % (len(out), out[-1][1][-3][2], dz))
    return out


def _pose(arm, entries):
    for bone in arm.pose.bones:
        bone.rotation_mode = "XYZ"
        bone.rotation_euler = (0.0, 0.0, 0.0)
        bone.location = (0.0, 0.0, 0.0)
        bone.scale = (1.0, 1.0, 1.0)
    for bone_name, channel, value in entries:
        bone = arm.pose.bones[bone_name]
        if channel in mk.LOC_INDEX:
            bone.location[mk.LOC_INDEX[channel]] = value
        elif channel in mk.SCALE_INDEX:
            bone.scale[mk.SCALE_INDEX[channel]] = value
        else:
            bone.rotation_euler[mk.AXIS_INDEX[channel]] = math.radians(value)
    bpy.context.view_layer.update()


# --------------------------------------------------------------------------------------
# main
# --------------------------------------------------------------------------------------

DIMENSIONS = {"height": HEIGHT, "ring": float(RING), "leg_top_z": LEG_TOP_Z,
              "eye_z": EYE_Z, "eye_x": EYE_X}


def main():
    coll = mk.scene_setup(COLLECTION)

    bm = stage_body()
    joints = {
        "jaw": stage_muzzle(bm),
        "ears": stage_ears(bm),
        "legs": stage_legs(bm),
        "tail": stage_tail(bm),
    }
    body = stage_finish_body(bm, coll)
    parts = stage_face_parts(coll, joints["jaw"])

    mats = stage_materials()
    stage_colour_body(body, mats)
    stage_colour_parts(parts, mats)

    all_objs = [body, *parts]
    mk.cleanup(all_objs)
    shift_z = mk.drop_to_ground(all_objs)
    mk.freeze_check(all_objs, FREEZE_PATH, MODEL_VERSION, DIMENSIONS, SHAPE_TOLERANCE_M)

    layout = rig_layout(shift_z, joints)
    arm = mk.build_armature(coll, ARM_NAME, layout)
    notes = stage_skin(body, parts, arm, layout)
    label = "THE GREAT ONE %s" % MODEL_VERSION
    CLIPS["defeat"] = (f(DEFEAT_S), _ground_defeat(arm, body, defeat_keys()), False)
    mk.author_clips(arm, CLIPS, FPS, label)
    failures = mk.validate_rig(arm, all_objs, layout, RIG_CHAIN, label, notes=notes,
                               extra_checks=[_limb_bleed_check(body), _face_bone_check(body)],
                               max_influences=MAX_INFLUENCES)

    mk.validate_mesh(all_objs, label)
    mk.export_glb(all_objs, arm, SOURCE_PATH, EXPORT_PATH)

    if failures:
        print("rig validation failed: %d problem(s)" % len(failures))
        sys.exit(3)


if __name__ == "__main__":
    main()
