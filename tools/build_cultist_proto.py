"""
THE CULTIST — the player's model (designed in Stage D12-B1, rigged in D12-B2, in the game
since D12-B3).

Run headless:
    blender --background --python tools/build_cultist_proto.py -- --rig
        the game's model: rigged, animated, exported to assets/models/cultist/
    blender --background --python tools/build_cultist_proto.py
        the static, unrigged D12-B1 prototype, to assets/models/cultist_proto/ (a design
        reference only; nothing in the game loads it)

Direction approved in D12-A (docs/art/PURRITUAL_ART_DIRECTION.md, §4 and the concept sheet
docs/art/concepts/cultist_directions.svg): the LANTERN ACOLYTE with the FAMILIAR KEEPER's
scarf. In priority order, what the model has to get right at ~40 px tall:

  1. an oversized hood with two soft ear points — the silhouette, from any side
  2. a deep shadow inside the hood with two amber eyes that stay visible from the
     gameplay camera (pitched ~41 deg down): the opening faces forward and a little up,
     and nothing overhangs it
  3. gold edges — hood rim, capelet, cuffs, hem — so the character reads in gold even
     with every light off
  4. a long rust scarf trailing behind one shoulder: direction and secondary shape, and
     the thing that identifies the cultist from behind
  5. a short robe on small boots, a capelet over the shoulders, a gold amulet and a
     small lantern at the hip

Built like the cats and the boss (tools/meshkit.py): lofted ring sections, smoothed by one
level of subdivision. Trims are swept along the real boundary loops of the cloth they
edge, after smoothing, so nothing floats and nothing sinks. Every part is its own object
with one material; Godot replaces the materials by name (scripts/presentation/cultist_model.gd)
so rim, roughness and emission are tuned on the game's side.

Blender is +Z up and the cultist faces -Y, the convention of the other models; the glTF
exporter converts to +Y up and the Godot view turns it to face -Z.
"""

import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import meshkit as mk

COLLECTION = "GEN_CultistProto"
PREFIX = "CultistProto"
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASE = os.path.join(HERE, "assets/models/cultist_proto")
SOURCE_PATH = os.path.join(BASE, "source/cultist_proto.blend")
EXPORT_PATH = os.path.join(BASE, "export/cultist_proto.glb")
# Stage D12-B2: with `-- --rig` the same model is rigged, given its clips and exported;
# the static GLB (approved in D12-B1.1) is left as it is. Since D12-B3 the rigged export
# is the game's player model (scripts/presentation/player_view.gd), so it lives in the
# production folder.
RIG = "--rig" in sys.argv
ANIM_BASE = os.path.join(HERE, "assets/models/cultist")
ANIM_SOURCE_PATH = os.path.join(ANIM_BASE, "source/cultist.blend")
ANIM_EXPORT_PATH = os.path.join(ANIM_BASE, "export/cultist.glb")
FPS = 24

RING = 28
# The fabrics' colour attribute stores value / CLOTH_GAIN; Godot multiplies the palette
# colour by CLOTH_GAIN (in linear), so 1/CLOTH_GAIN is exactly the palette.
CLOTH_GAIN = 1.3
# The hood's face opening: an oval on the hood's front, in (angle round the hood, height).
OPEN_HALF_DEG = 40.0
OPEN_Z = 0.962
OPEN_HALF_H = 0.128

# Palette (sRGB), docs/art/PURRITUAL_ART_DIRECTION.md §3. Godot overrides these by name;
# they are set here too so the GLB looks right in any viewer.
ROBE = (0x34 / 255, 0x25 / 255, 0x3f / 255, 1.0)
HOOD = (0x45 / 255, 0x33 / 255, 0x5a / 255, 1.0)
VOID = (0x07 / 255, 0x05 / 255, 0x0b / 255, 1.0)
GOLD = (0xd6 / 255, 0xa8 / 255, 0x5c / 255, 1.0)
SCARF = (0xb0 / 255, 0x4a / 255, 0x2c / 255, 1.0)
BOOT = (0x26 / 255, 0x1c / 255, 0x1e / 255, 1.0)
EYE = (0xff / 255, 0xe0 / 255, 0x8a / 255, 1.0)
CANDLE = (0xff / 255, 0xbd / 255, 0x5c / 255, 1.0)


# --------------------------------------------------------------------------------------
# Small geometry helpers
# --------------------------------------------------------------------------------------

def _new_obj(coll, name, bm):
    me = bpy.data.meshes.new(f"{PREFIX}_{name}")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(f"{PREFIX}_{name}", me)
    coll.objects.link(obj)
    return obj


