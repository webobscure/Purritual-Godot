# Technical debt

Known problems that are measured, understood and deliberately left for later. Each entry
says what happens, how it was measured, why it was not fixed where it was found, and the
likely way out. Recorded at Stage D0 (test runner and game time); remove an entry when it
is fixed.

---

## 1. Hit-stop depends on the frame rate below 60 FPS

**What happens.** HitStop slows the game through `Engine.time_scale`. Godot reads the time
scale once per drawn frame and applies it to every physics tick of that frame. When a frame
carries several ticks (the game running under 60 FPS), a slow-down that starts or ends
mid-frame lands on different ticks than it would at 60 FPS, so the game state drifts.

**Measured (D0).** A scripted bot, seed 77, to the ritual's completion: with the hit-stop
disabled, runs at 60 and 30 FPS (window) and uncapped and 15 FPS (headless) are identical
tick for tick (12157 and 14209 ticks). With it enabled they part at the first offering's
45 ms hit-stop (tick ~474). The hit-stop's own length is the same in ticks at any rate
(`tests/game_time_test.gd`); what differs is which ticks it slows.

**Why not fixed.** It needs a game-time scale applied per physics tick by the gameplay code
itself (bodies' velocities included, since `move_and_slide` uses the engine-scaled delta),
with `Engine.time_scale` kept for presentation only. That touches every gameplay system.

**At 60 FPS and above** each frame carries at most one tick and the effect does not occur.

## 2. One-off frame hitch at INTRO → HUNT

**What happens.** Entering HUNT does a burst of work in one go (spawners enabled, the first
spawns, every listener of the state change). Since D0 it runs on a physics tick, as all
gameplay transitions must, where it used to run in a drawn frame.

**Measured (D0, window).** Worst frame in the first second of HUNT: 25–28 ms before D0,
30–32 ms after; one frame is missed either way. The physics monitor shows a single tick of
~13–15 ms there; an idle measurement started later reads 0.40 ms (0.50 before D0).

**Likely way out.** Spread the entry work over a few ticks or warm it up during the intro.

## 3. Wave spawns depend on the viewport size

**What happens.** A spawn point must be off screen. Since D0 that is judged from the follow
camera's steady positions (`CameraRig.steady_focuses()`), not the frame-smoothed camera, so
it no longer depends on the frame rate — but what is on screen still depends on the window
size and aspect, so the same seed spawns differently at another resolution (and headless,
whose viewport differs from the 1600×900 window, differs from a window).

**Why it is left.** It is a real rule of the game (never spawn in view), not a timing fault.
If replays must match across resolutions, judge visibility against a fixed reference
viewport instead of the live one.

## 4. AudioStreamWAV warning on an abrupt exit during a sound

**What happens.** Quitting while one of AudioManager's placeholder sounds plays — or within
~50 ms of stopping it — leaves the AudioServer holding the `AudioStreamPlaybackWAV`, and a
debug build reports it and its `AudioStreamWAV` as two leaked ObjectDB instances at exit.

**Measured (D0).** Reproduced with play-then-quit, stop-then-quit-next-frame (leaks) against
stop-then-wait-50 ms and a sound left to finish (no leak), headless and windowed. A scene
alive at exit is not the cause. No test suite showed it; scratch scripts that quit right
after a sound did.

**Handled for tests.** `tests/test_exit.gd` stops every sound and waits 100 ms of real time
before quitting. The game itself is unchanged: closing the window during a sound can still
print the warning in a debug console. It is harmless (the process is ending), and a fix
would mean delaying the application's own exit.

**It reaches the regression's MAIN SCENE step (measured at Stage D1-B).** That step runs the
real main scene for 4000 frames and stops it with `--quit-after`, which is the abrupt exit
above: when a placeholder sound happens to be playing at that moment, the step reports
`WARNING: 2 ObjectDB instances were leaked at exit` — `AudioStreamWAV` and its
`AudioStreamPlaybackWAV` (identified with `--verbose`) — and fails, as it must (warnings are
neither silenced nor excluded). Ten runs of the step each: at D0 (`4fa35ee`) 1 in 10, with
Stage D1's Ritual Blessings 2 in 10, the same two objects every time. D1 adds no sound, so an
effect of D1 on the rate is not shown; ten runs cannot tell 1 from 2 in 10. The last full
regression of D1-B was 34 suites, 672 checks, 1 failed — MAIN SCENE, this warning — and is
not a green run.

**Measured again at Stage D7-A.** 41 alternating runs of the step each: `a769ac9` (before
D7-A) 10 of 41, D7-A 18 of 41, the same two objects. Not shown to differ (p ≈ 0.1), but a
mechanism for a higher rate is plausible: the step leaves a level-up open (no one chooses),
and since D7-A a sound held by that pause keeps its voice instead of being taken over, so
more paused playbacks can be alive at the abrupt exit. In play it changes nothing.

## 5. Isolated physics spikes in the D3 measurements (cause unconfirmed)

**Observed (D3).** The largest paired increase in mean physics time against D2-B was
**+0.429 ms** (3.028 -> 3.457 ms). One D3 sample's physics p99 was **7.843 ms**. Both came
from the second repetition of the four-flight stress scenario. Frame p99 remained stable:
17.251 ms in its D2-B sample and 17.177 ms in D3; the full D3 comparison stayed around
17-18 ms at a 60 FPS cap.

**Measurement context.** Godot 4.7.2, Apple M4, Metal, 1280x720; three sequential paired
repetitions at 0, 1 and 4 flights, with 600 measured frames after warmup. The existing
`spectral_leash_load_test` held 100 living Shadow Creatures, 8 cats, XP and two weapons.
D3 used the maximum upgrade configuration; four concurrent flights and all three upgrades
at level II are instrumentation, beyond the ordinary run's limits. Other tests and bots
were stopped for these measurements.

**Interpretation.** The cause is not established. These individual spikes are an observation,
not a proven D3 regression. Median physics changes were smaller (+0.023 / +0.076 / +0.096 ms
for 0 / 1 / 4 flights), but the earlier +0.25 ms guideline was not met by every paired sample.

**Follow-up.** Repeat the matched scenarios under controlled machine load and capture a
physics profile when a spike occurs before attributing it to an upgrade, targeting, VFX or
background activity. Do not change unrelated systems or balance on this evidence alone.

## 6. AudioStreamWAV playback objects left at exit after rapid Spectral Decoy activations (D4)

**Observed (D4).** During development of `tests/ritual_harmony_test.gd`, an accelerated
series of Spectral Decoy activations — many `RitualHarmonyController.try_activate()` calls
with no real-time delay between them, each one requesting `AudioManager.play("ritual_pulse")`
on the eight-player round-robin pool — ended with `AudioStreamWAV` / `AudioStreamPlaybackWAV`
objects still held at process exit and reported as leaked ObjectDB instances. These are the
same two object types as entry 4. The number of runs and the reproduction rate were not
recorded.

**How the suites run now.** `ritual_harmony_test` calls `AudioManager.set_enabled(false)`
before its logical checks, and the regression runner treats any `WARNING:` in that suite as a
failure (the warning is neither hidden nor filtered). The real-window GUI capture
(`ritual_harmony_gui_test`) and the normal game keep the standard sound path enabled; the game
itself does not disable or mute audio.

**Not established.** Whether the cause is the zero-delay request rate outpacing the mixer, the
abrupt-exit mechanism of entry 4, or something specific to the decoy path is not proven. Its
effect on ordinary gameplay, where activations are limited by Harmony charges and real time,
is not shown either.

**Follow-up.** Reproduce with audio enabled under controlled timing (same activation count,
with and without real-time spacing, with and without `stop_all()` + 100 ms before exit) and
identify the objects with `--verbose` before changing AudioManager. Revisit together with any
D5 audio work that adds sounds or voice limits.

**D5-A note.** AudioManager now admits sounds by priority and caps repeats: `ritual_pulse`
(the decoy's sound) is limited to two at once and 120 ms apart, so a zero-delay series of
activations now starts far fewer playbacks. This was not re-measured against the warning,
and the cause above is still not established; the entry stands.

## 7. Thief tether drawn with a world-axis scale (pre-existing, found in D5-A)

**What happens.** `EnemyView._show_tether` builds the Tiny Demon's grab line with
`Basis.looking_at(direction, up).scaled(...)`. `Basis.scaled` scales along the world axes, so
the line's length lands on world Z: a line running along X draws short and wide, a diagonal
one sheared; only lines along Z look right. Found in code review; not measured on screen.

**Why not fixed here.** D5-A's Spectral Decoy thread had the same construction and was fixed
(`scaled_local`); the grab tether is outside D5-A's scope. The fix is the same one-word change.

## 8. Audio voice bookkeeping keeps running while the game is paused (D5-A) — resolved in D7-A

**What happens.** AudioManager decides a voice is free from the time its sound started plus
the sound's length, on the wall clock. The pool's players pause with the tree, the clock does
not, so a sound paused mid-way counts as finished once its time has passed and may be cut by
the next sound after unpausing. The voice cap still holds; the effect is that one paused,
still-audible sound can be replaced early.

**Way out.** Treat a voice as busy while its player reports playing (after confirming that
the headless audio driver ends playback the same way), or count paused time out of the clock.

**Resolved (D7-A).** AudioManager listens to `Pause.changed` and its bookkeeping clock
stops while Pause is held (paused time is left out of `_now()`), so a sound held by the pause
keeps its voice through it and after. Only pauses made through Pause count: code that sets
`get_tree().paused` directly (two tests do) still pauses the players but not the clock.
Covered by `tests/playability_test.gd`.

## 9. THE GREAT ONE's hit reaction can be held by damage under 140 ms apart (D10-T-02)

**What happens.** Damage taken during the boss's hit reaction restarts its 140 ms
(`hit_state.gd::on_damaged`), so hits that keep coming less than 140 ms apart hold the boss
in hit, without attacking, for as long as they come.

**Reachable?** Not endlessly with the current weapons (measured in D10-T, re-measured after
D10-FIX-01 with the same result). No weapon repeats faster than 140 ms: the basic attack is
at most 5.46 swings/s (183 ms, FRENZY 5 with WILD MAGIC's +55 %), SPIRIT BOLT at most one bolt
at the boss per 0.805 s. Two weapons landing inside one reaction extend it: 343 ms at the
most with every reachable bonus, then it ends. Only artificial damage every tick holds it
(`tests/boss_phase_hit_test.gd`, the `[KNOWN] D10-T-02` line).

**Watch for.** A new weapon, a damage-over-time effect, or several hits per tick on the boss
would make it reachable. Way out then: do not restart the reaction on damage during hit
(flash only), or give the boss a short window after a reaction in which damage does not
start another.
