# PURRITUAL — stylized realism and cinema follow-up

**Status: in development; owner request 2026-12-28.** The functional 100-step
roadmap and build #84 remain accepted as functional evidence, not visual approval.
This follow-up supersedes the older D12 art bible's deliberate oversized heads,
chunky bodies and squash/stretch *where they make a character appear toy-like*.
We keep the ritual palette, silhouette hierarchy, game-camera readability and
independence of gameplay timing from presentation.

## Target

A night ritual with anatomically plausible figures, deliberate physical weight and
painterly, dark occult material treatment: **stylized realism, not photorealism**.
The cultist remains identifiable by hood, amber eyes, robes and weapon silhouettes;
ordinary felines retain recognizable breed anatomy, and cursed bosses retain their
readable warning silhouettes. Threat-orange remains reserved for real warnings.
Geometry should imply joints and bodies beneath cloth/fur rather than disconnected
spheres and capsules. Animation should show planted feet and weight transfer;
attack timing, navigation and collision remain authoritative and unchanged.

## Deliverables and gates (historical initial brief)

| Independent track | Desired outcome | Acceptance evidence |
| --- | --- | --- |
| Prerendered prologue | Cultist runs, fights with katana and staff, carries/offers cats, confronts the Great One | Actual decoded silent film, opening/turning/closing frames, independent of live game models |
| Five prerendered epilogues | Cursed boss transforms to ordinary cat of the corresponding breed | Five recognizably different endings, independently decoded, no baked localized text |
| Film playback | First-run, replay, skip, reduced motion, fallback and victory recap remain reliable | Godot 4.7.2 source and actual PCK media decode, old/future profiles, EN/RU, none of the durable facts duplicated |
| Cultist | Physical stance / locomotion, anatomy, cloth and grips | Matched live game-camera frames/motion; original damage timing and carry/weapon transforms |
| Cats and bosses | More convincing gait, contacts, transitions, breed presentation | Matched live frames, movement/animation checks; no changes to attack warnings, cat carry/offer or collisions |
| Ordinary enemies | Cohesive organic silhouettes, weight, contacts and attack readability | Matched live frames and unchanged warning/timing, Feral baseline preserved |

## Review

Compare at 800×600 and 1280×720 from the same real gameplay camera, not only
asset turntables. Include moving footage where it exposes foot slip and stiffness;
use fixed fixtures/seeds and distinguish staged captures from a human playthrough.
Check warning geometry, character-background contrast, profile semantics and
performance. For the movies, inspect decoded frames and full duration, ensure
assets and licenses/source are tracked, use 16:9 silent Ogg Theora and a bounded
combined file size (target ≤32 MiB). Stage candidate previews for owner taste;
independent review is required before direct publication on main and normal
three-platform export gates. Report real Linux software-renderer results honestly;
native macOS/Windows GPU and final human approval are separate.

## Environment readability corrective candidate

The old world decoration shader unconditionally transformed authored sRGB
colours to linear. Compatibility works in sRGB (`OUTPUT_IS_SRGB` is true), so
this unnecessarily darkened the forest and erased sculpted surfaces in the
software renderer. Preserve the previous linear branch for Forward+/Mobile,
use authored display colour in Compatibility, and make the innermost dithering
actually transparent (old Bayer zero retained one opaque sample per tile).
Radius 1.5 → 2.0 m widens the player visibility corridor, without changing
geometry, render layers, collision, threat data, or camera. See
[Godot spatial shader built-ins](https://docs.godotengine.org/en/latest/tutorials/shaders/shader_reference/spatial_shader.html).

Native X11/Mesa Compatibility, same seed 42, original gameplay camera and
staged real spawns: idle near-black display-luma (<0.025) fraction changed
23.61% → 9.13% at 800×600 and 21.85% → 7.89% at 1280×720. The real Fast
Shadow committed warning was unchanged in the 800×600 paired capture, with
less stipple on the hero. Both 800×600 and 1280×720 native probes passed 12/12; existing
static decor and threat-layer F5 journey checks passed 56/56 across RU/EN,
seeds 42/83. This is paired software-rendered evidence, not a native GPU/FPS
or aesthetics guarantee. The authored tree geometry remains the same.

Pre-cloth-feedback merged candidate (cultist, feline, three processional enemies,
visibility shader): clean runtime-only import and mandatory critical gate passed;
root re-ran 245 focused fixed-60 checks (36 feline stride, 64 processional,
71 player view, 17 muzzle, 57 staff). Independent exact package verification
remains separate. Owner later identified robe/arm clipping, so this is not the
final cloth candidate or an approval claim.

## Owner direction update — 2026-12-28

The owner liked the separately illustrated visual style but rejected its
awkward motion, including a revised motion pilot. We did **not** release
those OGV assets or the video-player integration. Direction changed to
native Godot cinematics built on the improved gameplay models, with
actor-specific choreography, planted motion, plausible grips and camera
direction. The music approved by the owner was released separately in #85;
it remains active. Existing native scene lifecycles are the safe baseline
until the next cinematic staging pass is complete.

The final garment feedback pass uses the same original rig and attacks
with a continuous shoulder seam. Tested exterior sleeve/cape contact across
239 actual poses, including LMB/RMB, catch/carry, throw, Shift and measured
90-degree turn: zero sampled exterior intersections. Internal torso/sleeve
seam intersections are not a fully simulated cloth collision guarantee.

### Native cinematic follow-up

Original soundtrack and actual updated project rigs are used live in Godot 4.7.2.
The prologue uses distance-driven step sampling across speed changes, not a
loop restarted on every speed bin. On measured straight approach/carry,
loaded foot planar displacement P95 1.225 mm/frame at 60 Hz (not absolute
foot lock; turning samples have greater displacement). Both hands support
the same cat, the second enemy is in front of the vigil stone at impact,
and the boss reveal is a single camera move. Focused source checks: 35/35.
Victory now stages the actual breed-specific defeat at fixed model scale,
cuts via a broken ritual seal, and reveals the corresponding ordinary cat
after the boss is hidden. Four contact shadows, weight-shift gesture, and
separate cursed/ordinary lighting avoid floating/overexposed subjects. Old
first launch, replay/skip, reduced effects, victory outcome and R semantics
are preserved. No prerecording or third-party visual media is in the game.