def _apply_modifiers(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def subdivide(obj, levels=1):
    m = obj.modifiers.new("Subsurf", "SUBSURF")
    m.levels = levels
    m.render_levels = levels
    m.boundary_smooth = "PRESERVE_CORNERS"
    _apply_modifiers(obj)


def solidify(obj, thickness, offset=-1.0):
    m = obj.modifiers.new("Solidify", "SOLIDIFY")
    m.thickness = thickness
    m.offset = offset
    m.use_even_offset = True
    m.use_rim = True
    _apply_modifiers(obj)


def _frames(points, up_hint):
    """Parallel-transport frames (tangent, normal, binormal) along a polyline."""
    tangents = []
    for i in range(len(points)):
        a = points[max(i - 1, 0)]
        b = points[min(i + 1, len(points) - 1)]
        tangents.append((b - a).normalized())
    n = tangents[0].cross(up_hint).cross(tangents[0])
    if n.length < 1e-6:
        n = tangents[0].orthogonal()
    n.normalize()
    frames = []
    for i, t in enumerate(tangents):
        if i > 0:
            n = (n - t * n.dot(t))
            if n.length < 1e-6:
                n = t.orthogonal()
            n.normalize()
        frames.append((t, n, t.cross(n).normalized()))
    return frames


def sweep(bm, points, half_w, half_t, up_hint=Vector((0, 0, 1)), closed=False, ring=12,
          cap_ends=True, twist=None):
    """
    A tube of elliptical section along `points`. half_w / half_t are floats or per-point
    lists: the section's half-width along the frame's binormal and half-thickness along its
    normal. Returns the rings.
    """
    count = len(points)
    hw = half_w if isinstance(half_w, list) else [half_w] * count
    ht = half_t if isinstance(half_t, list) else [half_t] * count
    frames = _frames(points, up_hint)
    rings = []
    for i, p in enumerate(points):
        t, n, b = frames[i]
        if twist is not None:
            a = twist[i]
            n, b = (n * math.cos(a) + b * math.sin(a)), (b * math.cos(a) - n * math.sin(a))
        verts = []
        for k in range(ring):
            ang = math.tau * k / ring
            verts.append(bm.verts.new(p + b * math.cos(ang) * hw[i] + n * math.sin(ang) * ht[i]))
        rings.append(verts)
    pairs = list(zip(rings[:-1], rings[1:]))
    if closed:
        pairs.append((rings[-1], rings[0]))
    for ra, rb in pairs:
        for k in range(ring):
            j = (k + 1) % ring
            bm.faces.new((ra[k], ra[j], rb[j], rb[k]))
    if cap_ends and not closed:
        mk.cap(bm, list(reversed(rings[0])), points[0])
        mk.cap(bm, rings[-1], points[-1])
    return rings


def boundary_loops(obj):
    """Ordered world-space boundary loops of a mesh (each a list of points)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    edges = [e for e in bm.edges if e.is_boundary]
    nbr = {}
    for e in edges:
        a, b = e.verts
        nbr.setdefault(a.index, []).append(b.index)
        nbr.setdefault(b.index, []).append(a.index)
    co = {v.index: obj.matrix_world @ v.co.copy() for v in bm.verts}
    seen = set()
    loops = []
    for start in nbr:
        if start in seen:
            continue
        loop = [start]
        seen.add(start)
        prev, cur = None, start
        while True:
            nxt = [v for v in nbr[cur] if v != prev and v not in seen]
            if not nxt:
                break
            prev, cur = cur, nxt[0]
            seen.add(cur)
            loop.append(cur)
        loops.append([co[i] for i in loop])
    bm.free()
    return loops


def resample(points, step, closed):
    """Even spacing along a polyline (keeps trims round after the cloth's subdivision)."""
    pts = list(points) + ([points[0]] if closed else [])
    total = sum((b - a).length for a, b in zip(pts[:-1], pts[1:]))
    n = max(4, int(total / step))
    out = []
    seg = 0
    acc = 0.0
    seg_len = [(b - a).length for a, b in zip(pts[:-1], pts[1:])]
    for i in range(n if closed else n + 1):
        d = total * i / n
        while seg < len(seg_len) - 1 and acc + seg_len[seg] < d:
            acc += seg_len[seg]
            seg += 1
        t = 0.0 if seg_len[seg] == 0 else (d - acc) / seg_len[seg]
        out.append(pts[seg].lerp(pts[seg + 1], min(1.0, max(0.0, t))))
    return out


def smooth(points, passes, closed):
    pts = list(points)
    for _ in range(passes):
        nxt = []
        for i, p in enumerate(pts):
            if not closed and (i == 0 or i == len(pts) - 1):
                nxt.append(p)
                continue
            a = pts[(i - 1) % len(pts)]
            b = pts[(i + 1) % len(pts)]
            nxt.append(p * 0.5 + (a + b) * 0.25)
        pts = nxt
    return pts


def ellipsoid(bm, centre, radii, rings=10, segments=16):
    res = bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
    for v in res["verts"]:
        v.co = Vector((v.co.x * radii[0], v.co.y * radii[1], v.co.z * radii[2])) + centre
    return res["verts"]


def trim(coll, name, loop, radius, closed, mats, keep=None, step=0.03):
    """A gold piping along a cloth edge. `keep` filters the points that get piping."""
    pts = loop
    if keep is not None:
        # The longest run of consecutive kept points becomes one open piece.
        flags = [keep(p) for p in pts]
        if all(flags):
            pass
        else:
            n = len(pts)
            start = next(i for i in range(n) if not flags[i])
            run, best = [], []
            for k in range(1, n + 1):
                i = (start + k) % n
                if flags[i]:
                    run.append(pts[i])
                else:
                    if len(run) > len(best):
                        best = run
                    run = []
            if len(run) > len(best):
                best = run
            pts = best
            closed = False
    pts = smooth(resample(pts, step, closed), 3, closed)
    bm = bmesh.new()
    sweep(bm, pts, radius, radius, closed=closed, ring=5, cap_ends=True)
    obj = _new_obj(coll, name, bm)
    obj.data.materials.append(mats["gold"])
    return obj


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def hash01(p):
    """A cheap, repeatable value noise in [0, 1) from a position (cloth variation)."""
    h = math.sin(p.x * 127.1 + p.y * 311.7 + p.z * 74.7) * 43758.5453
    return h - math.floor(h)


FOLD = "fold"          # per-vertex fold depth: -1 deep in a valley, +1 on a ridge


def fold_attr(me):
    a = me.attributes.get(FOLD)
    if a is None:
        a = me.attributes.new(FOLD, "FLOAT", "POINT")
    return a


def apply_folds(obj, field):
    """
    Large cloth folds: every vertex moves along its horizontal radius by
    field(co) -> (radial offset, vertical offset, fold value). The fold value is kept in a
    vertex attribute, so the painting pass can shade the valleys.
    """
    me = obj.data
    attr = fold_attr(me)
    for v in me.vertices:
        dr, dz, f = field(v.co)
        r = Vector((v.co.x, v.co.y, 0.0))
        if r.length > 1e-6:
            v.co += r.normalized() * dr
        v.co.z += dz
        attr.data[v.index].value = f


def sweep_cloth(bm, points, half_w, half_t, cup, up_hint=Vector((0, 0, 1)), closed=False,
                steps=4, twist=None, cap_ends=True):
    """
    A strip of cloth along `points`: a flat section, slightly cupped across its width
    (fabric curls, a ribbon does not), with a real thickness. half_w per point.
    """
    count = len(points)
    hw = half_w if isinstance(half_w, list) else [half_w] * count
    frames = _frames(points, up_hint)
    rings = []
    for i, p in enumerate(points):
        t, n, b = frames[i]
        if twist is not None:
            a = twist[i]
            n, b = (n * math.cos(a) + b * math.sin(a)), (b * math.cos(a) - n * math.sin(a))
        us = [-1.0 + 2.0 * k / steps for k in range(steps + 1)]
        top = [p + b * u * hw[i] + n * (half_t + cup * (1.0 - u * u) * hw[i]) for u in us]
        bot = [p + b * u * hw[i] + n * (-half_t + cup * (1.0 - u * u) * hw[i]) for u in reversed(us)]
        rings.append([bm.verts.new(q) for q in top + bot])
    m = len(rings[0])
    pairs = list(zip(rings[:-1], rings[1:]))
    if closed:
        pairs.append((rings[-1], rings[0]))
    for ra, rb in pairs:
        for k in range(m):
            j = (k + 1) % m
            bm.faces.new((ra[k], ra[j], rb[j], rb[k]))
    if cap_ends and not closed:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return rings


def paint_cloth(obj, light_from_above=0.18):
    """
    The cloth's variation, in the active colour attribute (multiplied into the fabric's
    albedo in Godot): lighter high up and on faces turned to the sky — what the camera
    above sees, and what parts the cultist from a dark ground — darker toward the hem and
    in the folds' valleys, and a faint weave-like noise. 1.0 is the palette colour; the
    attribute stores value / CLOTH_GAIN so highlights can exceed it.
    """
    me = obj.data
    me.calc_normals_split() if hasattr(me, "calc_normals_split") else None
    attr = me.color_attributes.get("Col")
    if attr is None:
        attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    me.color_attributes.active_color = attr
    fold = me.attributes.get(FOLD)
    for v in me.vertices:
        h = smoothstep(0.05, 1.30, v.co.z)
        value = 0.80 + 0.22 * h
        # Faces turned to the sky, and a little those turned toward the camera's side.
        value += light_from_above * max(0.0, v.normal.z) ** 0.8
        if fold is not None:
            f = fold.data[v.index].value
            value -= 0.16 * max(0.0, -f) - 0.05 * max(0.0, f)
        value *= 0.95 + 0.10 * hash01(v.co * 37.0)
        value = max(0.35, min(CLOTH_GAIN, value)) / CLOTH_GAIN
        attr.data[v.index].color = (value, value, value, 1.0)


# --------------------------------------------------------------------------------------
# Parts
# --------------------------------------------------------------------------------------

def scallop(ring_verts, depth, waves, z_only=False):
    """Soft waves along a hem: the cloth hangs in folds, not as a lathe edge."""
    for i, v in enumerate(ring_verts):
        a = math.tau * i / len(ring_verts)
        w = math.sin(a * waves)
        v.co.z += depth * w
        if not z_only:
            r = Vector((v.co.x, v.co.y, 0.0))
            v.co.x += r.normalized().x * depth * 0.6 * w
            v.co.y += r.normalized().y * depth * 0.6 * w


def build_robe(coll, mats):
    # (z, half-width, half-depth, front squash) — the front is -Y.
    sections = [
        (0.065, 0.300, 0.270, 1.00),     # hem, flared
        (0.140, 0.290, 0.262, 1.00),
        (0.300, 0.248, 0.222, 1.00),
        (0.440, 0.207, 0.188, 1.02),     # waist
        (0.560, 0.214, 0.192, 1.06),     # chest
        (0.680, 0.196, 0.178, 1.00),
        (0.780, 0.125, 0.118, 1.00),     # neck
    ]
    bm = bmesh.new()
    rings = mk.loft(bm, [(Vector((0, 0, z)), rx, ry, sq) for z, rx, ry, sq in sections],
                    axis="z", cap_start=False, cap_end=True, ring_count=RING)
    obj = _new_obj(coll, "Robe", bm)
    obj.data.materials.append(mats["robe"])
    subdivide(obj)

    def robe_folds(co):
        # Seven folds falling from the belt, irregular (a little wander and uneven depth),
        # deepest at the hem; the hem rises over each valley and dips under each ridge.
        ang = math.atan2(co.y, co.x)
        env = smoothstep(0.44, 0.10, co.z)
        f = math.cos(7.0 * ang + 0.35 + 0.8 * math.sin(3.0 * ang))
        f *= 0.75 + 0.25 * math.cos(2.0 * ang + 1.1)
        hem = smoothstep(0.13, 0.065, co.z)
        return 0.026 * env * f, 0.020 * hem * (-f), f * env
    apply_folds(obj, robe_folds)
    hem = max(boundary_loops(obj), key=len)
    t = trim(coll, "HemTrim", hem, 0.014, True, mats)
    # No inner shell (nothing sees inside a robe standing on the ground): the hem is closed
    # by a floor just above the ground instead, which costs a fan, not a second robe.
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    edges = [e for e in bm.edges if e.is_boundary]
    bmesh.ops.holes_fill(bm, edges=edges, sides=0)
    bm.to_mesh(obj.data)
    bm.free()
    return [obj, t]


def build_belt(coll, mats):
    bm = bmesh.new()
    pts = []
    for i in range(32):
        a = math.tau * i / 32
        pts.append(Vector((math.cos(a) * 0.214, math.sin(a) * 0.195 * (1.03 if math.sin(a) < 0 else 1.0), 0.445)))
    sweep(bm, pts, 0.022, 0.010, up_hint=Vector((0, 0, 1)), closed=True, ring=6,
          twist=[math.pi * 0.5] * len(pts))
    belt = _new_obj(coll, "Belt", bm)
    belt.data.materials.append(mats["boot"])
    # Buckle: a rounded gold plate on the belt's front.
    bm = bmesh.new()
    ellipsoid(bm, Vector((0, -0.205, 0.445)), (0.040, 0.014, 0.032), 6, 12)
    buckle = _new_obj(coll, "Buckle", bm)
    buckle.data.materials.append(mats["gold"])
    return [belt, buckle]


def build_boots(coll, mats):
    objs = []
    for side in (-1, 1):
        bm = bmesh.new()
        ellipsoid(bm, Vector((side * 0.095, -0.075, 0.045)), (0.062, 0.095, 0.050), 8, 14)
        for v in bm.verts:
            v.co.z = max(v.co.z, 0.0)           # a flat sole on the ground
        o = _new_obj(coll, "Boot%s" % ("L" if side < 0 else "R"), bm)
        o.data.materials.append(mats["boot"])
        objs.append(o)
    return objs



def production_tailoring(objs):
    """Tailor the bind pose, keeping the original hand/weapon/carry coordinates.
    Edging and its cloth get the same transform to keep seams closed."""
    hood = {"Hood", "HoodTrim", "FaceShadow", "EyeL", "EyeR"}
    for obj in objs:
        part = obj.name.removeprefix(PREFIX + "_")
        for v in obj.data.vertices:
            q = v.co
            if part in hood:
                neck = smoothstep(.760, .885, q.z)
                crown = smoothstep(1.02, 1.28, q.z)
                # Reduce helmet volume; the offset, falling peak reads as cloth.
                if part == "Hood":
                    # Long biased fabric darts meet at the back crown; soften
                    # the hollow between rolls without denting the face opening.
                    ang = math.atan2(q.x, -(q.y - .012))
                    mask = smoothstep(.87, 1.22, abs(ang))
                    vertical = smoothstep(.805,.865,q.z) * smoothstep(1.286,1.18,q.z)
                    a = abs(ang) - (1.63 + 1.9*(q.z - .89))
                    dart = .023*math.exp(-((a+.18)/.19)**2) - .028*math.exp(-(a/.17)**2)
                    b = abs(ang) - (2.70 - 1.5*(q.z - .98))
                    dart += .016*math.exp(-((b+.16)/.21)**2) - .020*math.exp(-(b/.21)**2)
                    length = math.hypot(q.x,q.y-.012)
                    if length > .01:
                        q.x += q.x/length * mask * vertical * dart
                        q.y += (q.y-.012)/length * mask * vertical * dart
                q.x *= 1.0 - .235 * neck
                q.y = .012 + (q.y - .012) * (1.0 - .185 * neck)
                q.x += .048 * crown
                q.y += .038 * crown
                q.z -= .089 * crown + .025 * neck
            elif part in {"Robe", "HemTrim", "Amulet", "AmuletGem", "AmuletCord"}:
                # A fitted shoulder/chest under the split mantle. The lower
                # belt/hem stay put; a separate loose sleeve should meet the
                # torso at the armhole, not vanish halfway into a barrel.
                chest = smoothstep(.446,.535,q.z) * smoothstep(.788,.685,q.z)
                q.x *= 1.-.29*chest
                if q.y < 0:
                    q.y *= 1.-.30*chest
                if part not in {"Robe", "HemTrim"}:
                    continue
                hem = smoothstep(.425, .075, q.z)
                front = smoothstep(.03, -.19, q.y)
                q.x *= 1.0 - .090 * hem
                q.y *= 1.0 - .135 * hem
                q.z += (.082 + .096 * front + .030 * smoothstep(.05,.20,abs(q.x))) * hem
            elif part in {"SleeveL", "SleeveR", "CuffL", "CuffR"}:
                side = -1 if part.endswith("L") else 1
                sh = SH_L if side < 0 else SH_R
                hand = HAND_L if side < 0 else HAND_R
                axis = hand - sh
                t = max(0., min(1., (q-sh).dot(axis)/axis.length_squared))
                centre = sh + axis * t
                bulge = math.sin(math.pi*t)**2
                # Taper the sleeve and articulate the back of the elbow between
                # unchanged wrist/shoulder: no offset to the actual held prop.
                q[:] = centre + (q-centre)*(1.-.235*t) + Vector((side*.022, .034, .008))*bulge
        obj.data.update()


def build_hood_welts(coll, mats, hood):
    """Two low sewn panel edges, projected onto the actual tailored hood.
    The welt shares the hood's weight rule and follows its spring animation.
    Not a floating gold ornament or a new material/draw surface."""
    objs = []
    center = Vector((0, .020, .958))
    for sign in (-1, 1):
        path = []
        # From the upper brow, over the side of the crown, folding to the nape.
        for i in range(19):
            u = i/18.
            arc = math.radians(42. + 161.*u)
            side = sign*(.44*math.sin(math.pi*u)**.65 + .20)
            direction = Vector((side,-math.cos(arc),math.sin(arc))).normalized()
            hit, at, normal, _ = hood.ray_cast(center+direction*1.5, -direction, distance=1.65)
            if hit:
                path.append(at + normal*.0015)
        if len(path)<8:
            raise RuntimeError("Hood panel projection missed its cloth")
        bm = bmesh.new()
        taper = [min(1.,.28 + min(i,len(path)-1-i)*.30) for i in range(len(path))]
        sweep(bm,path,[.008*t for t in taper],[.004*t for t in taper],
              up_hint=Vector((1,0,0)),ring=5)
        o = _new_obj(coll, "HoodWelt" + ("L" if sign<0 else "R"),bm)
        o.data.materials.append(mats["boot"])
        objs.append(o)
    return objs


def build_gaiters(coll, mats):
    """Instep, ankle, calf and cuff match each flat sole. Calf blends back
    into the pelvis rather than sliding a detached boot below the robe."""
    objs = []
    for side in (-1, 1):
        cx = side * .095
        sections = [(.034,-.057,.042,.054), (.066,-.040,.049,.059),
                    (.094,-.014,.042,.043), (.109,-.011,.044,.042),
                    (.142,-.006,.052,.044), (.178,-.002,.054,.047),
                    (.185,-.001,.056,.049), (.196,0.,.053,.047),
                    (.234,.009,.046,.039), (.285,.018,.042,.037)]
        bm = bmesh.new()
        mk.loft(bm, [(Vector((cx,y,z)),w,d,1.) for z,y,w,d in sections],
                axis="z",cap_start=True,cap_end=True,ring_count=12)
        obj = _new_obj(coll, "Gaiter" + ("L" if side < 0 else "R"), bm)
        obj.data.materials.append(mats["boot"])
        objs.append(obj)
    return objs

def build_capelet(coll, mats):
    """A short cape over the shoulders, open at the front so the amulet shows."""
    sections = [
        (0.810, 0.150, 0.140, 1.00),
        (0.775, 0.235, 0.215, 1.00),
        (0.715, 0.300, 0.265, 1.02),
        (0.640, 0.330, 0.288, 1.04),
        (0.585, 0.336, 0.292, 1.04),
    ]
    bm = bmesh.new()
    rings = mk.loft(bm, [(Vector((0, 0, z)), rx, ry, sq) for z, rx, ry, sq in sections],
                    axis="z", cap_start=False, cap_end=False, ring_count=RING)
    # The front opening: a V from the neck down.
    gone = []
    for f in bm.faces:
        c = f.calc_center_median()
        ang = math.degrees(math.atan2(c.x, -c.y))       # 0 = straight ahead
        lim = 14.0 + (0.81 - c.z) * 120.0               # wider toward the hem
        if c.y < 0 and abs(ang) < lim and c.z < 0.79:
            gone.append(f)
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    obj = _new_obj(coll, "Capelet", bm)
    obj.data.materials.append(mats["hood"])
    subdivide(obj)

    def cape_folds(co):
        ang = math.atan2(co.y, co.x)
        env = smoothstep(0.74, 0.59, co.z)
        f = math.cos(6.0 * ang + 0.9 + 0.6 * math.sin(2.0 * ang))
        hem = smoothstep(0.62, 0.585, co.z)
        return 0.014 * env * f, 0.012 * hem * (-f), f * env
    apply_folds(obj, cape_folds)
    edge = max(boundary_loops(obj), key=len)
    t = trim(coll, "CapeletTrim", edge, 0.011, True, mats, keep=lambda p: p.z < 0.765)
    solidify(obj, 0.014)
    return [obj, t]


def build_split_yoke(coll, mats):
    """A centre-back mantle cut away around the sleeve openings.
    The front neckline is sewn into the existing scarf. The two outer
    shoulder pieces are made around each moving sleeve below."""
    objs = []
    # Back panel is narrower than the shoulder joint separation. It covers the
    # centre back, not the swept volume of each sleeve. Its upper edge is hidden
    # by the collar and its spine-weighted gold border follows the cloth.
    bm = bmesh.new()
    grid = []
    for z, width, deep in [(0.810,.125,.146), (.775,.143,.206), (.715,.151,.263), (.655,.153,.283), (.585,.152,.298)]:
        row=[]
        for i in range(13):
            u=(i-6)/6.
            fold=math.cos(3.0*math.pi*u+.35)
            row.append(bm.verts.new((width*u,deep-.051*u*u+.006*(1.-u*u)*fold,
                                     z+.022*u*u+.007*fold*smoothstep(.72,.585,z))))
        grid.append(row)
    for a,b in zip(grid[:-1],grid[1:]):
        for i in range(len(a)-1):bm.faces.new((a[i],b[i],b[i+1],a[i+1]))
    o=_new_obj(coll,"YokeBack",bm)
    o.data.materials.append(mats["hood"])
    loop=max(boundary_loops(o),key=len)
    edge=trim(coll,"YokeBackTrim",loop,.009,True,mats,keep=lambda p:p.z<.769,step=.030)
    solidify(o,.013)
    objs.extend([o,edge])
    # The scarf itself is the front collar; a hidden pinned seam should
    # not reintroduce a rigid plate across the overhead throw.
    return objs


def build_shoulder_mantles(coll,mats,objs):
    """A real split upper mantle, open on its underarm side. Its lower edge
    inherits the sleeve's exact rigid transform, not the stationary torso.
    Construct the curved outer panel from the sleeve's radius in bind space;
    no sleeve can re-emerge through this panel because both share a bone."""
    out=[]
    for sign,suffix in ((-1,"L"),(1,"R")):
        sh=SH_L if sign<0 else SH_R
        hand=HAND_L if sign<0 else HAND_R
        axis=(hand-sh).normalized()
        outward=(Vector((sign,0,0))-axis*axis.dot(Vector((sign,0,0)))).normalized()
        fore=Vector((0,-1,0));fore=(fore-axis*fore.dot(axis)-outward*fore.dot(outward)).normalized()
        sleeve=next(o for o in objs if o.name==PREFIX+"_Sleeve"+suffix)
        # Exact envelope of the existing tailored sleeve. Conservative maximum
        # radius retains true thickness even on a flexed arm, independent of
        # the wrist and animation phase.
        coords=[((v.co-sh).dot(axis),(v.co-sh)-axis*(v.co-sh).dot(axis)) for v in sleeve.data.vertices]
        bm=bmesh.new();rows=[]
        for i in range(7):
            u=i/6.
            t=(-.025+.168*u)
            near=[r.length for a,r in coords if abs(a-t)<.032]
            radius=max(near or [.084])+.013+.014*u
            if i==0:radius*=.76
            row=[]
            for j in range(13):
                v=(j-6)/6.
                # A broad flap over the shoulder, hanging down the outside.
                arc=v*(1.71+0.12*u)
                direction=outward*math.cos(arc)+fore*math.sin(arc)
                flutes=(.004*math.cos(4.5*arc+.4)+.003*math.sin(7*arc))*u
                # t ranges only over the upper sleeve, leaving a deliberate,
                # rounded sleeve opening rather than trying to simulate collisions.
                at=t-.026*v*v*u
                row.append(bm.verts.new(sh+axis*at+direction*(radius+flutes)))
            rows.append(row)
        # Sew the exterior cloth into the actual shoulder socket below the
        # loose sleeve's swept volume. Relax the seam into the moving outer
        # shoulder. This is continuous fabric, not a detached shoulder pad.
        # A fixed extended collar would intersect an overhead throw.
        shoulder=rows[0]
        bridge=[]
        pins={}
        for u,w in [(0.,0.),(.25,.72),(.55,.96),(.80,1.)]:
            row=[]
            for j,v in enumerate(shoulder):
                theta=(j-6)/6.*1.71
                collar=sh+Vector((-sign*(.021+.006*math.cos(theta)),
                                   -.019*math.sin(theta),.023+.004*math.cos(theta)))
                point=collar.lerp(v.co,u)
                # A shallow gathering fold at the pinned neckline.
                point.z += .012*math.sin(math.pi*u)*(1.+.25*math.cos(3.*theta))
                q=bm.verts.new(point);row.append(q);pins[q]=w
            bridge.append(row)
        rows=bridge+rows
        for a,b in zip(rows[:-1],rows[1:]):
            for j in range(12):
                # Correct outward normals on each mirrored arm.
                order=(a[j],b[j],b[j+1],a[j+1])
                bm.faces.new(order if sign<0 else tuple(reversed(order)))
        bm.verts.index_update()
        weights=[pins.get(v,1.) for v in bm.verts]
        o=_new_obj(coll,"Mantle"+suffix,bm);o.data.materials.append(mats["hood"])
        pin=o.data.attributes.new("mantle_weight","FLOAT","POINT")
        for i,w in enumerate(weights):pin.data[i].value=w
        # The curved sampled cloth grid needs no subdivision. Retain the same
        # part/material count and a single transform per shoulder.
        # Border the hanging end and its two slit edges; omit the shoulder seam.
        loop=max(boundary_loops(o),key=len)
        edge=trim(coll,"MantleTrim"+suffix,loop,.0075,True,mats,
                  keep=lambda p:(p-sh).dot(axis)>.005,step=.024)
        solidify(o,.007)
        out.extend([o,edge])
    return out


def build_hood(coll, mats):
    """The oversized hood: two ear points, an opening that faces forward and a little up."""
    # (z, half-width, half-depth, front squash, centre y). Deeper than wide and leaning back
    # as it rises: a hood that falls behind the head, not a ball on the shoulders. The
    # lowest rings flare to rest on the capelet.
    sections = [
        (0.770, 0.178, 0.168, 1.00, 0.015),
        (0.815, 0.268, 0.258, 1.03, 0.015),
        (0.860, 0.316, 0.308, 1.05, 0.016),
        (0.910, 0.336, 0.336, 1.06, 0.018),
        (0.965, 0.338, 0.348, 1.06, 0.022),
        (1.020, 0.326, 0.346, 1.04, 0.030),
        (1.075, 0.300, 0.332, 1.02, 0.042),
        (1.150, 0.250, 0.290, 1.00, 0.058),
        (1.225, 0.172, 0.215, 1.00, 0.074),
        (1.280, 0.082, 0.112, 1.00, 0.084),
    ]
    bm = bmesh.new()
    rings = mk.loft(bm, [(Vector((0, yc, z)), rx, ry, sq) for z, rx, ry, sq, yc in sections],
                    axis="z", cap_start=False, cap_end=True, ring_count=32)
    # Ear points: the top rings rise and lean out over each side, a little forward.
    for ri, ring in enumerate(rings):
        lift = {7: 0.045, 8: 0.105, 9: 0.105}.get(ri, 0.0)
        if lift == 0.0:
            continue
        for v in ring:
            d = Vector((v.co.x, v.co.y, 0.0))
            ang = math.atan2(d.y, d.x)                     # 0 = +X
            for ear in (math.radians(-28.0), math.radians(180.0 + 28.0)):
                diff = math.atan2(math.sin(ang - ear), math.cos(ang - ear))
                w = math.exp(-(diff / 0.44) ** 2)
                v.co.z += lift * w
                v.co.x += d.normalized().x * lift * 0.30 * w
                v.co.y += d.normalized().y * lift * 0.20 * w - lift * 0.15 * w
    # Settle the apex a little lower, between the ears: the top reads as two points.
    for v in bm.verts:
        if abs(v.co.x) < 0.02 and abs(v.co.y - 0.084) < 0.02 and v.co.z > 1.27:
            v.co.z -= 0.02
    # The face opening: an oval, wider than tall, its top a little further forward than
    # its bottom so the brow never shades the eyes from a camera above.
    gone = []
    for f in bm.faces:
        c = f.calc_center_median()
        if c.y >= 0.0:
            continue
        ang = math.degrees(math.atan2(c.x, -c.y))
        e = (ang / OPEN_HALF_DEG) ** 2 + ((c.z - OPEN_Z) / OPEN_HALF_H) ** 2
        if e < 1.0:
            gone.append(f)
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    # Put the cut edge exactly on the oval, so smoothing rounds it instead of keeping the
    # stair-steps of the faces that were removed.
    for v in bm.verts:
        if not v.is_boundary or v.co.y >= 0.0 or v.co.z < 0.80:
            continue
        r = math.hypot(v.co.x, v.co.y - 0.015)
        ang = math.degrees(math.atan2(v.co.x, -(v.co.y - 0.015)))
        u, w = ang / OPEN_HALF_DEG, (v.co.z - OPEN_Z) / OPEN_HALF_H
        k = math.hypot(u, w)
        if k < 1e-6:
            continue
        ang, z = ang / k, OPEN_Z + (v.co.z - OPEN_Z) / k
        v.co.x = r * math.sin(math.radians(ang))
        v.co.y = 0.015 - r * math.cos(math.radians(ang))
        v.co.z = z
    obj = _new_obj(coll, "Hood", bm)
    obj.data.materials.append(mats["hood"])
    subdivide(obj)

    def hood_folds(co):
        # Broad folds down the back and sides, where the cloth gathers toward the neck,
        # and a soft crease down the back; none near the face, none on the crown.
        ang = math.atan2(co.x, -(co.y - 0.02))            # 0 = straight ahead
        side = smoothstep(math.radians(62.0), math.radians(95.0), abs(ang))
        env = smoothstep(0.78, 0.86, co.z) * smoothstep(1.16, 1.02, co.z)
        f = math.cos(5.0 * ang + 0.4) * side * env
        back = abs(abs(ang) - math.pi)
        crease = math.exp(-(back / 0.22) ** 2) * smoothstep(0.84, 0.95, co.z) * smoothstep(1.24, 1.10, co.z)
        return 0.016 * f - 0.010 * crease, 0.0, f - 0.8 * crease
    apply_folds(obj, hood_folds)
    # A soft point falling down the back (a short liripipe): from behind and from above the
    # hood is a teardrop, not a ball.
    for v in obj.data.vertices:
        ang = math.atan2(v.co.x, -(v.co.y - 0.02))
        back = smoothstep(math.radians(120.0), math.radians(170.0), abs(ang))
        w = back * math.exp(-((v.co.z - 1.10) / 0.085) ** 2)
        v.co.y += 0.075 * w
        v.co.z -= 0.035 * w
    loops = boundary_loops(obj)
    rim_loop = max(loops, key=lambda l: sum(1 for p in l if p.z > 0.82))
    rim = trim(coll, "HoodTrim", rim_loop, 0.016, True, mats)
    neck = min(loops, key=lambda l: min(p.z for p in l))
    # No inner shell: the face shadow below fills the hood, and the gold rim covers the
    # cloth's cut edge, so a second hood would only be drawn where nobody looks.
    # The shadow inside: a dark head volume just behind the opening.
    bm = bmesh.new()
    ellipsoid(bm, Vector((0, 0.0, 0.965)), (0.285, 0.265, 0.215), 8, 14)
    void = _new_obj(coll, "FaceShadow", bm)
    void.data.materials.append(mats["void"])
    # Eyes: wide, low ellipses on the front of the shadow, almost flush with the opening,
    # so the brim cannot hide them from a camera above.
    eyes = []
    for side in (-1, 1):
        bm = bmesh.new()
        c = Vector((side * 0.088, -0.262, 0.968))
        vs = ellipsoid(bm, c, (.045,.014,.017) if RIG else (.050,.020,.032), 6, 12)
        if RIG:
            for v in vs:
                dx = v.co.x - c.x
                # A shallow watchful amber almond instead of a round lamp.
                v.co.z = c.z + (v.co.z-c.z) * (1.-.28*min(1.,abs(dx)/.045)) + side*dx*.12
        o = _new_obj(coll, "Eye%s" % ("L" if side < 0 else "R"), bm)
        o.data.materials.append(mats["eye"])
        eyes.append(o)
    _ = neck
    return [obj, rim, void] + eyes


def build_sleeves(coll, mats):
    objs = []
    for side in (-1, 1):
        s = "L" if side < 0 else "R"
        path = [Vector((side * 0.200, 0.010, 0.700)), Vector((side * 0.250, -0.005, 0.610)),
                Vector((side * 0.282, -0.030, 0.520)), Vector((side * 0.300, -0.055, 0.445))]
        path = smooth(resample(path, 0.02, False), 2, False)
        n = len(path)
        widths = [0.082 + 0.030 * (i / (n - 1)) ** 1.6 for i in range(n)]
        bm = bmesh.new()
        sweep(bm, path, widths, [w * 0.92 for w in widths], up_hint=Vector((0, -1, 0)), ring=12,
              cap_ends=False)
        bm.faces.ensure_lookup_table()
        # Close the shoulder end only (it is inside the capelet); the cuff stays open.
        sleeve = _new_obj(coll, "Sleeve" + s, bm)
        sleeve.data.materials.append(mats["robe"])
        cuff_loop = min(boundary_loops(sleeve), key=lambda l: sum(p.z for p in l))
        cuff = trim(coll, "Cuff" + s, cuff_loop, 0.012, True, mats)
        solidify(sleeve, 0.012)
        # Hand: a dark mitten just inside the cuff.
        bm = bmesh.new()
        ellipsoid(bm, path[-1] + Vector((side * 0.002, -0.010, -0.012)), (0.040, 0.044, 0.042), 8, 12)
        hand = _new_obj(coll, "Hand" + s, bm)
        hand.data.materials.append(mats["boot"])
        objs += [sleeve, cuff, hand]
    return objs


def build_scarf(coll, mats):
    """
    A wool scarf: a broad, slightly cupped band wrapped round the neck over the capelet,
    tied at the back-right in a knot; a long end falls behind the shoulder, widening and
    rippling as it goes, with a gold band and a fringe at its end; a short end hangs beside
    it. Cloth, not ribbon: real thickness, a curl across the width, uneven width.
    """
    bm = bmesh.new()
    wrap = []
    for i in range(36):
        a = math.tau * i / 36
        wrap.append(Vector((math.cos(a) * 0.176, math.sin(a) * 0.166, 0.812 + 0.012 * math.sin(a * 2))))
    sweep_cloth(bm, wrap, 0.046, 0.012, 0.18, closed=True, twist=[math.pi * 0.5] * len(wrap))
    neck = _new_obj(coll, "ScarfWrap", bm)
    neck.data.materials.append(mats["scarf"])
    # The knot, where both ends leave the wrap.
    bm = bmesh.new()
    ellipsoid(bm, Vector((0.100, 0.168, 0.800)), (0.052, 0.040, 0.046), 8, 12)
    knot = _new_obj(coll, "ScarfKnot", bm)
    knot.data.materials.append(mats["scarf"])
    # The long end.
    tail = [Vector((0.112, 0.180, 0.790)), Vector((0.178, 0.262, 0.728)), Vector((0.238, 0.330, 0.605)),
            Vector((0.270, 0.378, 0.468)), Vector((0.312, 0.432, 0.345)), Vector((0.392, 0.515, 0.250))]
    tail = smooth(resample(tail, 0.022, False), 3, False)
    n = len(tail)
    s_ = [i / (n - 1) for i in range(n)]
    widths = [(0.046 + 0.050 * s ** 1.1) * (1.0 + 0.07 * math.sin(9.0 * s)) for s in s_]
    twist = [0.55 * math.sin(math.pi * s) for s in s_]
    bm = bmesh.new()
    rings = sweep_cloth(bm, tail, widths, 0.010, 0.22, twist=twist)
    # Fringe: short strands continuing the end.
    end = tail[-1]
    direction = (tail[-1] - tail[-2]).normalized()
    t_, n_, b_ = _frames(tail, Vector((0, 0, 1)))[-1]
    a = twist[-1]
    b_ = b_ * math.cos(a) - n_ * math.sin(a)
    for k in range(6):
        u = -0.8 + 1.6 * k / 5
        root = end + b_ * u * widths[-1]
        tip = root + direction * (0.026 + 0.008 * ((k * 7) % 3)) + Vector((0, 0, -0.008))
        sweep(bm, [root - direction * 0.006, tip], 0.0085, 0.0065, ring=4)
    # The short end, beside the long one.
    short = [Vector((0.070, 0.190, 0.785)), Vector((0.056, 0.248, 0.705)), Vector((0.080, 0.282, 0.605))]
    short = smooth(resample(short, 0.02, False), 2, False)
    m = len(short)
    sweep_cloth(bm, short, [0.040 + 0.014 * i / (m - 1) for i in range(m)], 0.010, 0.2,
                twist=[-0.4 * i / (m - 1) for i in range(m)])
    tail_obj = _new_obj(coll, "ScarfTail", bm)
    tail_obj.data.materials.append(mats["scarf"])
    # The gold band, a little above the fringe.
    i0, i1 = n - 4, n - 3
    bm = bmesh.new()
    sweep_cloth(bm, [tail[i0], tail[i1]], [widths[i0] * 1.06, widths[i1] * 1.06], 0.014, 0.22,
                twist=[twist[i0], twist[i1]])
    band = _new_obj(coll, "ScarfBand", bm)
    band.data.materials.append(mats["gold"])
    return [neck, knot, tail_obj, band]


def build_amulet(coll, mats):
    objs = []
    centre = Vector((0.0, -0.212, 0.580))
    bm = bmesh.new()
    res = bmesh.ops.create_cone(bm, cap_ends=True, segments=20, radius1=0.042, radius2=0.042, depth=0.012)
    for v in res["verts"]:
        v.co = Vector((v.co.x, v.co.z, v.co.y)) + centre       # face -Y
    disc = _new_obj(coll, "Amulet", bm)
    disc.data.materials.append(mats["gold"])
    # The cat-eye gem.
    bm = bmesh.new()
    ellipsoid(bm, centre + Vector((0, -0.008, 0)), (0.012, 0.006, 0.022), 6, 10)
    gem = _new_obj(coll, "AmuletGem", bm)
    gem.data.materials.append(mats["candle"])
    # The cord, resting on the chest up to the scarf.
    bm = bmesh.new()
    for side in (-1, 1):
        cord = [centre + Vector((side * 0.012, 0.004, 0.040)), Vector((side * 0.050, -0.196, 0.680)),
                Vector((side * 0.085, -0.150, 0.790))]
        cord = smooth(resample(cord, 0.02, False), 2, False)
        sweep(bm, cord, 0.0045, 0.0045, ring=4)
    c = _new_obj(coll, "AmuletCord", bm)
    c.data.materials.append(mats["gold"])
    return [disc, gem, c]


def build_lantern(coll, mats):
    """A small lantern hung from the belt at the left hip — attached, never floating."""
    hook = Vector((-0.214, -0.060, 0.435))
    top = Vector((-0.232, -0.085, 0.330))
    bm = bmesh.new()
    sweep(bm, smooth(resample([hook, hook + Vector((-0.012, -0.010, -0.050)), top + Vector((0, 0, 0.040))], 0.01, False), 2, False),
          0.004, 0.004, ring=6)
    link = _new_obj(coll, "LanternLink", bm)
    link.data.materials.append(mats["gold"])
    bm = bmesh.new()
    res = bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=0.036, radius2=0.010, depth=0.030)
    for v in res["verts"]:
        v.co += top + Vector((0, 0, 0.022))
    res = bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=0.032, radius2=0.032, depth=0.012)
    for v in res["verts"]:
        v.co += top + Vector((0, 0, -0.072))
    for k in range(4):
        a = math.tau * k / 4 + math.pi / 4
        bar_a = top + Vector((math.cos(a) * 0.030, math.sin(a) * 0.030, 0.006))
        bar_b = top + Vector((math.cos(a) * 0.030, math.sin(a) * 0.030, -0.066))
        sweep(bm, [bar_a, bar_b], 0.004, 0.004, ring=6)
    cage = _new_obj(coll, "LanternCage", bm)
    cage.data.materials.append(mats["gold"])
    bm = bmesh.new()
    ellipsoid(bm, top + Vector((0, 0, -0.030)), (0.026, 0.026, 0.036), 8, 12)
    glass = _new_obj(coll, "LanternGlass", bm)
    glass.data.materials.append(mats["candle"])
    return [link, cage, glass]


