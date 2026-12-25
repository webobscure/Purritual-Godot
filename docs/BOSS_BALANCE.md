# Optional boss balance diagnostic

This diagnostic measures real boss damage and pressure without changing the shipped HP, attack intervals, hitboxes, movement, or RNG policy. It is intentionally **not** part of the default regression runner: a long balance experiment is different from a correctness gate. Use it when adjusting boss balance, melee reach, attack cadence, movement or ritual casting. It does not assess visual quality or substitute for human playtests.

## Reproduce

From the repository root, use the same Godot version as the regular tests. Example, Godot 4.7.2:

```sh
GODOT=/path/to/godot
# If this is a fresh checkout, import first.
"$GODOT" --headless --path . --import
# Six cases: utility/mixed/damage × near/guarded, magic on, seed 642.
"$GODOT" --headless --fixed-fps 60 --path . \
  --scene res://tests/boss_balance_probe.tscn --quit-after 200000 -- \
  --bench-seeds=642 --bench-seconds=45 --bench-magic=on
```

Run in an isolated test profile/environment, not alongside a running personal game. On Linux, set fresh `XDG_DATA_HOME`, `XDG_CONFIG_HOME` and `XDG_CACHE_HOME` if desired. The probe loads the real stage as a child of a diagnostic scene; scene-root-dependent presentation is not a measurement here. `--fixed-fps 60` makes physics simulation independent of host render speed. To observe elapsed wall time on a particular machine, omit fixed FPS and use `--max-fps 120` instead, but record host contention and verify the actual physics result. Neither host wall time in fixed-FPS mode nor a mathematical projection of short segments is a measured human kill time.

Available user arguments after `--`:

| Argument | Options / meaning |
|---|---|
| `--bench-build` | `utility`, `mixed`, `damage`, `all` (default) |
| `--bench-policy` | `near`, `guarded`, `reactive`, `all` (default: near + guarded) |
| `--bench-magic` | `on` (default), `off`, `both` |
| `--bench-seeds` | Comma-separated integer seeds (default `642`) |
| `--bench-seconds` | Game-time horizon (8–180 s, default 18) |
| `--bench-phase` | `1` (default), `2`, `3`: starting boss phase fixture |

For phase 2/3 pressure, run the same guarded matrix twice with `--bench-seconds=30 --bench-policy=guarded --bench-phase=2` and `--bench-phase=3`. Phase preconditioning uses an ordinary Health event before the observation starts and is excluded from all measured damage. Phase changes during a sample remain enabled. Do not mix samples with different starting phases when interpreting DPS. For a full-fight sample from phase 1, use `--bench-seconds=180 --bench-policy=reactive --bench-build=utility` or `--bench-build=damage`. The measured kill/death terminates it early; an intact player and boss at the horizon is censored, not a kill estimate.

Each completed case emits one `BENCHMARK_ROW` JSON line. The final line must say `BENCHMARK CASES=<expected count> failures=0`; missing rows, a frame-limit exit, missing fixture, and failed accounting assertions are not successful experiments. The probe itself exits through `TestExit` with code 0 on all accounting assertions passing. An ordinary player death is a valid, censored sample, not a harness failure.

## Fixtures and controls

Equal budgets of six legal card picks isolate stat effects, rather than cherry-picking different quantities of upgrades or pretending these exact offers occur in every random run:

- Utility: Swift Feet III, Quick Recovery II, Thick Skin I.
- Mixed: Ritual Strength II, Frenzy II, Wide Swing I, Swift Feet I.
- Damage: Ritual Strength III, Frenzy III.

The fixture enters a seeded RUN through the real level flow, selects these legal upgrades via the existing component, stops hunt waves, summons the actual boss and positions the player once 4.2 m from its center. No extra weapons are picked, and the scripted movement does not use a dash; Quick Recovery therefore does not directly boost this fixture’s attacks. Typical stage RNG is seeded normally; direct card selection avoids consuming offer RNG. No health, invulnerability, damage or attack cadence is modified during measurement. Boss attacks, phases, knockback, hit-stop, real attack cooldowns, Health damage and defeat continue normally. Every accepted cast is a regular manual cast API request aimed toward the boss at that moment; it does not bypass commitment, windup or cooldown. The fixture does not inject synthetic damage during a measured interval.

