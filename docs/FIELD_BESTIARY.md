# The Field Bestiary
During regular play press **Esc → BESTIARY**. Choose a chapter, then a folio.
**Tab / Shift+Tab / Enter** and mouse work throughout. **Esc** returns to the
same pause menu, focused on BESTIARY; a second Esc resumes. The book adds no
HUD pings and owns no additional pause reason.

## Which creatures and what counts
The catalog indexes CatRegistry.spawnable(), EnemyRegistry.all() and the actual
RUN boss scenes. The 12 entries are five familiars (normal, fat, black,
ghost, golden), four hunt adversaries (shadow creature / Ash Feral, fast
shadow, skeleton cultist, tiny demon) and three divinities (Great One, Veiled Oracle and Briar Regent). A prototype model, the
victory kitten or an unimplemented 2D species is not a new collectible.
Undiscovered pages reveal chapter/folio number only. Captures/offerings are
independent: a spectral offering need not be a hand-capture.

* **Encountered:** a visible actor within the active game camera's frustum
  during HUNT, sampled on game time every 0.35 seconds (not an occlusion/raycast
  promise). A god is encountered when its own actual fight opens. A
  confirmed terminal interaction can independently establish an encounter.
* **Caught:** the player catch event on the actual cat in CAPTURED; not a miss,
  a mere approach, a steal, or a ritual leash claim.
* **Offered:** the consumed cat's identity and species match the current run's
  already-recorded manual/spectral offering receipt. A receipt replay, a throw
  outside the pit and duplicate deliveries grant nothing.
* **Defeated:** an enemy emits its death with zero HP; cleanup, retreat and
  an altar pull are not kills. A boss defeat requires VICTORY and zero HP on that specific boss.

Marks are first facts, **not kill/encounter totals**. Repeating an event or
restarting cannot double-count them. Collection has no effect on run RNG,
stats, spawns, rewards or balance. Developer mode, SLICE, experimental route launches, non-main scenes and
unconfigured headless runs do not read/write the real archive.

## Save and future achievements
Local file: `user://field_bestiary.json`, version 1. Keys are stable
`cat/<registry-id>`, `enemy/<registry-id>`, `boss/great_one`, `boss/veiled_oracle`, and `boss/briar_regent`. Each integer
has bit 1 encountered, 2 caught, 4 offered, 8 defeated; only category-legal
bits are accepted. Names, UI positions, translations and cosmetics are not
identifiers. The writer validates staged JSON, keeps the previous good save
in .bak, and retains a malformed primary in .corrupt on recovery. Unknown
newer schema versions are left untouched. If local writes fail, the game
remains playable and the book reports that new progress is in memory only.

`profile.milestones()` is a **read-only, idempotent reconciliation snapshot**;
a future Steam adapter may query it on sign-in/load and subscribe to
`profile.checkpoint_saved(earned_api_names)` for subsequent durable changes.
These explicit API names are reserved locally, not registered with Steam:

| Stable API name | Required facts (frozen v1 cohort) |
| --- | --- |
| FIELD_ARCHIVIST_V1 | Encounter all 10 original entries (no Oracle or Regent required) |
| FIELD_FIVE_OFFERINGS_V1 | Offer each of the five current cat species |
| FIELD_FOUR_ADVERSARIES_V1 | Defeat each of the four current hunt enemies |
| FIELD_GODFALL_V1 | Defeat The Great One |

The Oracle and the Regent each have their own folio. Defeating either cannot stamp the Great One or grant Godfall v1. Adding future species does not revoke the v1 milestones. No Steamworks SDK,
App ID, cloud save, account, network or analytics integration is included.

## Regression
`./run_tests.sh res://tests/field_bestiary_test.tscn` starts the real game
scene, uses a disposable, headless-only `user://bestiary_test_*.json` fixture,
and covers saved facts, corrupt/forward-version recovery, actual capture/pit/
death/boss events, menu input, restart persistence and four desktop sizes.