def build_back_sigil(coll, mats):
    """A gold cat-eye sigil on the capelet's back: the cultist reads from behind too."""
    # On the capelet surface at the back, slightly outside it.
    c = Vector((0.0, 0.282, 0.690))
    bm = bmesh.new()
    pts = []
    for i in range(40):
        a = math.tau * i / 40
        pts.append(c + Vector((math.cos(a) * 0.060, 0.0, math.sin(a) * 0.034)))
    # Lay the ring on the capelet's curve: push each point onto a cylinder of its radius.
    laid = []
    for p in pts:
        r = math.hypot(p.x, p.y)
        target = 0.296 + (0.72 - p.z) * 0.12
        laid.append(Vector((p.x * target / r, p.y * target / r, p.z)))
    sweep(bm, laid[::2], 0.0065, 0.0065, closed=True, ring=4)
    pupil = [Vector((0, 0, 0.026)), Vector((0, 0, -0.026))]
    pupil = [c + p for p in pupil]
    pupil = [Vector((p.x, 0.300 + (0.72 - p.z) * 0.12, p.z)) for p in pupil]
    sweep(bm, pupil, 0.008, 0.005, ring=4)
    sig = _new_obj(coll, "BackSigil", bm)
    sig.data.materials.append(mats["gold"])
    return [sig]


