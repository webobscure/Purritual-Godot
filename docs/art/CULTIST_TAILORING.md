# Lantern acolyte: tailoring and planted stride

The playable cultist remains the project's own Lantern Acolyte, not an externally sourced character. Preserve the amber face, scarf and sigil. This revision is a presentation pass on the existing build/rig, not ragdoll simulation, new collisions, or a full humanoid IK rig.

- A narrower, asymmetrically draped hood exposes the shoulders. Two low panel welts follow the actual modeled cloth and its existing bone weights; oblique folds and smaller almond eyes replace a round helmet/face read. A neutral violet wool and duller brass retain the night palette.
- Tapered sleeves shape the elbow; both original mitten/sockets stay put. Four staggered fingers and an opposing thumb follow each existing handle. A shorter cut and a small weighted hem expose ankle/calf motion. The calves blend back to the pelvis; they are not independent IK knees.
- The eight-frame run now has a longer sweep and shorter stance. At ordinary 6 m/s the clip cycles about 3.52 times/s, versus 6.90 in build 84. Author contact keys linearly and import the 24 fps animation at an exact multiple (48) so the contact-to-swing corner is not softened by a 30 fps resample. Sustained carrying movement selects and slows the same stride by actual planar speed; idle/walk/run layering and all gameplay timing stay separate.
- The slash uses less shoulder wind-up, more torso contribution and a lighter recovery, with the original clip duration and gameplay hit frame. The cradle still uses two original arms and the real supported cat surface.
- One hero: **14,740** triangles instead of 13,880 (+860), the same eight skinned surfaces, thirteen bones and nine source clips. This exceeds the historical 3–7k concept target; no measured GPU/frame-time or crowd-budget claim. No new per-enemy work, per-frame raycasts or gameplay physics. Projection of the seams is an *offline* Blender authoring operation.

## Authoring and checking

The existing procedural authoring script and native Blender source ship with the game repository. No new downloaded art, textures, fonts or music. Rebuild with Blender 4.3.2 and the existing meshkit:

```sh
blender -t 2 -b --factory-startup --python-exit-code 1 \
  --python tools/build_cultist_proto.py -- --rig
godot --headless --path . --import
GODOT=/path/to/godot ./run_tests.sh res://tests/player_view_test.tscn
GODOT=/path/to/godot ./tools/ci/test-cultist-stance.sh
```

Godot 4.7.2 comparison against build 84, seed 42, straight full-speed input on the original clearing. An isolated fixture places the player on clear floor and a normal cat within reach; input/animation/weapon and catch/carry still use the real game. Measure displacement of each foot **in world space** over consecutive samples within 16 mm of its low pose, not theoretical raycast/force contact. This is a straight constant-speed sample, not proof of zero sliding during turns, dashes, stairs, all speed builds, or every frame. F5 game-camera crops and a separately labeled close-up accompany the test; rendering evidence is native Linux Compatibility/Mesa software, not native Mac/Windows hardware.

## Revision 2: the split mantle (28 December)

The closed, mostly spine-weighted capelet was visible through the swinging sleeves,
particularly the real carry rig's forward arm pose. Replaced its sides with two
thick, curved panels constructed outside the actual tailored sleeve's radius.
Each panel's upper edge is **sewn into the shoulder socket**; authored per-vertex
weights relax from spine to arm through the seam. The hanging portion and its
bound edge follow the exact arm transformation (including the cradle modifier).
The central back cloth and its sigil stay attached to the spine; the scarf is the
front collar. The fitted upper robe reduces additional underarm overlap, and
its amulet and cord follow the same tailoring. The sleeve, wrists, bone lengths,
attack clips/timing, hold position and game control logic are unchanged.

The revised baked GLB uses **14,516 triangles, eight material meshes, thirteen
bones, nine clips** and the same 48 fps import. It is smaller than the first
tailoring revision and satisfies the existing <15k production test. No new
render-time cloth simulation, traces, shader or bones. No frame-rate claim.

`GODOT=/path/to/godot BLENDER=/path/to/blender ./tools/ci/test-cultist-cloth.sh`
starts the actual clearing in an isolated marked profile after import. It records
the final skeleton transforms in the `skeleton_updated` signal after the active
modifiers. A seeded lane and nearby ordinary cat are test fixtures; movement,
90-degree change of direction, click attacks, E catch and throw, and Shift
dash are real inputs. An offline Blender diagnostic rebuilds the exact
unmerged production pieces and applies those final sampled bone matrices with
the same skin weights. It checks BVH triangle overlap beyond the first 45 mm
of the arm (the deliberately joined shoulder sewing line).

Compared to the initial tailoring, **zero outer mantle/sleeve triangle overlaps
across the 239 sampled poses**. This measures the separate exterior fabric,
not every material, every possible blend or cloth-collision physics. The
underlying same-material torso/sleeve layers still overlap internally at
some positions (reported separately, including cuff/mitten contacts), so this
is not a universal self-collision guarantee. Matched native close and original
game camera captures are evidence of the improvement, not a replacement for
playtesting on target hardware.
