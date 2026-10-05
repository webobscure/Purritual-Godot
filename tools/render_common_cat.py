"""
Renders review images of COMMON CAT from the .blend.

    blender --background --python tools/render_common_cat.py

Six views land in assets/models/cats/common_cat/export/review/:

    01 front   02 three-quarter   03 side   04 back   05 top   06 game camera

Views 01-05 use Blender's WORKBENCH engine on purpose. An earlier version lit them by hand
with area lights and produced first a black frame, then a blown-out white one — the
framing was fine both times, the lighting was not. Workbench shades straight from the
surface normal and the material colour: it cannot be under- or over-exposed, which is
exactly what an asset review wants. View 06 uses EEVEE with the arena's warm/cool pair,
because there the lighting IS the thing being judged.

Cameras are aimed with an explicit rotation rather than to_track_quat(): that helper is
degenerate when the view direction is parallel to the up axis, which silently emptied the
front, back and top frames on the first attempt.
"""

import math
import os
import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BLEND = os.path.join(HERE, "assets/models/cats/common_cat/source/common_cat.blend")
OUT = os.path.join(HERE, "assets/models/cats/common_cat/export/review")

RES = (900, 900)
RIG = "GEN_CommonCat"
R90 = math.radians(90.0)
R180 = math.radians(180.0)


def clean_helpers():
    """Removes only objects this script creates."""
    for obj in list(bpy.data.objects):
        if obj.name.startswith("REVIEW_"):
            bpy.data.objects.remove(obj, do_unlink=True)


def isolate_model():
    """
    Hides everything that is not part of the cat.

    The build script deliberately leaves objects outside its own collection alone, which
    means Blender's 2 m startup Cube is still sitting at the origin in the saved .blend.
    It is excluded from the GLB (that export is selection-based) but it was swallowing a
    0.4 m cat in every render — the giant flat surfaces in the first review images were
    its faces seen from inside.
    """
    keep = set(bpy.data.collections[RIG].objects)
    hidden = 0
    for obj in bpy.data.objects:
        if obj in keep or obj.name.startswith("REVIEW_"):
            continue
        if obj.type in {"MESH", "CURVE", "SURFACE", "META", "FONT", "VOLUME"}:
            obj.hide_render = True
            obj.hide_viewport = True
            hidden += 1
    if hidden:
        print(f"    isolated model: hid {hidden} object(s) not belonging to the cat")


def model_bounds():
    pts = []
    for obj in bpy.data.collections[RIG].objects:
        if obj.type == "MESH":
            for v in obj.data.vertices:
                pts.append(obj.matrix_world @ Vector(v.co))
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def add_camera(name, location, euler, ortho_scale=None, lens=55.0):
    data = bpy.data.cameras.new(f"REVIEW_{name}")
    cam = bpy.data.objects.new(f"REVIEW_{name}", data)
    bpy.context.scene.collection.objects.link(cam)
    cam.location = location
    cam.rotation_euler = euler
    if ortho_scale is not None:
        data.type = "ORTHO"
        data.ortho_scale = ortho_scale
    else:
        data.lens = lens
    return cam


def frame_check(cam, lo, hi, label):
    """
    Projects the model's bounding box through the camera and reports where it lands in
    normalised device coords. 0..1 is on screen.

    This exists because three separate attempts at hand-placed cameras produced blank
    frames that looked identical to a lighting failure. Guessing was the problem; this
    makes the framing a number that can be read in the log.
    """
    scene = bpy.context.scene
    previous = scene.camera
    scene.camera = cam
    bpy.context.view_layer.update()
    xs, ys, zs = [], [], []
    for sx in (lo.x, hi.x):
        for sy in (lo.y, hi.y):
            for sz in (lo.z, hi.z):
                ndc = world_to_camera_view(scene, cam, Vector((sx, sy, sz)))
                xs.append(ndc.x); ys.append(ndc.y); zs.append(ndc.z)
    scene.camera = previous
    ok = min(xs) > -0.05 and max(xs) < 1.05 and min(ys) > -0.05 and max(ys) < 1.05 and min(zs) > 0.0
    print("    %-14s x %.2f..%.2f  y %.2f..%.2f  depth %.2f..%.2f  %s"
          % (label, min(xs), max(xs), min(ys), max(ys), min(zs), max(zs),
             "IN FRAME" if ok else "OUT OF FRAME"))
    return ok


def render(cam, filename):
    scene = bpy.context.scene
    scene.camera = cam
    bpy.context.view_layer.update()
    scene.render.filepath = os.path.join(OUT, filename)
    bpy.ops.render.render(write_still=True)
    print(f"  rendered {filename}")


def use_workbench(flat_colour):
    """
    Solid shading, studio matcap-style lighting, no scene lights involved.

    `flat_colour` False shades by material colour so the ginger markings are visible;
    True renders a single flat colour, which is how the silhouette gets judged.
    """
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.render.resolution_x, scene.render.resolution_y = RES
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"

    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.studio_light = "Default"
    shading.color_type = "SINGLE" if flat_colour else "MATERIAL"
    shading.single_color = (0.06, 0.06, 0.07)
    shading.show_shadows = True
    shading.shadow_intensity = 0.35
    shading.show_cavity = True
    shading.cavity_type = "BOTH"
    shading.curvature_ridge_factor = 0.7
    shading.curvature_valley_factor = 0.7
    scene.display.render_aa = "16"
    bpy.context.scene.world = None


