"""
Poses COMMON CAT's rig and reports what the skin did.

    blender --background --python tools/pose_test_common_cat.py

A rig that exports cleanly can still be wrong: weights can tear a limb, a bone can turn
out to own nothing, or a vertex left unweighted can collapse to the model origin. None of
that is visible in a rest-pose render, which is why this exists as a separate pass.

For each test pose it

  * evaluates the armature modifier and measures how far every vertex actually moved,
  * fails on a vertex that moved absurdly far (the signature of a collapse to origin),
  * fails if the REST pose is not bit-identical to the unposed mesh,
  * fails if any edge stretches past MAX_STRETCH times its rest length (a torn face),
  * renders the pose so the deformation can be judged by eye.

Workbench again for the renders, for the reason given in render_common_cat.py: it cannot
be under- or over-exposed, so a bad image means bad geometry rather than bad lighting.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_common_cat as R          # camera, framing and render helpers

OUT = os.path.join(R.HERE, "assets/models/cats/common_cat/export/review")

# A vertex should not travel further than the model is long. Anything beyond this is not
# a pose, it is a weighting bug — most often a vertex with no weight snapping to the
# origin. A fraction of the model's own span rather than metres: 0.45 m was right for the
# 0.49 m common cat and rejected a 4.6 m boss swinging its paw 1.2 m.
MAX_TRAVEL_FRACTION = 0.92

# No edge may stretch past this multiple of its rest length. A face torn between two
# limbs — a vertex of one paw weighted to the other — stretched 8.5x in the lunge while
# every travel and weight check passed; ordinary deformation at the most extreme pose
# here stays under 3x. Edges shorter than 1 mm are skipped: their ratio is noise.
MAX_STRETCH = 4.0

# (bone, axis, degrees) per pose. Rotations are bone-local, which is the space an animator
# and Godot both work in.
POSES = {
    "rest": [],
    "walk": [
        ("Leg_FrontL_Upper", "X", -26.0), ("Leg_FrontL_Lower", "X", 14.0),
        ("Leg_FrontR_Upper", "X", 22.0), ("Leg_FrontR_Lower", "X", -10.0),
        ("Leg_BackL_Upper", "X", 24.0), ("Leg_BackL_Lower", "X", -16.0),
        ("Leg_BackR_Upper", "X", -22.0), ("Leg_BackR_Lower", "X", 12.0),
        ("Spine_01", "Z", 5.0), ("Tail_01", "X", -18.0), ("Tail_02", "X", -14.0),
    ],
    "head_turn": [
        ("Neck", "Y", 24.0), ("Head", "Y", 22.0),
        ("Ear_L", "X", -30.0), ("Ear_R", "X", 16.0), ("Jaw", "X", -12.0),
    ],
    "pounce": [
        ("Hips", "X", 14.0), ("Spine_01", "X", -12.0), ("Spine_02", "X", -16.0),
        ("Neck", "X", 18.0), ("Head", "X", 10.0),
        ("Leg_FrontL_Upper", "X", -48.0), ("Leg_FrontR_Upper", "X", -48.0),
        ("Leg_BackL_Upper", "X", 38.0), ("Leg_BackR_Upper", "X", 38.0),
        ("Tail_01", "X", 30.0), ("Tail_02", "X", 24.0),
    ],
    "tail_curl": [
        ("Tail_01", "X", -34.0), ("Tail_02", "X", -32.0),
        ("Tail_03", "X", -30.0), ("Tail_04", "X", -28.0),
    ],
}

AXIS = {"X": 0, "Y": 1, "Z": 2}


def _clip_pose(name, key_index):
    """A pose straight from the common cat's clip table, rotations only."""
    import build_common_cat as C
    entries = C.CLIPS[name][1][key_index][1]
    return [(bone, channel, value) for bone, channel, value in entries if channel in AXIS]

# The two newest clips, measured from what actually ships: a flee stride and the peak of
# the capture startle, the hardest bend any clip asks of the legs.
POSES["flee_stride"] = _clip_pose("flee", 0)
POSES["captured_peak"] = _clip_pose("captured", 1)

# Which camera each pose is judged from; anything unlisted is shown from the side.
# Another model's pose test overrides POSES and VIEWS and reuses everything else.
VIEWS = {"rest": "three_quarter", "head_turn": "front"}
LABEL = "COMMON CAT"


def meshes():
    return [o for o in bpy.data.collections[R.RIG].objects if o.type == "MESH"]


def armature():
    for obj in bpy.data.collections[R.RIG].objects:
        if obj.type == "ARMATURE":
            return obj
    raise SystemExit("no armature in %s — run tools/build_common_cat.py first" % R.RIG)


def clear_pose(arm):
    for bone in arm.pose.bones:
        bone.rotation_mode = "XYZ"
        bone.rotation_euler = (0.0, 0.0, 0.0)
        bone.location = (0.0, 0.0, 0.0)
        bone.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()


