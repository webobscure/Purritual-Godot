# D20-A — Expanded Pilgrimage

## Ordinary RUN, not a hidden playtest

The ordinary F5/packaged game starts a seeded 108m diameter world (radius 54m,
previously 41m). Its playable area increases by 73.5%, without stretching the
central ritual clearing (14m), altar, boss fight, energy target (155) or ordinary
cat population cap (11). Every district keeps its existing ID, colour palette
and original landmark: Dark Forest, Sodden Swamp, Graveyard and Ancient Ruins.
A run seed rotates/reflections the districts, bends paths and varies decoration.

Each of the four primary trails leads into a real district crossroads.
Four additional walkable connectors form a continuous outer network, with
authored low-profile inlays and a small depth-tested world label at each
junction. They communicate the district's distinctive danger and the two
neighbouring destinations, without introducing a permanent HUD panel. The paths
are actual terrain and navigation, not a picture; the same planned collider
circles drive steering and physics. The familiar pit compass remains homeward.
Local mob weights are implemented in the separate D20-C district roster work;
the labels describe tendencies, not enemy exclusivity.

Forked Omens are optional in ordinary RUN: stop empty-handed on one seal to
choose a nearer or farther hunt. No action key, scoring, extra cat slot or bonus
is attached to the seal by itself. A reserved cat still occupies one normal
timed spawn slot. Follow the existing catch/carry/throw or unlocked spectral
delivery rules to offer it. Ordinary nearby hunts can always continue; the
outer loop is an optional shortcut/network for exploration, not a mandatory
detour to finish the first ritual.

The explicit D16 comparison launch remains reproducible:
```sh
godot --path . -- --route-trial --run-seed=42
```
That flag and the old F6 trial scene deliberately keep radius41 geometry,
whereas an ordinary run with `-- --run-seed=42` is radius54. Ordinary RUN draws from three released
bosses. Forest doubles the Briar Regent’s weight, but a forest boss is not guaranteed.
Only explicit trials permit a boss override. See [Boss roster](BOSS_ROSTER_TRIAL.md).
SLICE remains the old compact 41m world with its original target, cap and
default geography; direct legacy `WorldLayout.new(seed[,variant])` fixtures
remain stable.

## Cat population on the larger map

The normal cap is unchanged. If all slots are occupied and there is no loose
cat within 20m, one eligible unmarked Normal Cat at least 34m away may migrate
on an existing scheduled spawn tick. It must have been FREE, unscored,
quiet IDLE/WANDER, offscreen and unclaimed/untargeted for six game seconds;
rare, unique, announced, omen, carried, stolen, thrown, grabbed and active
leash cats are protected. The destination is a free 12–19.5m spot inside the
ordinary player distance band and outside the steady camera envelope (the
same deterministic projection policy as existing enemy waves). Missing
proper camera/director fails closed. It keeps its serial, definition,
personality, state, timer and ordinary behavior; no new cat is created,
nothing is deleted, no spawn event or reward emitted, no reset of the old
species or spawn-point RNG. A dedicated stream handles only migration
positions. Pausing freezes the grace/scheduled clock; disabling the spawner
or restarting discards candidate bookkeeping. If there is no safe eligible
candidate or destination it waits. This is intentionally conservative, not
an invisible cat reroll.

## D20 verification before the D23 boss roster (official Godot 4.7.2, cloud headless)

- **42/42** focused checks. Across 12 actual seeds, all primary and outer
  corridors have their full clearance against solid circles, endpoints connect
  actual districts, 4 distinct authored crossroads exist, outer content is
  present in all four biomes (minimum 328 outer decor entries, 202 interior
  solid circles), and each offered branch has an actual legal spawn point.
  Minimum far-vs-near nominal anchor difference: 7.1m.
- Seed42: primary path network 43.4m previously → 80.1m now (+84.6%),
  plus 359.3m of connected outer paths. These are actual path centre-line
  lengths, **not** forced player travel for an ordinary ritual.
- Actual player movement drove W/A/S/D strengths from the real initial
  spawn to a gate, the real chosen cat at its real spawn point, then across
  an outer connector while carrying and home on the adjacent trail. Total
  approach/carry/return movement **169.5m in 37.2 game seconds**, reached
  46.2m while carrying; actual E catch/ballistic E offer credited +3 once.
  Enemies and the chosen cat's escape motion were isolated in this fixture;
  movement/physics, carry slowdown and scoring were not replaced.
- Full-cap test: same ordinary Normal migrated to 17.3m by the actual timer
  after sufficient quiet time, preserving all identities/cap/old RNG states,
  protected rare/marked positions and energy. Pause/local-cat lock verified.
- Actual player reached 53.60m then was stopped by outer physics boundary;
  existing compass worked, summon returned player to original 14.6m barrier
  and the normal Great One. Fresh seed and actual SLICE scene checked.
- Seed42 ordinary main at HUNT, headless count: 852 registered physical
  collider circles (including the edge treeline), 357 batched decoration
  MultiMeshes, 454 separate scene meshes. Cold first instantiate/ready
  approximately 2.25s; next seed approximately 1.15s; SLICE approx 0.38s in
  the same sample. 12-seed max plan time 0.415s. Full copied-cache import
  scan 28.9s. These are environment-specific headless measurements, not
  platform startup guarantees, visual GPU/FPS or draw-call measurements.
  No legacy mesh-budget threshold is weakened.

No new asset download, music, user-device operation or purchased model used.
Visual and live performance approval remains subject to real GPU playtesting.
