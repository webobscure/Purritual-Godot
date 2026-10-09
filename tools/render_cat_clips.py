"""
One frame of every COMMON CAT clip, as a contact sheet.

    blender --background --python tools/render_cat_clips.py

Each clip is shown at a characteristic frame — mid-stride, the peak of the startle, the
middle of the dangle — from the side, where legs, tail base and head are all readable,
and assembled into review/clips_sheet.png in the order the review scene steps through.
"""

import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_common_cat as R

OUT = os.path.join(R.HERE, "assets/models/cats/common_cat/export/review")

# (clip, frame, view)
SHOTS = [
    ("idle", 24, "three_quarter"), ("walk", 0, "side"), ("run", 0, "side"),
    ("flee", 0, "side"), ("alert", 0, "three_quarter"), ("tired", 12, "three_quarter"),
    ("captured", 2, "side"), ("carried", 9, "three_quarter"), ("thrown", 12, "side"),
]


def main():
    bpy.ops.wm.open_mainfile(filepath=R.BLEND)
    R.clean_helpers()
    R.isolate_model()
    R.use_workbench(flat_colour=False)
    arm = [o for o in bpy.data.collections[R.RIG].objects if o.type == "ARMATURE"][0]
    arm.animation_data_create()
    lo, hi = R.model_bounds()
    centre = (lo + hi) * 0.5
    span = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)
    paths = []
    for clip, frame, view in SHOTS:
        arm.animation_data.action = bpy.data.actions[clip]
        bpy.context.scene.frame_set(frame)
        if view == "side":
            camera = R.add_camera("Clip_" + clip, (centre.x + span * 4.0, centre.y, centre.z),
                                  (R.R90, 0.0, R.R90), span * 1.6)
        else:
            location = Vector((span * 1.55, centre.y - span * 1.95, centre.z + span * 1.15))
            euler = (centre - location).normalized().to_track_quat("-Z", "Y").to_euler()
            camera = R.add_camera("Clip_" + clip, location, euler, None, lens=52.0)
        name = "clip_%s.png" % clip
        R.render(camera, name)
        paths.append(os.path.join(OUT, name))
        R.clean_helpers()
    arm.animation_data.action = None

    # 3 x 3 sheet, in review order, reading left to right, top to bottom.
    images = [bpy.data.images.load(p) for p in paths]
    w, h = images[0].size
    sheet = bpy.data.images.new("clips_sheet", w * 3, h * 3)
    pixels = [0.0] * (w * 3 * h * 3 * 4)
    for i, image in enumerate(images):
        col, row = i % 3, 2 - i // 3
        src = list(image.pixels)
        for y in range(h):
            dst = ((row * h + y) * w * 3 + col * w) * 4
            pixels[dst:dst + w * 4] = src[y * w * 4:(y + 1) * w * 4]
    sheet.pixels = pixels
    sheet.filepath_raw = os.path.join(OUT, "clips_sheet.png")
    sheet.file_format = "PNG"
    sheet.save()
    print("sheet: %s" % sheet.filepath_raw)


if __name__ == "__main__":
    main()
