# Hostile warning audio (082)

Short, original nonmusical one-shots distinguish warning families by texture,
attack/decay, cadence and length. They supplement the existing visual tells;
no sound decides damage, range, cooldown, spawn, target, phase, or safe ground.

| Committed visual | Cue character | Duration |
|---|---|---|
| ordinary melee sector | two dry claw rasps | 170 ms |
| Fast Shadow's locked lunge | rising rushing scrape | 230 ms |
| Skeleton's real swelling staff orb | narrow electric hiss | 200 ms |
| Tiny Demon cat tether or radial snatch | three hollow catches | 210 ms |
| Rootsnarer fixed circle | wood splitting / root crackle | 270 ms |
| Marsh Lantern reserved circle | low wet sputter | 300 ms |
| Bellringer's visible invocation glyphs | hollow inharmonic knock | 250 ms |
| Great One hammer lane | two heavy iron collar scrapes | 250 ms |
| Regent committed lane | low gritty acceleration | 290 ms |
| Bengal primary and counter landing | steel intake / two short snaps | 310 / 220 ms |
| Oracle disc and annulus | hollow close hiss / spreading metallic air | 240 / 280 ms |
| Lunar Guardian wide and narrow crescent | nock and low swell / short bright rush | 320 / 200 ms |

Each waveform is generated once at startup as 22,050 Hz mono signed PCM16 in
`hostile_warning_sfx.gd`: local seeded noise, filtered bands, short inharmonic
transients, smooth zero endpoints, finite-bias removal, peak/RMS leveling.
There are no samples, licensed recordings, melody, external services or
runtime API credentials. The existing AudioManager remains the sole event
pool and audio settings authority. Normal warning gain is -10 dB before the
Effects bus (ordinary effects unchanged at -12 dB), with the existing master
limiter. Common close/projectile/theft/invocation cues are HIGH; dangerous
lunge, root, marsh and boss cues are CRITICAL. The same-family caps and short
spacing prevent crowd spam. An eight-voice pool admits or rejects immediately:
there is no pending sound, deferred replay or extra AudioStreamPlayer. A
player's low-priority swing cannot evict a warning. A real admitted critical
warning uses the same 081 ambient duck hook and gain; mute stays on its bus.

## Exact trigger and lifecycle

For ordinary enemies the attack state commits first, then the actual view
renders its corresponding tell; `Enemy._announce_warning` runs only once
for that commitment. Projectile audio waits for the real first charged orb
frame, not merely the idle staff prop. Ground and invocation cues require
the actual reserved warning's visible marker; grey decoy-targeted melee,
rejected/retired/hidden marks and off-screen sources are not announced as
player danger. For the gods, the actual controller's already fixed ground
tell triggers its own cue after successful commit. Bengal counter and Lunar
narrow use the committed pattern, not a phase changed halfway through it.
The [weapon sounds](AUDIO_MIX.md) follow the committed warning. The controllers
retain authority over movement, attack timing, hitboxes and eligibility.

A one-shot can be heard while its danger is being read, but never repeats
when its visual progresses. Pause freezes the existing voice clock and attack
simulation. Reduced effects and master/Effects mute leave actual danger
geometry and gameplay intact. On a new run or closed fight, the mixer clears
remaining warnings, their cooldowns and weapon windups. Release and contact
tails keep playing.

## Verification

`tests/hostile_warning_audio_test.tscn` compares actual generated PCM data,
peak/RMS/DC/endpoints, temporal/spectral variants, local RNG isolation and
real eight-player admission/eviction, bus routing/mute, 081 duck, duplicate
requests, pause and terminal/restart cleanup. `tools/ci/test-hostile-warnings.sh`
uses actual F5, ordinary AI/spawner/tells and real boss summons/Health. The
muted/reduced Rootsnarer mark can still be physically walked out of before
release; fixture placement only shortens the approach, and existing attack
geometry controls the outcome. Headless checks verify the generated PCM and
engine mixer/admission state, not a human listening evaluation or native macOS
speaker output.
