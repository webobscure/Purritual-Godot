# 045 — tactile cues for the new armaments

The three functional armaments retain their own triggering rules and damage. No
new button, damage request, hit-stop, stat, XP award, HUD element or gameplay random
roll is introduced by this layer.

| Armament | Committed action (including miss) | Actual accepted contact |
|---|---|---|
| Lunar Sickle | Blue curved release stroke at the blade's locked world origin; short airy metallic scrape | Bright crossed stroke at the real body rim; sharper metal clink |
| Pilgrim's Censer | Jade incense curl at the newly laid actual walking ember; gentle hiss | Three jade fragments and a central sparkle at the real body rim; dry pop |
| Bell of the Vow | Quiet bronze outline/tap on the actual prepared dagger swing | Bronze ringing brackets at the accepted dagger contact; a short inharmonic metallic ring |

A miss stops at the committed-action cue. A blocked or rejected Health application
never has a confirmed-hit cue. The Bell's confirmation is the same accepted,
mitigated dagger transaction, not a second damage amount. Snapshots are copied
before Health callbacks may remove or move targets. Generic enemy/boss sounds,
base dagger/ritual feedback and Sickle's previous bounded sparks remain unchanged.

`Events.armament_cue` carries armament ID, release/accepted flag, world position,
actual accepted amount (0 on release), and run number. `CombatFeedback` owns a
pausable six-node world-space pool (one release and one contact glyph per weapon).
Each slot admits at most one cue per process frame, otherwise replaces its prior
short-lived mark on a subsequent frame. Nothing tracks an enemy or the cursor
after the actual event. Marks are opaque, depth-tested, no emission or screen flash.
Reduced Effects uses a smaller, static shape rather than the tiny normal snap/decay.
Phase transition/new run clears any old visual marks; stale/invalid events are rejected.

Six original, one-shot procedural WAV effects (105–260 ms), local seeded noise and
non-musical transients, route through the existing `AudioManager` and eight-voice
Ritual Effects bus. Releases are LOW priority, contacts MEDIUM, one voice per cue
with minimum spacing. Existing master/Effects mute, priority rules and limiter
apply; no separate audio stream, gain setting or ambient/music track is added.

The headless test uses the real shipped stage, actual mouse/keyboard input and
real Health callbacks, including blocked hits, mitigation, muted bus voice and
fixed-pool receipts. Controlled clocks/profile and quiet actors are test fixtures.
Native GPU appearance and subjective listening are not established by headless tests.

The existing audio-load regression now checks a fresh offering voice synchronously
(at actual event admission, stream, bus and playing state) rather than waiting a
render frame that can exceed the 450 ms sound under a throttled headless runner.
The 1.5 s CRITICAL survival window likewise starts at the actual 1.8 s boss cue
admission, observes its exact voice identity, and ignores natural expiry after a
long frame. A live competing burst is always tested synchronously. The offering
and priority requirements themselves are unchanged.
