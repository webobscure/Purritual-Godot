"""
COMMON CAT — procedural source model for PURRITUAL 3D.

Run headless:
    blender --background --python tools/build_common_cat.py

What it does, in order: scene setup, body, head, muzzle, ears, legs, tail, eyes,
materials, markings, cleanup, shape freeze check, armature, skinning, validation, export.
Each stage is its own function so a stage can be re-run or replaced without touching the
rest.

The current shape is frozen (see SHAPE_FREEZE.json next to the .blend). The rig stages add
a 27-bone deform skeleton and weights on top of it and must not move a vertex; the freeze
check is what enforces that.

Repeatability
-------------
Everything is created inside one collection, `GEN_CommonCat`. On each run that collection
and its objects are removed first, and generated materials are reused by name rather than
recreated. Nothing outside the collection is touched, so a user's own objects in the same
.blend survive. No `Cat.001` / `Material.017` accumulation.

Scale
-----
Measured from the live project, not guessed:

    Balance.CAT_RADIUS_PX = 16 px, Scale.PX_PER_M = 50  ->  0.32 m gameplay radius
    Scale.size_table cat_height_m                        ->  0.42 m
    CatView placeholder bounds                           ->  W 0.294  L 0.638  H 0.415
                                                             (0.536 including the tail)

The model matches the VISUAL placeholder, not the collider: the collider is a 0.64 m
capsule, roughly twice the visual width, and matching it would produce a cat twice as fat
as the one in the game today. The collider is not modified by this stage.

Blender is +Z up, Godot is +Y up; the glTF exporter converts on the way out. Inside this
file Z is height.
"""

import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import meshkit as mk                   # the shared pipeline; this file is only the cat

# --------------------------------------------------------------------------------------
# Configuration
# --------------------------------------------------------------------------------------

COLLECTION = "GEN_CommonCat"
OBJECT_PREFIX = "CommonCat"

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# The version lives here and in the freeze record, not in the file names: a file called
# common_cat_v1.glb that holds v2 is a name that will mislead someone. v1 is archived
# under source/archive/v1/.
MODEL_VERSION = "v2"
SOURCE_PATH = os.path.join(HERE, "assets/models/cats/common_cat/source/common_cat.blend")
EXPORT_PATH = os.path.join(HERE, "assets/models/cats/common_cat/export/common_cat.glb")
FREEZE_PATH = os.path.join(HERE, "assets/models/cats/common_cat/source/SHAPE_FREEZE.json")

# v1's shape is frozen: the rig is built on top of it and must not move a vertex. The
# freeze record below is written on the first run and compared on every run after it, so a
# shape change becomes a failed build instead of a surprise in a render three steps later.
# Deliberate shape work sets ALLOW_SHAPE_CHANGE=1, which rewrites the record.
SHAPE_TOLERANCE_M = 1e-4

# Target dimensions in metres.
#
# These are the second pass. The first attempt used a 0.30 m torso against a 0.135 m head
# and rendered as a generic low-poly quadruped — the head did not dominate, the body was a
# long tube and the tail vanished behind it. The concept sheet asks for roughly 45% of the
# visual mass in the head, so the torso is now SHORTER than the head is wide.
BODY_LENGTH = 0.185         # torso only; short and plump, not a tube
BODY_WIDTH = 0.170
BODY_HEIGHT = 0.150
HEAD_RADIUS = 0.112         # head diameter 0.224 > body length 0.185, as intended
LEG_LENGTH = 0.072          # stubby
TAIL_LENGTH = 0.265         # oversized on purpose; a major silhouette cue
GROUND_Z = 0.0

# Where the four legs attach: (tag, x in metres, y as a multiple of half the body length).
# Shared by the mesh stage and the armature stage on purpose — a bone whose position is
# typed in a second time is a bone that drifts out of its limb the next time a number
# changes.
LEG_SPEC = [
    ("FrontL", -0.055, -0.42),
    ("FrontR", 0.055, -0.42),
    ("BackL", -0.060, 0.70),
    ("BackR", 0.060, 0.70),
]

# Ring resolution. 16 is enough for a character that is ~90 px tall on screen.
# 16 left the underside paved with faces wide enough that a four-face leg patch spanned
# 77 mm — more than half the body's width — and the legs came out as slabs. 24 makes each
# face narrow enough for a patch to be a leg-sized footprint.
RING = 24

# Colours are read from the game's palette, not copied from it. They are sRGB, as every
# Godot palette colour is, and are converted to linear on the way into Blender: glTF's
# base colour is linear and Godot converts it back on import, so a palette value written
# straight in arrived in the game visibly paler — the ginger markings came out a washed
# peach. Pupil and catchlight are plain near-black and white, not palette colours.
PALETTE_PATH = os.path.join(HERE, "scripts/core/palette.gd")
_PALETTE = mk.read_godot_colours(PALETTE_PATH, ["COMMON_CAT_FUR", "COMMON_CAT_MARKING",
                                                "COMMON_CAT_PINK", "CAT_EYES"])
CREAM = _PALETTE["COMMON_CAT_FUR"]
GINGER = _PALETTE["COMMON_CAT_MARKING"]
PINK = _PALETTE["COMMON_CAT_PINK"]
AMBER = _PALETTE["CAT_EYES"]
DARK = (0.05, 0.04, 0.06, 1.0)
WHITE = (1.0, 1.0, 1.0, 1.0)


# --------------------------------------------------------------------------------------
# 1. Scene setup
# --------------------------------------------------------------------------------------





# --------------------------------------------------------------------------------------
# Loft helper — the basis of every deformable part
# --------------------------------------------------------------------------------------











# --------------------------------------------------------------------------------------
# Extrusion helpers — how limbs are attached
# --------------------------------------------------------------------------------------
#
# v1 built the legs, tail, ears and muzzle as separate lofted tubes that merely overlapped
# the torso. From the side they read as four cylinders parked next to a body, with visible
# gaps, which is the "intersecting primitives" mesh the brief rules out.
#
# They are now grown OUT of the body surface: pick the faces where the limb belongs,
# extrude them in steps, and the result is one continuous mesh with a real edge loop at
# every joint. That is both what the silhouette needed and what skinning will need.






