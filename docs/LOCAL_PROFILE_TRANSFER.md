# Local profile portability (roadmap 079)

Pause → Settings → Local profile. Export selects a local JSON file through
the platform file picker, with no login, cloud, Steam or network. Import
first reads and validates the selected artifact; its preview states the
included/changed/omitted files, settings categories, archive marks and
history count. Cancel (default focus), Escape or pad Back do not stage or
write anything. The explicit replacement action ends the current run,
closes the game, and applies the staged import at the next launch **before
any saved-data owner loads**. Omitted components remain unchanged.

## Portable V1 envelope

```json
{"format":"purritual-local-profile","version":1,"files":[{"id":"language","text":"[interface]\nlanguage=\"en\"\n"}]}
```

Only the twelve fixed game-owned primary paths are legal: accessibility/audio,
controls, language, first-run guide, archive, archive-reading sidecar, region
sidecar, history, personal trials, cover, local delivery queue, local acceptance
sink. The exact UTF-8 supported value is embedded in the envelope; caps,
duplicate logical IDs/JSON keys, closed schema validators, known archive stamp
masks, offline acknowledgement consistency and supported V1 versions are
checked before a preview. The early data-only archive masks are checked against
the complete live catalog by CI. Future files or protected recovery copies
block replacement/export; a missing primary with any recovery candidate
requires restoration/reload first. Unknown supported-version fields/opaque
archive IDs are retained exactly. The envelope never includes a path,
credentials, system data, logs, backup/quarantine copies or platform credits.
A chosen export destination can replace only an existing valid portable
profile (native save confirmation); it cannot overwrite managed files.

## Local transaction and recovery

Confirmation revalidates the artifact SHA and freshly reads destination
snapshots. A fixed directory under the game profile holds verified old/new
bytes and an atomic bounded manifest. At next launch, preflight checks all
affected fixed targets against their original hashes. The manifest moves
from `prepared` to `committing` before any primary changes. Each candidate
is checked and renamed atomically, each previous primary retained as a good
backup, obsolete valid staging copies retired. On an I/O failure or an
interrupted committing state, rollback uses original exact bytes (including
previous backups and staging copies) and removes only files that did not
exist before. A verified `committed` or `rolled_back` state cleans known
staging names; unknown/external/future data is never clobbered. If recovery
itself is obstructed, it pauses rather than guessing; settings displays the
outcome. This is a conservative filesystem transaction, not a simultaneous
multi-file OS-atomic operation or a defense against arbitrary out-of-game
edits during a commit. Game receipts do not imply external achievements.

## Regression

`ONLY=profile_transfer GODOT=/path/to/godot ./run_all_tests.sh`.
Linux headless F5 with native menu/mouse/keyboard/pad routing, actual chosen
path delivered through the FileDialog selection signal (no operating-system
window in headless mode). Synthetic isolated settings/archive/history and
local receipt fixtures only; EN partial import and RU full import, all
primary and recovery bytes compared before confirm and after cold boot.
OS file write failure by occupying the second temporary file path with a
directory, and interrupted commit after an initial real candidate install,
both verify rollback on a fresh startup (the interrupted candidate snapshot can
be lost; verified originals are sufficient). A lone future journal marker
and its opaque snapshot remain byte-for-byte untouched. Native macOS/Windows picker UX is
not claimed by this headless gate.