# --------------------------------------------------------------------------------------
# Build
# --------------------------------------------------------------------------------------

def materials():
    return {
        "robe": mk.material("Robe", ROBE, 0.9, prefix=PREFIX, srgb=True),
        "hood": mk.material("Hood", HOOD, 0.88, prefix=PREFIX, srgb=True),
        "void": mk.material("FaceShadow", VOID, 1.0, prefix=PREFIX, srgb=True),
        "gold": mk.material("Gold", GOLD, 0.42, metallic=0.55, prefix=PREFIX, srgb=True),
        "scarf": mk.material("Scarf", SCARF, 0.85, prefix=PREFIX, srgb=True),
        "boot": mk.material("Leather", BOOT, 0.8, prefix=PREFIX, srgb=True),
        "eye": mk.material("Eyes", EYE, 0.5, emission=EYE, emission_strength=3.0, prefix=PREFIX, srgb=True),
        "candle": mk.material("Candle", CANDLE, 0.5, emission=CANDLE, emission_strength=1.2, prefix=PREFIX, srgb=True),
    }



# --------------------------------------------------------------------------------------
# Rig (Stage D12-B2)
# --------------------------------------------------------------------------------------
#
# Sixteen deform bones, no controls, no IK: Godot drives them from the clips below and a
# light procedural pass (scarf and hood-tip lag). Weights are assigned by rule, part by
# part, not by bone heat: every part either follows one bone rigidly (boots, hands,
# trims, accessories, eyes — nothing that must not stretch is ever blended) or blends
# smoothly along one axis (robe hips -> chest, hood neck -> head -> tip, scarf along its
# chain). Rules cannot fail the way heat weighting can, and they keep the vertex colours
# and every part's shape intact.
#
# Bone axes (checked in Blender): a bone pointing up has X = world X, Y = up, Z = front
# (-Y). +X therefore pitches it forward. Arms point down along their sleeves with Z rolled
# to the front, so +X swings an arm forward and up; Z swings arm_R outward and arm_L
# inward (so an outward fling is arm_L -Z, arm_R +Z). Feet point forward with Z up: LOCY is
# a step forward, LOCZ a lift.

