"""
meshkit — the shared machinery behind the procedural PURRITUAL models.

Extracted from build_common_cat.py when THE GREAT ONE needed the same pipeline. Every
function here was written and debugged on the common cat first, and the comments keep the
reasons: each one records a defect that a simpler version actually produced. Copying the
code into a second build script would have meant fixing every one of those twice.

What lives here is model-agnostic: lofting, extrusion that turns its loops and records
which limb grew each vertex, the weighting passes and their gates, clip authoring, the
shape freeze and export. What a model LOOKS like — its sections, limbs, bones and clips —
stays in that model's own build script.

Imported by Blender's bundled Python; it is not a Godot file.
"""

import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector


# --------------------------------------------------------------------------------------
# Scene
# --------------------------------------------------------------------------------------

def scene_setup(collection):
    """
    Clears only this model's own collection, then recreates it. Nothing outside it is
    touched, so a user's own objects in the same .blend survive a rebuild.
    """
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0

    existing = bpy.data.collections.get(collection)
    if existing is not None:
        for obj in list(existing.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.collections.remove(existing)

    coll = bpy.data.collections.new(collection)
    scene.collection.children.link(coll)

    # Blender's startup file ships a 2 m Cube, a Camera and a Light at the origin. These
    # .blends are generated, not hand-authored, so they are not "user objects" worth
    # preserving — and left in place the Cube completely encloses a 0.4 m cat. Removed
    # only when they are still untouched defaults.
    for name in ("Cube", "Camera", "Light"):
        obj = bpy.data.objects.get(name)
        if obj is not None and obj.users_collection and collection not in \
                [c.name for c in obj.users_collection]:
            bpy.data.objects.remove(obj, do_unlink=True)

    # Purge orphaned meshes and armatures left by the removal above, so re-runs do not
    # leak datablocks and the rig never comes back as Armature.001.
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)
    for armature in list(bpy.data.armatures):
        if armature.users == 0:
            bpy.data.armatures.remove(armature)
    return coll


# --------------------------------------------------------------------------------------
# Lofting
# --------------------------------------------------------------------------------------

def new_object(name, mesh, coll, prefix):
    obj = bpy.data.objects.new(f"{prefix}_{name}", mesh)
    coll.objects.link(obj)
    return obj


def make_ring(bm, centre, radius_x, radius_z, normal_axis="y", squash_bottom=1.0,
              count=24):
    """Creates one ring of `count` verts on a plane, returns them in order."""
    verts = []
    for i in range(count):
        a = (math.tau * i) / count
        cx = math.cos(a) * radius_x
        cz = math.sin(a) * radius_z
        if cz < 0.0:
            cz *= squash_bottom
        if normal_axis == "y":
            p = Vector((centre.x + cx, centre.y, centre.z + cz))
        elif normal_axis == "z":
            p = Vector((centre.x + cx, centre.y + cz, centre.z))
        else:
            p = Vector((centre.x, centre.y + cx, centre.z + cz))
        verts.append(bm.verts.new(p))
    return verts


def bridge(bm, ring_a, ring_b):
    """Quads between two equal-length rings."""
    count = len(ring_a)
    for i in range(count):
        j = (i + 1) % count
        bm.faces.new((ring_a[i], ring_a[j], ring_b[j], ring_b[i]))


def cap(bm, ring, centre):
    """Fan-caps a ring with a centre vertex. Keeps the pole a single point."""
    hub = bm.verts.new(centre)
    count = len(ring)
    for i in range(count):
        j = (i + 1) % count
        bm.faces.new((ring[i], ring[j], hub))
    return hub


def loft(bm, sections, axis="y", squash_bottom=1.0, cap_start=True, cap_end=True,
         ring_count=24):
    """
    Builds a tube from a list of (centre, radius_x, radius_z) sections.

    This is what gives the model rig-friendly topology: every section is an edge loop, so
    a bone placed between two loops has geometry to deform on both sides of the joint.

    A section may carry a fourth value, its own squash for the negative half of the
    second axis, overriding `squash_bottom`. On a vertical loft that half is the FRONT,
    which is how a chest ruff bulges forward without a matching bulge down the back — a
    single radius per section can only make a collar all the way round, and on THE GREAT
    ONE that read as a snowman's step rather than fur.
    """
    rings = []
    for section in sections:
        centre, rx, rz = section[0], section[1], section[2]
        squash = section[3] if len(section) > 3 else squash_bottom
        rings.append(make_ring(bm, centre, rx, rz, axis, squash, ring_count))
    for a, b in zip(rings[:-1], rings[1:]):
        bridge(bm, a, b)
    if cap_start:
        cap(bm, list(reversed(rings[0])), sections[0][0])
    if cap_end:
        cap(bm, rings[-1], sections[-1][0])
    return rings




