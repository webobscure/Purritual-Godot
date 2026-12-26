# PURRITUAL — Godot 4 3D vertical slice

An **isolated experiment**, not a migration. It exists to answer one question: would
PURRITUAL be better as a stylized 3D game?

The production TypeScript/Phaser game is untouched. Nothing in this folder imports from
it, and nothing outside this folder was modified.

---

## Continue development

Read [CLAUDE_HANDOFF.md](CLAUDE_HANDOFF.md) for the current accepted code, saved
validation results, and the unfinished D10 boss audit.

## Opening and running

```bash
# Editor
open -a Godot project.godot

# or from the command line
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

Godot version used: **4.7.2.stable**. The project declares `4.7` in its features.
No third-party addons, no C#, no external dependencies.

In the editor, `scenes/world/ritual_clearing.tscn` is already the main scene — press
**F5** or the play button.

## Automated desktop builds

Every push to `main` starts [PURRITUAL desktop builds](https://github.com/webobscure/Purritual-Godot/actions).
Download the macOS universal ZIP, Windows x86_64 ZIP, or Linux x86_64 TAR.GZ
from the completed run's **Artifacts** section. Artifacts expire after three days.
See [docs/BUILD.md](docs/BUILD.md) for export requirements and macOS launch notes.

## Controls

| Key | Action |
|---|---|
| `W A S D` / arrows | move |
| `E` | grab a nearby cat / throw the carried cat |
| left mouse / `Space` | basic attack toward cursor / facing (also automatic in RUN) |
| right mouse / `C` | ritual cast toward cursor / facing (independent cooldown) |
| `Shift` | dash |
| `Esc` | pause; resume, consult the guide or bestiary, change language, start a new run, or replay this clearing |
| `Tab` or the recap button | after defeat or the final victory beat, open/close the completed run’s recap |
| `R` | new run (fresh seed, unless pinned by `--run-seed=N`) |
| **Replay this clearing** / **Повторить поляну** | in pause or the end recap: same paths and seal offers for this version, with fresh HP, equipment and progress. **REPLAY** / **ПОВТОР** on the hunt clock identifies this ordinary run; bestiary records still count. |
| `F10` | switch RUN <-> SLICE and start a fresh run |

**Gamepad (standard layout):** left stick moves; right stick aims independently, including the carried cat’s throw. A / south catches or throws, B / east dashes along your movement, RB / R1 swings the dagger, LB / L1 casts. X / west holds the unlocked leash, Y / north uses the unlocked decoy, and Start / Options pauses. Neutral aim uses your facing. Pause → Settings includes the same reference in English and Russian.

### Developer mode

The debug readout and every shortcut that bends a run are off in normal play — a game
started from Godot, debug build or not, has none of them. Turn them on at launch with
either:

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path . -- --dev
PURRITUAL_DEV=1 /Applications/Godot.app/Contents/MacOS/Godot --path .
```

The gate is `scripts/core/dev_mode.gd` (`DevMode.enabled()`). With it on:

| Key | Action |
|---|---|
| `F1` | toggle the debug overlay |
| `F2` | +10 ritual energy |
| `F3` | force the boss summon |
| `F4` | damage the boss by 800 |
| `N` / `J` / `K` | spawn one enemy / 20 enemies / clear enemies (with the overlay open) |
| `F5`-`F9` | presentation toggles (simplified, lighting, props, particles, cat rig) |

The HUD is on by default: player HP top-left, ritual energy bottom-centre, boss HP
top-centre during the fight, and a `CARRYING CAT` line while holding one. Control hints
fade out after a few seconds. The clock top-right shows hunt time (`HUNT mm:ss`): it
runs only during the hunt, not during the intro, the boss fight or any pause.

## The loop

```
INTRO  -> HUNT -> RITUAL_COMPLETE -> BOSS_SUMMON -> BOSS_FIGHT -> VICTORY
          ^  |
          |  cats spawn, are chased, caught (E), carried, thrown (E)
          |  a cat that lands in the pit is consumed: +10 energy
          +--repeat until 30/30
```

Three cats complete the ritual. The target is deliberately small for testing — the 2D
build uses 155.

---

## Scale contract

One factor converts the 2D game's pixels into metres, defined once in
`scripts/core/scale.gd`:

**50 px = 1 metre**

It was derived from the player, not chosen for roundness — `GameConfig.player.radius` is
20 px and a person is about 0.4 m in radius. Everything else then lands correctly:

| Thing | 2D value | 3D size |
|---|---|---|
| player radius | 20 px | 0.40 m |
| player height | — | 1.70 m |
| player speed | 300 px/s | 6.00 m/s |
| ordinary cat radius | 16 px | 0.32 m |
| THE GREAT ONE body radius | 150 px | 3.00 m |
| THE GREAT ONE height | — | ~4.60 m |
| PawSwipe reach | 360 px | 7.20 m |
| ritual pit radius | 92 px | 1.84 m |
| arena radius | — | 14.0 m |

If the feel is wrong, change `PX_PER_M` in one place — never a call site.

All balance numbers are **copied** from the Phaser build into `scripts/core/balance.gd`,
each with its 2D original in a comment so drift is visible in review. They are copied
rather than imported because the prototype must not couple to the production project.

---

## Scene structure

```
RitualClearing              scripts/world/ritual_clearing.gd
├── WorldEnvironment        fog, glow, SSAO, tonemap
├── Lighting
│   └── Moonlight           cool DirectionalLight3D, shadows on
├── Arena                   scripts/world/arena.gd  (built procedurally)
│   ├── Ground              disc + trodden patches + grass
│   ├── RitualPit           well, rim stones, glowing rings, runes, embers, warm light
│   ├── Props               standing stones, candles, bones
│   └── ArenaBounds         StaticBody3D ring of walls
├── Effects                 scripts/world/effects.gd  (one-shot particle bursts)
├── CameraRig               scripts/camera/camera_rig.gd
│   └── Pivot
│       └── Camera3D
├── DebugOverlay            scripts/ui/debug_overlay.gd
├── Player                  (instanced at runtime)
├── Cat                     (instanced at runtime)
└── GreatOne                (instanced at runtime)
```

### Camera

`CameraRig` → `Pivot` → `Camera3D`. Pitch lives on the pivot, distance on the camera, so
changing the angle never moves the anchor. Exported and tunable:

- `pitch_degrees` — default **48°** (brief asked for 35–55°)
- `distance`, `height`, `follow_smoothing`, `look_ahead`, `look_ahead_smoothing`

The rig follows the player on XZ and leads slightly in the direction of travel. It never
rotates, and the mouse cannot move it — the top-down readability of the 2D game is the
point.

---

## THE GREAT ONE

### Model structure

```
GreatOne (CharacterBody3D)      scripts/great_one/great_one.gd
├── Collision                   CylinderShape3D r=3.0 h=4.6
├── ModelRoot                   <- THE REPLACEABLE PART
│   └── GreatOnePlaceholder     extends BossModel
│       ├── Rig
│       │   └── Body            breath, squash, lean
│       │       ├── Head        cheeks, muzzle, nose, FOLDED ears, brows, amber eyes
│       │       ├── FrontPawPivot   the striking paw + PawTip marker
│       │       ├── TailPivot       plume
│       │       └── (aura OmniLights)
│       └── AnimationPlayer     six clips, built in code
├── Health                      max_hp 4000
├── PawAttackArea               AttackHitbox, closed by default
├── TelegraphDecal              ground marker shown during windup
├── AttackOrigin                Marker3D
└── StateMachine
    ├── Idle / PawSwipe / Hit / Defeat
```

### Replacing the placeholder with a Blender model

This is the hard architectural requirement, and it is enforced by `BossModel`
(`scripts/great_one/boss_model.gd`). Gameplay calls exactly five methods:

```gdscript
play_state(state, duration_ms)   # "idle", "paw_swipe_windup", "paw_swipe_release",
                                 # "paw_swipe_recovery", "hit", "defeat"
paw_tip_position()               # effects only, never damage
set_facing(yaw, delta)
set_phase_aura(colour)
flash_hit()
```

To swap in production art:

1. Put `GreatOne.glb` under `ModelRoot` (delete `GreatOnePlaceholder`).
2. Attach a script `extends BossModel` that forwards `play_state()` to its `AnimationTree`.
3. Change nothing else.

The AI, health, damage, state machine, hitboxes and navigation never look up a mesh, never
read a material and never read an animation's progress — so none of them can break.

### Animations

Six clips, **one rig**. There is no per-state geometry anywhere in the placeholder, which
is precisely the property the 2D sprite pipeline could not hold.

| Clip | Length | Source of the number |
|---|---|---|
| `idle` | 2.856 s, looping | `breathRatePerMs` 0.0022 → one breath = 2π/rate |
| `paw_swipe_windup` | phase telegraph | 950 / 780 / 560 ms |
| `paw_swipe_release` | 500 ms | the 2D contract: 8 frames @ 16 fps |
| `paw_swipe_recovery` | 260 ms | prototype value |
| `hit` | 140 ms | `hitReactionMs` |
| `defeat` | 1800 ms | `defeatCollapseMs` |

