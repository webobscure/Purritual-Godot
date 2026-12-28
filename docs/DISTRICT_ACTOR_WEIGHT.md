# District actor weight and support

These are presentation-only changes to the four native district specialist actors. They do
not replace their silhouettes, logic, attack windups, hitboxes, or navigation. No new
art imports, strings, sounds, movement passives, or animation-time dependencies.

- **Forest Rootsnarer:** four individual roots step diagonally; each stem stays attached
  to its origin on the wooden torso while its planted tip countertranslates the actor.
- **Ruins Sentinel:** two alternating ground-level boots, with shins fitted from the
  moving body to the planted ankle. Unlike a swinging cuboid, the sole stays level
  during stance and the return foot visibly lifts.
- **Graveyard Bellringer:** the bronze bell compensates for its moving hand and its
  clapper carries a separate small deflection, including during invocation.
- **Marsh Lantern:** the cage and all three links follow a single suspension line;
  direction/speed changes trail the raised hand and the lantern settles at rest.

Walk distance drives the gait. An observer-only damped spring reacts to lateral load;
reduced-motion disables secondary swing and hard simulation hitches reset rather
than amplify it. No rigid bodies, gameplay impulses, queries per foot, random combat
draws, or per-frame node allocation. Contact is defined on the character's local
ground plane; this is not per-foot terrain IK.

## Verification

Run the dedicated source scene with Godot 4.7.2:

    godot --headless --path . res://tests/district_actor_motion_test.tscn

It measures the actual transformed boot sole/root tip in forward, strafe and reverse
travel, floor clearance, settling, collision/HP invariance, the clapper's range,
three collinear lamp links, and reduced-motion/hitch bounds.

Source F5 journeys, using disposable user profiles, cover normal AI, routing, pursuit,
warnings, hit/miss/interruption or hazards, pause/retry and local-language integration:

    tools/ci/test-forest-rootsnarer.sh
    tools/ci/test-newcomer.sh --ruins-sentinel
    tools/ci/test-windfall.sh BellringerJourneyTree
    tools/ci/test-windfall.sh MarshLanternJourneyTree

The external `tools/ci/probe-district-actor-motion.gd` runs in a clean empty working
directory against a mounted shipping PCK, with no editor or test scenes. Use an isolated
XDG profile with the first-run guide marked seen; launch with `--main-pack GAME.pck
--script /absolute/probe-district-actor-motion.gd -- --run-seed=42`. It enters the normal
seeded title handoff, checks four real spawned rigs and all four natural warnings/releases.
In an X11/native graphical run, set `DISTRICT_FRAME` to an absolute PNG path to save the
ordinary gameplay camera during a Bellringer invocation. The controlled source A/B
showcase (diagnostic outside the release PCK) uses the same camera, layout, pose steps,
lighting and actor placement in both revisions.