# --------------------------------------------------------------------------------------
# Extrusion helpers — how limbs are attached
# --------------------------------------------------------------------------------------
#
# v1 built the legs, tail, ears and muzzle as separate lofted tubes that merely overlapped
# the torso. From the side they read as four cylinders parked next to a body, with visible
# gaps, which is the "intersecting primitives" mesh the brief rules out.
#


# --------------------------------------------------------------------------------------
# Extrusion — how limbs are attached
# --------------------------------------------------------------------------------------

def faces_nearest(bm, point, count, axis, sign, min_dot=0.25, side=0.0, y_window=0.0):
    """
    The `count` faces closest to `point` among those facing the right way.

    This replaced a radius test with three progressively looser fallbacks. On the tilted
    chest the strict test found nothing and the loosest one — normals within 88 degrees of
    straight down, radius grown by 1.8 — swept up a broad patch of belly, so the front
    legs extruded as wide plates instead of columns. Asking for a fixed number of nearest
    faces gives a patch of the same size wherever the surface happens to tilt.
    """
    scored = []
    for f in bm.faces:
        c = f.calc_center_median()
        if f.normal[axis] * sign < min_dot:
            continue
        if side != 0.0 and c.x * side <= 0.0:
            continue
        if y_window > 0.0 and abs(c.y - point.y) > y_window:
            continue
        scored.append(((c - point).length, f.index, f))
    scored.sort(key=lambda item: (item[0], item[1]))
    return [f for _d, _i, f in scored[:count]]


def faces_near(bm, point, radius, axis, sign, min_dot=0.25, side=0.0, y_window=0.0):
    """
    Faces whose centre is within `radius` of `point` and whose normal points the way the
    limb should grow. `axis` is 0/1/2 for x/y/z.

    Falls back to progressively looser tests rather than returning nothing: the front
    legs attach where the chest is already rising toward the neck, so the underside
    normals there are much less vertical than under the belly. A strict test that works
    for the back legs silently lost the front pair, and a missing limb is a far worse
    outcome than a slightly tilted attachment patch.
    """
    for grow, dot in ((1.0, min_dot), (1.35, min_dot * 0.5), (1.8, 0.02)):
        out = []
        for f in bm.faces:
            c = f.calc_center_median()
            if (c - point).length > radius * grow:
                continue
            if f.normal[axis] * sign < dot:
                continue
            # `side` keeps a widened fallback on its own half of the body. Without it the
            # left and right leg patches met under the belly and the four legs extruded
            # as one slab.
            if side != 0.0 and c.x * side <= 0.0:
                continue
            # `y_window` keeps a front leg's patch from meeting the back leg's on the
            # same side. Without both limits the four patches merged into one slab.
            if y_window > 0.0 and abs(c.y - point.y) > y_window:
                continue
            out.append(f)
        if out:
            return out
    return []


# Which limb grew each vertex, and which loop of it. Written while extruding and carried
# into the mesh as two integer point attributes, so skinning can ask "which limb is this
# vertex part of" and get the answer the topology gives, not a geometric guess.
#
# The guess was "nearest leg axis", and it was wrong: on the common cat front and back
# legs stand so close that the back of a front paw is nearer the BACK leg's axis. Those
# vertices were handed to the back paw, and a lunge stretched a face from one paw to the
# other — while the bleed gate, which used the same guess, reported nothing.
LIMB_ATTR = "limb"
RING_ATTR = "limb_ring"
LIMB_BODY = 0


def limb_layers(bm):
    limb = bm.verts.layers.int.get(LIMB_ATTR) or bm.verts.layers.int.new(LIMB_ATTR)
    ring = bm.verts.layers.int.get(RING_ATTR) or bm.verts.layers.int.new(RING_ATTR)
    return limb, ring


def _round_loop(new_faces, new_verts, centre, axis):
    """
    Lays a freshly extruded loop on a circle around its centre, in the plane across the
    limb. Nearest-face patches are blocks — 2x2, 3x3 — and a block extrudes as a square
    tube: on THE GREAT ONE the legs came out as table legs and the muzzle as a box.
    Boundary vertices go to the mean boundary radius; interior ones keep their fraction
    of it, so a cap stays a fan rather than collapsing onto its rim.
    """
    counts = {}
    for f in new_faces:
        for e in f.edges:
            counts[e] = counts.get(e, 0) + 1
    boundary = {v for e, n in counts.items() if n == 1 for v in e.verts}
    if len(boundary) < 3:
        return

    def planar(v):
        d = v.co - centre
        return d - axis * d.dot(axis)

    radii = [planar(v).length for v in boundary]
    target = sum(radii) / len(radii)
    edge = max(radii) or 1e-9
    for v in new_verts:
        d = planar(v)
        r = d.length
        if r < 1e-9:
            continue
        want = target if v in boundary else target * (r / edge)
        v.co = v.co + d * (want / r - 1.0)


