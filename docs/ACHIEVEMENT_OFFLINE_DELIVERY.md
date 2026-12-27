# Achievement delivery (078): offline outbox

This is the delivery layer, not a way to earn achievements. The game still
records the actual archive facts (V1 and V2). The genuine scene recorder
attaches the observer to the already-persisted profile and listens to both
checkpoint signals. It reads `Profile.durable_milestones()` rather than trusting
signal arguments. Dirty/missing/failed archive writes, browsing, forged signal
payloads, unrecorded actions, SLICE, experiments, practice, dev mode and default
headless tests cannot create a new deliverable achievement. Startup reconciles
previously persisted achievements, including the frozen four V1 keys, without
re-awarding or moving them.

## Explicitly offline

There is no Steam integration, SDK, API key, account or network in this step.
`delivery_adapter.gd` defines the backend contract: return `OK` only when the
stable API name is durably accepted, including an earlier acceptance of that
same name. A backend must be idempotent by that name. Failure leaves it queued.

The shipped simulator is `local_preview_v1`. Its receipts are **not Steam
unlocks**. The backend name is part of the queue and receipt format; an eventual
real platform adapter needs its own namespace/path and must not reuse simulator
acknowledgements. There is no new in-game notification/button or translation
needed; archive presentation is unchanged by delivery.

## Two separate versioned files

- `user://achievement_delivery.json`: V1 queue, explicit `backend`, ordered
  unique `pending` and `acknowledged` ID lists, never overlapping.
- `user://achievement_local_sink.json`: V1 simulator receipt, explicit `backend`,
  unique `accepted` IDs. Kept independently from the queue, so replay is safe
  when the fake backend accepted the achievement just before the queue's
  acknowledgement write failed or the process exited.

The two files use the common bounded, checked profile transaction from 074:
validated bytes, previous good backup, atomic install and stale-writer guard.
Unknown schema/backend/IDs or newer/blocked file copies fail closed, never
rewritten to an older format. Known corrupt primary with a verified previous
copy can recover; reconciliation restores any missing legitimate new keys.
The seven allowed IDs are the fixed V1 and V2 API names, not localized labels.
An empty profile does not create either file. Test-only paths are derived from
the test archive name, not the real player files.

Event flow: durable archive checkpoint -> enqueue durable receipt -> local
adapter accepts exact ID -> durable queue acknowledgement. Failure of enqueue
cannot invoke the adapter. Failure/exit between the final two steps replays
the same name; the local sink checks its own durable receipt first. The scene
retries a bounded batch no more often than every 8 seconds of allowed, pausable
scene time, as well as startup reconciliation after a new scene/process.
Pending work is never dropped on restart. No gameplay RNG, damage, loot or
unlock effects are changed. This is asynchronous with respect to future game
launches, but the small local disk transactions themselves are synchronous.

## Tests

`tests/achievement_delivery_test.tscn` tests durable write ordering, duplicate
requests, transient failure, restart, the accepted-but-unacknowledged crash
window, stale concurrent writers, protected/future files, exact verified
recovery, invalid names/backend, and the real Profile's failed-versus-durable
checkpoint boundary. It uses isolated test-specific names and never writes the
actual player files.

`tools/ci/test-achievement-delivery.sh` boots the real F5 main scene in both
English and Russian (independent disposable profiles). Four pre-existing boss
facts and three pre-existing visited districts are explicit fixture records;
the final district is recorded by genuine resolved player movement and the
final pantheon member by the actual ordinary seeded summon and Health defeat.
The adapter is deliberately blocked, yielding authentic pending V1/V2 keys.
A separate Godot process on the same disposable profile leaves the archive
unchanged, replays the outbox and records exactly one local acceptance per ID;
a physical R restart and trial negative control prove no duplicate or false
unlock. No network service is contacted in either test.