- **Near:** use ordinary movement inputs to maintain about 4.2 m center distance; no dodge. This is a sustained damage ceiling, deliberately unsafe.
- **Guarded:** aim for 4.2 m during the first 1.4 s of each four-second game-time cycle, 6 m otherwise; sidestep with ordinary movement input during the visible paw telegraph/hitbox. This is one reproducible conservative movement pattern, not an optimal policy or a player model.
- **Reactive:** maintain 4.2 m center distance, sidestep only while the real paw telegraph/hitbox is visible. This estimates a better-informed defensive playing style without deliberately waiting outside dagger reach.

The actual eligible time is measured from the real `auto_target()` result. The inner-to-outer standoff interval between melee reach and the boss's idle chase threshold is separately counted. Magic range uses the cast reach plus body radius; actual cast hits still have to pass the real fan overlap at release. The diagnostic records actual effective HP reduction, nominal damage signals and hit counts separately, so a lethal overkill is not mistaken for extra damage or extra hits.

## What to compare

- Successful dagger hits and actual HP damage, magic hits and actual HP damage. Starts minus hits and pending-at-end are resolved non-hits (including possible terminal cancellation); they are never credited as damage. Pending observations are not counted as misses. Zero damage is recorded explicitly.
- Game seconds: sum of scaled physics deltas. Unscaled simulated seconds: physics ticks / tick rate, including hit-stop. DPS uses both denominators. Host wall seconds is a third, independent quantity. Never replace unscaled simulation time with fixed-FPS execution time when estimating gameplay rhythm.
- Real melee eligibility, standoff exposure, cast range, paw starts/releases and intervals, longest hit reaction, player starting/ending HP, and end phase. A sample ending in death or victory stops before the requested horizon.

## Reference run (Godot 4.7.2, fixed 60 FPS)

Seed 642, all six legal picks applied, magic enabled, 45 game seconds starting at phase 1; each row is one completed case, not a full-fight result.

| Build | Policy | HP removed (dagger + magic) | Actual DPS / unscaled simulated second | Melee eligible | Player HP end / start | Paw starts / releases |
|---|---|---:|---:|---:|---:|---:|
| Utility | Near | 1468 (1164 + 304) | 29.94 | 100% | 4 / 12 | 8 / 8 |
| Utility | Guarded | 736 (432 + 304) | 15.67 | 34.5% | 12 / 12 | 9 / 9 |
| Mixed | Near | 2256 (1952 + 304) | 45.27 | 100% | 3 / 10 | 7 / 7 |
| Mixed | Guarded | 1072 (768 + 304) | 22.66 | 36.9% | 10 / 10 | 9 / 9 |
| Damage | Near | 2582 (2278 + 304) | 51.49 | 100% | 3 / 10 | 7 / 7 |
| Damage | Guarded | 1120 (816 + 304) | 23.67 | 34.6% | 10 / 10 | 9 / 9 |

All 19 cast requests hit in every case. The damage/guarded fixture had three resolved dagger non-hits (48 hits / 51 starts); all other dagger starts hit. There were no deaths and no pending swings/casts at the horizon. Near samples reached phase 2; guarded samples remained phase 1. Guarded standoff exposure was 63.1–65.5%; its lower DPS is therefore not a broken hit calculation. Hit-stop accounted for 4.2–10.2% of unscaled simulated time. Boss pressure remained active: seven to nine paws were started/released in every case. These short observations do not measure TTK. A separate 30 game-second phase 1 control with the same utility cards and guarded policy, but magic disabled, did 300 HP (25/25 dagger hits, zero cast requests), 9.75 DPS per unscaled simulated second, 36.1% melee eligibility and no player damage. This confirms low melee uptime alone can produce a very slow fight, even with no hit calculation failures.

### Late-phase pressure (guarded)

Seed 642, 30 game seconds in each separately preconditioned phase; same card budget and movement policy. Initial boss HP was 2600 (phase 2) or 1200 (phase 3), not a measurement of damage needed to enter those phases.

| Phase | Build | HP removed | DPS / unscaled simulated second | Melee eligible | Player HP end / start | Paw starts / releases |
|---|---|---:|---:|---:|---:|---:|
| 2 | Utility | 508 | 16.20 | 34.5% | 12 / 12 | 7 / 7 |
| 2 | Mixed | 736 | 23.30 | 36.9% | 10 / 10 | 7 / 7 |
| 2 | Damage | 769 | 24.35 | 33.6% | 10 / 10 | 7 / 7 |
| 3 | Utility | 508 | 16.18 | 36.0% | 11 / 12 | 9 / 9 |
| 3 | Mixed | 720 | 22.81 | 37.4% | 8 / 10 | 9 / 9 |
| 3 | Damage | 752 | 23.70 | 34.5% | 4 / 10 | 9 / 9 |