SH_L = Vector((-0.205, 0.000, 0.700))
SH_R = Vector((0.205, 0.000, 0.700))
HAND_L = Vector((-0.300, -0.055, 0.445))
HAND_R = Vector((0.300, -0.055, 0.445))
DAGGER_GRIP = HAND_R + Vector((0.004, -0.012, -0.020))
SCARF_PTS = [Vector((0.112, 0.180, 0.790)), Vector((0.238, 0.330, 0.605)), Vector((0.300, 0.420, 0.360)),
             Vector((0.392, 0.515, 0.250))]

RIG_BONES = [
    # name, head, tail, parent, roll axis (the bone's Z points this way)
    ("root", (0, 0, 0.0), (0, 0, 0.20), None, (0, -1, 0)),
    ("hips", (0, 0, 0.30), (0, 0, 0.55), "root", (0, -1, 0)),
    ("spine", (0, 0, 0.55), (0, 0, 0.78), "hips", (0, -1, 0)),
    ("head", (0, 0.01, 0.80), (0, 0.01, 1.08), "spine", (0, -1, 0)),
    ("hood_tip", (0, 0.06, 1.08), (0, 0.10, 1.28), "head", (0, -1, 0)),
    ("arm_L", tuple(SH_L), tuple(HAND_L), "spine", (0, -1, 0)),
    ("arm_R", tuple(SH_R), tuple(HAND_R), "spine", (0, -1, 0)),
    # D12-B3.2: the dagger on a bone of its own, from the grip along the blade, so the carry
    # can fold it away (scaled into the fist) while both hands hold the cat.
    ("dagger", tuple(DAGGER_GRIP), tuple(DAGGER_GRIP + Vector((0, -0.095, -0.140))), "arm_R", (1, 0, 0)),
    ("foot_L", (-0.095, -0.020, 0.045), (-0.095, -0.150, 0.045), "root", (0, 0, 1)),
    ("foot_R", (0.095, -0.020, 0.045), (0.095, -0.150, 0.045), "root", (0, 0, 1)),
    ("scarf_1", tuple(SCARF_PTS[0]), tuple(SCARF_PTS[1]), "spine", (1, 0, 0)),
    ("scarf_2", tuple(SCARF_PTS[1]), tuple(SCARF_PTS[2]), "scarf_1", (1, 0, 0)),
    ("scarf_3", tuple(SCARF_PTS[2]), tuple(SCARF_PTS[3]), "scarf_2", (1, 0, 0)),
]


