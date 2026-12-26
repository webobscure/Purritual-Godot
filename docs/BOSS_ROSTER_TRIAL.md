# Boss roster — three gods of the clearing

Ordinary F5/desktop RUN chooses among three released bosses. No flag is needed.
SLICE keeps the original Great One. The explicit route trial still uses its comparison
map and permits a test-only override:

```sh
godot --path . -- --route-trial --run-seed=642
godot --path . -- --route-trial --run-seed=642 --boss=veiled_oracle
```

The optional editor scene `res://scenes/dev/boss_roster_trial.tscn` enables the
same roster for development. Desktop exports omit dev scenes but include the
runtime boss scenes/scripts, so the route flag does not depend on a dev scene.
Only a trial can force `--boss=great_one`, `--boss=veiled_oracle` or `--boss=briar_regent`; an unknown
override warns and safely uses Great One. SLICE ignores the roster.

## Selection

One fresh dedicated `RunState.make_rng(&"boss_roster")` stream, at the single
boss summon commit, stable sorted implemented IDs. Same run seed and route context
replay the same boss. All eligible bosses remain possible; a chosen matching route
or zone doubles that definition's weight, only once even if both match. The latest actually chosen Forked Omen
supplies its retained route/zone; merely seeing a new choice never changes the affinity. Alternatively,
LevelFlow may be explicitly given context before summon. No chosen omen leaves
equal weights. Fresh seeds may legitimately repeat a boss. No other world, cat,
wave, blessing or upgrade RNG stream is consumed.

| Ordinary encounter | Affinity (double weight, not a guarantee) |
| --- | --- |
| The Great One · Scottish Fold | Hearth route, forest or swamp |
| The Veiled Oracle · Sphynx | Whisper route, graveyard or ruins |
| The Briar Regent · Maine Coon | Forest only |

For a reproducible ordinary Regent, launch `godot --path . -- --run-seed=2`, **skip
both route seals** and fill the altar normally. With no gate selected, seed 0 gives
the Great One and seed 1 the Oracle. To compare a forced Regent on the trial map,
use `godot --path . -- --route-trial --run-seed=42 --boss=briar_regent`.
Instead of leaving a circular blast area, move **sideways** out of the lit strip;
the Regent commits to that lane. Close in after it stops.

A future breed should enter the normal roster only after it has a real scene,
a fair counter, QA and measured balance.
No additional XP, loot or achievement economy is introduced by the roster.

## Oracle encounter

An original procedural angular Sphynx model: upright tall ears, lean long torso,
bare neck folds, four articulated limbs, whip tail, a copper seal and glowing
slit eyes. It supports the existing BossModel presentation seam and terminal
body sphere/camera pose, rather than reusing the Great One's GLB.

The Oracle alternates the inner disc (radius 4.1 m) and the outer annulus
(4.1–6.6 m), locks its ground center and shows the exact marked footprint during
the committed windup and 0.16 s live interval. Leave the marked ground; move
inward for the outer ring. A player capsule touching a marked footprint counts
as overlapping; each window attempts Health damage at most once. Player
i-frames, pause, defeat, run reset and fight lock work as before. The three
phases use longer disc warnings so base movement from the center can reach safe
ground; no dash is required in that idealized calculation. Actual reaction
time and carried-cat slowdown still matter. Initial HP is 3600, the tested starting value; no human difficulty claim. Original Great One health and timing remain
unchanged.

## Validation

```sh
./run_tests.sh res://tests/boss_roster_test.tscn
godot --headless --fixed-fps 60 --path . --scene res://tests/oracle_balance_probe.tscn --quit-after 200000 -- --bench-seeds=642 --bench-seconds=180 --bench-policy=reactive --bench-build=utility --bench-magic=on
godot --headless --fixed-fps 60 --path . --scene res://tests/oracle_balance_probe.tscn --quit-after 200000 -- --bench-seeds=642 --bench-seconds=180 --bench-policy=reactive --bench-build=damage --bench-magic=on
```

The optional diagnostic uses D15F's actual six-pick utility/damage fixtures, real
auto dagger/cast/Health, actual directional movement requests, game-time vs
unscaled simulation vs host wall time, and reports kill/death/censored. Its
reactive policy follows the real marked seal; historic `paw_*` output fields mean
pulse starts/releases in the Oracle row. It deliberately does not measure human
reaction time, real random upgrade luck, or a full-run economy. Use actual trial
results to decide whether HP, pressure or tell art needs tuning; do not infer a
time-to-kill from a censored short sample.

### Measured seed-642 diagnostic (Godot 4.7.2)

| Fixture, reactive policy + ritual cast | Outcome | Game sec | Unscaled sim sec | Player HP end | Accepted dagger / starts | Accepted magic / starts |
|---|---|---:|---:|---:|---:|---:|
| Veiled Oracle, utility | Victory | 124.608 | 133.900 | 12 / 12 | 231 / 238 | 52 / 52 |
| Veiled Oracle, damage | Victory | 72.253 | 79.183 | 10 / 10 | 184 / 187 | 30 / 31 |
| Original Great One, utility (baseline) | Victory | 122.974 | 133.217 | 12 / 12 | — | — |
| Original Great One, damage (baseline) | Victory | 69.773 | 77.517 | 5 / 10 | — | — |

Each Oracle fight credited exactly 3600 damage; no incoming damage under this
ideal reactive policy, with 34 and 20 committed pulse releases respectively.
No claim of human reaction difficulty is made: the controller sees the real
hazard state and begins moving immediately. The comparable synthetic duration
supported retaining 3600 HP in the original trial and subsequent RUN promotion. Damage/utility fixtures use the original six fixed choices, not
the two new armaments. Separate focused integration covers their actual damage,
Oracle's real body radius and Oathfang's marker height.

The runtime-route smoke exercises the ordinary packed main scene, not a dev
inherited scene. It covers actual standing gate selection, context retention at
summon, a forced boss and the experimental bestiary persistence guard:

```sh
godot --headless --fixed-fps 60 --path . --scene res://tests/boss_roster_test.tscn -- --route-trial --run-seed=642 --boss=veiled_oracle
```

The explicit trial is excluded from Field Bestiary recording. Ordinary RUN records
each real encounter and defeat under its own stable ID. The original ten-entry v1
achievement cohort is unchanged; neither the Regent nor the Oracle can grant Great One Godfall.
