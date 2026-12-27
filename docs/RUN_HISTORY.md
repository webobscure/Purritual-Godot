# 073 — Last ten runs / История забегов

Open Pause in an ordinary hunt, then **RUN HISTORY / ИСТОРИЯ ЗАБЕГОВ** beside
Equipment and Last Offerings. This is a separate, read-only folio with up to
five newest-first rows per page and the full selected recap. It retains the
same single pause reason; mouse, native keyboard focus, controller A/D-pad,
Previous/Next and Back are supported. Language and large-text changes do not
modify a record. This is distinct from the current run's last three offerings.

## What counts

A scene-owned `RunHistoryRecorder` listens to `LevelFlow.run_finished`, verifies
that the emitted identity is **the same actual terminal snapshot from this live
ordinary RUN**, and captures the values once before victory choreography/R
can reload the scene. Real DEFEAT and VICTORY count. Abandoning a hunt, opening
or closing pause, retrying/playing the same seed, reading a page, duplicated
terminal signals, staged route trials, SLICE, practice, dev previews, and
default headless regression runs do not manufacture a terminal entry. Separate
completed runs with the same seed are separate entries, not deduplicated by
seed. No gameplay stats, RNG, rewards or field bestiary stamps are modified.

## Sidecar and format

`user://run_history.json` V1 is separate from the existing V1 bestiary and its
read-state sidecar, language/preferences and game controls. No older record
or profile is migrated or assumed absent by this step. Shape:

```json
{"version":1,"next_ordinal":2,"results":[{"ordinal":1,"outcome":"DEFEAT","elapsed_ms":62000,"district_id":"forest","offerings":5,"manual_deliveries":4,"boss_id":"","run_seed":"42","run_mode":1,"last_attacker":"shadow_creature","last_wound":"melee","report_line":"PURRITUAL version=source-unversioned seed=42 mode=RUN district=forest phase=DEFEAT"}]}
```

Disk order oldest-first, monotonically increasing local ordinal. The eleventh
accepted completed record evicts the oldest; UI uses detached newest-first
copies. Decimal seed **string** preserves exact explicitly supplied int64
seeds beyond JSON's binary64 integer precision. Store only scalar values and
stable untranslated identifiers, not live nodes or displayed text. The
terminal recap and history share lookup/weak-source fallback formatting.

Write only upon actual acceptance (not when reading/opening history), stage
and validate `.next` then `.tmp`, retain previous good `.bak`, then install
the validated primary. If a replacement primary appeared since this scene
loaded, reject the stale write; do not erase a newer game instance's history.
Malformed or future primary remains byte-for-byte unchanged and is displayed
read-only (a valid old backup can be browsed when the primary is corrupt).
With a missing primary a valid staged or backup file can be read without
writing; the dedicated 074 migration/recovery follow-up may strengthen this
behavior. No invalid file is silently replaced by zero rows.

Tests: deterministic 11 persisted records/retention, exact seeds, detached
values, prior good bytes and corruption/future/concurrent writer protections;
actual F5 ordinary terminal defeat/victory and no duplicate on R/pause/replayed
terminal stamps, native UI in EN/RU at 800×600/850×480/1280×720 (normal/large),
and trial negative control. A separate actual UI layout gate checks all ten
records with long localized sources and full int64 seeds at all 12 locale/size/
text combinations (120 individual selections). The F5 driver uses controlled actor placement and
accepted Health/meter fixtures only to reach the genuine terminal path; this
is not a human full-combat balance or native-GPU claim.