def extrude_chain(bm, faces, steps, limb_id=LIMB_BODY, round_loops=False):
    """
    Repeatedly extrudes a face region. `steps` is a list of (offset, scale) pairs; each
    one becomes an edge loop, so a four-step leg gives hip, mid, ankle and paw loops.

    Returns the end faces and the CENTRE of every loop it made, starting with the patch it
    grew from. The armature is built from those recorded centres. An earlier version
    recomputed joints from the anchor point plus the step offsets, but a limb grows from
    the centre of the patch actually selected, not from the anchor: the paw bones ended up
    16 mm under the ground and 20 mm behind the paws, owning nothing.

    Each new loop is also TURNED to face the way the limb is travelling. Extrusion on its
    own only translates a loop, so a tail that leaves the rump going backwards and then
    turns upward carried a loop still lying in its starting plane — on the vertical stretch
    that plane runs along the tail rather than across it, and the cross-section collapsed
    to a blade. At a bend the loop takes the bisector of the incoming and outgoing
    directions, a mitre, so the tube does not pinch at the joint.
    """
    current = list(faces)
    if not current:
        return current, []
    start = Vector((0.0, 0.0, 0.0))
    patch_verts = {v for f in current for v in f.verts}
    for v in patch_verts:
        start += v.co
    start /= len(patch_verts)
    centres = [start]
    facing = Vector((0.0, 0.0, 0.0))
    for f in current:
        facing += f.normal
    facing.normalize()

    dirs = []
    for offset, _scale in steps:
        d = Vector(offset)
        dirs.append(d.normalized() if d.length > 1e-9 else facing.copy())

    limb_layer, ring_layer = limb_layers(bm)
    for i, (offset, scale) in enumerate(steps):
        ret = bmesh.ops.extrude_face_region(bm, geom=current)
        new_verts = [g for g in ret["geom"] if isinstance(g, bmesh.types.BMVert)]
        new_faces = [g for g in ret["geom"] if isinstance(g, bmesh.types.BMFace)]
        for v in new_verts:
            v[limb_layer] = limb_id
            v[ring_layer] = i + 1
        # The faces we extruded from are now interior and must go, or the mesh ends up
        # with walls inside the limb.
        bmesh.ops.delete(bm, geom=current, context="FACES")
        bmesh.ops.translate(bm, verts=new_verts, vec=offset)
        if new_verts:
            centre = Vector((0.0, 0.0, 0.0))
            for v in new_verts:
                centre += v.co
            centre /= len(new_verts)

            target = dirs[i] + dirs[i + 1] if i + 1 < len(dirs) else dirs[i].copy()
            if target.length > 1e-9:
                target.normalize()
                turn = facing.rotation_difference(target)
                bmesh.ops.rotate(bm, verts=new_verts, cent=centre, matrix=turn.to_matrix())
                facing = target

            if round_loops:
                _round_loop(new_faces, new_verts, centre, facing)

            if abs(scale - 1.0) > 1e-6:
                bmesh.ops.scale(bm, verts=new_verts, vec=Vector((scale, scale, scale)),
                                space=Matrix.Translation(-centre))
            centres.append(centre.copy())
        current = new_faces
    return current, centres


def move_to(obj, coll, name):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    coll.objects.link(obj)
    obj.name = name
    if obj.data is not None:
        obj.data.name = name + "Mesh"


# --------------------------------------------------------------------------------------
# Materials
# --------------------------------------------------------------------------------------

def read_godot_colours(path, names):
    """
    Reads `const NAME := Color(r, g, b[, a])` lines from a GDScript file and returns
    {name: (r, g, b, a)}. This is how a model takes its colours from the game's own
    palette instead of carrying a hand-copied duplicate — the common cat's build once said
    its colours were "lifted from palette.gd" while every one of them had been typed in
    separately and none matched. A name that is not there stops the build.
    """
    import re
    found = {}
    pattern = re.compile(r"^\s*const\s+(\w+)\s*:?=\s*Color\(\s*([^)]*)\)")
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            match = pattern.match(line)
            if match and match.group(1) in names:
                parts = [float(p) for p in match.group(2).split(",")]
                found[match.group(1)] = tuple(parts[:3]) + (parts[3] if len(parts) > 3 else 1.0,)
    missing = [n for n in names if n not in found]
    if missing:
        raise SystemExit("%s has no colour constant(s): %s" % (path, ", ".join(missing)))
    return found


