# 061 — Bengal Huntress / Бенгальская охотница

This is the original model seam only, **not an encounter**. Ordinary boss
selection, bestiary, body collision, HP, movement, leap landing and damage
remain unchanged. A later actor can mount
`res://scripts/bosses/bengal_huntress_model.gd` beneath its ModelRoot, facing
**-Z**, at ground level. Do not derive a gameplay collision radius or a landing
footprint from the tail, a sphere used by victory clearance, or an animation.

## A distinct short-haired predator

24 authored closed joint meshes, 4,332 triangles: narrow tapered golden torso,
broad shoulder and swept haunch, low short face, cupped rounded ears, small
green-yellow hunter eyes, dark tabby mask, four genuinely jointed long legs
and a six-part ringed tail. Blackened bronze collar is subtle, not a second
crown. It is intentionally lower and longer than the tall-eared Oracle and
bushy coroneted Regent. The torso itself is 1.58 m wide. Entire neutral visual
mesh is about **2.05 × 2.73 × 6.85 m**, including slender whiskers/tail; all four
individual paw surfaces contact the floor within 7 mm. No collision object
exists inside the model. The two local neutral lights affect the boss-only
render layer, not a future attack tell on the ground.

Rosettes are real pigment in the trunk's periodic longitudinal/circumferential
UVs. The original, lossless 768×512 `bengal_coat.png` was made without reference
images by `tools/make_bengal_coat.py` (numpy/Pillow, development-only). Its
asymmetric broken sable outlines and warm centers deliberately survive the
fully pulled-back action camera. The gameplay material uses this authentic
UV texture with mipmaps, not floating patches or a post-process overlay.

## Animation seam for 062/063

- `play_state(STATE_WINDUP, duration_ms)`: deliberate 0.37 m low, planted brace.
- `play_state(STATE_RELEASE, duration_ms)`: stretched visual flight pose;
  the real forepaw reaches forward, rear legs extend, but the actor/model
  root never translates or jumps. Actual travel/landing authority is later
  combat logic, not the pose.
- `play_state(STATE_RECOVERY, duration_ms)`: asymmetric low landing onto the
  leading right paw, then opens back into neutral stance. The actual actor
  may independently block or accept hits.
- Idle and diagonal stalking gait, independent hit flash without restarting a
  committed pose, phase tint on the eyes without changing coat, yaw blended
  visually, terminal grounded defeat. Repeated state notifications do not
  reset the current pose. `body_points()` derives conservative segmented
  spheres from actual transformed triangles for victory placement only.

Headless gate `bengal_huntress_model_test`: compares the actual triangles,
UV texture and z-buffered silhouette against the real Oracle and Regent at
800×600, 850×480 and 1280×720, four viewing angles with unchanged pulled-back
boss camera (46° FOV, 28.918 m boom). Separately measures brace, air, landing,
and fallen silhouettes at all three sizes, actual individual paws and gait,
marker displacement, body clearance and terminal cleanup. No claim is made
about native GPU shading, physical hardware performance or combat balance.
