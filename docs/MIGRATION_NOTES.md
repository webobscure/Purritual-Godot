# What the prototype taught us

Notes from building the slice. **This is not a migration proposal** — it records what the
implementation actually demonstrated, so the decision can be made on evidence rather than
on how appealing 3D sounds.

---

## 1. The identity problem does look solvable in 3D

The 2D pipeline's persistent failure is documented across `GREAT_ONE_PAW_RELEASE_AUDIT_V*.md`:
twenty-two candidate sprite sheets, none passing the identity gate of 0.9400 NCC against
the canonical idle face. The best band values ever measured — brow 0.930, eye line 0.913,
muzzle 0.627, jaw 0.577 — were each achieved at some point, but **never in the same file**,
because each regeneration redraws the whole character.

In this prototype THE GREAT ONE has six animation states and exactly one head. Nothing in
`great_one_placeholder.gd` is duplicated per state; the clips only pose `FrontPawPivot`,
`Body`, `Head` and `TailPivot`. The question "does the face still match in frame 4 of the
release?" cannot be asked, because there is no frame 4 — there is a model and a transform.

That is the single strongest argument the prototype produces. It is also worth being
precise about what it does *not* prove: it removes per-frame identity drift, it does not
remove the need for someone to make the model look right once.

## 2. What translates directly

- **All balance numbers.** Speeds, HP, telegraph windows, attack intervals, phase
  thresholds, detection radii, stamina — copied into `balance.gd` unchanged and they work.
  A single conversion factor (50 px = 1 m) was enough.
- **The damage-authority rule.** "Gameplay decides when damage happens, the animation only
  illustrates it" transfers unchanged and is arguably cleaner in Godot, because `Area3D`
  monitoring is an explicit on/off rather than an overlap test the game has to remember
  to run.
- **The declared-size contract.** `ArtManifest`'s rule that display size is declared and
  never inherited from source resolution has a direct Godot equivalent, and the prototype's
  `Scale`/`Balance` split is that rule in another form.
- **The presentation/gameplay separation.** `BossVisuals` already had this seam in 2D;
  `BossModel` is the same seam. The port was conceptual, not structural.
- **Phase escalation carried by magic, not fur tint.** The 2D `BossTypes` comment explains
  that tinting a cream cat destroys the likeness. The prototype keeps the fur constant and
  recolours aura lights, telegraph decal and eye bleed per phase. Same rule, same result.

## 3. What is harder in 3D

- **Wedge hitboxes.** The 2D swipe is an arc: reach plus `PAW_SPREAD` radians. Godot has no
  wedge collision shape. The prototype approximates it with a box sized
  `2·reach·sin(spread/2)` wide. It is close, but a player standing at the wedge's corner is
  hit slightly differently than in 2D. A faithful port needs either a custom
  `ConvexPolygonShape3D` built from the arc, or a manual angular test in code. This is a
  real behavioural difference, not a cosmetic one.
- **Everything the camera now has to be told.** In 2D, "readable" was mostly free. In 3D
  it is a rig with pitch, distance, height, smoothing and look-ahead, all of which had to
  be chosen. They will need retuning once real models exist, because silhouette reads
  differently at different angles.
- **Placeholder art is expensive.** Reaching "presentable, not default cubes" took a
  meaningful share of the work — a procedural ground with patches, rim stones, glowing
  rings, runes, candles, embers, standing stones. In 2D a placeholder is a coloured
  rectangle. This cost is not visible in the final numbers but it was real.
- **Type inference.** GDScript cannot infer types through a loosely-typed reference. The
  state machine holds its controller as `Node3D`, so every `boss.something()` return needs
  an explicit annotation. Three parse errors came from this during the build. It is minor
  but it will recur across 37 500 lines.

## 4. What becomes easier in 3D

- **One asset, many angles.** The boss faces any direction with no new art. In 2D a
  flipped sprite is the only cheap direction change.
- **Animation timing is data, not baked frames.** `play_state(state, duration_ms)` stretches
  the windup clip to whatever the phase telegraph is. The 2D build needed a derived frame
  rate per sheet, and got it wrong once already (`Phaser` ignores `duration` unless
  `frameRate` is `null` — a bug this session found and corrected).
- **Lighting does the atmosphere.** The "cute + occult" read comes from a warm pit light
  against cool moonlight with fog. In 2D that has to be painted into every asset.
- **Hit feedback is cheap.** Camera impulse, knockback, particle bursts and an emissive
  flash are a few lines each and work on any model.

## 5. What would need Blender

Everything currently assembled from primitives:

- THE GREAT ONE — rigged, with a skeleton and the six clips authored against it
- the player character
- the ordinary cat (and the other species)
- environment props that deserve more than a box

The architecture is ready for all of them: `ModelRoot` + `BossModel` for the boss, and the
player and cat build their placeholders into a `ModelRoot` for the same reason. None of the
gameplay scripts reference a mesh.

The prototype deliberately does **not** answer how long modelling and rigging takes, or who
does it. Given the 2D art pipeline is the project's measured bottleneck — twenty-two
iterations on one animation state, 5 of 15 states accepted for one boss — that question
matters more than any of the engineering above, and the prototype has no data on it.

## 6. What would need rewriting in a real migration

Roughly in order of pain, from the audit in `GODOT_MIGRATION_PLAN.md`:

- `TextureFactory.ts` (2 178 lines) — procedural placeholder art via `Phaser.Graphics` and
  `RenderTexture`. No direct analogue; a reimplementation. Worth asking first whether it is
  needed at all, since 42 of 45 manifest entries are already production art.
- `GameScene.ts` (2 509 lines, 64 Phaser references) — should be cut up in the TypeScript
  repository *before* any port, or it moves as one lump.
- `src/entities`, `src/scenes`, `src/ui` (~10 400 lines) — new code, not translation.
- 834 tests — 22 of 32 files are Phaser-free and port nearly as-is; 10 need rewriting.

And the two assets that make a port verifiable, neither of which this slice used yet:

- `Random.ts` (mulberry32, seeded) — reproduces bit-for-bit in C#, needs `& 0xFFFFFFFF`
  masking in GDScript. Verify with a 10 000-value sequence test **before** anything else.
- `RunSimulator.ts` (848 lines, headless) — port it early and require identical results
  across the same seeds. That turns "the logic port probably works" into a measurement.

## 7. Open questions the prototype does not answer

1. **Console export conditions** for the target platforms. This may decide GDScript vs C#
   and possibly the whole plan. Worth confirming before writing more Godot code.
2. **Does the 3D version still read as the same game?** Only a human looking at the running
   scene can say. The headless verification covers behaviour, not feel.
3. **Art throughput.** 3D removes per-frame identity drift. It does not make a rigged,
   appealing cat god appear, and nothing here estimates that cost.

---

# Addendum — after the playable vertical slice

The first pass was a technical slice: one boss, one attack, no loop. This pass added the
actual game — hunt, catch, carry, throw, sacrifice, summon, fight, victory. What that
changed about the conclusions above:

## What the loop confirmed

- **The 2D balance numbers survive intact.** Detection radius, flee stamina, tired
  multiplier, catch range, catch windup, dash distance/duration/cooldown/i-frames, hit
  flash, hit-stop, damage-number lifetime, knockback decay, the boss phase table — all
  copied and all behave sensibly at 50 px = 1 m. Not one needed adjusting for 3D.
- **Ballistic throwing is better in 3D and was free.** In the 2D build a thrown cat is a
  tween along a path. Here it is real motion with an arc the player reads and aims, and it
  took about fifteen lines. This is a genuine gameplay gain, not just a visual one.
- **The summon sells scale in a way the 2D build cannot.** The boss climbing out of the pit
  while the camera shakes is the moment the size difference lands. In 2D the equivalent is
  a sprite appearing at a larger scale.

## What got harder

- **Everything is now a lighting problem.** A dark arena with a warm pit reads beautifully
  until you need to see a grey cat at the edge of it. The cats had to be lightened
  (`Palette.CAT_FUR`) and the player given a small personal light purely so both stay
  legible. In 2D, readability is a paint decision per sprite; here it is a scene-wide
  budget that every new object competes for.
- **Headless testing needs a trick.** Godot's `--quit-after` counts idle frames, which run
  uncapped without a display, while physics ticks on a 60 Hz clock. A sensible-looking
  budget ends the run after a fraction of a second of simulated time and every probe
  silently reports nothing. `run_tests.sh` uses 400 000 frames for this reason. Worth
  knowing before anyone writes CI for a real port.
- **Positional scene arguments do not override `run/main_scene`.** `run_tests.sh` swaps the
  project setting and restores it on exit. Minor, but it cost time to find.

## What is still unproven

The visual judgement. Every check in this repository is behavioural — states, counts,
timings, leaks. Whether the clearing actually feels *cute + occult + slightly creepy*, and
whether THE GREAT ONE reads as the same character the 2D art established, cannot be
answered by a headless run. That needs a human pressing Play.

The art-throughput question from §7 is also unchanged: 3D removes per-frame identity drift,
and nothing here estimates what a rigged, appealing cat god costs to make once.
