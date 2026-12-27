# Roadmap 077 — local achievement V2

The V1 archive format, ten historical cohort entries, four achievement API
names, `Profile.milestones()` and `checkpoint_saved` remain unchanged.
The following new fixed achievements belong to a separate cohort; future
bosses/districts must not change their historical requirements:

| Stable API ID | Durable rule |
| --- | --- |
| `FIELD_PANTHEON_SEEN_V2` | Great One, Veiled Oracle, Briar Regent, Bengal Huntress, and Lunar Guardian have accepted SEEN archive bits. |
| `FIELD_PANTHEON_DEFEATED_V2` | All five have accepted DEFEATED and SEEN archive bits. |
| `FIELD_FOUR_DISTRICTS_VISITED_V2` | Forest, swamp, graveyard, and ruins have actual recorded physical crossings. |

Previously persisted boss facts legitimately count; unseen, opaque or pending
facts do not. Region visits are **not inferred** from old boss encounters,
cat species, unlocked route choices, navigation predictions, or a remembered
seed. A player must actually cross into the region in an ordinary expanded
HUNT. Player emits only after resolved `move_and_slide`; Recorder independently
checks active scene/mode/run, current player, alive/control, source/destination,
actual position delta and real World zone. Clearing is not a district. Practice,
SLICE, developer, route-trial and headless preview do not persist regions.

Visit sidecar is `<archive path>.regions.json` (normal:
`user://field_bestiary.json.regions.json`), version 1, `visited` sorted stable
IDs (e.g. `region/forest`). Read cap 64 KiB, 256 unique IDs, 128 chars per ID.
Valid unknown IDs and extra same-version fields round-trip without adding
achievements. A valid primary/tmp/backup recovers the last stored snapshot;
unknown newer versions and unreadable/oversize candidates protect all rotation
locations. Writes validate staged bytes before rename, preserve the previous
valid backup, and quarantine a malformed primary. Region-only checkpoints do
not rewrite V1 archive bytes or send the V1 checkpoint signal.

`Profile.milestones_v2()` uses the last durably stored boss/visit snapshot.
`Profile.durable_milestones()` (also `all_milestones()`) provides stable
V1 + V2 earned names for a **local** future adapter. The distinct
`v2_checkpoint_saved` signal sends the complete durable V2 set only when a new
ID is first added in this loaded session; load reconciliation uses the
durable API rather than generating artificial events. There is no Steam API,
online write, token, connection, reward, run statistic, or RNG change.

The ordinary field-book header shows only counts, localized EN/RU: seen gods
/5, victories /5, and regions /4. Reading/sealed identity, boss drawings,
index navigation, existing pause ownership and discovery facts are unchanged.
If region data is a newer/unknown edition, its count is unavailable (—/4);
known durable boss counts can still display. Preview and future base archive
do not reveal V2 progress.

## Verification

- `tests/achievement_v2_test.tscn`: explicit isolated storage fixtures check
  fixed IDs and exact V1 legacy names/signals, pending vs persisted progress,
  all three V2 unlocks, duplicate suppression, old-save migration, corrupted
  primary recovery, opaque valid fields/IDs, future versions at all rotation
  paths, malformed/oversize files and retry after storage failure.
- `tools/ci/test-achievement-v2.sh`: real configured F5, seeds 42 (EN) and
  83 (RU), independent disposable named profiles; stock player movement along
  actual generated spokes and actual deliberate held omen gate. Ordinary cat
  spawning remains active. Enemy pressure is isolated for repeatable navigation.
  No teleport, HP/stat override, forced god, hand-stamped archive or accepted
  fabricated visits. Invalid public crossing dispatch is a deliberate negative
  test. Existing pit-energy and accepted Health damage fixtures shorten the
  unrelated offering/damage economy; they are not a full natural victory or a
  claim that a person completed the run blind. Observe actual ordinary
  LevelFlow sighting and accepted defeat, then independent reloads.
- Actual book counts measure all six desktop window/text combinations
  (800×600, 850×480, 1280×720, normal/large) in both languages, with no sealed
  identity or control overlap.