def leg_steps(drop, front):
    """
    One leg's extrusion steps. Scales compound down the chain, so values below 1.0 stack
    into a pinch: an earlier attempt ran 0.90 x 0.92 x 0.98 and produced thin sticks.
    These hold the thickness and flare only at the paw.
    """
    # Back legs carry a slight natural bend; front legs stay vertical.
    bend = 0.0 if front else -0.008
    # Five loops, not four. v1 had one loop per joint and nothing between, so a bent knee
    # creased into a hard fold. The thigh step is now split, which puts a loop on each
    # side of the knee for the weights to blend across.
    return [
        (Vector((0.0, 0.0, -drop * 0.24)), 1.04),           # hip loop
        (Vector((0.0, bend * 0.5, -drop * 0.17)), 0.97),    # mid thigh
        (Vector((0.0, bend * 0.5, -drop * 0.17)), 0.97),    # knee
        (Vector((0.0, bend, -drop * 0.28)), 0.96),          # ankle
        (Vector((0.0, bend * 0.5, -drop * 0.14)), 1.30),    # paw, deliberately oversized
    ]


def tail_steps():
    """
    Six steps: rises steeply behind the rump, then the tip curls forward over the back.
    Thick throughout and thickest in the middle — never a thin cylinder. Scales compound,
    so an earlier 1.18 x 1.10 x 1.02 ballooned the tail to 1.32x its root before tapering
    and it swallowed the rump.
    """
    step = TAIL_LENGTH / 6.0
    return [
        (Vector((0.0, step * 0.55, step * 0.32)), 0.96),
        (Vector((0.0, step * 0.40, step * 0.88)), 1.04),
        (Vector((0.0, step * 0.16, step * 1.06)), 1.00),
        (Vector((0.0, -step * 0.12, step * 1.06)), 0.98),
        (Vector((0.0, -step * 0.36, step * 0.92)), 0.92),
        (Vector((0.0, -step * 0.48, step * 0.60)), 0.66),
    ]


# Which limb grew each vertex, and which loop of it. Written while extruding and carried
# into the mesh as two integer point attributes, so skinning can ask "which leg is this
# vertex part of" and get the answer the topology gives, not a geometric guess.
#
# The guess was "nearest leg axis", and it was wrong: front and back legs stand so close
# that the back of a front paw is nearer the BACK leg's axis. Those vertices were handed
# to the back paw, and the lunge stretched a face from one paw to the other — while the
# bleed gate, which used the same guess, reported nothing.
LIMB_IDS = {"FrontL": 1, "FrontR": 2, "BackL": 3, "BackR": 4,
            "Tail": 5, "EarL": 6, "EarR": 7, "Jaw": 8}






# --------------------------------------------------------------------------------------
# 2-3. Body, neck and head as ONE continuous mesh
# --------------------------------------------------------------------------------------