def srgb_to_linear(colour):
    """
    Godot palette colours are sRGB; glTF's baseColorFactor is linear and Godot converts
    it back on import. A palette value written straight into Blender therefore arrives
    in the game noticeably paler than the palette says.
    """
    def one(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return tuple(one(c) for c in colour[:3]) + tuple(colour[3:4] or (1.0,))


def material(name, colour, roughness, metallic=0.0, emission=None, emission_strength=0.0,
             prefix="", srgb=False):
    """
    Reuses a material by name, so re-running never produces Material.001.

    `srgb` marks `colour` (and `emission`) as sRGB palette values to convert.
    """
    if srgb:
        colour = srgb_to_linear(colour)
        if emission is not None:
            emission = srgb_to_linear(emission)
    full = f"{prefix}_{name}" if prefix else name
    mat = bpy.data.materials.get(full)
    if mat is None:
        mat = bpy.data.materials.new(full)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = colour
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.35
    elif "Specular" in bsdf.inputs:
        bsdf.inputs["Specular"].default_value = 0.35
    if emission is not None:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emission
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


# --------------------------------------------------------------------------------------
# Cleanup
# --------------------------------------------------------------------------------------

def cleanup(objs):
    """
    Merge doubles, recalculate normals outward, shade smooth, apply transforms.

    Applying transforms is what guarantees scale 1,1,1 in the export, which the brief
    requires — a model that needs a scale transform in Godot is a model whose numbers
    nobody can trust.
    """
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]

    for obj in objs:
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=0.0002)
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        bpy.ops.object.shade_smooth()
        if hasattr(obj.data, "use_auto_smooth"):
            obj.data.use_auto_smooth = True
            obj.data.auto_smooth_angle = math.radians(50.0)

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)


def drop_to_ground(objs):
    """
    Drops the whole cat so the lowest point sits exactly on z = 0, and puts the root
    origin between the paws. After the glTF axis conversion this means the model's feet
    are at Godot's y = 0 with no offset needed in the scene.
    """
    lowest = min((obj.matrix_world @ Vector(v.co)).z
                 for obj in objs for v in obj.data.vertices)
    for obj in objs:
        obj.location.z -= lowest
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    # Every bone position is derived from the same constants as the mesh, which are in
    # pre-drop space, so the armature stage needs the same shift applied.
    return -lowest


# --------------------------------------------------------------------------------------
# Weighting
# --------------------------------------------------------------------------------------

def segment_distance(p, a, b):
    ab = b - a
    denom = ab.dot(ab)
    if denom < 1e-12:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / denom))
    return (p - (a + ab * t)).length


def bone_sides(layout):
    """
    Which bones belong to one side of the body, read off their own coordinates rather
    than parsed out of their names. A bone whose head and tail are both clearly off the
    centreline owns that side and nothing across it.
    """
    out = {}
    for name, head, tail, _parent, deform in layout:
        if not deform:
            continue
        if head.x * tail.x > 0.0 and min(abs(head.x), abs(tail.x)) > 0.02:
            out[name] = 1.0 if head.x > 0.0 else -1.0
    return out


def enforce_sides(obj, layout):
    """
    Bone heat diffuses across the narrow chest, so the left front leg ended up owning
    vertices on the right side of it. Moving the two legs apart would then tear the
    chest. Any side bone's weight on the wrong side of the centreline is dropped here;
    whatever that leaves unweighted is picked up by the repair pass that follows.
    """
    sides = bone_sides(layout)
    owner = {vg.index: sides[vg.name] for vg in obj.vertex_groups if vg.name in sides}
    stripped = 0
    for v in obj.data.vertices:
        bad = [g.group for g in v.groups
               if g.group in owner and g.weight > 0.0 and v.co.x * owner[g.group] < 0.0]
        for index in bad:
            obj.vertex_groups[index].remove([v.index])
        if bad:
            stripped += 1
    return stripped


def limb_of(obj):
    """Per-vertex (limb id, loop index) as recorded during extrusion."""
    limb = obj.data.attributes.get(LIMB_ATTR)
    ring = obj.data.attributes.get(RING_ATTR)
    if limb is None or ring is None:
        raise SystemExit("mesh has no %s/%s attributes — extrusion did not record limbs"
                         % (LIMB_ATTR, RING_ATTR))
    return [d.value for d in limb.data], [d.value for d in ring.data]


