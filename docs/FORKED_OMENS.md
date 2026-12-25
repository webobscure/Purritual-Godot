# D16-A — Forked Omens (experimental playtest)

> **D23 update:** Ordinary RUN can now reveal one [second fork](#d23--the-second-fork-in-ordinary-run)
> after a marked offering and the first altar threshold. The classic trial remains one fork.
>
> **D20-A update:** Forked Omens now also appear in ordinary RUN's larger
> seeded 54m-radius world. The documented F6 scene and explicit `--route-trial`
> still reproduce the old 41m comparison geometry. SLICE remains unchanged.
> See [Expanded Pilgrimage](EXPANDED_PILGRIMAGE.md) for the current normal entry.
> The D16 notes/results below describe the historical prototype.

**Goal.** Make the route through an existing PURRITUAL hunt a decision, not just a
random arrangement of props. Preserve the recognisable cat hunt, ritual pit, and
boss. This is a staged original design: the useful principle of a roguelite is
choosing between visible tradeoffs, not reproducing another game's rooms or art.

## D23 — The second fork in ordinary RUN

Fulfil the first selected omen by actually offering its marked cat. Once the
altar has also crossed its **first existing energy threshold (19 of 155)**,
two new optional hunts appear at the exits of the **other two districts**.
Either condition may come first. The same stone seals relight, labelled
**SECOND FORK** / **РАЗВИЛКА II**. When close, each seal names its actual
destination district as well as the quarry, energy and carry/catch tradeoff. Before the threshold the fulfilled seal shows
the required altar energy; no popup or permanent HUD widget is added.

Hearth offers a different ordinary species than its first proposal (Fat or
Normal); Whisper varies by the new district (a Ghost or Black Cat in the
Graveyard, a Black Cat in the Ruins). The original species, rewards, dangers,
pit rules, and ordinary capped spawn slots remain authoritative. Decline the
second fork simply by not stopping on a seal. If a new seal appears underfoot,
step off and return. A new commitment changes the route affinity used for the
boss draw; without it the first chosen omen still counts. Even after two
successful hunts no third pair appears. A lost or merely caught first quarry,
a replayed signal and the ritual-completing final offering cannot open a fork.
No change to the original 41 m comparison trial or SLICE.

The D23 focused regression `res://tests/second_fork_test.tscn` verifies 32
seeds, both marked cats caught and thrown with physical E in the ordinary
entry scene, both real pit receipts, commitment history and EN/RU live
waymark text. At 800×600 the measured Russian fulfilled sign was 360×53 px
and the near second-fork preview 327×99 px using the production camera
transform. This headless projection check is not a gameplay screenshot.

## Why start here

The existing map already has meaningful biomes. `WorldLayout` defines four
landmarks, different cat weights, and different enemy weights downstream. The
world builder plans walkable routes and batches decoration. The run seed drives
cats, enemy schedules and upgrades already. However, the shipped `WorldBuilder`
instantiates its layout with a fixed exported `DEFAULT_SEED`, so the geography
and the map's decoration don't actually reroll on normal restart.

## Playtest: one optional branching hunt

- An experimental scene inherits the real clearing. An explicit launch flag
  enables the same trial in packaged RUN; default launch and SLICE stay untouched.
- In RUN the layout is derived from the run seed. Rotate/mirror the four
  existing districts, bend their routes, and use the same seeded terrain
  planner. This changes actual paths and zone-conditioned creature choices.
- Two of the routes offer mutually exclusive **Omens**. They are deliberately
  different, legible at the gate before committing:
  - **Hearth trail** — a nearer hunt for a Normal or Fat Cat. Normal is a
    smaller, straightforward offering with ordinary carrying speed; the Fat
    Cat gives its actual max-HP effect but makes the return slow. Orange and
    Mushroom have registry data but are not yet enabled for regular spawns,
    so the trial deliberately does not special-spawn them.
  - **Whisper trail** — a farther hunt in the Graveyard or Ruins, a Black or
    Ghost cat. Blink/phase make catching substantially less predictable; a real
    offering may credit more energy or apply its own existing luck/magic effect.
- The player voluntarily stands still on one small sigil for a short hold.
  No extra interaction key competes with E, Q, F, attack, or dash. The other
  proposal dims. No cat, enemy, or ordinary route is locked off.
- One chosen target occupies the next *normal CatSpawner slot*: existing cap,
  interval, placement clearance, cat definition, signals and scoring remain
  authoritative. No extra cat wave, currency, blessings, damage or heal is
  granted for picking the path. A reservation that lacks a valid position or
  population slot waits; ordinary spawns continue normally. The player can
  still ignore the omen and play the original hunt.
- A small matching world sigil identifies the selected cat and its route;
  its precise behaviour is the ordinary species' behaviour. Completion is the
  actual offering event for that cat's run/serial, never arriving at a marker.

## Presentation

Two original stone seals read as old cat-cult waymarks: chunky dark stone,
engraved cropped cat ears and a moonlit paw/eye glyph. Warm brass for Hearth,
muted bone/teal for Whisper, no hostile red or violet. Small world-space labels
name the actual species and its known cat reward/challenge, not an invented
bonus. A short hold lights the seal. The target's corresponding mark is subtle
and depth-tested. Existing game camera, fog, terrain materials, HUD, sounds,
ritual and boss remain the visual context. No new music or sourced assets.

## Safety gates before integration

- Reproducible: seed -> variant map, option pair, approximate target route. No
  draws from the existing combat, species, aura or reward RNG streams.
- Default main/SLICE unchanged. No scoring while merely selecting a route. The
  actual target consumes one ordinary spawn opportunity; never removes a
  pre-existing cat or exceeds the cap.
- All seeded paths remain clear of colliders and stay inside their original
  world bounds. The clearing radius, pit and boss barrier remain untouched.
- No selection while carrying, ordinary catch or spectral binding is active, paused, dead, or in a cinematic; stage
  cleanup hides markers and drops only an unfulfilled reservation, never a cat.
- Test real scene choice, pause/reset, spawn capacity and successful existing
  offering; compare placement and choice across many seeds. Judge labels and
  symbols at 800x600 and 1280x720 in addition to headless tests.

## Next after the prototype proves fun

Offer a second pair after a real ritual milestone, not a time gate; add a
small set of authored encounter motifs per biome (quiet grove, risky shortcut,
patrolled crossing), still in the open-world hunt. Only then consider a larger
room/portal structure or changing the stage's progression economy. Preserve
successful capture and delivery as the identity of PURRITUAL.

## How to play this cloud-isolated stage

The regular **F5** main is deliberately unchanged. To try the route prototype in
Godot 4.7.2, open `scenes/dev/ritual_route_trial.tscn` and press **F6**, or run:

```sh
godot --path . --scene res://scenes/dev/ritual_route_trial.tscn -- --run-seed=42
```

An export excludes the development scenes, so the exact same optional trial
is also available in the real entry scene without developer cheats:

```sh
godot --path . -- --route-trial --run-seed=42
# Packaged Windows game:
PURRITUAL.exe -- --route-trial --run-seed=42
```

Omit `--run-seed=42` for a fresh geography and fork each restart. The
`--route-trial` flag is only an explicit launch option; it neither enables debug
shortcuts nor changes settings, and it never applies to SLICE. In the
clearing, move toward the two marked stone seals to read their tradeoffs. Stop
on the one you want (with no cat in your arms) until its small ring fills. A
chosen sigil lights a trail; the marked cat appears in the next available
regular spawn opportunity. Catch/throw it using the usual E controls, or deliver
it with the already-unlocked leash if eligible. Ignore the marks to hunt as
normal. R reloads the trial and Escape still pauses. This is not a mandatory
room, a teleport or an extra reward.

New scene regression: `./run_tests.sh res://tests/ritual_routes_trial_test.tscn`
with `GODOT` pointing to the project engine. It exercises the real inherited
scene, actual spawner slots and offering, and seeded collider/route invariants.

The command-line entry smoke can be run separately:
```sh
godot --headless --path . --scene res://tests/ritual_routes_trial_test.tscn -- --route-trial --run-seed=42
```

## Cloud validation (Godot 4.7.2 stable)

- Trial regression: **52 / 52** checks, including 16 deterministic layouts,
  12 distinct orientation/reflection combinations, 9 distinct offer pairs,
  all route corridors/actual collider circles, every option's valid target,
  one normal spawn slot, and a real E catch / ballistic E offering (+3 base
  energy once). A catch whose target disappeared and an actual active Q binding
  both block the hold. Pause, death, reset, and ritual-completion closure were
  exercised. The choice also observes the existing player-control lock.
- Explicit real-entry CLI regression: **6 / 6**. RUN with flag/seed gets the
  trial, debug remains off, SLICE with the same flag remains original.
- Legacy run foundation: **21 / 21**. Legacy world: **24 / 25**, including all
  world geometry, steering, spawn-distance, path and boss-barrier checks.
  The pre-existing global separate-mesh ceiling (420) is exceeded on both
  snapshots: 428 in the final ordinary-world suite, 448 in a separate
  original-base MAIN/HUNT probe; the ordinary world had the same
  223 decoration MultiMeshes and 613 registered obstacle circles.
  These are separate node-count samples, not measured FPS or performance
  parity. The threshold is deliberately unchanged.
- Production-camera projection of a route label: 22.1 px line height at
  800×600, 26.5 px at 1280×720. The cloud engine has no graphical viewport:
  these are geometry checks, not rendered screenshots or a claim of final art
  approval. An accompanying technical atlas samples the real layout and
  collider data for seeds 42, 83 and 515. Visual playtesting remains a gate
  before making this optional prototype the default.