def stage_body_head():
    """
    Torso -> neck -> head in one lofted surface. Returns the live bmesh so the limb
    stages can grow out of it; the object is created later by `stage_finish_body`.

    -Y is forward (the cat faces -Y), +Z is up.
    """
    bm = bmesh.new()

    hl = BODY_LENGTH * 0.5
    hw = BODY_WIDTH * 0.5
    hh = BODY_HEIGHT * 0.5
    base_z = GROUND_Z + LEG_LENGTH + hh * 0.86

    # Rear -> front. Short, egg-shaped torso, a tight neck loop, then a head wider than
    # the body. Cheek flare sits behind the muzzle so the face reads round from above.
    sections = [
        (Vector((0.0, hl * 1.06, base_z + 0.012)), hw * 0.50, hh * 0.52),   # rump cap
        (Vector((0.0, hl * 0.74, base_z + 0.016)), hw * 0.88, hh * 0.94),   # haunches
        (Vector((0.0, hl * 0.26, base_z + 0.010)), hw * 1.00, hh * 1.00),   # widest
        (Vector((0.0, -hl * 0.24, base_z + 0.006)), hw * 0.96, hh * 0.96),  # chest
        (Vector((0.0, -hl * 0.66, base_z + 0.024)), hw * 0.70, hh * 0.70),  # shoulders
        (Vector((0.0, -hl * 0.94, base_z + 0.050)), hw * 0.46, hh * 0.46),  # NECK LOOP
        (Vector((0.0, -hl * 1.18, base_z + 0.082)), HEAD_RADIUS * 0.80, HEAD_RADIUS * 0.78),
        (Vector((0.0, -hl * 1.62, base_z + 0.100)), HEAD_RADIUS * 1.02, HEAD_RADIUS * 1.00),
        (Vector((0.0, -hl * 2.10, base_z + 0.104)), HEAD_RADIUS * 1.08, HEAD_RADIUS * 1.02),
        (Vector((0.0, -hl * 2.56, base_z + 0.098)), HEAD_RADIUS * 0.94, HEAD_RADIUS * 0.90),
        (Vector((0.0, -hl * 2.92, base_z + 0.086)), HEAD_RADIUS * 0.62, HEAD_RADIUS * 0.60),
        (Vector((0.0, -hl * 3.10, base_z + 0.074)), HEAD_RADIUS * 0.30, HEAD_RADIUS * 0.30),
    ]
    # The legs grow from rump..shoulders, where the sections were 30-46 mm apart and every
    # face was a long strip. A midpoint between each pair sits on the straight segment
    # the loft already draws between them, so the silhouette is unchanged — but the faces
    # come out roughly square, which is what lets a four-face patch be a round footprint.
    dense = []
    for i, section in enumerate(sections):
        dense.append(section)
        if i < 4:
            a, b = section, sections[i + 1]
            dense.append(((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5, (a[2] + b[2]) * 0.5))
    mk.loft(bm, dense, axis="y", squash_bottom=0.86, ring_count=RING)
    # Face picking below is by normal direction, so the normals have to be right first.
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def stage_finish_body(bm, coll):
    mesh = bpy.data.meshes.new(f"{OBJECT_PREFIX}_BodyMesh")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(mesh)
    bm.free()
    return mk.new_object("Body", mesh, coll, OBJECT_PREFIX)


# --------------------------------------------------------------------------------------
# 4. Muzzle — extruded from the front of the face
# --------------------------------------------------------------------------------------

def stage_muzzle(bm):
    hl = BODY_LENGTH * 0.5
    base_z = GROUND_Z + LEG_LENGTH + BODY_HEIGHT * 0.5 * 0.86
    anchor = Vector((0.0, -hl * 3.02, base_z + 0.062))
    faces = mk.faces_near(bm, anchor, 0.055, axis=1, sign=-1.0, min_dot=0.35)
    if not faces:
        print("  WARNING: no muzzle faces found")
        return []
    # Short and small; no realistic feline jaw.
    _end, centres = mk.extrude_chain(bm, faces, limb_id=LIMB_IDS["Jaw"], steps=[
        (Vector((0.0, -0.016, -0.004)), 0.92),
        (Vector((0.0, -0.014, -0.006)), 0.74),
    ])
    return centres


# --------------------------------------------------------------------------------------
# 5. Ears — extruded from the top of the skull
# --------------------------------------------------------------------------------------

def stage_ears(bm):
    joints = {}
    hl = BODY_LENGTH * 0.5
    base_z = GROUND_Z + LEG_LENGTH + BODY_HEIGHT * 0.5 * 0.86
    for side in (-1.0, 1.0):
        # Set wide and sampled tightly. At the first attempt the anchors were 0.144 apart
        # with a 0.060 radius and a loose normal test, so the two regions met over the
        # crown: both ears extruded from one patch and fused into a single cone, taking
        # the top of the skull with them.
        anchor = Vector((side * 0.086, -hl * 1.74, base_z + 0.150))
        faces = mk.faces_near(bm, anchor, 0.036, axis=2, sign=1.0, min_dot=0.40, side=side)
        if not faces:
            print(f"  WARNING: no ear faces found for side {side}")
            continue
        # Large, slightly rounded triangles splaying outward, so the two of them are
        # unmistakable from directly above.
        tag = "L" if side < 0.0 else "R"
        _end, joints[tag] = mk.extrude_chain(bm, faces, limb_id=LIMB_IDS["Ear" + tag], steps=[
            (Vector((side * 0.006, 0.002, 0.026)), 1.05),   # base stays broad
            (Vector((side * 0.014, 0.000, 0.034)), 0.74),
            (Vector((side * 0.012, -0.003, 0.030)), 0.34),  # tip
        ])
    return joints


# --------------------------------------------------------------------------------------
# 6. Legs — extruded from the underside of the torso
# --------------------------------------------------------------------------------------

def stage_legs(bm):
    """
    Four short, thick legs, each a chain of loops at hip, mid, ankle and paw.

    Set well apart so a future skeleton can weight them without the two sides fighting
    over the same vertices.
    """
    hl = BODY_LENGTH * 0.5
    hh = BODY_HEIGHT * 0.5
    base_z = GROUND_Z + LEG_LENGTH + hh * 0.86
    under = base_z - hh * 0.88

    joints = {}
    for tag, x, y_mul in LEG_SPEC:
        y = hl * y_mul
        anchor = Vector((x, y, under))
        faces = mk.faces_nearest(bm, anchor, 4, axis=2, sign=-1.0, min_dot=0.25,
                               side=(1.0 if x > 0.0 else -1.0), y_window=0.034)
        if not faces:
            print(f"  WARNING: no leg faces found for {tag}")
            continue
        # Measured from the patch the leg actually grows from. Using the nominal
        # underside height left the back paws hanging 5 mm off the ground, because the
        # belly is not flat and the back patches sit higher than the front ones.
        patch = {v for f in faces for v in f.verts}
        top = sum((v.co for v in patch), Vector((0.0, 0.0, 0.0))) / len(patch)
        drop = top.z - GROUND_Z
        _end, joints[tag] = mk.extrude_chain(bm, faces, leg_steps(drop, tag.startswith("Front")),
                                           limb_id=LIMB_IDS[tag])
    return joints


# --------------------------------------------------------------------------------------
# 7. Tail — extruded from the rump
# --------------------------------------------------------------------------------------

def tail_root(base_z):
    """Centre of the rump cap — where the tail grows from."""
    hl = BODY_LENGTH * 0.5
    return Vector((0.0, hl * 1.06, base_z + 0.012))


def stage_tail(bm):
    """
    Thick, slightly oversized, with a curled tip. Grown from the whole rump cap.

    v1 picked the faces nearest a point on the rump. The rump is closed by a FAN of
    triangles around one hub vertex, so the nearest few faces were a pie slice — a wedge —
    and a wedge extrudes as a flat blade. That was the flat tail.

    Now the entire cap is taken, inset to leave a rim of rump around the root, and the
    inner region extruded. A fan's outline is a full ring, so the tail comes out round.
    """
    hh = BODY_HEIGHT * 0.5
    base_z = GROUND_Z + LEG_LENGTH + hh * 0.86
    root = tail_root(base_z)

    cap = [f for f in bm.faces
           if f.normal.y > 0.80 and (f.calc_center_median() - root).length < 0.06]
    if not cap:
        print("  WARNING: no rump cap found for the tail")
        return []
    bmesh.ops.inset_region(bm, faces=cap, thickness=0.011, depth=0.0, use_even_offset=True)
    _end, centres = mk.extrude_chain(bm, cap, tail_steps(), limb_id=LIMB_IDS["Tail"])
    return centres


# --------------------------------------------------------------------------------------
# 8. Eyes
# --------------------------------------------------------------------------------------

def stage_eyes(coll):
    """
    Three parts per eye, kept as separate objects on purpose: an eye that is part of the
    skin mesh cannot be given its own material or moved by a future eye bone.

      sclera-less amber dome  ->  the eye itself
      dark pupil              ->  a smaller sphere just in front
      catchlight              ->  a tiny bright sphere, offset up and out

    Big, round, and distinctly non-human, per the concept sheet.
    """
    objs = []
    hl = BODY_LENGTH * 0.5
    base_z = GROUND_Z + LEG_LENGTH + BODY_HEIGHT * 0.5 * 0.86
    for side, tag in ((-1.0, "L"), (1.0, "R")):
        # Very large and set well apart — on the concept sheet the eyes are most of the
        # face, and that is the whole source of the character.
        # Pulled BACK into the head rather than sitting on its surface: at the first
        # attempt the eyes read as two balls stuck to the face, with the catchlights
        # floating clear of them.
        # Between the two earlier attempts: far enough forward to be clearly visible,
        # flattened enough not to bulge off the skull like a stuck-on ball.
        cx = side * 0.052
        cy = -hl * 2.62
        cz = base_z + 0.110

        bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=0.050,
                                             location=(cx, cy, cz))
        eye = bpy.context.active_object
        # Flattened along the view axis so the eye hugs the skull curve.
        eye.scale = (1.0, 0.55, 1.0)
        mk.move_to(eye, coll, f"{OBJECT_PREFIX}_Eye{tag}")
        objs.append(eye)

        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.031,
                                             location=(cx + side * 0.003, cy - 0.021, cz))
        pupil = bpy.context.active_object
        pupil.scale = (1.0, 0.50, 1.0)
        mk.move_to(pupil, coll, f"{OBJECT_PREFIX}_Pupil{tag}")
        objs.append(pupil)

        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=6, radius=0.0085,
                                             location=(cx + side * 0.014, cy - 0.032, cz + 0.019))
        spark = bpy.context.active_object
        mk.move_to(spark, coll, f"{OBJECT_PREFIX}_Catchlight{tag}")
        objs.append(spark)

    # Nose: small, simple, muted pink.
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.013,
                                         location=(0.0, -hl * 3.12, base_z + 0.060))
    nose = bpy.context.active_object
    nose.scale = (1.2, 0.8, 0.8)
    mk.move_to(nose, coll, f"{OBJECT_PREFIX}_Nose")
    objs.append(nose)
    return objs