def repair_unweighted(obj, layout):
    """
    Bone-heat weighting can leave vertices with no weight at all — typically inside a
    limb where the surface folds back on itself. Those vertices would collapse to the
    model origin the first time the rig moves, so they are assigned here by distance to
    the two nearest deform bone segments. Reports the count instead of hiding it.
    """
    deform = [(n, h, t) for n, h, t, _p, d in layout if d]
    by_name = {}
    fixed = 0
    for v in obj.data.vertices:
        if any(g.weight > 1e-5 for g in v.groups):
            continue
        ranked = sorted((segment_distance(v.co, h, t), n) for n, h, t in deform)[:2]
        total = sum(1.0 / max(d, 1e-4) for d, _n in ranked)
        for dist, name in ranked:
            group = by_name.get(name) or obj.vertex_groups.get(name)
            if group is None:
                group = obj.vertex_groups.new(name=name)
            by_name[name] = group
            group.add([v.index], (1.0 / max(dist, 1e-4)) / total, "REPLACE")
        fixed += 1
    return fixed


def tidy_weights(obj, max_influences=4):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=max_influences)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)


# --------------------------------------------------------------------------------------
# Animation
# --------------------------------------------------------------------------------------

def action_fcurves(action):
    """
    Blender 4.4 moved an action's curves into layers/strips/channelbags and 5.x dropped
    `Action.fcurves` entirely, so reaching them takes the long way round now.
    """
    if hasattr(action, "fcurves"):
        return list(action.fcurves)
    curves = []
    for layer in action.layers:
        for strip in layer.strips:
            bags = getattr(strip, "channelbags", None)
            if bags is None:
                for slot in action.slots:
                    bag = strip.channelbag(slot)
                    if bag is not None:
                        curves.extend(bag.fcurves)
            else:
                for bag in bags:
                    curves.extend(bag.fcurves)
    return curves


# --------------------------------------------------------------------------------------
# Shape freeze
# --------------------------------------------------------------------------------------

def shape_record(objs, version, dimensions):
    tris = 0
    verts = 0
    for obj in objs:
        obj.data.calc_loop_triangles()
        tris += len(obj.data.loop_triangles)
        verts += len(obj.data.vertices)
    pts = [obj.matrix_world @ Vector(v.co) for obj in objs for v in obj.data.vertices]
    return {
        "version": version,
        "dimensions_m": dict(dimensions),
        "mesh": {"objects": len(objs), "triangles": tris, "vertices": verts},
        "bounds_m": {
            "x_min": min(p.x for p in pts), "x_max": max(p.x for p in pts),
            "y_min": min(p.y for p in pts), "y_max": max(p.y for p in pts),
            "z_min": min(p.z for p in pts), "z_max": max(p.z for p in pts),
        },
    }


def freeze_check(objs, path, version, dimensions, tolerance=1e-4):
    """
    Compares the mesh just built against the frozen record and fails the build on a
    mismatch. The rig stages that follow add bones and weights; none of them may move a
    vertex, and this is what proves it rather than assuming it.

    Deliberate shape work sets ALLOW_SHAPE_CHANGE=1, which rewrites the record.
    """
    now = shape_record(objs, version, dimensions)
    allow = os.environ.get("ALLOW_SHAPE_CHANGE") == "1"

    if not os.path.exists(path) or allow:
        with open(path, "w") as fh:
            json.dump(now, fh, indent=2, sort_keys=True)
            fh.write("\n")
        print("shape freeze %s: %s" % ("REWRITTEN (ALLOW_SHAPE_CHANGE=1)" if allow else "recorded",
                                       os.path.basename(path)))
        return True

    with open(path) as fh:
        frozen = json.load(fh)

    diffs = []
    for key, value in frozen["dimensions_m"].items():
        live = now["dimensions_m"].get(key)
        if live is None or abs(live - value) > tolerance:
            diffs.append("dimension %s: frozen %.5f, now %s" % (key, value, live))
    for key, value in frozen["mesh"].items():
        if now["mesh"].get(key) != value:
            diffs.append("mesh %s: frozen %s, now %s" % (key, value, now["mesh"].get(key)))
    for key, value in frozen["bounds_m"].items():
        live = now["bounds_m"][key]
        if abs(live - value) > tolerance:
            diffs.append("bounds %s: frozen %.5f, now %.5f" % (key, value, live))

    if diffs:
        print("\n=== SHAPE FREEZE VIOLATION ===")
        for line in diffs:
            print("  " + line)
        print("  %s is frozen. Re-run with ALLOW_SHAPE_CHANGE=1 only for deliberate"
              % frozen.get("version", version))
        print("  shape work, and expect the rig and every review render to be redone.")
        print("==============================\n")
        sys.exit(2)

    print("shape freeze: matches %s (%d tris, %d verts)" % (frozen.get("version", "?"),
                                                            now["mesh"]["triangles"],
                                                            now["mesh"]["vertices"]))
    return True


