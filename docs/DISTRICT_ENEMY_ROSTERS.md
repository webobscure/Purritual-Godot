# D20-C — Native district enemies in RUN

Four actual fighting styles make routes matter. The familiar Feral is universal
in the protected first minute. The original ramps remain Fast Shadows from
60 s, Tiny Demons from 90 s, Skeleton Cultists from 150 s. By the second and
third minutes, the district is an important clue to the fight ahead.

- **Forest** — Feral melee packs and Fast Shadow ambushes, no local ranged Cultist.
- **Swamp** — Feral patrols and frequent Tiny Demons. Protect the cat: their theft
  and snatch behaviour are unchanged. No native lunge/shooter.
- **Graveyard** — Feral opposition and the strongest Skeleton Cultist presence.
  The danger shifts to real ranged shots after their original gate. No native Fast Shadow.
- **Ruins** — Fast Shadow lunges and Skeleton Cultist crossfire alongside Feral.
- **Clearing** — original neutral mix.

Rare roaming Tiny Demons may originate everywhere. Living pursuers retain
their species, Health, serial, target and ownership when they chase or relocate
across a boundary. Returning with a cat is never categorically safe. SLICE
still has no automatic enemy waves.

## Exact policy

The WaveDirector selects a real valid, unseen spawn point first, asks
`World.zone_at(at)`, then weights eligible kinds. These are **additional**
local multipliers on the existing definition weight, including original time
ramp, ritual progress, breather multiplier and old Skeleton zone factors (2.0
Graveyard / 1.3 Ruins).

| Native district | Feral | Fast Shadow | Skeleton Cultist | Tiny Demon |
|---|---:|---:|---:|---:|
| Clearing / unknown | 1 | 1 | 1 | 1 |
| Forest | 1.45 | 1.70 | 0 | 0.30 |
| Swamp | 1 | 0 | 0 | 4 |
| Graveyard | 0.90 | 0 | 4 | 0.45 |
| Ruins | 0.85 | 2.35 | 2.30 | 0.65 |

Zero is a native spawn exclusion, not immunity or removal. Global caps remain
Fast 20 / Skeleton 6 / Tiny Demon 3, total horde 120, at most 3 per tick.
Feral always remains an eligible fallback. No new damage, speed, HP, XP,
theft/targeting, spawn radius, placement retry, camera rule, schedule, wave
budget, retreat or relocation change. One existing WAVE_KINDS RNG draw per
pick, even when no eligible kind exists. An explicit nonempty diagnostic
`allowed_kinds` list retains the old exact behavior (including time gates and
caps) so balance bots and tests still can request a particular archetype.
Ordinary RUN never sets that override.

## Verification

`district_enemy_roster_test.tscn`: real MAIN, actual picker at world district
centres, known seeded draws at 120 and 180 seconds, old first-minute/gates,
neutral clearing sequence, unrelated RNG isolation and one draw per pick,
actual timed enemy births across districts, free physical placement,
per-kind/global caps and live Feral fallback while specialists are capped,
roaming identity and SLICE gating. The bestiary's existing four stable enemy
pages and achievement requirements do not change; no unimplemented entries.

The test suite samples the real picker before caps to measure its weighting,
then observes actual spawned actors and their birthplace under active waves.
These are not a promise of exact counts in a human run: current caps, route,
accepted camera-safe birthplaces, pursuers, ritual progress and breathers
naturally change groups.

### Measured on official Godot 4.7.2, base e0cf1d0 + this patch

Seed 642, test ritual progress about 45%, no specialty caps reached during the
picker sample. Each row has 1,800 picks at each age. Percentages are rounded;
the real population is cap-limited (especially Tiny Demons and Cultists).

| District | 120 s: Feral / Fast / Cultist / Demon % | 180 s: Feral / Fast / Cultist / Demon % |
|---|---|---|
| Clearing | 79.9 / 13.9 / 0 / 6.1 | 67.4 / 22.6 / 2.6 / 7.3 |
| Forest | 82.9 / 15.9 / 0 / 1.2 | 69.8 / 28.6 / 0 / 1.6 |
| Swamp | 77.1 / 0 / 0 / 22.9 | 68.9 / 0 / 0 / 31.1 |
| Graveyard | 96.8 / 0 / 0 / 3.2 | 70.1 / 0 / 26.3 / 3.7 |
| Ruins | 66.4 / 30.7 / 0 / 2.9 | 43.9 / 44.4 / 6.8 / 4.8 |

**29/29 checks** passed (headless fixed 60 simulation, zero warnings/errors).
40 ordinary timed births in traversal fixture: Graveyard 11, Swamp 11, Ruins
11, Forest 3, Clearing 4, including 16 births outside the player's own district.
All matched their own actual birthplace policy, original unseen/clearance/ring
conditions and caps. The separate real cap fixture filled additional lawful
vacancies with Feral while all three specialties were globally capped. This
isolated measurement used the prior verified map; the expanded-map merge
requires its own combined regression.
