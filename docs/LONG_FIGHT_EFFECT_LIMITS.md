# Long-fight presentation limits (roadmap 088)

Health, accepted damage and actor/receipt lifecycle remain the authority.
Presentation does not change hit tests, damage, XP, wave pressure, AI,
weapon ranks or named RNG streams. An old transient effect must not hold
a dead enemy or hide a real hostile warning. The existing altar gift,
Hostile Intent, boss telegraphs, and audio priority keep their own unchanged
authority and geometry.

- Floating damage numbers: at most 36 retained enemy labels, with the
  original 0.35 s per-enemy merge and strong/ordinary size, and two
  independent high-priority lanes (4 player wounds, 6 boss hits). A full
  enemy lane may omit a low-priority new number as before. A full player or
  boss lane adds the *actual newly accepted amount* to its newest visible
  label and renews that reading. Neither high-priority lane can evict
  the other. The 0.8 s rise and delayed fade (1.16 s total) are pausable,
  retain no actor references, and need no per-label tweens or allocation.
  The original presentation-only jitter draws still occur on each new
  display/direct event; none touch named gameplay streams.
- Existing impact emitter budget: 32 fixed nodes, no more than 10 regular
  starts per process frame, high-priority hit overruns/preempts as before.
  Reuse one actual mutable emissive ink per slot instead of putting every
  arbitrary tint into the shared material cache. Explicitly stop and hide
  expired systems on the same pausable lifetime clock; reset on new run.
- Heavy Devotion and Consecrated Ground use three retained rings **each**,
  one shared torus and six slot inks. Real offering shove/stun/slow and
  receipt already happened; a full same-colour lane refreshes its latest
  display. Both colours remain independent. Original cubic expansion
  (0.45 s) and fade (0.55 s), no per-offering tween or mesh allocation.
- Dash (12), Censer (5), Grave Seal (3), Spirit Bolts (12), contact marks
  (6+2), armament marks (6), death rings (6) and gift marks (3) already
  have explicit bounds. They are not shortened, disabled or repurposed.
  Cat trail/sparkle nodes belong to their actual cat; ordinary spawn limits
  are unchanged. Active-enemy attached marks do not survive their owner.

## Regression model

`ONLY=long_fight_effects GODOT=/path/to/godot ./run_all_tests.sh`.
Actual F5 ordinary RUN; fixed seed, stock WaveDirector admits births at ten
real seeded peak slices. The fixture accelerates only the schedule clock
and supplies extra actual EnemySpawner cohorts and maximum-rank upgrades
through genuine managers; it does not pretend to be a ten-minute unassisted
human run. Genuine weapon contacts/Health events, real E throw and multiple
ballistic cat arrivals, independent real committed hostile warning, accepted
wound/refused i-frame repeat, paused clocks and physical R replay exercise
the same scene and ownership contracts. Explicit additional low-priority
colour requests isolate material cache behaviour; these are cosmetic-only,
not fabricated hits.

Measure actual Label3D/particle/ring nodes, visible counts, retained slot
caps, SceneTree tween count, shared Resources keys, actual Health and
receipt counts before/after each cohort. Compare exact seeded birth
signatures and corresponding gameplay against unchanged previous runtime
with the same fixture. No claims are made about GPU timing, draw calls,
hardware audio, or native human playtesting from a headless run.

### Measured seed 42, previous runtime vs 088

Same actual ten seeded peak/admission fixture, max ranks, 42-hostile first
and last cohorts / 12 in the middle. Both produced all ten real peaks and
returned active labels/bursts/contact marks/armament marks/dash/Censer/
death rings to zero after every cohort. A separate exact real scheduler
fixture replayed all ten accepted births on the previous and new runtime:
same species IDs, serials, X/Z to centimetres, peak starts/build-up durations.

| Sample | Before | 088 |
|---|---:|---:|
| Warm first crowded peak: visible damage labels / active label tweens | 36 / 36 | 36 / 0 |
| After first cohort: shared material cache entries | 80 | 72 |
| 10th crowded peak: labels / active label tweens | 36 / 36 | 36 / 0 |
| After all cohorts: visible (not merely clock-inactive) impact emitters | 32 | 0 |
| After all cohorts: active temporary labels, wave rings, dash/Censer etc. | 0 | 0 |
| Scene nodes after warm cohort retirement (controlled fixture) | 2892 | 2944 |
| Six accepted ballistic Fat offers together: active wave nodes | 12 | 6 |
| Same snapshot: all SceneTree tweens, including non-wave work | 20 | 8 |

The +52 idle scene nodes are deliberately retained invisible slots (46
labels + 6 wave rings), not a claim that the total static scene graph is
smaller. Active labels, emitted particle systems and ring allocations no
longer churn at repeated peaks. The same 80-tint cosmetic flood grew the
old shared cache but not the new slot materials; neither case changes the
accepted gameplay damage or seeded wave schedule.

Focused same-seed actual boss storm: 64 accepted hits × 2 = 128 HP on
both runtimes. Before, 64 active labels / 65 tweens (one unrelated);
now, six active boss labels / one unrelated tween. The player received
13 accepted damage events totaling 25 (12 diagnostic zero-i-frame wounds
plus one real warned attack), boss 64 events totaling 128, and seven
actual receipts on both; both physically replayed. Cosmetic tint cache
grew by 70 entries before and zero after. Independent seed-83 ordinary
F5 completed all ten real peak cohorts, 180 deaths, 483 actual enemy
Health-number events, 16 native-scheduler XP, all receipt/warning/priority
and R checks: 298/298. Original old-number and selected heavy/consecrated/
pause/restart blessing assertions remain unchanged and pass 2/2 + 20/20.