Windup is *stretched* to the phase's telegraph via `play_state(state, duration_ms)`, so
phase 3's faster attack is the same animation played faster — not a second asset.

### PawSwipe

```
Idle ──(attack interval elapses)──► PawSwipe
                                      │
        windup   phase telegraph      │  hitbox CLOSED, telegraph decal visible
        release  500 ms               │  hitbox OPEN for the first 160 ms
        recovery 260 ms               │  hitbox CLOSED
                                      ▼
                                    Idle
```

**Damage authority never moved.** The 2D build applies damage the instant `telegraphMs`
reaches zero (`releaseAttack()` → `onPawSwipe(...)`). Here the state machine opens the
hitbox at exactly that moment and the animation illustrates it. No animation callback
triggers damage; no damage code reads an animation.

### Attack hitbox

`PawAttackArea` is an `AttackHitbox` (`scripts/combat/attack_hitbox.gd`), `monitoring =
false` by default. Sized from the 2D wedge — reach `bodyRadius + 210 px` = 7.2 m,
`PAW_SPREAD` 0.62 rad — as a box approximating that wedge (see MIGRATION_NOTES for why).

- opened only during the release window, closed on any exit from the state, including
  interruption by Hit or Defeat
- each target hit **at most once** per open window
- anything already overlapping when the window opens is still hit

### State machine

`scripts/great_one/states/`. The controller owns shared data (health, phase, target,
model, hitbox); states own behaviour. Transitions are explicit — a state emits
`transition_requested`, it never reaches into a sibling.

`Defeat` is terminal: `_enter()` refuses every transition once it is active, so a queued
attack cannot resurrect a dead boss.

---

## Verification performed

Godot 4.7.2 headless, on this machine:

- project imports with **zero errors and zero warnings**
- main scene runs 600 frames clean
- `tests/probe.tscn` drives a full fight and confirms the contract:

```
frame 151  state -> paw_swipe
frame 210  HITBOX OPEN            (983 ms after windup began; phase 1 telegraph is 950 ms)
frame 220  HITBOX CLOSED          (open 166 ms; specified 160 ms)
frame 255  state -> idle          (release 500 + recovery 260 ms)
frame 330  state -> hit
frame 460  state -> defeat        (hitbox force-closed on exit)
frame 520  forced transition out of defeat REFUSED, state still "defeat"

PawSwipe cycle ran:  true
hitbox opened:       true
defeat is terminal:  true
```

**Not verified:** anything visual. There is no way to judge silhouette, lighting,
composition or game feel from a headless run — that needs a human opening the editor.

---

## COMMON CAT — model and rig

The first real 3D asset, and the one the game now uses: `cat.gd` spawns `CatModelView`,
which drives the rigged model through an `AnimationTree` behind the same `set_pose()` seam
the procedural `CatView` had. `CatView` is kept only as the comparison half of the review
scene.

```
tools/build_common_cat.py        builds the mesh, armature and weights; writes .blend + .glb
tools/render_common_cat.py       eight asset review renders
tools/pose_test_common_cat.py    poses the rig, measures the skin, renders five poses
scenes/dev/common_cat_model_review.tscn   interactive review next to the placeholder
tests/rig_test.tscn              the rig contract, checked from Godot's side
```

```bash
blender --background --python tools/build_common_cat.py
blender --background --python tools/pose_test_common_cat.py
./run_all_tests.sh
```

The current shape is **v2**, frozen. v1 was frozen first as a placeholder so the rig,
clips and integration could proceed; v2 then fixed its slab legs, creasing joints and flat
tail against the same 27-bone contract; the bone list, clips and `set_pose()` seam are
unchanged.
`docs/COMMON_CAT_RIG.md` has the bone list, what each gate checks, and what v2 fixed.

---

## THE GREAT ONE — model, rig and clips

The boss is now a rigged model of the project owner's own cat — a cream and apricot
longhair Scottish Fold — built by `tools/build_great_one.py` and drawn by `GreatOneModel`
behind the unchanged `BossModel` seam. `great_one.tscn` swapped one node; the state
machine, hitbox, telegraph and every timing number are untouched, and the PawSwipe probe
reports the same frames as before the swap.

```
tools/build_great_one.py        mesh, 25-bone rig, weights, six clips; writes .blend + .glb
tools/render_great_one.py       review renders
tools/pose_test_great_one.py    poses from the clip tables, measured and rendered
tools/meshkit.py                the pipeline shared with the common cat
tests/boss_model_test.tscn      the asset and the seam, 29 checks
```

`docs/GREAT_ONE_MODEL.md` has the reference, the bone list, the clips, how the strike was
solved, and what is not done yet.

