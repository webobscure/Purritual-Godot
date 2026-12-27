# Honest boss terrain preferences (070)

In the regular RUN pause → Field Bestiary → Divinities book, a **seen, released** boss's folio displays its favoured omen terrain and the explicit note **More likely, never guaranteed** (EN/RU). It uses the actual released `BossRoster.definition(id).zones`, translated with the same district legend as the Pilgrim Map. The old name, engraving, lore, tactical hint and defeated stamp remain. It intentionally does not announce a current prediction, reveal a sealed boss or unchosen route, store a last-seen district, or claim that a single encounter was caused by its terrain. Both new labels' text and visibility are cleared on sealed pages, other shelves and non-recording previews. The actual pause page measures its wrapped labels and keeps the existing cat/adversary layouts.

This describes a preference in the existing weighted selector, not a new mechanic: matching either declared route OR district of the player's accepted omen gives weight 2 instead of 1; matching both is not weight 4. Every other released god still has positive weight. No change to the roster, selection, RNG streams, discovery, save format, profile facts, or rewards. A seen V1 archive can derive current released preferences without saving a new fact or replaying an encounter.

## Fixed-seed audit

The actual selector matched 9,216 independently calculated single-draw choices (1,024 seeds × nine contexts). Each context tested retained all five outcomes; each favoured group was more common than against the paired neutral seeds. Some examples, in the stable sorted roster order:

| Context | Bengal | Regent | Great One | Lunar | Oracle | Results not matching either affinity |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Neutral | 186 | 215 | 203 | 214 | 206 | — |
| Hearth / Forest | 249 | 271 | 246 | 135 | 123 | 258 |
| Hearth / Swamp | 172 | 150 | 328 | 194 | 180 | 696 |
| Whisper / Graveyard | 172 | 150 | 155 | 173 | 374 | 650 |
| Whisper / Ruins | 165 | 158 | 159 | 285 | 257 | 482 |

These are measured counts on the stated seeds, not promised results for a particular player. The test verifies both the existing private one-draw stream and untouched unrelated/persistent streams. The actual first-omen plan identifies two deterministic cases: seed 2, Whisper/Ruins, neutral Great One → favoured Lunar Guardian; seed 6, Hearth/Swamp, neutral Great One → unexpected Bengal Huntress (she favours Forest). The real F5 journey physically approaches and holds those offered gates, then uses a meter-only completion fixture to invoke the normal summon. The actual unforced released boss records its genuine encounter. Both previously unencountered new boss folios start sealed in each isolated V1 profile; the historical old folios are pre-existing V1 facts, not synthetic new encounters. Unknown V1 keys and old marks survive the actual new receipt, preview and R restart. The opened shipping book measures 800×600/850×480/1280×720 in normal and large text and checks live locale refresh and sealed suppression. Headless checks are not a native GPU screenshot or human usability review.
