# The unbinding

Each of the five encounters has a bipedal monster shell and a living cat inside. On a normal victory the monster drops to its knees. The plates split apart, the cat hops out and looks up, and the player regains control in the same clearing. The victory, history and bestiary updates are committed before the epilogue opens.

| Encounter | Monster silhouette | Released cat |
|---|---|---|
| The Great One | Heavy shoulders and coiled horns | Scottish Fold |
| The Veiled Oracle | Third eye and pointed crown | Sphynx |
| The Briar Regent | Forked antlers and thorns | Maine Coon |
| The Bengal Huntress | Swept blades and saber teeth | Bengal |
| The Lunar Guardian | Crescent horns | Russian Blue |

## Presentation

Each encounter scene places `MonsterShell` beside the original `BossModel` under `ModelRoot`. The carvings, material and biped pose live in `scripts/presentation/monsters/`. The shell reads movement, facing, accepted hits and the model state. Foot contacts follow measured travel. Damped springs move the horns and shoulders. None of these parts has a collider or determines an attack.

The shell stores the original cat meshes’ render layers and clears them during combat. The native skeleton, contact samples, shadow and lights remain available. At 2.05 seconds the epilogue freezes the kneeling pose and positions the concealed cat. The render layers return at cat size. The same native meshes and skeleton transfer to the live cat when the shot ends or is skipped. The ordinary C2 presentation stays hidden. Trial and development victories keep their separate reward path.

The interactive cat released back into the clearing keeps that appearance but has the former reward kitten's ordinary behavior and rules. No inventory or progress is granted by the film. Escape, Enter, the button or controller A/B/Start skip it. The scene also ends automatically. Reduced motion uses two fixed framings instead of the tracking shot. R retains its existing restart behavior. Normal and reduced timings are 7.15 and 4.35 seconds.

## Breaking the armour

The last grip eases out over 0.44 seconds. At the kneel, `armor_break.gd` detaches the weapon and splits the original mask, jaw and breastplate along matching seams in `obsidian.gdshader`. Each plate moves relative to its frozen transform and its rune fades independently. A single temporary mesh draws the remaining sparks. The first glimpse of the small cat comes at about 2.68 seconds, followed by a short hold and a hop. The camera follows the same arc as the cat. The reduced sequence bypasses the moving armour and sparks.

| Guardian | Armour motion | Cat reaction |
|---|---|---|
| Great One | Heavy plates hit the stones in sequence and rebound | Dips its head, then looks up |
| Oracle | Crown and plates spiral upward | Turns to listen |
| Regent | Thorn rows fan out at the shoulders | Shakes its head |
| Huntress | Two staggered diagonal cuts split the shell | Tracks the falling sparks |
| Guardian | Bow and armour rise along a crescent | Raises its gaze |

## Weapons and markings

The held meshes in `scripts/presentation/monsters/relic.gd` share the shell material. Runes brighten during windup. Defeat removes the equipment with the outer shell. Rebuild the packed relief, metal and emissive masks plus the common wear map with `python3 tools/make_monster_inlays.py` (Pillow 9.1 or later). Import them as linear data with mipmaps.

| Weapon | Accepted impact |
|---|---|
| Great One's hammer | Drives the player along the locked strike direction |
| Oracle's staff | Repels from the disc and pulls inward from the ring |
| Regent's spear | Carries the player along the charge lane |
| Huntress's twin katanas | First and second landings cut in opposite directions |
| Guardian's bow | A moving crescent volley, with stronger knockback on the narrow volley |

Player movement takes the impulse from the attacking controller only on accepted damage. Existing attack windows, wound IDs and health gates still apply. The arrows share one swept crescent with a safe gap.

Both settings menus offer **Boss attack markers**. For a new profile or one without the marker preference, the default is on. A stored explicit on/off choice is preserved. The switch masks the floor preview via rendering layers so changing it cannot invalidate a committed landing or a wave. Released spells and arrows remain visible.

On release, `relic_effects.gd` draws a single mesh in world space with the weapon's rune colour. The hammer splits the ground at the locked strike point. The staff sends crystals outward across the disc or inward through the annulus. Thorns follow the Regent's travelled path. Each katana leaves a ribbon sampled from its blade. The bow volley follows the current band and leaves the safe gap open. Reduced motion dims the effects, shortens ribbons and omits debris and thorns. Interrupting the attack clears the mesh.

## Reading the windup

Each controller exposes a read-only `attack_progress()` clock. Values 0, 1, 2 and 3 correspond to commitment, release, recovery and rest. A value of −1 means there is no active attack. The shell can preview clips on its own when the controller is idle. During combat, `attack_motion.gd` samples the live clock, including the original windup duration when health crosses a phase threshold. Damage never waits for a rendered frame.

The hammer settles at the centre of its lane and the staff strikes the floor on release. The other staff pose gathers both arms for an inward pull. The lance stays aligned with the charge. The Huntress takes off at 1 and cuts on landing at 2, reversing the leading hand for her counter. The archer aims outside the safe gap. The iris contracts with the runes, then dims during defeat. Reduced motion suppresses the extra rebound and string vibration.

## Verification

Run `./run_tests.sh res://tests/monster_shell_test.tscn` to check the five bipeds, their stride, hit reactions, attacks and release.

Run `./run_tests.sh res://tests/relic_effects_test.tscn` to verify the visual effects against the controllers with attack markers off.

Run `./run_tests.sh res://tests/armor_break_test.tscn` to check the interrupted swing, matching seams, separate trajectories, fading runes, cat visibility and reduced sequence.

On a disposable Linux setup, import the project with Godot 4.7.2, then run `GODOT=/path/to/godot bash tools/ci/test-unbinding.sh`. Alternatively select `ONLY=unbinding_journey` in the project regression runner. The driver boots the configured main scene, uses the ordinary seeded roster (2, 17, 4, 1, 0), supplies ritual energy to shorten the hunt, and applies one lethal accepted hit to the real boss. These are fixtures for the result/visual pipeline, not evidence that a human completed five fights or that balance changed. Also checks skip, reduced motion, controller, completion, recap, mid-film restart, pause, duplicate notifications, abandonment, defeat, developer and trial exclusion. The fixture also clicks Pause → Practice Clearing → Start and verifies that a late boss notification in the actual separate practice yard cannot open or record an ending.

To render all five victories on an active Linux display, run `GODOT=/path/to/godot bash tools/ci/capture-unbinding.sh /path/to/empty/output`. Set `UNBINDING_BATTLE_STILL=1` for a live preview after 70 combat ticks and 24 fps epilogues. The standard capture samples at 8 fps. Set `UNBINDING_STILLS_ONLY=1` for individual frames.