# --------------------------------------------------------------------------------------
# 9. Materials
# --------------------------------------------------------------------------------------



def stage_materials():
    """Stylized PBR-lite: no metal, mid-high roughness, one glossier material for eyes."""
    return {
        "fur": mk.material("Fur", CREAM, 0.78, prefix=OBJECT_PREFIX, srgb=True),
        "ginger": mk.material("FurGinger", GINGER, 0.76, prefix=OBJECT_PREFIX, srgb=True),
        "pink": mk.material("Pink", PINK, 0.62, prefix=OBJECT_PREFIX, srgb=True),
        "eye": mk.material("Eye", AMBER, 0.22, prefix=OBJECT_PREFIX, srgb=True),
        "pupil": mk.material("Pupil", DARK, 0.30, prefix=OBJECT_PREFIX, srgb=True),
        "spark": mk.material("Catchlight", WHITE, 0.08, emission=WHITE, emission_strength=1.2,
                             prefix=OBJECT_PREFIX, srgb=True),
    }


# --------------------------------------------------------------------------------------
# 10. Markings
# --------------------------------------------------------------------------------------

def stage_markings(body, mats):
    """
    Orange markings by per-face material assignment rather than a texture.

    The model has no UV unwrap, so a painted texture is not available; assigning the ginger
    material to selected faces gives the same read at gameplay distance for the cost of
    one extra material. Deliberately asymmetric: the right flank carries a patch the left
    does not, so the cat never looks mirrored.

    Now that the body, legs, tail and ears are one mesh, every marking is selected
    geometrically from that single mesh.
    """
    me = body.data
    me.materials.clear()
    me.materials.append(mats["fur"])      # 0
    me.materials.append(mats["ginger"])   # 1
    me.materials.append(mats["pink"])     # 2

    hl = BODY_LENGTH * 0.5
    base_z = GROUND_Z + LEG_LENGTH + BODY_HEIGHT * 0.5 * 0.86

    # Tail bands: measured along the tail's own height, which is where it travels.
    tail_pts = [p.center for p in me.polygons if p.center.y > hl * 1.0 or p.center.z > base_z + 0.12]
    tail_lo = min((p.z for p in tail_pts), default=0.0)
    tail_hi = max((p.z for p in tail_pts), default=1.0)
    tail_span = max(tail_hi - tail_lo, 1e-6)

    for poly in me.polygons:
        c = poly.center
        n = poly.normal
        idx = 0

        on_tail = c.z > base_z + 0.13 and c.y > hl * 0.55
        on_head_top = n.z > 0.25 and c.y < -hl * 1.15 and c.z > base_z + 0.13
        on_back = n.z > 0.30 and -hl * 0.60 < c.y < hl * 1.00
        on_right_flank = c.x > 0.052 and hl * 0.00 < c.y < hl * 0.60
        on_ear = c.z > base_z + 0.20 and abs(c.x) > 0.045 and c.y < -hl * 1.40
        inner_ear = on_ear and n.y < -0.25

        if on_tail:
            band = int(((c.z - tail_lo) / tail_span) * 5.0) % 2
            idx = 1 if band == 1 else 0
        elif inner_ear:
            idx = 2
        elif on_ear:
            idx = 1
        elif on_head_top or on_back or on_right_flank:
            idx = 1

        poly.material_index = idx


def stage_assign_simple_materials(objs, mats):
    """Eyes, pupils, catchlights and the nose — the only parts still separate meshes."""
    for obj in objs:
        obj.data.materials.clear()
        n = obj.name
        if "Pupil" in n:
            obj.data.materials.append(mats["pupil"])
        elif "Catchlight" in n:
            obj.data.materials.append(mats["spark"])
        elif "Eye" in n:
            obj.data.materials.append(mats["eye"])
        elif "Nose" in n:
            obj.data.materials.append(mats["pink"])
        else:
            obj.data.materials.append(mats["fur"])


# --------------------------------------------------------------------------------------
# 11. Cleanup
# --------------------------------------------------------------------------------------





# --------------------------------------------------------------------------------------
# 12. Shape freeze — v1's silhouette is approved and must not move
# --------------------------------------------------------------------------------------





# --------------------------------------------------------------------------------------
# 13. Armature
# --------------------------------------------------------------------------------------
#
# A deform-only skeleton: 27 bones, no control bones, no IK, no constraints. Godot drives
# it either from imported clips or from code, and both want plain bones.
#
# Layout is derived from the SAME constants and step tables the mesh was built from, so a
# bone end sits on the edge loop its joint created instead of near it.

ARM_NAME = OBJECT_PREFIX + "_Armature"


