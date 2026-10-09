"""
Poses THE GREAT ONE's rig and reports what the skin did.

    blender --background --python tools/pose_test_great_one.py

Same measurements and gates as the common cat's pose test — exact rest pose, no vertex
thrown, no edge stretched past 4x — run on poses taken straight from the boss's clip
tables, so what is tested is what ships: the cocked paw at the end of the windup, the
contact frame of the strike, its follow-through, and the end of the defeat collapse.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_common_cat as R
import pose_test_common_cat as PT
import build_great_one as G

R.BLEND = G.SOURCE_PATH
R.RIG = G.COLLECTION
R.OUT = os.path.join(G.BASE, "export/review")
PT.OUT = R.OUT
PT.LABEL = "THE GREAT ONE"


def rotations(entries):
    """The clip tables also carry scale channels; the pose test applies rotations."""
    return [(bone, channel, value) for bone, channel, value in entries if channel in ("X", "Y", "Z")]


_defeat_keys = G.defeat_keys()
PT.POSES = {
    "rest": [],
    "windup_cocked": rotations(G.COCKED),
    "strike_contact": rotations(G.CONTACT),
    "follow_through": rotations(G.FOLLOW),
    # Without the Hips roll: that is the whole body falling over rigidly (88 degrees, the
    # tail tip travelling ~6.7 m), not the skin deforming, and the thrown-vertex gate is
    # about skin. Everything the skin does on top of the fall — neck, head, paws, tail,
    # the squash — is still here.
    "defeat_end": [e for e in rotations(_defeat_keys[-1][1]) if e[0] != "Hips"],
    "chase_roll": rotations(G.CLIPS["chase"][1][0][1]),
}
PT.VIEWS = {"rest": "three_quarter", "windup_cocked": "front", "strike_contact": "front",
            "follow_through": "three_quarter"}

# Isolation: when ONLY the ears turn, nothing outside an ear and the ring it stands on may
# move; when only the eyes turn, no body vertex may move at all. Before the ear and eye
# weights were confined, an ear owned ~110 crown vertices and an eye ~80 of face skin.
ISOLATION_POSES = {
    "ears_back_extreme": [("Ear_L", "X", 25.0), ("Ear_R", "X", 25.0)],
    "ears_forward_extreme": [("Ear_L", "X", -35.0), ("Ear_R", "X", -35.0)],
    "ears_out_extreme": [("Ear_L", "Z", 15.0), ("Ear_R", "Z", -15.0)],
    "ears_in_extreme": [("Ear_L", "Z", -15.0), ("Ear_R", "Z", 15.0)],
    "eyes_turned": [("Eye_L", "Z", 20.0), ("Eye_R", "Z", 20.0), ("Eye_L", "X", -15.0), ("Eye_R", "X", -15.0)],
}
CROWN_TOLERANCE_M = 0.001


def isolation():
    import bpy
    bpy.ops.wm.open_mainfile(filepath=R.BLEND)
    arm = PT.armature()
    body = bpy.data.objects["%s_Body" % G.OBJECT_PREFIX]
    zones = G._ear_zone(body)
    allowed = set()
    for ear, base in zones.values():
        allowed |= ear | base
    PT.clear_pose(arm)
    rest = PT.deformed_points(body)
    failures = []
    print("\n=== THE GREAT ONE — FACE BONE ISOLATION ===")
    for name, spec in ISOLATION_POSES.items():
        PT.apply_pose(arm, spec)
        now = PT.deformed_points(body)
        ears_only = name.startswith("ears")
        worst = 0.0
        moved = 0
        for i, (a, b) in enumerate(zip(rest, now)):
            if ears_only and i in allowed:
                continue
            d = (a - b).length
            if d > 1e-6:
                moved += 1
            worst = max(worst, d)
        limit = CROWN_TOLERANCE_M if ears_only else 0.0
        verdict = worst <= limit + 1e-6
        print("  %-22s body verts moved outside %s: %4d   worst %.4f m   %s" % (
            name, "ear + base ring" if ears_only else "nothing", moved, worst,
            "ok" if verdict else "FAIL"))
        if not verdict:
            failures.append("%s moved %d body vertices it should not (worst %.4f m)" % (name, moved, worst))
    PT.clear_pose(arm)
    print("  %s" % ("isolation holds" if not failures else "FAILURES"))
    print("============================================\n")
    return failures


# --- defeat: ground contact and clipping, on the clip as it ships -------------------------
#
# The shipped "defeat" action, Hips translation included, frame by frame. Regions are by
# each vertex's strongest bone. "Clipping" is face pairs of two regions that intersect,
# counted the same way on the rest pose first: the tail wraps the body and the paws sit
# against the chest by design, so the rest pose has its own touching pairs, and only what
# goes BEYOND that baseline is clipping.

CONTACT_M = 0.05             # within this of the ground counts as lying on it
GROUNDED_M = 0.005           # the lowest point of the skin, every frame
TAIL_JOINT_MAX_M = 1.0       # Tail_03..05 at rest lie 0.66-0.78 m up (the plume's radius)
PAW_STACK_GAP_M = 0.08       # the top paw resting on the bottom one
CLIP_EXCESS_MAX = 6          # intersecting face pairs above the rest pose's own
STRETCH_MAX = 4.0            # the same edge-stretch gate as every other pose, every frame
CLIP_PAIRS = [("tail", "trunk"), ("tail", "head"), ("head", "trunk"), ("pawL", "trunk"),
              ("pawR", "trunk"), ("armL", "trunk"), ("armR", "trunk"), ("pawL", "pawR"),
              ("armR", "armL"), ("pawR", "armL"), ("pawR", "head"), ("pawL", "head")]


def _region(name):
    if name.startswith("Tail"):
        return "tail"
    if name in ("Head", "Jaw", "Cheek_L", "Cheek_R", "Ear_L", "Ear_R", "Eye_L", "Eye_R"):
        return "head"
    if name.startswith("Leg_FrontL"):
        return "armL" if name.endswith("Upper") else "pawL"
    if name.startswith("Leg_FrontR"):
        return "armR" if name.endswith("Upper") else "pawR"
    return "trunk"


def defeat_contact():
    import bpy
    from mathutils.bvhtree import BVHTree
    from mathutils.kdtree import KDTree
    bpy.ops.wm.open_mainfile(filepath=R.BLEND)
    arm = PT.armature()
    body = bpy.data.objects["%s_Body" % G.OBJECT_PREFIX]
    groups = {g.index: g.name for g in body.vertex_groups}
    own = [_region(groups[max(v.groups, key=lambda g: g.weight).group]) for v in body.data.vertices]
    idx = {}
    for i, r in enumerate(own):
        idx.setdefault(r, []).append(i)
    faces = {}
    for poly in body.data.polygons:
        rs = [own[i] for i in poly.vertices]
        faces.setdefault(max(set(rs), key=rs.count), []).append(tuple(poly.vertices))

    def clips(pts, a, b):
        verts = [tuple(v) for v in pts]
        ta = BVHTree.FromPolygons(verts, faces[a])
        tb = BVHTree.FromPolygons(verts, faces[b])
        return sum(1 for i, j in ta.overlap(tb) if not set(faces[a][i]) & set(faces[b][j]))

    PT.clear_pose(arm)
    rest = PT.deformed_points(body)
    baseline = {pair: clips(rest, *pair) for pair in CLIP_PAIRS}
    edges = [tuple(e.vertices) for e in body.data.edges]
    rest_len = [max((rest[a] - rest[b]).length, 1e-6) for a, b in edges]
    worst_stretch = (0.0, 0.0)

    arm.animation_data_create()
    arm.animation_data.action = bpy.data.actions["defeat"]
    scene = bpy.context.scene
    length = G.f(G.DEFEAT_S)
    frames = [float(i) for i in range(int(length) + 1)] + [length]
    failures = []
    worst_ground = 0.0
    worst_clip = {pair: (0, 0.0) for pair in CLIP_PAIRS}
    pts = None
    for frame in frames:
        scene.frame_set(int(frame), subframe=frame - int(frame))
        pts = PT.deformed_points(body)
        worst_ground = max(worst_ground, abs(min(p.z for p in pts)))
        st = max((pts[a] - pts[b]).length / l for (a, b), l in zip(edges, rest_len))
        if st > worst_stretch[0]:
            worst_stretch = (st, frame / G.FPS)
        for pair in CLIP_PAIRS:
            excess = clips(pts, *pair) - baseline[pair]
            if excess > worst_clip[pair][0]:
                worst_clip[pair] = (excess, frame / G.FPS)

    print("\n=== THE GREAT ONE — DEFEAT CONTACT ===")
    print("  lowest skin point, every frame: within %.4f m of the ground" % worst_ground)
    if worst_ground > GROUNDED_M:
        failures.append("the body floats or sinks by %.3f m during the fall" % worst_ground)

    lowest = {r: min(pts[i].z for i in ids) for r, ids in idx.items()}
    joints = {b: (arm.matrix_world @ arm.pose.bones[b].tail).z for b in ("Tail_03", "Tail_04", "Tail_05")}
    tree = KDTree(len(idx["pawL"]) + len(idx["armL"]))
    for i in idx["pawL"] + idx["armL"]:
        tree.insert(pts[i], i)
    tree.balance()
    stack_gap = min(tree.find(pts[i])[2] for i in idx["pawR"])
    print("  worst edge stretch over the clip: %.2fx at %.2f s" % worst_stretch)
    if worst_stretch[0] > STRETCH_MAX:
        failures.append("an edge stretched %.1fx at %.2f s" % worst_stretch)
    print("  final pose, lowest point above the ground:")
    for r in ("trunk", "head", "tail", "pawL", "armL", "pawR", "armR"):
        print("    %-6s %.3f m" % (r, lowest[r]))
    print("    tail joints Tail_03..05 at %s m" % ", ".join("%.2f" % z for z in joints.values()))
    print("    top paw to bottom paw: %.3f m" % stack_gap)
    for r, label in (("trunk", "body"), ("head", "head"), ("tail", "tail"), ("pawL", "underneath paw")):
        if lowest[r] > CONTACT_M:
            failures.append("the %s does not reach the ground (%.3f m)" % (label, lowest[r]))
    if max(joints.values()) > TAIL_JOINT_MAX_M:
        failures.append("the tail is not lying down (a joint at %.2f m)" % max(joints.values()))
    if stack_gap > PAW_STACK_GAP_M:
        failures.append("the top paw hangs in the air (%.3f m from the bottom one)" % stack_gap)
    print("  clipping, face pairs beyond the rest pose's own, worst frame:")
    for pair in CLIP_PAIRS:
        excess, at = worst_clip[pair]
        print("    %-12s %3d (rest %2d)%s" % ("%s-%s" % pair, excess, baseline[pair],
                                            "   at %.2f s" % at if excess > 0 else ""))
        if excess > CLIP_EXCESS_MAX:
            failures.append("%s-%s clip: %d face pairs beyond rest at %.2f s" % (pair[0], pair[1], excess, at))
    arm.animation_data.action = None
    PT.clear_pose(arm)
    print("  %s" % ("contact holds" if not failures else "FAILURES"))
    for f in failures:
        print("    - %s" % f)
    print("======================================\n")
    return failures


if __name__ == "__main__":
    import sys as _sys
    _failures = isolation()
    if _failures:
        _sys.exit(5)
    if defeat_contact():
        _sys.exit(6)
    PT.main()
