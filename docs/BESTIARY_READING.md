# 071 — Bestiary reading bookmarks / Закладки бестиария

The ordinary field book has a single **Next new (n)** action in the index header.
It opens the first unread encountered folio in the canonical shelf/index order,
including other shelves, and marks that actually opened page read. The index
uses a four-point star for new and a check for read, with localized text and
accessible tooltip wording; a sealed folio still has neither name nor mark.
Selecting an already-revealed index row by mouse, Enter or controller A release
also marks it read once. Opening the book or a shelf automatically displays a
default page but does not consume it. Hover, focus movement, language/layout
refresh and repeated sightings, catches, offerings or defeats cannot add a
second page or consume/read a page. When no unread entries remain the shortcut
is disabled and native focus stays on a valid visible row. No additional pause
owner and no change to gameplay input, stats, energy, RNG or facts.

Persistence: the original `field_bestiary.json` V1 facts and four frozen V1
achievement cohorts are unchanged. Presentation reading markers belong to a
separate versioned sidecar derived from the archive path (`field_bestiary.json.reading.json`):

```json
{"version":1,"read":["cat/normal_cat","enemy/shadow_creature"]}
```

Sorted unique stable IDs only, bounded file/list/ID lengths. Preserve valid
opaque IDs on downgrade, but never expose unknown or sealed creatures. A legacy
V1 archive with no sidecar starts with all encountered pages unread, because
no historical read flags existed. No file is created by merely loading/opening
or by preview. Only a loaded genuine ordinary recorder profile can write
reading metadata; even a test/preview profile assigned in-memory to an existing
book cannot inherit that authorization. The recorder's explicitly isolated
headless test path produces its own sidecar, not the player's path.

Writes close/validate a candidate before staging, preserve the last valid
backup, quarantine malformed primary, and retry a dirty in-memory flag on
available storage. Unknown future versions (including rotation destinations)
and bounded unreadable files are never silently replaced. A newer main archive
also blocks read changes and pending retries. Reading writes never emit an
achievement checkpoint, change stamp bits or alter the V1 file.

`ONLY='bestiary_reading' GODOT=... ./run_all_tests.sh` runs storage validation and
actual ordinary F5 EN/RU: camera-recorded real cats/adversary, real accepted enemy
defeat and actual boss reveal, preview protection, explicit mouse/keyboard/pad
navigation, idle/focus/language invariants, both text sizes at 800/850/1280, and
ordinary R reload. Encounter actor placement and quiet prerequisites are explicit
fixtures; no synthetic discovery/reading stamps in the live test profile.