All 13 cast requests hit in every late-phase case. All phase 2 dagger starts hit. Phase 3 had one and three resolved non-hits for mixed and damage respectively; utility had none. No deaths/pending windows and no blocked-pressure flags. Median paw-start intervals shrank from 4.02–4.05 game seconds in phase 2 to 3.10–3.25 in phase 3. The utility fixture's movement speed and extra HP have a practical defensive benefit, even though its raw damage is lower. The measured damage-focused build lost six HP within this short phase 3 window, so the boss is not harmless. All six accounting cases completed cleanly.

### Reactive sidestep instead of fixed retreat

Seeds 6100 and 2026, 30 game seconds starting at phase 1: the two separate seeded fixtures produced identical gameplay counts for all three builds. This is a repeatability check, not a sample of random card offers or human skill variance.

| Build | HP removed | DPS / unscaled simulated second | Melee eligible | Player HP end / start | Paw starts / releases |
|---|---:|---:|---:|---:|---:|
| Utility | 988 | 30.37 | 100% | 12 / 12 | 5 / 5 |
| Mixed | 1504 | 45.46 | 100% | 10 / 10 | 5 / 4 |
| Damage | 1721 | 51.73 | 100% | 10 / 10 | 5 / 4 |

Every resolved dagger and magic commitment hit; no deaths. Mixed and damage had one pending dagger at the horizon, not a whiff, and their fifth paw had not yet released. A player who sidesteps on visible tells while staying in melee reach can sustain near damage without the early-phase tanking losses. This makes positioning/readability a more immediate issue than attack arithmetic.

### Actual full fights (not projected)

Seed 642, reactive policy, starting from 4000 boss HP in phase 1, 180 game-second cap. Both cases reached the actual `VICTORY` level state with zero boss HP after all three phases. The times below stop at lethal damage; they do not include the victory presentation.

| Build | Actual game seconds | Unscaled simulated seconds (incl. hit-stop) | HP removed (dagger + magic) | Player HP end / start | Paw starts / releases |
|---|---:|---:|---:|---:|---:|
| Utility | 122.974 | 133.217 (2m 13s) | 4000 (3168 + 832) | 12 / 12 | 26 / 26 |
| Damage | 69.773 | 77.517 (1m 18s) | 4000 (3536 + 464) | 5 / 10 | 13 / 13 |

Neither case was censored or ended in player defeat. Utility landed all 264 dagger and 52 magic hits; damage landed all 208 dagger and 29 magic hits. Zero resolved non-hits/pending commitments, 100% measured melee eligibility, and a maximum 0.290 game-second hit reaction in both. The player received five points of damage in the damage build and none in the utility build. Host execution times in fixed-FPS mode were 53.44 and 37.35 seconds; those are not playtime. The measured damage build finished about **1.72× faster**, with a clear cost in survivability.

### Balance decision

Retain current **4000 boss HP and phase/attack timings** based on these measured fixtures. The base-damage build can finish in roughly two simulated minutes while reacting to telegraphs; the damage-focused build finishes substantially quicker, but receives more damage. A conservative fixed retreat spends roughly two thirds of the time in the actual melee standoff band and is much slower despite almost no failed registered strikes. Lowering HP substantially to compensate for low attack uptime would undermine build differentiation without fixing the positional misunderstanding.

Prefer clearer melee reach feedback and explicit instruction to sidestep the locked paw telegraph while staying within strike range, using the manual cast while outside dagger range. Keep pressure active; the measured boss released all 13 or 26 paw attacks in the full fights, and the late-phase samples confirmed increasing danger. Existing very-high-frequency hit-reaction debt remains a separate watch item, particularly if new weapons/damage-over-time are added.

These are equal-budget, deterministic input fixtures, not a random-offer distribution or human playtest. Re-measure whole fights after any proposed HP or attack changes, and use human feedback from the revised combat/readability pass before altering HP. A modest isolated HP trial might still be justified if real players with reasonable melee uptime consistently find the fight too long; do not lower HP and alter healing, reach or attack cadence together.
