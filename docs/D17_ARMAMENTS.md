# D17 — run armaments: Grave Seal and Oathfang

Two original magical arms found in ordinary experience-upgrade choices in RUN, beside Orbiting Sigil, Spirit Bolt and Warding Pulse. The dagger (auto / LMB or Space), manually aimed ritual (RMB/C), dash, carrying and all original weapon/HP/cat mechanics remain unchanged. The new arms reward different play: route planning and intentional target follow-up, instead of another automatic projectile or radial pulse.

## Grave Seal — escape / route play

An ordinary accepted dash must cover at least 0.9 m of actual horizontal, consecutive, unobstructed displacement before placing one stationary seal at its real departure. The observer reads the physics movement, not the dash VFX. A blocked or externally teleported unfinished dash cannot invent a seal. Carry-shortened dashes still work if they cover the threshold. A seal takes 0.20 game seconds to arm, then one living active hostile whose body overlaps its radius consumes it. Nearest centre wins, ties by stable enemy serial/path. A valid but invulnerable target can consume a seal without accepted damage or impact feedback. Existing Health applies the accepted hit with the player as source, so ordinary enemy death/XP, feedback and cat-theft interruptions stay on the same path. A boss is eligible only in the actual active BOSS_FIGHT and uses its real body radius. No cat, player, shove, safety area or guaranteed hit.

| Level | Normal damage | Boss damage | Radius | Armed life | Recharge | Max retained live seals |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 10 | 8 | 0.80 m | 3.0 s | 2.2 s | 2 |
| 2 | 12 | 9 | 0.80 m | 3.0 s | 2.2 s | 2 |
| 3 | 12 | 9 | 1.05 m | 4.0 s | 2.2 s | 3 |
| 4 | 12 | 9 | 1.05 m | 4.0 s | 1.8 s | 3 |
| 5 | 16 | 12 | 1.05 m | 4.0 s | 1.8 s | 3 |

Recharge begins on a real placement and is multiplied by the existing weapon-cooldown stat. No dash cooldown/speed/range/iframes change. Parameters are captured on placement; later upgrades do not strengthen a pre-existing seal. If capacity is reached, the oldest unused seal is replaced. Three reusable world-space mesh nodes with one geometry and two materials; no per-dash node/mesh allocation. The pale violet broken perimeter depicts the nominal seal footprint (body-radius overlap is the existing physical tolerance, not a safety boundary).

## Oathfang — ritual → dagger combo

A real manual ritual release marks the first **surviving, accepted** target in its existing stable order (one at a time; a new successful mark replaces it). The next actual accepted hit from the same player's ordinary AttackHitbox on that same Health owner consumes the mark before attempting one additional Health hit. A whiff, different target, refused original hit, original lethal dagger, disappeared/previous-run/invalid target, other weapon's hit, or refused bonus never fabricates bonus damage. The ritual's fan, damage, windup and cooldown and the original dagger's cadence are unchanged. The mark is a small pale violet diamond above the target, with a dim final 0.35 s; only a genuinely accepted bonus gets a bounded spark. Oath bonus/window snapshot when marked, not on mid-mark upgrade.

| Level | Bonus on accepted combo | Mark window |
| --- | ---: | ---: |
| 1 | 10 | 2.0 s |
| 2 | 13 | 2.0 s |
| 3 | 13 | 3.0 s |
| 4 | 16 | 3.0 s |
| 5 | 20 | 3.0 s |

One possible bonus per ritual release (natural 2.4 s ritual cadence); no automatic cast or new input. The original cast still hits every legitimate victim as before, and the original dagger still deals its ordinary damage.

Both armaments fight only in RUN/HUNT or an actual RUN/BOSS_FIGHT with alive controlled player. Game-time clocks freeze with pause and hitstop. Control lock, phase transition, defeat and reset clear placed marks/seals; an interruption does not refund the seal's already spent recharge. A same-player diagnostic reset retires the old new-weapon nodes and old-run callbacks. Legacy weapons retain their existing contract.

## Upgrade distribution and balance

Both are uncommon, each with relative weight 0.9 (25.2 on the existing rarity scale). Old 13 weights, levels, requirements and RNG consumption rules are unchanged. SLICE filters the two new RUN-only definitions before selection, so its ordered eligible pool and seeded sequence are identical to the original. RUN intentionally has 15 choices, so seeds from an older game version need not give the same upgraded cards; within a version, same seed + choices give the same sequence.

Exact initial three-card draw without replacement (all eligible): any weapon changes 54.82% → 65.39%; at least one of the two new weapons 23.32%, each individually 12.15%; at least one of the original three 51.01%. No new independent RNG stream. Each acquired level costs the same ordinary upgrade choice as existing cards; no free global damage or cooldown buff. Max theoretical boss bonus per game second is 12/(1.8×0.7)=9.52 from Grave Seal with three Quick Recovery levels, only if every ready dash placement reaches boss; and 20/2.4=8.33 from Oathfang if every ritual and matching dagger actually hit. By comparison Spirit Bolt level 5's one boss bolt has nominal 18/(1.15×0.7)=22.36. These figures are ceilings, **not** predictions of actual fights or human DPS.

## Verification

- `armaments_test.tscn` uses the real MAIN/card manager/manual input, actual physical dash and carry, real actor overlap and Health/XP, same-target combo, old SLICE and weighted RUN offer contracts, blocked movement, cooldown/phase/pause/reset/death, body-edge boss checks and fixed retained nodes. Registered in `run_all_tests.sh`.
- `upgrade_test.tscn`: registry count intentionally 13 → 15, with old behavior checks kept.
- `armament_balance_probe.tscn` is an optional live-boss diagnostic with equal six-pick builds (`utility`, `damage`, `seal`, `oath`, `bolt`), same range-maintenance/reactive sidestep/actual-dash policy and actual game-time Health accounting. No dummy HP/speed/damage tuning or position resets during measurement. Example:

```bash
godot --headless --path . --fixed-fps 60 res://tests/armament_balance_probe.tscn -- --bench-seconds=18 --bench-build=all --bench-seeds=642
```

Short samples are censored at the horizon; even a complete bot fight is not a claim about human completion time. Existing boss probe is unchanged. Review on actual renderer at small gameplay view separately; headless geometry tests are not a native GPU screenshot.

### Measured 4.7.2 baseline snapshot (91ac463)

- Focused integration: **72/72**; no script/runtime errors. Actual 3,000 seeded RUN three-card offers: any new 22.73%, each 11.87% / 12.23%, any weapon 66.37%, original weapon 52.13%; within the exact distribution tolerances.
- Equal six-pick live boss diagnostic, phase I, seed 642, common reactive policy, 12 game seconds: utility **308** HP / 25.66 DPS; damage **607** / 50.57; Grave Seal **292** / 24.33 (two seals placed, **zero boss hits** at those departure positions); Oathfang **420** / 35.00 (four accepted combos / +52 nominal); original Spirit Bolt **484** / 40.29 (ten hits / +140 nominal). All five accounting cases passed, all retained full player HP, all censored; none were whole-fight predictions. Grave Seal is deliberately route/HUNT utility, not a universal boss-DPS upgrade. The separate real boss-body integration confirms its accepted level-one 8-damage collision.