def build_rig(coll):
    data = bpy.data.armatures.new(f"{PREFIX}_Rig")
    arm = bpy.data.objects.new(f"{PREFIX}_Rig", data)
    coll.objects.link(arm)
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for name, head, tail, parent, roll in RIG_BONES:
        b = data.edit_bones.new(name)
        b.head = head
        b.tail = tail
        b.align_roll(Vector(roll))
        b.use_deform = True
        if parent:
            b.parent = made[parent]
            b.use_connect = (made[parent].tail - Vector(head)).length < 1e-6
        made[name] = b
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def _seg_param(p, pts):
    """Arc-length parameter in [0, 1] of the point on a polyline nearest to p."""
    best, best_d, acc = 0.0, 1e9, 0.0
    lengths = [(b - a).length for a, b in zip(pts[:-1], pts[1:])]
    total = sum(lengths)
    for (a, b), l in zip(zip(pts[:-1], pts[1:]), lengths):
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
        d = (a + ab * t - p).length
        if d < best_d:
            best_d, best = d, (acc + t * l) / total
        acc += l
    return best


def _weights_for(name, co):
    """{bone: weight} for one vertex of the part `name` (weights are normalised later)."""
    n = name.replace(f"{PREFIX}_", "")
    if n in ("GaiterL", "GaiterR"):
        planted = 1.0 - smoothstep(.105, .285, co.z)
        return {"foot_" + n[-1]: planted, "hips": 1. - planted}
    if n in ("BootL",):
        return {"foot_L": 1.0}
    if n in ("BootR",):
        return {"foot_R": 1.0}
    if n.endswith("L") and n[:-1] in ("Sleeve", "Cuff", "Hand"):
        return {"arm_L": 1.0}
    if n.endswith("R") and n[:-1] in ("Sleeve", "Cuff", "Hand"):
        return {"arm_R": 1.0}
    if n == "Dagger":
        return {"dagger": 1.0}
    if n in ("Belt", "Buckle", "LanternLink", "LanternCage", "LanternGlass"):
        return {"hips": 1.0}
    if n in ("Robe", "HemTrim"):
        w = smoothstep(0.42, 0.64, co.z)
        # Small local lift over a boot, with the centre seam anchored.
        leg = .25 * smoothstep(.34, .095, co.z) * smoothstep(.014,.12,abs(co.x)) if RIG else 0.
        return {"hips": max(0., 1.0-w-leg), "spine": w, ("foot_L" if co.x<0 else "foot_R"): leg}
    if n.startswith("Yoke"):
        return {"spine": 1.0}
    if n.startswith("Mantle"):
        return {"arm_" + n[-1]:1.0}
    if n in ("Capelet", "CapeletTrim"):
        # The capelet's sides give a little to the arms, so a raised arm lifts its edge.
        side = smoothstep(0.22, 0.33, abs(co.x)) * smoothstep(0.72, 0.60, co.z) * 0.25
        return {"spine": 1.0 - side, ("arm_L" if co.x < 0 else "arm_R"): side}
    if n in ("Amulet", "AmuletGem", "AmuletCord", "BackSigil", "ScarfWrap", "ScarfKnot"):
        return {"spine": 1.0}
    if n in ("FaceShadow", "EyeL", "EyeR", "HoodTrim"):
        return {"head": 1.0}
    if n in {"Hood","HoodWeltL","HoodWeltR"}:
        neck = smoothstep(0.86, 0.78, co.z)
        tip = smoothstep(1.08, 1.24, co.z) * 0.75
        back = smoothstep(0.10, 0.17, co.y) * smoothstep(0.98, 1.12, co.z) * 0.35    # the liripipe
        tip = max(tip, back)
        head = max(0.0, 1.0 - neck - tip)
        return {"spine": neck, "head": head, "hood_tip": tip}
    if n in ("ScarfTail", "ScarfBand"):
        s = _seg_param(co, SCARF_PTS)
        # Three bones of equal share along the chain; neighbours blend across joints.
        out = {}
        for i, centre in enumerate((1 / 6, 3 / 6, 5 / 6)):
            out[f"scarf_{i + 1}"] = max(0.0, 1.0 - abs(s - centre) * 3.0)
        if s < 0.12:
            out["spine"] = (0.12 - s) / 0.12
        return out
    return {"spine": 1.0}


def weights_for_vertex(obj, v):
    pin=obj.data.attributes.get("mantle_weight")
    if pin is not None:
        w=pin.data[v.index].value
        return {"spine":1.-w,"arm_"+obj.name[-1]:w}
    return _weights_for(obj.name,v.co)


def bind_by_rules(objs, arm):
    unweighted = 0
    for o in objs:
        groups = {}
        for v in o.data.vertices:
            w = {b: x for b, x in weights_for_vertex(o,v).items() if x > 1e-4}
            total = sum(w.values())
            if total <= 0:
                unweighted += 1
                w, total = {"spine": 1.0}, 1.0
            for b, x in w.items():
                if b not in groups:
                    groups[b] = o.vertex_groups.get(b) or o.vertex_groups.new(name=b)
                groups[b].add([v.index], x / total, "REPLACE")
        o.parent = arm
        o.matrix_parent_inverse = arm.matrix_world.inverted()
        mod = o.modifiers.new(name="Armature", type="ARMATURE")
        mod.object = arm
    print(f"  rule weights: {len(objs)} parts bound, {unweighted} vertices fell back to spine")
    return unweighted


def build_dagger(coll, mats):
    """The ritual dagger in the right hand: a gold hilt and guard, a short blade."""
    hand = DAGGER_GRIP
    bm = bmesh.new()
    sweep(bm, [hand + Vector((0, 0.010, 0.030)), hand + Vector((0, -0.012, -0.025))], 0.010, 0.010, ring=6)
    sweep(bm, [hand + Vector((-0.032, -0.014, -0.028)), hand + Vector((0.032, -0.014, -0.028))], 0.006, 0.006, ring=5)
    blade = [hand + Vector((0, -0.016, -0.030)), hand + Vector((0, -0.060, -0.090)), hand + Vector((0, -0.095, -0.140))]
    sweep(bm, blade, [0.016, 0.012, 0.0015], 0.004, up_hint=Vector((1, 0, 0)), ring=6)
    o = _new_obj(coll, "Dagger", bm)
    o.data.materials.append(mats["gold"])
    return [o]


# The dagger folded into the fist while carrying (scale about its grip; not quite zero).
CARRY_DAGGER = (("dagger", "SCALEX", 0.01), ("dagger", "SCALEY", 0.01), ("dagger", "SCALEZ", 0.01))


def K(*entries):
    """Shorthand: K(('spine', 'X', 5), ...) -> list of (bone, channel, value)."""
    return list(entries)


