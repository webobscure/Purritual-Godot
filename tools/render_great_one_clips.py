"""
THE GREAT ONE's clips at characteristic moments, plus the chase seen from the game camera.

    blender --background --python tools/render_great_one_clips.py

Writes to assets/models/great_one/export/review/:

    clips_sheet.png        idle, chase, windup end, contact, hit, defeat end
    chase_game_camera.png  four beats of the chase cycle from the boss-fight camera

What this cannot show: head tracking, cheek lag and the idle ear twitch are applied at
run time in Godot by GreatOnePoseLayer, on top of the clips; a Blender render shows the
clips alone.

The game camera is reproduced from camera_rig.gd in BOSS mode — 19.0 m up and 21.8 m
back from a focus point a third of the way from the player toward the boss, 46 degree
vertical field of view — with the arena's warm/cool light pair. It is a reproduction in
Blender, not a frame captured from Godot.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_common_cat as R
import build_great_one as G

R.BLEND = G.SOURCE_PATH
R.RIG = G.COLLECTION
R.OUT = os.path.join(G.BASE, "export/review")

F = G.FPS
SHOTS = [
    ("idle", G.f(G.BREATH_S * 0.5), "three_quarter"),
    ("chase", 0, "front"),
    ("paw_swipe_windup", G.f(G.TELEGRAPH_S), "front"),
    ("paw_swipe_release", G.f(0.10), "front"),
    ("hit", G.f(G.HIT_S * 0.4), "three_quarter"),
    ("defeat", G.f(G.DEFEAT_S), "three_quarter"),
]
CHASE_BEATS = [0, 6, 12, 18]

# camera_rig.gd, BOSS mode
BOSS_CAM_HEIGHT = 11.6 + 7.4
BOSS_CAM_DISTANCE = 13.2 + 8.6
BOSS_BIAS = 0.34
FOCUS_HEIGHT = 1.05
PLAYER_OFFSET = 6.0          # player in front of the boss, as the slice's fight places it


def set_frame(arm, action, frame):
    arm.animation_data.action = bpy.data.actions[action]
    whole = int(math.floor(frame))
    bpy.context.scene.frame_set(whole, subframe=frame - whole)


def sheet(paths, cols, out):
    images = [bpy.data.images.load(p) for p in paths]
    w, h = images[0].size
    rows = (len(images) + cols - 1) // cols
    img = bpy.data.images.new("sheet", w * cols, h * rows)
    px = [0.12] * (w * cols * h * rows * 4)
    for i, image in enumerate(images):
        c, r = i % cols, rows - 1 - i // cols
        src = list(image.pixels)
        for y in range(h):
            dst = ((r * h + y) * w * cols + c * w) * 4
            px[dst:dst + w * 4] = src[y * w * 4:(y + 1) * w * 4]
    img.pixels = px
    img.filepath_raw = out
    img.file_format = "PNG"
    img.save()
    print("sheet: %s" % out)


def main():
    bpy.ops.wm.open_mainfile(filepath=R.BLEND)
    R.clean_helpers()
    R.isolate_model()
    arm = [o for o in bpy.data.collections[R.RIG].objects if o.type == "ARMATURE"][0]
    arm.animation_data_create()
    lo, hi = R.model_bounds()
    centre = (lo + hi) * 0.5
    span = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)

    R.use_workbench(flat_colour=False)
    paths = []
    for action, frame, view in SHOTS:
        set_frame(arm, action, frame)
        if view == "front":
            cam = R.add_camera("C_" + action, (centre.x, centre.y - span * 4.0, centre.z),
                               (R.R90, 0.0, 0.0), span * 1.4)
        else:
            loc = Vector((span * 1.55, centre.y - span * 1.95, centre.z + span * 1.15))
            cam = R.add_camera("C_" + action, loc,
                               (centre - loc).normalized().to_track_quat("-Z", "Y").to_euler(), None, lens=40.0)
        name = "clip_%s.png" % action
        R.render(cam, name)
        paths.append(os.path.join(R.OUT, name))
        R.clean_helpers()
    sheet(paths, 3, os.path.join(R.OUT, "clips_sheet.png"))

    # The chase from the boss-fight camera, in the arena's light.
    R.use_eevee_arena(span / 0.49, (centre.x, centre.y, lo.z + (hi.z - lo.z) * 0.43))
    R.add_floor((0.128, 0.142, 0.132, 1.0))
    focus = Vector((0.0, -PLAYER_OFFSET * BOSS_BIAS, FOCUS_HEIGHT))
    loc = focus + Vector((0.0, -BOSS_CAM_DISTANCE, BOSS_CAM_HEIGHT))
    cam = R.add_camera("BossCam", loc, (focus - loc).normalized().to_track_quat("-Z", "Y").to_euler())
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle = math.radians(46.0)
    beats = []
    for frame in CHASE_BEATS:
        set_frame(arm, "chase", frame)
        name = "chase_game_%02d.png" % frame
        R.render(cam, name)
        beats.append(os.path.join(R.OUT, name))
    sheet(beats, 4, os.path.join(R.OUT, "chase_game_camera.png"))
    arm.animation_data.action = None
    R.clean_helpers()


if __name__ == "__main__":
    main()