def apply_pose(arm, spec):
    clear_pose(arm)
    for name, axis, degrees in spec:
        bone = arm.pose.bones.get(name)
        if bone is None:
            print("    WARNING: pose names a bone that does not exist: %s" % name)
            continue
        bone.rotation_euler[AXIS[axis]] = math.radians(degrees)
    bpy.context.view_layer.update()


def deformed_points(obj):
    """Vertex positions after the armature modifier, in world space."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    evaluated = obj.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    points = [evaluated.matrix_world @ Vector(v.co) for v in mesh.vertices]
    evaluated.to_mesh_clear()
    return points


def main():
    bpy.ops.wm.open_mainfile(filepath=R.BLEND)
    os.makedirs(OUT, exist_ok=True)
    R.clean_helpers()
    R.isolate_model()
    arm = armature()
    objs = meshes()

    clear_pose(arm)
    base = {obj.name: deformed_points(obj) for obj in objs}
    edges = {obj.name: [tuple(e.vertices) for e in obj.data.edges] for obj in objs}
    rest_reference = {obj.name: [obj.matrix_world @ Vector(v.co) for v in obj.data.vertices]
                      for obj in objs}

    R.use_workbench(flat_colour=False)
    lo, hi = R.model_bounds()
    centre = (lo + hi) * 0.5
    span = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)
    ortho = span * 1.55
    back = span * 4.0
    max_travel = MAX_TRAVEL_FRACTION * span

    print("\n=== %s — POSE TEST ===" % LABEL)
    print("  bones %d   meshes %d   vertices %d"
          % (len(arm.data.bones), len(objs), sum(len(o.data.vertices) for o in objs)))

    failures = []
    index = 0
    for pose_name, spec in POSES.items():
        apply_pose(arm, spec)
        worst = 0.0
        worst_where = ""
        moved = 0
        for obj in objs:
            now = deformed_points(obj)
            reference = rest_reference[obj.name] if pose_name == "rest" else base[obj.name]
            for i, point in enumerate(now):
                travel = (point - reference[i]).length
                if travel > 1e-5:
                    moved += 1
                if travel > worst:
                    worst = travel
                    worst_where = "%s[%d]" % (obj.name, i)

        stretch = 1.0
        stretch_where = ""
        for obj in objs:
            now = deformed_points(obj)
            rest_pts = base[obj.name]
            for a, b in edges[obj.name]:
                rest_len = (rest_pts[a] - rest_pts[b]).length
                if rest_len < 0.001:
                    continue
                ratio = (now[a] - now[b]).length / rest_len
                if ratio > stretch:
                    stretch = ratio
                    stretch_where = "%s edge %d-%d" % (obj.name, a, b)

        if pose_name == "rest":
            # The rest pose must reproduce the mesh exactly. If it does not, the armature
            # was bound with a transform baked in and every clip will be offset.
            status = "exact" if worst < 1e-5 else "OFFSET BY %.5f m at %s" % (worst, worst_where)
            print("  %-10s %s" % (pose_name, status))
            if worst >= 1e-5:
                failures.append("rest pose is not identical to the unposed mesh (%.5f m)" % worst)
        else:
            print("  %-10s %4d/%4d verts move   max travel %.4f m   worst stretch %.2fx at %s"
                  % (pose_name, moved, sum(len(o.data.vertices) for o in objs), worst,
                     stretch, stretch_where))
            if stretch > MAX_STRETCH:
                failures.append("pose '%s' stretched an edge %.1fx (max %.1fx) at %s"
                                % (pose_name, stretch, MAX_STRETCH, stretch_where))
            if moved == 0:
                failures.append("pose '%s' moved nothing — the skin is not bound" % pose_name)
            if worst > max_travel:
                failures.append("pose '%s' threw a vertex %.3f m (max %.2f) at %s"
                                % (pose_name, worst, max_travel, worst_where))

        index += 1
        view = VIEWS.get(pose_name, "side")
        if view == "front":
            location = (centre.x, centre.y - back, centre.z)
            euler = (R.R90, 0.0, 0.0)
        elif view == "three_quarter":
            location = Vector((span * 1.55, centre.y - span * 1.95, centre.z + span * 1.15))
            euler = (centre - Vector(location)).normalized().to_track_quat("-Z", "Y").to_euler()
        else:
            location = (centre.x + back, centre.y, centre.z)
            euler = (R.R90, 0.0, R.R90)
        camera = R.add_camera("Pose_%s" % pose_name, location, euler,
                              None if view == "three_quarter" else ortho,
                              lens=52.0)
        R.frame_check(camera, lo, hi, pose_name)
        R.render(camera, "rig_%02d_%s.png" % (index, pose_name))
        R.clean_helpers()

    clear_pose(arm)
    print("  %s" % ("all pose checks passed" if not failures else "FAILURES"))
    for line in failures:
        print("    - " + line)
    print("=================================\n")
    if failures:
        sys.exit(4)


if __name__ == "__main__":
    main()