RUN_FRAMES = 8
RUN_STRIDE = 0.32        # half a step: the foot travels +/- this far, fore and aft
RUN_STANCE = 3           # frames of the 8 a foot spends on the ground


def _foot_at(k):
    """(LOCY, LOCZ) of a foot at frame k of the run cycle (0 = touching down in front)."""
    k %= RUN_FRAMES
    s = RUN_STRIDE
    if k <= RUN_STANCE:
        # On the ground, sweeping back at a constant speed: keyed every frame so the curve
        # stays linear (an eased stance is what makes a planted foot skate).
        return s - 2.0 * s * k / RUN_STANCE, 0.0
    # In the air: lifted, carried forward.
    u = (k - RUN_STANCE) / (RUN_FRAMES - RUN_STANCE)
    return -s + 2.0 * s * (u * u * (3 - 2 * u)), 0.109 * math.sin(math.pi * u)


def run_keys():
    """
    The run, one key per frame. The feet: a long, flat stance and a quick high swing, half a
    cycle apart; the clip is played up to RUN_TIME_SCALE faster in Godot so a planted foot
    keeps pace with the ground. The body: hips turn with the stepping foot and the
    shoulders turn against them; a small dip as each foot lands, no hop; arms counter-swing.
    """
    keys = []
    half = RUN_FRAMES // 2
    for k in range(RUN_FRAMES):
        ly, lz = _foot_at(k)
        ry, rz = _foot_at(k + half)
        phase = math.tau * k / RUN_FRAMES          # 0: left foot lands
        keys.append((k, K(
            ("foot_L", "LOCY", ly), ("foot_L", "LOCZ", lz), ("foot_R", "LOCY", ry), ("foot_R", "LOCZ", rz),
            ("root", "LOCY", 0.010 * (1.0 - math.cos(2.0 * phase)) * 0.5 - 0.006),
            ("hips", "Y", 7.0 * math.cos(phase)), ("hips", "Z", 2.5 * math.cos(phase)),
            ("spine", "X", 14.0), ("spine", "Y", -5.0 * math.cos(phase)),
            ("head", "X", -9.0), ("head", "Y", 3.0 * math.cos(phase)),
            ("arm_L", "X", -16.0 * math.cos(phase)), ("arm_R", "X", 16.0 * math.cos(phase)),
            ("hood_tip", "X", -12.0))))
    return keys


def clips():
    """
    Name -> (frames at 24 fps, keys, loop?). Gameplay timing never waits on these: the
    attack's strike lands by frame 2 (83 ms, the swing's own 70 ms wind-up), the throw's
    release by frame 5, and every one-shot can be cut at any frame.
    """
    return {
        # Breathing, a slow look round; the hood tip lags the head.
        "idle": (48, [
            (0, K(("root", "LOCY", 0.0), ("spine", "X", 0), ("head", "X", 0), ("head", "Y", 0),
                  ("hood_tip", "X", 0), ("arm_L", "Z", 0), ("arm_R", "Z", 0))),
            (14, K(("root", "LOCY", 0.008), ("spine", "X", -2.5), ("head", "X", 2), ("head", "Y", 9),
                   ("hood_tip", "X", -3), ("arm_L", "Z", -3), ("arm_R", "Z", 3))),
            (30, K(("root", "LOCY", 0.0), ("spine", "X", 0.5), ("head", "X", -1), ("head", "Y", -6),
                   ("hood_tip", "X", 4), ("arm_L", "Z", 0), ("arm_R", "Z", 0))),
        ]),
        # A quick patter of short steps; the body leans in, arms swing a little.
        "walk": (16, [
            (0, K(("foot_L", "LOCY", 0.07), ("foot_L", "LOCZ", 0), ("foot_R", "LOCY", -0.07), ("foot_R", "LOCZ", 0),
                  ("root", "LOCY", 0), ("hips", "Z", 3), ("spine", "X", 6), ("head", "X", -3),
                  ("arm_L", "X", -14), ("arm_R", "X", 14), ("hood_tip", "X", -6))),
            (4, K(("foot_L", "LOCY", 0.0), ("foot_R", "LOCY", 0.0), ("foot_R", "LOCZ", 0.035),
                  ("root", "LOCY", 0.014), ("spine", "X", 6), ("head", "X", -3), ("hood_tip", "X", -9))),
            (8, K(("foot_L", "LOCY", -0.07), ("foot_R", "LOCY", 0.07), ("root", "LOCY", 0), ("hips", "Z", -3),
                  ("spine", "X", 6), ("head", "X", -3), ("arm_L", "X", 14), ("arm_R", "X", -14),
                  ("hood_tip", "X", -6))),
            (12, K(("foot_L", "LOCY", 0.0), ("foot_L", "LOCZ", 0.035), ("foot_R", "LOCY", 0.0),
                   ("root", "LOCY", 0.014), ("spine", "X", 6), ("head", "X", -3), ("hood_tip", "X", -9))),
        ]),
        # Running (D12-B2.1): built frame by frame from a foot cycle, see run_keys().
        "run": (RUN_FRAMES, run_keys()),
        # The dash: a committed forward lunge, arms swept back, feet together.
        "dash": (8, [
            (0, K(("spine", "X", 24), ("hips", "X", 6), ("head", "X", -14), ("arm_L", "X", -55), ("arm_R", "X", -55),
                  ("arm_L", "Z", -12), ("arm_R", "Z", 12), ("hood_tip", "X", -26), ("foot_L", "LOCY", -0.04),
                  ("foot_R", "LOCY", -0.06), ("root", "LOCY", 0.03))),
            (4, K(("spine", "X", 26), ("hips", "X", 6), ("head", "X", -15), ("arm_L", "X", -58), ("arm_R", "X", -58),
                  ("arm_L", "Z", -12), ("arm_R", "Z", 12), ("hood_tip", "X", -30), ("foot_L", "LOCY", -0.05),
                  ("foot_R", "LOCY", -0.05), ("root", "LOCY", 0.035))),
        ]),
        # The swing: the arm cocks back (anticipation), slashes across, then settles.
        "attack": (10, [
            (0, K(("arm_R", "X", 0), ("arm_R", "Z", 0), ("spine", "Y", 0), ("spine", "X", 0), ("head", "Y", 0))),
            (1, K(("arm_R", "X", -29), ("arm_R", "Z", 20), ("spine", "Y", 18), ("spine", "X", -4), ("head", "Y", -6))),
            (3, K(("arm_R", "X", 78), ("arm_R", "Z", -26), ("spine", "Y", -21), ("spine", "X", 9), ("head", "Y", 8))),
            (5, K(("arm_R", "X", 57), ("arm_R", "Z", -33), ("spine", "Y", -16), ("spine", "X", 7), ("head", "Y", 6))),
            (10, K(("arm_R", "X", 0), ("arm_R", "Z", 0), ("spine", "Y", 0), ("spine", "X", 0), ("head", "Y", 0))),
        ], False),
        # Hit: thrown back a step, arms flung out, a shake of the head.
        "hit": (8, [
            (0, K(("spine", "X", 0), ("head", "X", 0), ("head", "Z", 0), ("arm_L", "Z", 0), ("arm_R", "Z", 0),
                  ("root", "LOCY", 0), ("hood_tip", "X", 0))),
            (2, K(("spine", "X", -18), ("head", "X", -12), ("head", "Z", 8), ("arm_L", "Z", -30), ("arm_R", "Z", 30),
                  ("root", "LOCY", -0.02), ("hood_tip", "X", 16))),
            (4, K(("spine", "X", -8), ("head", "X", -2), ("head", "Z", -6), ("arm_L", "Z", -14), ("arm_R", "Z", 14),
                  ("root", "LOCY", 0), ("hood_tip", "X", -8))),
            (8, K(("spine", "X", 0), ("head", "X", 0), ("head", "Z", 0), ("arm_L", "Z", 0), ("arm_R", "Z", 0),
                  ("root", "LOCY", 0), ("hood_tip", "X", 0))),
        ], False),
        # Carrying a cat (D12-B3.2): cradled low in both hands in front of the chest — one
        # hand under its chest, a little higher, the other under its hindquarters — leaning
        # back a touch against its weight, the head up so the face stays clear above the cat.
        # A forward hunch was tried and dropped: from the game's camera it brought the hood
        # down onto the cat. The dagger is folded into the fist (scaled away) for as long as
        # the carry lasts. Arms, spine, head and dagger only: the legs keep walking. Hands
        # found by search, in the game's model space: (0.12, 0.75, -0.25), (-0.12, 0.72, -0.25).
        "carry": (24, [
            (0, K(("arm_L", "X", 100), ("arm_L", "Y", -10), ("arm_L", "Z", -40),
                  ("arm_R", "X", 75), ("arm_R", "Y", 10), ("arm_R", "Z", -40),
                  ("spine", "X", -4), ("head", "X", -10), *CARRY_DAGGER)),
            (12, K(("arm_L", "X", 98), ("arm_L", "Y", -10), ("arm_L", "Z", -40),
                   ("arm_R", "X", 73), ("arm_R", "Y", 10), ("arm_R", "Z", -40),
                   ("spine", "X", -5), ("head", "X", -11), *CARRY_DAGGER)),
        ]),
        # The offering: the cat raised high, flung to the pit, then a small bow.
        "offer": (14, [
            (0, K(("arm_L", "X", 100), ("arm_L", "Y", -10), ("arm_L", "Z", -40),
                  ("arm_R", "X", 75), ("arm_R", "Y", 10), ("arm_R", "Z", -40),
                  ("spine", "X", -4), ("head", "X", -10), ("root", "LOCY", 0))),
            (3, K(("arm_L", "X", 145), ("arm_R", "X", 145), ("arm_L", "Z", 10), ("arm_R", "Z", -10),
                  ("spine", "X", -16), ("head", "X", -18), ("root", "LOCY", 0.03))),
            (5, K(("arm_L", "X", 75), ("arm_R", "X", 75), ("arm_L", "Z", 6), ("arm_R", "Z", -6),
                  ("spine", "X", 20), ("head", "X", 4), ("root", "LOCY", 0))),
            (9, K(("arm_L", "X", 30), ("arm_R", "X", 30), ("arm_L", "Z", 18), ("arm_R", "Z", -18),
                  ("spine", "X", 18), ("head", "X", 22), ("root", "LOCY", -0.01))),
            (14, K(("arm_L", "X", 0), ("arm_R", "X", 0), ("arm_L", "Z", 0), ("arm_R", "Z", 0),
                   ("spine", "X", 0), ("head", "X", 0), ("root", "LOCY", 0))),
        ], False),
        # Death: a recoil, then the robe folds down on itself and the hood sinks forward.
        "death": (30, [
            (0, K(("root", "LOCY", 0), ("spine", "X", 0), ("hips", "X", 0), ("head", "X", 0), ("arm_L", "Z", 0),
                  ("arm_R", "Z", 0), ("arm_L", "X", 0), ("arm_R", "X", 0), ("hood_tip", "X", 0))),
            (5, K(("root", "LOCY", 0.01), ("spine", "X", -16), ("hips", "X", 0), ("head", "X", -14), ("arm_L", "Z", -34),
                  ("arm_R", "Z", 34), ("arm_L", "X", 20), ("arm_R", "X", 20), ("hood_tip", "X", 18))),
            (14, K(("root", "LOCY", -0.16), ("spine", "X", 20), ("hips", "X", 6), ("head", "X", 18), ("arm_L", "Z", -12),
                   ("arm_R", "Z", 12), ("arm_L", "X", 40), ("arm_R", "X", 40), ("hood_tip", "X", 10))),
            (22, K(("root", "LOCY", -0.30), ("spine", "X", 30), ("hips", "X", 8), ("head", "X", 20), ("arm_L", "Z", -8),
                   ("arm_R", "Z", 8), ("arm_L", "X", 70), ("arm_R", "X", 70), ("hood_tip", "X", 10))),
            (30, K(("root", "LOCY", -0.32), ("spine", "X", 31), ("hips", "X", 8), ("head", "X", 22), ("arm_L", "Z", -8),
                   ("arm_R", "Z", 8), ("arm_L", "X", 74), ("arm_R", "X", 74), ("hood_tip", "X", 12))),
        ], False),
    }