def rig_layout(shift_z, joints):
    """
    (name, head, tail, parent name or None, deforms) in final world space, parents first.

    Limb bones come from `joints`, the loop centres the extrusion stages recorded, so a
    bone end is ON the loop its joint created rather than computed to be near it. The
    spine, head and eyes are placed from the loft constants they were built from.
    """
    hl = BODY_LENGTH * 0.5
    hh = BODY_HEIGHT * 0.5
    base_z = GROUND_Z + LEG_LENGTH + hh * 0.86 + shift_z
    lift = Vector((0.0, 0.0, shift_z))

    def V(x, y, z):
        return Vector((x, y, z))

    def J(points):
        return [p + lift for p in points]

    bones = [
        # Root sits on the ground between the paws and does not deform: it is the handle
        # Godot moves the whole cat by, and weighting anything to it would smear the mesh.
        ("Root", V(0.0, 0.0, 0.0), V(0.0, 0.0, base_z), None, False),
        ("Hips", V(0.0, hl * 0.80, base_z + 0.014), V(0.0, hl * 0.20, base_z + 0.010), "Root", True),
        ("Spine_01", V(0.0, hl * 0.20, base_z + 0.010), V(0.0, -hl * 0.30, base_z + 0.008), "Hips", True),
        ("Spine_02", V(0.0, -hl * 0.30, base_z + 0.008), V(0.0, -hl * 0.90, base_z + 0.046), "Spine_01", True),
        ("Neck", V(0.0, -hl * 0.90, base_z + 0.046), V(0.0, -hl * 1.30, base_z + 0.090), "Spine_02", True),
        ("Head", V(0.0, -hl * 1.30, base_z + 0.090), V(0.0, -hl * 2.50, base_z + 0.103), "Neck", True),
    ]

    jaw = J(joints["jaw"])
    bones.append(("Jaw", jaw[0], jaw[-1], "Head", True))

    for tag in ("L", "R"):
        ear = J(joints["ears"][tag])
        bones.append(("Ear_" + tag, ear[0], ear[-1], "Head", True))

    for side, tag in ((-1.0, "L"), (1.0, "R")):
        eye_head = V(side * 0.052, -hl * 2.62, base_z + 0.110)
        bones.append(("Eye_" + tag, eye_head, eye_head + V(0.0, -0.030, 0.0), "Head", True))

    for tag, _x, _y_mul in LEG_SPEC:
        front = tag.startswith("Front")
        leg = J(joints["legs"][tag])
        parent = "Spine_02" if front else "Hips"
        prefix = "Leg_" + tag
        # joints: 0 hip anchor, 1 hip loop, 2 mid thigh, 3 knee, 4 ankle, 5 paw. The
        # upper bone spans three loops, so the thigh has geometry to bend on both sides
        # of the hip and of the knee.
        bones.append((prefix + "_Upper", leg[0], leg[3], parent, True))
        bones.append((prefix + "_Lower", leg[3], leg[4], prefix + "_Upper", True))
        bones.append((prefix + "_Paw", leg[4], leg[5], prefix + "_Lower", True))

    tail_joints = J(joints["tail"])
    tail_spans = ((0, 2), (2, 4), (4, 5), (5, 6))
    for i, (a, b) in enumerate(tail_spans):
        name = "Tail_%02d" % (i + 1)
        parent = "Hips" if i == 0 else "Tail_%02d" % i
        bones.append((name, tail_joints[a], tail_joints[b], parent, True))

    return bones


def stage_armature(coll, shift_z, joints):
    layout = rig_layout(shift_z, joints)
    return mk.build_armature(coll, ARM_NAME, layout), layout


# --------------------------------------------------------------------------------------
# 14. Skinning
# --------------------------------------------------------------------------------------

MAX_INFLUENCES = 4          # Godot's default skin weight count

# Which bone each separate little object rides. They are single-bone rigid parts: an eye
# must not stretch, so blending it across bones would be a defect, not a nicety.
FACE_BONES = {
    "EyeL": "Eye_L", "PupilL": "Eye_L", "CatchlightL": "Eye_L",
    "EyeR": "Eye_R", "PupilR": "Eye_R", "CatchlightR": "Eye_R",
    "Nose": "Jaw",
}










LEG_OF_ID = {LIMB_IDS[tag]: tag for tag, _x, _y in LEG_SPEC}


def _enforce_legs(obj, layout):
    """
    Bone heat bleeds between the front and back leg on the SAME side, which the side
    pass cannot see. Every vertex a leg's extrusion created belongs to that leg; any
    weight it carries on another leg's bone is moved to the matching bone of its own leg
    — Upper to Upper, Paw to Paw. Moving rather than dropping it matters: a dropped
    weight leaves the vertex on the spine alone, and it would still stretch away from its
    leg the moment the leg moved.
    """
    limbs, _rings = mk.limb_of(obj)
    name_of = {vg.index: vg.name for vg in obj.vertex_groups}
    moved = 0
    for v in obj.data.vertices:
        home = LEG_OF_ID.get(limbs[v.index])
        if home is None:
            continue
        transfers = []
        for g in v.groups:
            name = name_of.get(g.group, "")
            if not name.startswith("Leg_") or g.weight <= 0.0:
                continue
            _leg, tag, part = name.split("_")
            if tag != home:
                transfers.append((g.group, "Leg_%s_%s" % (home, part), g.weight))
        for source, target_name, weight in transfers:
            target = obj.vertex_groups.get(target_name) or obj.vertex_groups.new(name=target_name)
            name_of[target.index] = target_name
            existing = 0.0
            for g in v.groups:
                if g.group == target.index:
                    existing = g.weight
            obj.vertex_groups[source].remove([v.index])
            target.add([v.index], existing + weight, "REPLACE")
        if transfers:
            moved += 1
    return moved


# Loops of a leg, from `leg_steps()`: 1 hip, 2 mid thigh, 3 knee, 4 ankle, 5 paw.
PAW_LOOP_WEIGHTS = {4: 0.35, 5: 1.0}


def _assign_paws(obj, layout):
    """
    The paw bones are about 10 mm long, and bone heat gives a bone that short almost
    nothing — in v2 all four came back owning no vertices at all, which is a bone that
    ships in the file and does nothing in the game.

    The paw is weighted from the topology: the paw loop and pad of each leg at full
    weight, the ankle loop at about a third, with the competing groups scaled down to
    keep the sum at 1. Which vertices those are is recorded during extrusion, so there is
    no column radius or nearest-axis test left to get wrong.
    """
    limbs, rings = mk.limb_of(obj)
    touched = 0
    for v in obj.data.vertices:
        tag = LEG_OF_ID.get(limbs[v.index])
        weight = PAW_LOOP_WEIGHTS.get(rings[v.index])
        if tag is None or weight is None:
            continue
        paw_name = "Leg_%s_Paw" % tag
        group = obj.vertex_groups.get(paw_name) or obj.vertex_groups.new(name=paw_name)
        others = [(g.group, g.weight) for g in v.groups
                  if g.group != group.index and g.weight > 0.0]
        total = sum(w for _i, w in others)
        if total > 1e-6:
            for index, old in others:
                obj.vertex_groups[index].add([v.index], old * (1.0 - weight) / total, "REPLACE")
        group.add([v.index], weight, "REPLACE")
        touched += 1
    return touched