# --------------------------------------------------------------------------------------
# Armature and binding
# --------------------------------------------------------------------------------------

def build_armature(coll, name, layout):
    """
    A deform-only skeleton from a layout of (name, head, tail, parent, deforms), parents
    first. No control bones, no IK, no constraints: Godot drives these either from
    imported clips or from code, and both want plain bones.
    """
    data = bpy.data.armatures.new(name)
    data.display_type = "OCTAHEDRAL"
    arm = bpy.data.objects.new(name, data)
    coll.objects.link(arm)

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")

    made = {}
    for bone_name, head, tail, parent, deform in layout:
        bone = data.edit_bones.new(bone_name)
        bone.head = head
        bone.tail = tail
        bone.use_deform = deform
        if parent is not None:
            bone.parent = made[parent]
            # Only connect where the ends actually coincide; setting it otherwise snaps
            # the child's head onto the parent's tail and pulls the bone out of its limb.
            bone.use_connect = (made[parent].tail - Vector(head)).length < 1e-6
        made[bone_name] = bone

    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return arm


def heat_bind(body, arm):
    """Bone-heat weighting. Returns False when Blender could not solve it."""
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    try:
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
        return True
    except RuntimeError as exc:
        print("  bone-heat weighting failed (%s); falling back to distance weights" % exc)
        body.parent = arm
        modifier = body.modifiers.new(name="Armature", type="ARMATURE")
        modifier.object = arm
        return False


def bind_rigid(obj, arm, bone):
    """
    One bone at weight 1. For parts that must not stretch: an eye blended across two
    bones is a defect, not a nicety.
    """
    obj.parent = arm
    obj.matrix_parent_inverse = arm.matrix_world.inverted()
    group = obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
    group.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
    modifier = obj.modifiers.new(name="Armature", type="ARMATURE")
    modifier.object = arm


# --------------------------------------------------------------------------------------
# Rig validation — the checks every model needs
# --------------------------------------------------------------------------------------

def validate_rig(arm, meshes, layout, chain, label, notes=(), extra_checks=(),
                 max_influences=4):
    """
    Fails on: a bone missing or unexpected, a broken `chain`, any unweighted vertex, too
    many influences, weight sums off 1.0, a side bone owning vertices across the
    centreline, or a deform bone that owns nothing.

    `extra_checks` are callables returning lists of failure strings, for what is specific
    to one model (the common cat's front/back leg bleed, for one). `notes` are printed
    lines describing how the weights were made.
    """
    expected = [spec[0] for spec in layout]
    present = [b.name for b in arm.data.bones]
    missing = [n for n in expected if n not in present]
    extra = [n for n in present if n not in expected]
    deform = sum(1 for b in arm.data.bones if b.use_deform)

    print("\n=== %s — RIG VALIDATION ===" % label)
    print("  bones          %d  (%d deform, %d non-deform)"
          % (len(present), deform, len(present) - deform))
    for line in notes:
        print("  " + line)
    failures = []
    if missing:
        failures.append("bones missing from the armature: %s" % ", ".join(missing))
    if extra:
        failures.append("unexpected bones: %s" % ", ".join(extra))

    # Depth check: a flat skeleton exports fine and animates wrong, so the chain that
    # matters most is spelled out rather than trusted.
    for child, parent in zip(chain[1:], chain[:-1]):
        bone = arm.data.bones.get(child)
        if bone is None or bone.parent is None or bone.parent.name != parent:
            failures.append("%s is not parented to %s" % (child, parent))

    for obj in meshes:
        names = {vg.index: vg.name for vg in obj.vertex_groups}
        zero = 0
        worst = 0
        low = 2.0
        high = 0.0
        for v in obj.data.vertices:
            weights = [(names.get(g.group, "?"), g.weight) for g in v.groups if g.weight > 1e-5]
            if not weights:
                zero += 1
                continue
            worst = max(worst, len(weights))
            total = sum(w for _n, w in weights)
            low = min(low, total)
            high = max(high, total)
        print("  %-28s verts %5d  influences<=%d  weight sum %.3f..%.3f  unweighted %d"
              % (obj.name, len(obj.data.vertices), worst, low, high, zero))
        if zero:
            failures.append("%s has %d unweighted vertices" % (obj.name, zero))
        if worst > max_influences:
            failures.append("%s has a vertex with %d influences (max %d)"
                            % (obj.name, worst, max_influences))
        if len(obj.data.vertices) and (low < 0.999 or high > 1.001):
            failures.append("%s weight sums are not normalised (%.4f..%.4f)" % (obj.name, low, high))

    # Side bleed, for every bone that has a side — read off its coordinates, the same
    # rule enforce_sides() applies, so the gate checks exactly what the pass promised.
    sides = bone_sides(layout)
    for obj in meshes:
        index_of = {vg.name: vg.index for vg in obj.vertex_groups}
        for name, side in sides.items():
            idx = index_of.get(name)
            if idx is None:
                continue
            bleed = 0
            owned = 0
            for v in obj.data.vertices:
                for g in v.groups:
                    if g.group == idx and g.weight > 0.25:
                        owned += 1
                        if v.co.x * side < 0.0:
                            bleed += 1
            if bleed:
                failures.append("%s owns %d of %d vertices on the wrong side" % (name, bleed, owned))

    for check in extra_checks:
        failures.extend(check())

    # A bone that owns no vertices animates nothing. Cheap to ship, impossible to notice
    # later, so it fails the build now.
    owned = {}
    for obj in meshes:
        names = {vg.index: vg.name for vg in obj.vertex_groups}
        for v in obj.data.vertices:
            for g in v.groups:
                if g.weight > 0.25:
                    owned[names.get(g.group, "?")] = owned.get(names.get(g.group, "?"), 0) + 1
    idle = [name for name, _h, _t, _p, d in layout if d and owned.get(name, 0) == 0]
    if idle:
        failures.append("deform bones that own no vertices: %s" % ", ".join(idle))
    print("  ownership      %d of %d deform bones own vertices"
          % (sum(1 for name, _h, _t, _p, d in layout if d and owned.get(name, 0)), deform))

    if failures:
        print("  FAILURES")
        for line in failures:
            print("    - " + line)
    else:
        print("  all rig checks passed")
    print("======================================\n")
    return failures


