# Briar Regent: encounter timing diagnostic

This optional probe measures a **boss encounter**, not a whole run or a human playtest. It uses the same fixed six upgrade picks as the [Great One and Oracle comparison](BOSS_ROSTER_TRIAL.md), at seed 642. Only the fixture chooses the Regent and applies the upgrades. Once the timer starts, a player controller moves with ordinary directional actions, auto-attacks and casts the normal ritual spell towards the boss. The reactive policy immediately sidesteps a real committed warning. It does not dash, teleport, change HP or reset a cooldown during the measured fight.

Run after importing the project (Godot 4.7.2):

```sh
for build in utility damage; do
  godot --headless --fixed-fps 60 --path . res://tests/briar_balance_probe.tscn -- \
    --test-language=en --bench-seeds=642 --bench-seconds=165 --bench-phase=1 \
    --bench-policy=reactive --bench-magic=on --bench-build="$build"
done
```

The raw JSON reports true Health reductions and attack counts. `game_s` is the accumulated combat clock; `unscaled_sim_s` includes the ticks spent in hit-stop. Neither is the host computer's execution time. Historical `paw_*` column names denote the Regent's charge commits/releases. A time-limit, player death, and boss death are distinct outcomes; do not infer a kill time from a censored run.

## Seed 642, reactive policy, full health

| Six picks | Outcome | Game sec | Unscaled sim sec | Player HP end | Dagger hits / starts | Magic hits / starts | Charges released |
|---|---|---:|---:|---:|---:|---:|---:|
| Utility | Victory | 98.680 | 106.883 | 12/12 | 212/212 | 41/42 | 23 |
| Damage | Victory | 55.631 | 61.733 | 10/10 | 166/166 | 24/24 | 13 |

Both builds delivered exactly 3,200 damage and triggered the normal victory transition in phase three. Against the previously recorded Great One (122.974 / 69.773 game seconds for utility / damage) and Oracle (124.608 / 72.253), the Regent is approximately one fifth quicker for these two fixtures. A practiced player can punish the committed dash, and the damage build has a clear payoff. That is not evidence that a first-time player will notice the lane or finish at full health; that needs a playtest.
