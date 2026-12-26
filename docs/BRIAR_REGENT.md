# The Briar Regent

The Regent is a Maine Coon guardian in the ordinary RUN roster. The default boss is unchanged in SLICE. For a repeatable comparison, start the usual project with `-- --route-trial --boss=briar_regent`. This trial does not award bestiary stamps.

## What to read in combat

A long, warm lane with ivory edges marks the **front paws'** path. Its arrowheads show the direction. At the start of the windup the Regent chooses one direction and commits. Step **across** the lane, not away along its length. The boss does not turn during the charge, and the lane disappears behind it. The end of the run leaves a punish window. Not every part of the warned area hurts at once, and brushing the idle torso is not this attack.

| Health | Windup | Charge | Recovery |
| --- | ---: | ---: | ---: |
| Above 65% | 1.10 s | 10 m/s | 1.25 s |
| 65% or below | 1.03 s | 11.5 m/s | 1.18 s |
| 30% or below | 0.98 s | 13 m/s | 1.10 s |

HP: 3,200. Contact costs one HP at every phase. Changing phase can recolor an existing tell, but cannot redirect it, shorten its windup or speed up a charge already announced.

## Implementation and regression

The collision cylinder is 2.55 m in radius and 4.35 m tall. A shape sweep using the real body clips its maximum 7 m travel against the arena. The warning starts 1.10 m ahead of the body and has radius 1.35 m. The controller checks relative player/paw motion against the player's horizontal radius every active physics tick. It never uses the entire predicted lane as an instantaneous hit. A wall hit terminates the charge instead of redirecting it. One attack may only attempt one hit, even when Health refuses it because of dash i-frames.

Model poses and ground meshes are observers; neither moves the controller nor applies damage. The common BossModel/Health interfaces preserve existing weapon reach, HUD, defeat, and victory kitten placement.

Run `ONLY='^briar_regent_test$' GODOT=/path/to/godot ./run_all_tests.sh` after importing the project. The focused scene exercises moving footprints, timing, actual Health and arena geometry, real movement input with no dash, pause, restart, and both outcomes. A deterministic headless evasion test is not a substitute for checking readability from the gameplay camera with a human player.

See [the reproducible balance diagnostic](BRIAR_BALANCE.md) for two full reactive fights, the actual measured durations and the limits of headless evidence. For an ordinary neutral playtest in the current roster, start with `-- --run-seed=2`, skip omen seals and complete the ritual normally; forest seals bias the draw. This seed mapping applies to the current roster only.