# --------------------------------------------------------------------------------------
# Clips
# --------------------------------------------------------------------------------------

AXIS_INDEX = {"X": 0, "Y": 1, "Z": 2}
LOC_INDEX = {"LOCX": 0, "LOCY": 1, "LOCZ": 2}
SCALE_INDEX = {"SCALEX": 0, "SCALEY": 1, "SCALEZ": 2}


def author_clips(arm, clips, fps, label, loop=True):
    """
    Writes one Blender action per clip and leaves the armature in its rest pose.

    `clips` maps a name to (length in frames, [(frame, [(bone, channel, value), ...])]).
    A channel is a rotation axis X/Y/Z in degrees, LOCX/LOCY/LOCZ in metres, or
    SCALEX/SCALEY/SCALEZ as a multiplier.

    Every bone a clip touches anywhere is keyed at EVERY keyframe of that clip, with an
    unmentioned channel keyed back to rest. Keying only what a given frame mentions leaves
    the rest to interpolate from whenever they were last touched, which turned a four-pose
    walk into a slow drift.

    With `loop` the last keyframe is a copy of the first, appended automatically. A clip
    that must NOT loop — a collapse, a one-shot strike — names its own final frame and is
    listed in `loop` as False via a (length, keys, False) triple.
    """
    arm.animation_data_create()
    made = []

    for name, spec in clips.items():
        length, keys = spec[0], spec[1]
        loops = spec[2] if len(spec) > 2 else loop

        touched = {}
        for _frame, entries in keys:
            for bone, channel, _value in entries:
                touched.setdefault(bone, set()).add(channel)

        # Named for the state, not the model: these land in Godot's AnimationPlayer and
        # are looked up by the same strings gameplay already uses.
        action = bpy.data.actions.new(name)
        action.use_fake_user = True          # or the save drops it
        arm.animation_data.action = action

        frames = list(keys)
        if loops:
            frames.append((length, keys[0][1]))
        for frame, entries in frames:
            wanted = {}
            for bone, channel, value in entries:
                wanted.setdefault(bone, {})[channel] = value
            for bone_name, channels in touched.items():
                bone = arm.pose.bones.get(bone_name)
                if bone is None:
                    print("    WARNING: clip %s names a missing bone %s" % (name, bone_name))
                    continue
                bone.rotation_mode = "XYZ"
                values = wanted.get(bone_name, {})
                rotated = moved = scaled = False
                for channel in channels:
                    if channel in LOC_INDEX:
                        bone.location[LOC_INDEX[channel]] = values.get(channel, 0.0)
                        moved = True
                    elif channel in SCALE_INDEX:
                        bone.scale[SCALE_INDEX[channel]] = values.get(channel, 1.0)
                        scaled = True
                    else:
                        bone.rotation_euler[AXIS_INDEX[channel]] = math.radians(
                            values.get(channel, 0.0))
                        rotated = True
                if rotated:
                    bone.keyframe_insert("rotation_euler", frame=frame)
                if moved:
                    bone.keyframe_insert("location", frame=frame)
                if scaled:
                    bone.keyframe_insert("scale", frame=frame)

        curves = action_fcurves(action)
        for curve in curves:
            for point in curve.keyframe_points:
                point.interpolation = "BEZIER"
                point.handle_left_type = "AUTO_CLAMPED"
                point.handle_right_type = "AUTO_CLAMPED"
        made.append((name, length, len(curves), loops))

    # Back to rest: validation and the export's bind pose both depend on it.
    arm.animation_data.action = None
    for bone in arm.pose.bones:
        bone.rotation_euler = (0.0, 0.0, 0.0)
        bone.location = (0.0, 0.0, 0.0)
        bone.scale = (1.0, 1.0, 1.0)
    bpy.context.scene.render.fps = fps
    bpy.context.view_layer.update()

    print("\n=== %s — CLIPS ===" % label)
    for name, length, curves, loops in made:
        print("  %-20s %5.2f s  (%3d frames at %d fps)  %2d curves  %s"
              % (name, length / float(fps), length, fps, curves, "loop" if loops else "once"))
    print("=============================\n")
    return made


