# PURRITUAL — backlog

Future tasks, agreed but not scheduled. Each needs its own go-ahead before work starts.

## D11-UI-POLISH (after D11-UI, `9ac9350`)

Follow-ups from the visual review of the grimoire selection cards
(`scripts/ui/ritual_card.gd`, `level_up_screen.gd`, `blessing_screen.gd`):

1. Improve upgrade icon recognizability (`scripts/ui/upgrade_icon.gd`).
2. Refine spacing inside regular upgrade cards.
3. Improve contrast of keyboard hints.
4. Improve typography for long Blessing descriptions.

## D12-CARRY-POLISH (low priority, after D12-B3.1)

Follow-up from the visual review of the two-handed carry (approved;
`docs/reports/D12-B3.1-CULTIST-CARRY-POLISH.md`). Do not redesign the rig or the carry pose
for it.

1. From the front, the carried cat reads slightly too vertical. Its `carried` clip is a
   standing pose with dangling legs, held in the hands by `PlayerView.hold()`. Possible
   cheap fixes: a small visual-only pitch or roll of the held cat (`HOLD_YAW`/basis in
   `PlayerView.hold_transform()`), or a dedicated cradled clip for the cat.