def stage_skin(body, face_objs, arm, layout):
    """
    Body: bone-heat weighting, then a distance-based repair pass for anything it missed.
    Eyes, pupils, catchlights and nose: rigid, one bone each at weight 1.
    """
    heat_ok = mk.heat_bind(body, arm)

    # Legs first, sides last: rehoming moves weight between bones, and the side pass is
    # what guarantees none of it crossed the centreline on the way.
    rehomed = _enforce_legs(body, layout)
    stripped = mk.enforce_sides(body, layout)
    paw_verts = _assign_paws(body, layout)
    repaired = mk.repair_unweighted(body, layout)
    mk.tidy_weights(body, MAX_INFLUENCES)

    for obj in face_objs:
        tag = obj.name[len(OBJECT_PREFIX) + 1:]
        bone = FACE_BONES.get(tag)
        if bone is None:
            print("  WARNING: no bone mapped for %s" % obj.name)
            continue
        mk.bind_rigid(obj, arm, bone)

    return {"heat": heat_ok, "repaired": repaired, "stripped": stripped,
            "rehomed": rehomed, "paw_verts": paw_verts}


# --------------------------------------------------------------------------------------
# 15. Rig validation
# --------------------------------------------------------------------------------------



# --------------------------------------------------------------------------------------
# 16. Animation clips
# --------------------------------------------------------------------------------------
#
# One clip per pose the gameplay already asks for. `CatView.set_pose()` has taken these
# seven names since the placeholder was written, so the clip list is not a new contract —
# it is the existing one, now served by a rig instead of by procedural code.
#
# Every clip loops: the last keyframe is a copy of the first, appended automatically.

FPS = 24

