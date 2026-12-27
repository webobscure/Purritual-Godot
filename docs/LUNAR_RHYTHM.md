# 067 — Lunar Guardian changing moon / Переменчивая луна

The Russian Blue remains trial-only until 068. The original 066 first-phase
wide crescent profile is unchanged. The new rhythm opens only on an **accepted
Health damage** that leaves the boss alive at or below 65% HP (2,210 of 3,400).
It cannot be triggered by copying a profile, advancing a fake clock, clicking
a UI, a rejected hit, or healing. The existing phase HUD displays the same
localized phase name via `phase_changed`.

| Committed parameter | Wide / slow | Narrow / fast |
| --- | ---: | ---: |
| Starting/ending radius | 2.35 / 9.0 m | 2.35 / 9.0 m |
| Initial actual radial thickness | 0.85 m | 0.44 m |
| Propagation speed | 5.2 m/s | 8.0 m/s |
| Game-time travel | 1.278846 s | 0.831250 s |
| Open angular gap | ±43° | ±34° |
| Candidate side step | ±68° (original) | ±60° |
| Stationary warning | 1.20 s | 1.05 s |
| Recovery | 0.90 s | 0.72 s |
| Rest after recovery | 2.00 s | 1.60 s |

Before the threshold only wide. After it, the next **new** commit is narrow,
then wide/narrow in alternating actual visible releases. A hidden or cancelled
unreleased warning does not consume a cadence slot. No random stream is
needed. Each commit holds origin, direction, width, gap, speed, warning,
recovery and post-recovery interval. A real accepted HP transition during a
wide warning/active band changes only future selection and phase text, not
current color, committed one/two-paw pose, heading, speed, recovery or rest.
The next warning cannot overlap an earlier live wave.

Both warnings still paint their actual entire future annular sector with
straight gap lips and an open, unpainted safe corridor; they additionally show
the **true starting band thickness**, not an arbitrary decorative launch stripe.
A stationary 0.85 m vs 0.44 m launch is readable before the release, along with
the different real gap and the actual Russian Blue model's two-paw vs one-paw
windup. Narrow uses a violet-silver accent; geometry/pose are not color-only.
No extra HUD prompt, projectile, synthetic attack, immunity, extra damage,
or different wound ID is added. Reduced effects retain exact physical geometry.

The stock no-dash capsule can reach either candidate gap during the committed
warning. The existing route checker tests actual footprint/collision and
movement budget; where neither lateral gap is reachable it admits the current
bearing instead. The live band is the same swept interval given to the real
sector/capsule overlap test; actual damage remains one normal `lunar_arc`
Health attempt per wave. Pause, premature disappearance, cancel, boss/player
death and reset revoke authority. Even a hidden view cannot start another
wave or continue testing old ground.

Regression: unchanged 066 driver (wide first phase, obstruction fallback,
physical walk, Health, pause/terminal) plus `LunarRhythmJourneyTree` with real
F5/two fresh seeds/locales. Measurements use actual ImmediateMesh vertex
arrays and active game camera, not invented marker values, and real accepted
Health events. This is headless geometry/input evidence, not native GPU
performance or a subjective human balance claim.