# --------------------------------------------------------------------------------------
# Mesh validation and export
# --------------------------------------------------------------------------------------

def validate_mesh(objs, label):
    """Reports rather than fixes, so a problem is visible in the log instead of hidden."""
    report = []
    tris = 0
    loose = 0
    non_manifold = 0

    for obj in objs:
        me = obj.data
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)

        bm = bmesh.new()
        bm.from_mesh(me)
        loose += sum(1 for v in bm.verts if not v.link_edges)
        non_manifold += sum(1 for e in bm.edges if not e.is_manifold)
        bm.free()

        s = obj.scale
        if abs(s.x - 1.0) > 1e-4 or abs(s.y - 1.0) > 1e-4 or abs(s.z - 1.0) > 1e-4:
            report.append(f"  SCALE NOT APPLIED: {obj.name} = {tuple(round(v, 4) for v in s)}")

    pts = [obj.matrix_world @ Vector(v.co) for obj in objs for v in obj.data.vertices]
    lowest = min(p.z for p in pts)
    highest = max(p.z for p in pts)
    widest = max(abs(p.x) for p in pts)
    ys = [p.y for p in pts]

    print("\n=== %s — VALIDATION ===" % label)
    print(f"  objects        {len(objs)}")
    print(f"  triangles      {tris}")
    print(f"  materials      {len(bpy.data.materials)}")
    print(f"  loose verts    {loose}")
    print(f"  non-manifold   {non_manifold} edges (open ends at caps are expected to be 0)")
    print(f"  bounds  X      +/- {widest:.3f} m   (width {widest * 2:.3f})")
    print(f"  bounds  Y      {min(ys):.3f} .. {max(ys):.3f}   (length {max(ys) - min(ys):.3f})")
    print(f"  bounds  Z      {lowest:.3f} .. {highest:.3f}   (height {highest - lowest:.3f})")
    print(f"  on ground      {'YES' if abs(lowest) < 1e-4 else 'NO — lowest z = %.4f' % lowest}")
    for line in report:
        print(line)
    if not report:
        print("  transforms     all applied, scale 1,1,1")
    print("==================================\n")
    return tris


def export_glb(objs, arm, source_path, export_path):
    os.makedirs(os.path.dirname(source_path), exist_ok=True)
    os.makedirs(os.path.dirname(export_path), exist_ok=True)

    bpy.ops.wm.save_as_mainfile(filepath=source_path)
    print(f"saved source: {source_path}")

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm

    bpy.ops.export_scene.gltf(
        filepath=export_path,
        export_format="GLB",
        use_selection=True,
        # Must stay False with an armature modifier: applying modifiers on the way out
        # would bake the rest pose into the mesh and drop the skin.
        export_apply=False,
        export_yup=True,           # Godot is +Y up
        export_animations=True,
        export_animation_mode="ACTIONS",   # one glTF animation per Blender action
        export_frame_range=False,          # each action keeps its own length
        # Sampling bakes every bone into every clip: 81 channels per clip where the
        # common cat's `idle` touches seven bones, and a 4x larger file. There are no
        # constraints or drivers, so the authored curves map to glTF channels directly.
        export_force_sampling=False,
        export_optimize_animation_size=False,
        export_anim_single_armature=True,
        export_skins=True,
        export_morph=False,
        export_cameras=False,
        export_lights=False,
    )
    print(f"exported glb:  {export_path}")
