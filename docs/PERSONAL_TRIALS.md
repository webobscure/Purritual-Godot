# 075 — Personal trials / Личные испытания

Three **optional** goals are available in the existing Bestiary / Pilgrim Map
row of the ordinary RUN pause menu. There is no new HUD row or pause level.
All switches default OFF, and each switch clearly applies to the **next run**.
The current run locks those choices before HUNT; changing a wish never starts,
abandons, rewinds, forces a seed, or retroactively rewrites an active goal.

| Stable identifier | Goal |
|---|---|
| `no_dash` | Measured steps: win without any accepted dash. A refused cooldown press is not a dash. |
| `three_hand_offerings` | Three hand offerings: three accepted manual throws in one run. Spectral arrivals, echoes, aim preview and repeated/forged receipts never count. Completion is visible during the hunt. |
| `no_wounds` | Unbroken circle: win without any accepted wound. Rejected hits do not count; healing an accepted wound does not erase it. |

The scene-owned ChallengeTracker observes the actual attached player's accepted
dash serial and Health acceptance signals, verifies each newly committed manual
receipt against the real active pit transaction and immutable ledger copy, and
accepts only LevelFlow's frozen actual ordinary terminal snapshot. It exposes
copy-only `snapshot()` state for display and the later cosmetic step; this step
adds **no** rewards, unlocks, stats, health, energy, RNG streams, Steam records,
achievement counters, or history/bestiary schema changes. Debug, SLICE, practice
and explicit trials cannot participate. A replay is a fresh ordinary run, not
an automatically completed trial.

Independent local `personal_trials.json`, version 1, stores only explicit next
preferences plus **one** last actual selected ordinary terminal result (goal IDs
and completed/failed status). All-off, abandoned or trial runs leave the previous
result untouched. R does not duplicate or recapture it. The 074 SafeFile helper
validates version/shape, refuses future or protected files, detects stale
writers, and recovers a known good backup without overwriting newer information.
A failed preference save keeps the earlier choice; no hidden in-memory unlock.
The compact last-result readout is confined to the optional page.

Test: `ONLY='optional_challenges_profile_test|optional_challenges_journey' ./run_all_tests.sh`.
The F5 drivers use actual pause/menu/keyboard/mouse/SDL pad events, accepted dash
and Health signals, real E capture/ballistic throws and spectral Q arrival.
Cat placement/tiredness, isolated pressure, a filled ritual meter and accepted
lethal Health chips are explicitly disclosed fixtures for focused goals, not a
full human playthrough. Actual ordinary victory/defeat and several real R scene
reloads verify persistence. EN/RU at 800×600, 850×480 and 1280×720 with both text
sizes; no native GPU screenshot claim. Future-format and explicit-trial F5
branches verify read-only/hidden controls and absence of owner writes.
