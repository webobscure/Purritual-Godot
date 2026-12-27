# 054 — living carry (presentation only)

The original cultist carry animation remains the authored torso/head/leg and
throw animation. The two original shoulder-to-mitten bones are adjusted by a
scene-local `SkeletonModifier3D`, after the animation and secondary motion. No
new visible or collision objects, player movement/attack/cast timing, catch
rules, carried-cat body position, CarryAnchor, throw start or ballistic
velocity are introduced or changed. The 044 staff, blade and all auxiliary
mounts remain hidden while the actual cat occupies the hands.

## Contact geometry

- On the approved C2 mesh, select actual lower chest and rear flank skin
  vertices nearest two reviewed rest anatomy regions. The alternate Common
  Cat model has its own metre-space anatomical regions. Cache only the two
  vertex positions/weights/bind indices/morphs per mesh, not a full body skin
  copy. Use the actual skin matrix for each influence and both normalized or
  relative blend shape data; the fat coat/body morph and species scale are
  accounted for. The F9 procedural picture uses its actual two torso/haunch
  sphere surfaces. A new unsupported rig/invalid solve falls back to the
  original authored cradle, rather than stretching arms or guessing a new
  anchor.
- The original leather mitten's centre is 0.002/0.012/0.010 m off its arm tip
  in the rig's native rest axes (original `build_cultist_proto.py`). Keep
  both physical arm bone lengths; position the visual cat at the intersection
  of their two reach spheres after subtracting the two body support offsets.
  The palm centres sit 27 mm below and 22 mm outward along the support line
  (about 35 mm from skin; the original mitten radius is about 40 mm). Choose
  the valid solution nearest the existing authored cradle with a small 8°
  head-up presentation tilt and an initial -63° across the arms. Wider cats
  prefer a slightly more transverse yaw; retain a clear fit and consider
  nearby orientations using the actual head/paw landmarks and any 052 dorsal
  mantle bounds. Rotate the arm bones
  to match both targets. No synthetic hands or invisible larger contact pad.
- The cat's own nonuniform scale is retained in its LOCAL axes instead of
  scaling the rotated world basis. The fitted cradle is held in cultist-local
  space so it stays on the rendered hands between animation samples during
  movement/turns. Ghost hover and the actual carried cat animation are sampled
  through their live skin transforms; no suppressing the cat's natural pose,
  morph, eyes, paws or new dorsal adornments. Only the appearance is moved.
- When the real cat leaves the player, clear the fitted solver and ease the
  same visual back into its original local pose, as before. No physical point
  is derived from the visual transform. Death and restart retire the fit.

`living_cradle_journey` is an isolated true F5 test: actual E capture/walk/cast/E
throw and replay, real final mitten positions from `skeleton_updated`, actual
skin surface and head/paw landmarks projected by the stock camera. It exercises
multiple cat sizes and both F9 views, with intentionally quiet fixture actors.
The old player view regression uses final rendered mittens (regular pose getters
outside a SkeletonModifier callback report the pre-modifier animation) while
retaining its original drift, movement, hit, throw and death requirements.
These are headless geometric checks, not a native GPU/subjective art test.