# (bone, channel, value). Channel is a rotation axis in degrees, or LOCZ for an up/down
# offset in metres — the only translation any of these clips needs.
CLIPS = {
    # Slow breathing, a lazy tail, an occasional ear flick.
    "idle": (96, [
        (0, []),
        (24, [("Spine_01", "X", 1.6), ("Neck", "X", -2.0), ("Neck", "Y", 5.0),
              ("Tail_01", "Z", 7.0), ("Tail_02", "Z", 9.0), ("Tail_03", "Z", 11.0),
              ("Tail_04", "Z", 13.0)]),
        (40, [("Ear_L", "X", -12.0), ("Spine_01", "X", 0.8)]),
        (48, [("Spine_01", "X", -1.2), ("Neck", "X", 1.0)]),
        (72, [("Spine_01", "X", 1.4), ("Neck", "Y", -5.0),
              ("Tail_01", "Z", -7.0), ("Tail_02", "Z", -9.0), ("Tail_03", "Z", -11.0),
              ("Tail_04", "Z", -13.0)]),
    ]),
    # Diagonal pairs, so it reads as a trot rather than a hop — the same choice the
    # procedural placeholder made.
    "walk": (24, [
        (0, [("Leg_FrontL_Upper", "X", -20.0), ("Leg_FrontL_Lower", "X", 12.0),
             ("Leg_BackR_Upper", "X", -18.0), ("Leg_BackR_Lower", "X", 10.0),
             ("Leg_FrontR_Upper", "X", 20.0), ("Leg_FrontR_Lower", "X", -8.0),
             ("Leg_BackL_Upper", "X", 18.0), ("Leg_BackL_Lower", "X", -8.0),
             ("Hips", "LOCZ", 0.0), ("Tail_01", "Z", 8.0), ("Tail_02", "Z", 10.0)]),
        (6, [("Hips", "LOCZ", 0.010), ("Spine_01", "X", 1.5)]),
        (12, [("Leg_FrontL_Upper", "X", 20.0), ("Leg_FrontL_Lower", "X", -8.0),
              ("Leg_BackR_Upper", "X", 18.0), ("Leg_BackR_Lower", "X", -8.0),
              ("Leg_FrontR_Upper", "X", -20.0), ("Leg_FrontR_Lower", "X", 12.0),
              ("Leg_BackL_Upper", "X", -18.0), ("Leg_BackL_Lower", "X", 10.0),
              ("Hips", "LOCZ", 0.0), ("Tail_01", "Z", -8.0), ("Tail_02", "Z", -10.0)]),
        (18, [("Hips", "LOCZ", 0.010), ("Spine_01", "X", -1.5)]),
    ]),
    # Same gait, longer reach, more bounce, spine flexing, tail streaming back.
    "run": (16, [
        (0, [("Leg_FrontL_Upper", "X", -34.0), ("Leg_FrontL_Lower", "X", 20.0),
             ("Leg_BackR_Upper", "X", -30.0), ("Leg_BackR_Lower", "X", 18.0),
             ("Leg_FrontR_Upper", "X", 34.0), ("Leg_FrontR_Lower", "X", -14.0),
             ("Leg_BackL_Upper", "X", 30.0), ("Leg_BackL_Lower", "X", -14.0),
             ("Spine_01", "X", 6.0), ("Spine_02", "X", -4.0), ("Hips", "LOCZ", 0.0),
             ("Tail_01", "X", -22.0), ("Tail_02", "X", -14.0), ("Tail_03", "Z", 10.0)]),
        (4, [("Hips", "LOCZ", 0.020), ("Spine_01", "X", -5.0), ("Neck", "X", -5.0)]),
        (8, [("Leg_FrontL_Upper", "X", 34.0), ("Leg_FrontL_Lower", "X", -14.0),
             ("Leg_BackR_Upper", "X", 30.0), ("Leg_BackR_Lower", "X", -14.0),
             ("Leg_FrontR_Upper", "X", -34.0), ("Leg_FrontR_Lower", "X", 20.0),
             ("Leg_BackL_Upper", "X", -30.0), ("Leg_BackL_Lower", "X", 18.0),
             ("Spine_01", "X", 6.0), ("Spine_02", "X", -4.0), ("Hips", "LOCZ", 0.0),
             ("Tail_01", "X", -22.0), ("Tail_02", "X", -14.0), ("Tail_03", "Z", -10.0)]),
        (12, [("Hips", "LOCZ", 0.020), ("Spine_01", "X", -5.0), ("Neck", "X", -5.0)]),
    ]),
    # Run's stride with the panic turned up — and nothing else. The gait drives no speed:
    # cat.gd moves the body and only scales this clip's playback, exactly as for run.
    # Lower to the ground, head down and forward, ears flat back at every key, the tail
    # swinging wider and streaming lower than in a run.
    "flee": (16, [
        (0, [("Leg_FrontL_Upper", "X", -38.0), ("Leg_FrontL_Lower", "X", 22.0),
             ("Leg_BackR_Upper", "X", -34.0), ("Leg_BackR_Lower", "X", 20.0),
             ("Leg_FrontR_Upper", "X", 38.0), ("Leg_FrontR_Lower", "X", -16.0),
             ("Leg_BackL_Upper", "X", 34.0), ("Leg_BackL_Lower", "X", -16.0),
             ("Spine_01", "X", 9.0), ("Spine_02", "X", -6.0), ("Hips", "LOCZ", 0.026),
             ("Neck", "X", 10.0), ("Head", "X", 6.0),
             ("Ear_L", "X", 30.0), ("Ear_R", "X", 30.0),
             ("Tail_01", "X", -8.0), ("Tail_02", "X", -6.0),
             ("Tail_03", "Z", 24.0), ("Tail_04", "Z", 28.0)]),
        (4, [("Hips", "LOCZ", 0.018), ("Spine_01", "X", -3.0), ("Neck", "X", 6.0), ("Head", "X", 6.0),
             ("Ear_L", "X", 34.0), ("Ear_R", "X", 34.0),
             ("Tail_01", "X", -8.0), ("Tail_02", "X", -6.0)]),
        (8, [("Leg_FrontL_Upper", "X", 38.0), ("Leg_FrontL_Lower", "X", -16.0),
             ("Leg_BackR_Upper", "X", 34.0), ("Leg_BackR_Lower", "X", -16.0),
             ("Leg_FrontR_Upper", "X", -38.0), ("Leg_FrontR_Lower", "X", 22.0),
             ("Leg_BackL_Upper", "X", -34.0), ("Leg_BackL_Lower", "X", 20.0),
             ("Spine_01", "X", 9.0), ("Spine_02", "X", -6.0), ("Hips", "LOCZ", 0.026),
             ("Neck", "X", 10.0), ("Head", "X", 6.0),
             ("Ear_L", "X", 30.0), ("Ear_R", "X", 30.0),
             ("Tail_01", "X", -8.0), ("Tail_02", "X", -6.0),
             ("Tail_03", "Z", -24.0), ("Tail_04", "Z", -28.0)]),
        (12, [("Hips", "LOCZ", 0.018), ("Spine_01", "X", -3.0), ("Neck", "X", 6.0), ("Head", "X", 6.0),
              ("Ear_L", "X", 34.0), ("Ear_R", "X", 34.0),
              ("Tail_01", "X", -8.0), ("Tail_02", "X", -6.0)]),
    ]),
    # Frozen, head up, ears forward, tail stiff. The tell before it bolts — so it is held
    # almost perfectly still, with only enough breath to show it is alive.
    "alert": (60, [
        (0, [("Neck", "X", -14.0), ("Head", "X", -8.0),
             ("Ear_L", "X", -12.0), ("Ear_R", "X", -12.0),
             ("Tail_01", "X", -40.0), ("Tail_02", "X", -20.0)]),
        (30, [("Neck", "X", -13.0), ("Head", "X", -8.0),
              ("Ear_L", "X", -14.0), ("Ear_R", "X", -10.0),
              ("Tail_01", "X", -42.0), ("Tail_02", "X", -18.0)]),
    ]),
    # Heavy breathing, head low, ears back.
    "tired": (60, [
        (0, [("Neck", "X", 16.0), ("Head", "X", 6.0),
             ("Ear_L", "X", 24.0), ("Ear_R", "X", 24.0),
             ("Tail_01", "X", 10.0), ("Spine_01", "X", 4.0)]),
        (12, [("Spine_01", "X", -3.0), ("Neck", "X", 18.0)]),
        (24, [("Spine_01", "X", 4.0), ("Neck", "X", 16.0)]),
        (36, [("Spine_01", "X", -3.0), ("Neck", "X", 18.0), ("Tail_01", "X", 13.0)]),
        (48, [("Spine_01", "X", 4.0), ("Neck", "X", 16.0)]),
    ]),
    # Dangling and wriggling, tail whipping — visibly unhappy about it.
    "carried": (36, [
        (0, [("Leg_FrontL_Upper", "X", -25.0), ("Leg_FrontR_Upper", "X", 15.0),
             ("Leg_BackL_Upper", "X", 20.0), ("Leg_BackR_Upper", "X", -18.0),
             ("Leg_FrontL_Lower", "X", 20.0), ("Leg_FrontR_Lower", "X", 20.0),
             ("Leg_BackL_Lower", "X", 18.0), ("Leg_BackR_Lower", "X", 18.0),
             ("Spine_01", "Z", 10.0), ("Head", "Y", 20.0), ("Tail_01", "Z", 35.0)]),
        (9, [("Leg_FrontL_Upper", "X", 18.0), ("Leg_FrontR_Upper", "X", -22.0),
             ("Leg_BackL_Upper", "X", -16.0), ("Leg_BackR_Upper", "X", 22.0),
             ("Spine_01", "Z", -8.0), ("Head", "Y", -14.0), ("Tail_01", "Z", -30.0)]),
        (18, [("Leg_FrontL_Upper", "X", -22.0), ("Leg_FrontR_Upper", "X", 20.0),
              ("Leg_BackL_Upper", "X", 22.0), ("Leg_BackR_Upper", "X", -14.0),
              ("Spine_01", "Z", 9.0), ("Head", "Y", 16.0), ("Tail_01", "Z", 32.0)]),
        (27, [("Leg_FrontL_Upper", "X", 20.0), ("Leg_FrontR_Upper", "X", -18.0),
              ("Leg_BackL_Upper", "X", -18.0), ("Leg_BackR_Upper", "X", 20.0),
              ("Spine_01", "Z", -10.0), ("Head", "Y", -18.0), ("Tail_01", "Z", -34.0)]),
    ]),
    # Splayed legs, tail streaming. The spin itself is applied by the cat's motion code,
    # exactly as it was with the placeholder — the clip only holds the shape.
    "thrown": (24, [
        (0, [("Leg_FrontL_Upper", "X", -30.0), ("Leg_FrontR_Upper", "X", -30.0),
             ("Leg_BackL_Upper", "X", 26.0), ("Leg_BackR_Upper", "X", 26.0),
             ("Leg_FrontL_Lower", "X", -18.0), ("Leg_FrontR_Lower", "X", -18.0),
             ("Tail_01", "X", -55.0), ("Tail_02", "X", -30.0), ("Tail_03", "Z", 12.0),
             ("Neck", "X", -10.0)]),
        (12, [("Tail_03", "Z", -12.0), ("Tail_04", "Z", 14.0),
              ("Leg_FrontL_Upper", "X", -34.0), ("Leg_BackR_Upper", "X", 30.0)]),
    ]),
}







# --------------------------------------------------------------------------------------
# 17. Validation
# --------------------------------------------------------------------------------------