def check_deform(arm, objs):
    """
    Plays every clip at every 3rd frame and reports the largest edge stretch (deformed
    length / rest length) per part: tearing or a part pulled apart shows up as a large
    ratio. Rigid parts must stay at 1.0.
    """
    import bmesh as _bm
    worst = {}
    rest = {}
    deps = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        rest[o.name] = [(e.vertices[0], e.vertices[1], (o.data.vertices[e.vertices[0]].co - o.data.vertices[e.vertices[1]].co).length)
                        for e in o.data.edges]
    for name, spec in clips().items():
        arm.animation_data.action = bpy.data.actions[name]
        for f in range(0, spec[0] + 1, 3):
            bpy.context.scene.frame_set(f)
            deps = bpy.context.evaluated_depsgraph_get()
            for o in objs:
                ev = o.evaluated_get(deps)
                me = ev.to_mesh()
                ratios = []
                where = 0.0
                mx = 0.0
                for a, b, l in rest[o.name]:
                    if l > 1e-4:
                        r = (me.vertices[a].co - me.vertices[b].co).length / l
                        ratios.append(r)
                        if r > mx:
                            mx, where = r, o.data.vertices[a].co.z
                ev.to_mesh_clear()
                ratios.sort()
                p99 = ratios[int(len(ratios) * 0.99)] if ratios else 1.0
                key = o.name
                if mx > worst.get(key, (0, ""))[0]:
                    worst[key] = (mx, f"{name}@{f} (99th pct x{p99:.2f}, worst edge at z {where:.2f})")
    arm.animation_data.action = None
    bpy.context.scene.frame_set(0)
    # Back to rest: an action unassigned leaves its last evaluated pose on the bones, and the
    # export would carry it as the default pose.
    for b in arm.pose.bones:
        b.rotation_mode = "XYZ"
        b.rotation_euler = (0.0, 0.0, 0.0)
        b.location = (0.0, 0.0, 0.0)
        b.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()
    print("\n=== CULTIST RIG — DEFORMATION (max edge stretch per part over all clips) ===")
    for k, (v, where) in sorted(worst.items(), key=lambda kv: -kv[1][0]):
        print(f"  {k:<28} x{v:.3f}  at {where}")
    print("==========================================================================\n")
    return worst


def merge_by_material(objs, keep):
    """
    One object per material (one draw, and one per shadow pass, instead of one per part).
    Parts in `keep` stay separate: the scarf's tail and its band sway on their own pivot.
    """
    groups = {}
    out = []
    for o in objs:
        if o.name in keep:
            out.append(o)
            continue
        groups.setdefault(o.data.materials[0].name, []).append(o)
    for name, parts in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        if len(parts) > 1:
            bpy.ops.object.join()
        merged = bpy.context.view_layer.objects.active
        merged.name = name
        merged.data.name = name
        out.append(merged)
    return out


def main():
    coll = mk.scene_setup(COLLECTION)
    for m in list(bpy.data.materials):
        if m.name.startswith(PREFIX) and m.users == 0:
            bpy.data.materials.remove(m)
    mats = materials()
    objs = []
    objs += build_boots(coll, mats)
    objs += build_robe(coll, mats)
    objs += build_belt(coll, mats)
    objs += build_sleeves(coll, mats)
    objs += (build_split_yoke(coll,mats) if RIG else build_capelet(coll, mats))
    objs += build_amulet(coll, mats)
    objs += build_lantern(coll, mats)
    objs += build_scarf(coll, mats)
    objs += build_hood(coll, mats)
    objs += build_back_sigil(coll, mats)
    if RIG:
        objs += build_dagger(coll, mats)
        objs += build_gaiters(coll, mats)
        production_tailoring(objs)
        objs += build_shoulder_mantles(coll,mats,objs)
        hood = next(o for o in objs if o.name == PREFIX + "_Hood")
        objs += build_hood_welts(coll, mats, hood)
    for o in objs:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
    for o in objs:
        for p in o.data.polygons:
            p.use_smooth = True
    # Cloth variation on every fabric part (robe, sleeves, capelet, hood, scarf).
    for o in objs:
        if o.data.materials and o.data.materials[0].name in (f"{PREFIX}_Robe", f"{PREFIX}_Hood", f"{PREFIX}_Scarf"):
            o.data.update()
            # The hood and capelet catch the most light from above: the silhouette the
            # gameplay camera sees parts from the ground by value, not by glow.
            mat = o.data.materials[0].name
            above = 0.55 if mat.endswith("_Hood") else (0.16 if "Scarf" in o.name else 0.32)
            paint_cloth(o, light_from_above=above)
    tris = mk.validate_mesh(objs, "CULTIST PROTOTYPE")
    per = []
    for o in objs:
        o.data.calc_loop_triangles()
        per.append((len(o.data.loop_triangles), o.name))
    for t, n in sorted(per, reverse=True):
        print(f"  {n:<28} {t:>6} tris")
    if RIG:
        arm = build_rig(coll)
        bind_by_rules(objs, arm)
        mk.author_clips(arm, clips(), FPS, "CULTIST")
        # A planted boot moves backwards in actor space at a CONSTANT speed.
        # Easing the first & last part of the authored contact recreates
        # foot skate, especially at sub-frame animation times.
        run = bpy.data.actions["run"]
        for curve in mk.action_fcurves(run):
            left = curve.data_path == 'pose.bones["foot_L"].location'
            right = curve.data_path == 'pose.bones["foot_R"].location'
            if not (left or right):
                continue
            for point in curve.keyframe_points:
                phase = (round(point.co.x)+(0 if left else RUN_FRAMES//2)) % RUN_FRAMES
                if phase < RUN_STANCE:
                    point.interpolation = "LINEAR"
        objs = merge_by_material(objs, keep=set())
        for o in objs:
            # A join keeps one Armature modifier per source; one is enough.
            mods = [m for m in o.modifiers if m.type == "ARMATURE"]
            for m in mods[1:]:
                o.modifiers.remove(m)
        print(f"  merged into {len(objs)} skinned objects: " + ", ".join(o.name for o in objs))
        check_deform(arm, objs)
        os.makedirs(os.path.dirname(ANIM_EXPORT_PATH), exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=ANIM_SOURCE_PATH, compress=True)
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        arm.select_set(True)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.export_scene.gltf(
            filepath=ANIM_EXPORT_PATH, export_format="GLB", use_selection=True, export_apply=False,
            export_yup=True, export_animations=True, export_animation_mode="ACTIONS",
            export_frame_range=False, export_force_sampling=False, export_anim_single_armature=True,
            export_skins=True, export_morph=False, export_vertex_color="ACTIVE",
            export_cameras=False, export_lights=False)
        print(f"CULTIST_ANIM_OK tris={tris} objects={len(objs)} bones={len(arm.data.bones)} -> {ANIM_EXPORT_PATH}")
        return
    objs = merge_by_material(objs, keep={f"{PREFIX}_ScarfTail", f"{PREFIX}_ScarfBand"})
    print(f"  merged into {len(objs)} draw objects: " + ", ".join(o.name for o in objs))
    os.makedirs(os.path.dirname(SOURCE_PATH), exist_ok=True)
    os.makedirs(os.path.dirname(EXPORT_PATH), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=SOURCE_PATH)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=EXPORT_PATH, export_format="GLB", use_selection=True, export_apply=True,
        export_yup=True, export_animations=False, export_skins=False, export_morph=False,
        export_vertex_color="ACTIVE",
        export_cameras=False, export_lights=False)
    print(f"CULTIST_PROTO_OK tris={tris} objects={len(objs)} -> {EXPORT_PATH}")


if __name__ == "__main__":
    main()