def use_eevee_arena(scale=1.0, aim=(0.0, -0.03, 0.18)):
    """
    The clearing's own contrast: warm ritual key, cool moonlight fill.

    Positions and energies were set for the 0.4 m common cat. `scale` multiplies the
    distances (and energy by its square, so the light arriving is the same); without it
    the lights sat INSIDE a 4.6 m boss and the frame came out black.
    """
    scene = bpy.context.scene
    engines = [i.identifier for i in
               bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = RES
    scene.view_settings.view_transform = "Standard"

    world = bpy.data.worlds.get("REVIEW_World") or bpy.data.worlds.new("REVIEW_World")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.027, 0.023, 0.055, 1.0)
    bg.inputs[1].default_value = 0.6
    scene.world = world

    def light(name, kind, loc, aim, energy, colour, size=1.0):
        data = bpy.data.lights.new(f"REVIEW_{name}", type=kind)
        data.energy = energy
        data.color = colour
        if kind == "AREA":
            data.size = size
        obj = bpy.data.objects.new(f"REVIEW_{name}", data)
        bpy.context.scene.collection.objects.link(obj)
        obj.location = loc
        direction = (Vector(aim) - Vector(loc)).normalized()
        obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        return obj

    k = scale
    e = scale * scale
    light("Ritual", "AREA", (0.42 * k, -0.70 * k, 0.34 * k), aim, 55.0 * e, (1.0, 0.52, 0.18), size=0.9 * k)
    light("Moon", "AREA", (-0.75 * k, 0.85 * k, 1.20 * k), aim, 40.0 * e, (0.58, 0.68, 1.0), size=2.2 * k)
    light("EyeFill", "AREA", (0.0, -0.95 * k, 0.55 * k), aim, 14.0 * e, (1.0, 0.86, 0.48), size=0.7 * k)


def add_floor(colour):
    bpy.ops.mesh.primitive_plane_add(size=30.0, location=(0, 0, -0.002))
    floor = bpy.context.active_object
    floor.name = "REVIEW_Floor"
    mat = bpy.data.materials.get("REVIEW_FloorMat") or bpy.data.materials.new("REVIEW_FloorMat")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = colour
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
    floor.data.materials.clear()
    floor.data.materials.append(mat)


def main():
    bpy.ops.wm.open_mainfile(filepath=BLEND)
    os.makedirs(OUT, exist_ok=True)
    clean_helpers()
    isolate_model()

    lo, hi = model_bounds()
    centre = (lo + hi) * 0.5
    span = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)
    ortho = span * 1.35
    back = span * 4.0

    # --- 01-05: asset views, Workbench --------------------------------------------------
    # No floor in these passes: a 30 m plane next to a 0.4 m cat dominated the frame and
    # hid the subject behind its own edge on the first attempt.
    use_workbench(flat_colour=False)

    # The cat faces -Y, so FRONT sits on -Y and looks toward +Y.
    front = add_camera("Front", (centre.x, centre.y - back, centre.z), (R90, 0.0, 0.0), ortho)
    frame_check(front, lo, hi, "front")
    render(front, "01_front.png")
    # Three-quarter is off-axis, so a look-at is safe here.
    tq_loc = Vector((span * 1.55, centre.y - span * 1.95, centre.z + span * 1.15))
    tq_dir = (centre - tq_loc).normalized()
    tq = add_camera("ThreeQuarter", tq_loc, tq_dir.to_track_quat("-Z", "Y").to_euler(),
                    None, lens=52.0)
    frame_check(tq, lo, hi, "three-quarter")
    render(tq, "02_three_quarter.png")
    side = add_camera("Side", (centre.x + back, centre.y, centre.z), (R90, 0.0, R90), ortho)
    frame_check(side, lo, hi, "side")
    render(side, "03_side.png")
    back_cam = add_camera("Back", (centre.x, centre.y + back, centre.z), (R90, 0.0, R180), ortho)
    frame_check(back_cam, lo, hi, "back")
    render(back_cam, "04_back.png")
    # Straight down; identity rotation already looks along -Z, no constraint needed.
    top = add_camera("Top", (centre.x, centre.y, centre.z + back), (0.0, 0.0, R180), ortho)
    frame_check(top, lo, hi, "top")
    render(top, "05_top.png")

    # --- 05b: pure silhouette, the readability test that matters most --------------------
    clean_helpers()
    use_workbench(flat_colour=True)
    render(add_camera("Silhouette", (centre.x, centre.y - back, centre.z),
                      (R90, 0.0, 0.0), ortho), "07_silhouette_front.png")
    render(add_camera("SilhouetteTop", (centre.x, centre.y, centre.z + back),
                      (0.0, 0.0, R180), ortho), "08_silhouette_top.png")

    # --- 06: in the game's own light -----------------------------------------------------
    clean_helpers()
    # 0.49 m is the common cat's span, the size these lights were placed for.
    arena_scale = span / 0.49
    use_eevee_arena(arena_scale, (centre.x, centre.y - 0.03 * arena_scale, lo.z + (hi.z - lo.z) * 0.43))
    add_floor((0.128, 0.142, 0.132, 1.0))
    angle = math.radians(41.3)          # camera_rig.gd: atan2(11.6, 13.2)
    reach = span * 3.2
    focus = Vector((centre.x, centre.y, lo.z + (hi.z - lo.z) * 0.45))
    game = add_camera("Game",
                      (0.0,
                       focus.y - math.cos(angle) * reach,
                       focus.z + math.sin(angle) * reach),
                      (R90 - angle, 0.0, 0.0), None, lens=46.0)
    frame_check(game, lo, hi, "game camera")
    render(game, "06_game_camera.png")

    clean_helpers()
    print(f"\nreview images: {OUT}")


if __name__ == "__main__":
    main()