# --------------------------------------------------------------------------------------
# 18. Export
# --------------------------------------------------------------------------------------



# --------------------------------------------------------------------------------------
# main
# --------------------------------------------------------------------------------------

# The moment of capture: a one-shot startle, ~0.2 s. Legs snatched up under the body,
# back arched, head up, ears forward, tail stiff. Not a pose of any gameplay state —
# CAPTURED lasts zero frames, because the player captures and attaches in the same call —
# so the view fires it once on the way into CARRIED, layered over the carried loop.
#
# It ends on the carried loop's own first pose, so the one-shot fades out into the loop
# rather than snapping to it. Third element False: it plays once and is never looped.
_CARRIED_START = CLIPS["carried"][1][0][1]
_CAPTURED_NEUTRAL = [("Spine_01", "X", 0.0), ("Neck", "X", 0.0),
                     ("Ear_L", "X", 0.0), ("Ear_R", "X", 0.0), ("Tail_01", "X", 0.0)]
CLIPS["captured"] = (5, [
    (0, [("Leg_FrontL_Upper", "X", 0.0), ("Leg_FrontR_Upper", "X", 0.0),
         ("Leg_BackL_Upper", "X", 0.0), ("Leg_BackR_Upper", "X", 0.0)] + _CAPTURED_NEUTRAL),
    # Folded at elbow and knee rather than swung at the hip: swinging the front legs back
    # 55 degrees and the back legs forward 50 made the four paws meet under the belly and
    # knot through each other. Folding raises them toward the body and keeps front in
    # front of back.
    (2, [("Leg_FrontL_Upper", "X", 18.0), ("Leg_FrontR_Upper", "X", 18.0),
         ("Leg_FrontL_Lower", "X", -78.0), ("Leg_FrontR_Lower", "X", -78.0),
         ("Leg_BackL_Upper", "X", -16.0), ("Leg_BackR_Upper", "X", -16.0),
         ("Leg_BackL_Lower", "X", 74.0), ("Leg_BackR_Lower", "X", 74.0),
         ("Spine_01", "X", -8.0), ("Neck", "X", -6.0),
         ("Ear_L", "X", -20.0), ("Ear_R", "X", -20.0), ("Tail_01", "X", -50.0)]),
    (5, list(_CARRIED_START) + _CAPTURED_NEUTRAL),
], False)


RIG_CHAIN = ["Root", "Hips", "Spine_01", "Spine_02", "Neck", "Head", "Jaw"]


def _leg_bleed_check(body, layout):
    """
    Front/back bleed: a leg bone carrying ANY weight on a vertex that another leg's
    extrusion created. The side check cannot see it — both legs are on the same side —
    and it shows up only when the legs move apart, as a face stretched between paws.
    Membership comes from the topology, not from distance; the distance version of this
    gate passed a model with exactly that defect.
    """
    def run():
        failures = []
        limbs, _rings = mk.limb_of(body)
        index_of = {vg.name: vg.index for vg in body.vertex_groups}
        for name in (spec[0] for spec in layout if spec[0].startswith("Leg_")):
            tag = name.split("_")[1]
            idx = index_of.get(name)
            if idx is None:
                continue
            foreign = 0
            for v in body.data.vertices:
                owner = LEG_OF_ID.get(limbs[v.index])
                if owner is None or owner == tag:
                    continue
                if any(g.group == idx and g.weight > 1e-4 for g in v.groups):
                    foreign += 1
            if foreign:
                failures.append("%s weights %d vertices of another leg" % (name, foreign))
        return failures
    return run


def stage_validate_rig(arm, meshes, layout, skin_info):
    notes = [
        "weighting      %s" % ("bone heat" if skin_info["heat"] else "distance fallback"),
        "corrections    %d side-bleed verts stripped, %d moved to their own leg,"
        " %d paw verts weighted directly, %d repaired by distance"
        % (skin_info["stripped"], skin_info["rehomed"], skin_info["paw_verts"],
           skin_info["repaired"]),
    ]
    return mk.validate_rig(arm, meshes, layout, RIG_CHAIN, "COMMON CAT %s" % MODEL_VERSION,
                           notes=notes, extra_checks=[_leg_bleed_check(meshes[0], layout)],
                           max_influences=MAX_INFLUENCES)


DIMENSIONS = {
    "body_length": BODY_LENGTH,
    "body_width": BODY_WIDTH,
    "body_height": BODY_HEIGHT,
    "head_radius": HEAD_RADIUS,
    "leg_length": LEG_LENGTH,
    "tail_length": TAIL_LENGTH,
}


def main():
    coll = mk.scene_setup(COLLECTION)

    # One mesh: torso, neck and head lofted, then muzzle, ears, legs and tail grown out
    # of it by extrusion. Nothing here is a separate overlapping primitive.
    bm = stage_body_head()
    joints = {
        "jaw": stage_muzzle(bm),
        "ears": stage_ears(bm),
        "legs": stage_legs(bm),
        "tail": stage_tail(bm),
    }
    body = stage_finish_body(bm, coll)

    # Eyes and nose stay separate: an eye welded into the skin cannot take its own
    # material, and a future eye bone could not move it.
    face = stage_eyes(coll)

    mats = stage_materials()
    stage_markings(body, mats)
    stage_assign_simple_materials(face, mats)

    all_objs = [body, *face]
    # Cleanup welds vertices, so it has to finish before anything is weighted: weights
    # are per vertex index and remove_doubles rewrites those indices.
    mk.cleanup(all_objs)
    shift_z = mk.drop_to_ground(all_objs)

    # The shape is approved and frozen here. Everything below adds a skeleton and
    # weights; none of it may move a vertex.
    mk.freeze_check(all_objs, FREEZE_PATH, MODEL_VERSION, DIMENSIONS, SHAPE_TOLERANCE_M)

    arm, layout = stage_armature(coll, shift_z, joints)
    skin_info = stage_skin(body, face, arm, layout)
    mk.author_clips(arm, CLIPS, FPS, "COMMON CAT %s" % MODEL_VERSION)
    rig_failures = stage_validate_rig(arm, all_objs, layout, skin_info)

    mk.validate_mesh(all_objs, "COMMON CAT %s" % MODEL_VERSION)
    mk.export_glb(all_objs, arm, SOURCE_PATH, EXPORT_PATH)

    if rig_failures:
        print("rig validation failed: %d problem(s)" % len(rig_failures))
        sys.exit(3)


if __name__ == "__main__":
    main()
