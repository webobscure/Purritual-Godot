# 042 — Pilgrim's Censer / Кадило путника

The stable ID `pilgrim_censer` now has five real RUN ranks through the ordinary
UpgradeManager and level-up cards (046). Rank one retains the 042 walking contract;
the base SLICE deck and legacy cards' relative weights remain unchanged. No new input button.
The later ranks raise damage, then duration, then radius, then damage again. Existing
embers retain the damage, duration, and footprint of the rank that actually laid them.

## Gameplay contract

- Every 1.0 m of actual voluntary walking lays one ground-fixed ember. The observer
  runs after `move_and_slide`, uses actual resolved horizontal distance, the real
  movement direction and carried/mud speed ceiling, and rejects discontinuities,
  post-dash overspeed, involuntary knockback, impossible chords and stationary input.
  Interrupted unfinished distance is discarded: standing cannot charge the weapon.
- Five retained procedural glyphs at most; oldest replaced first when full. They
  describe the 0.85 m radius with a cool, segmented rim and incense curl; opacity
  fades with the 1.4 s lifetime. No physics Areas or invisible extra damage radius.
- A contact includes the hostile's real body circle. World obstacle footprints
  and the solid layer ray must both be clear from the ember to the target. Nearest
  valid living enemy in HUNT or active boss in BOSS_FIGHT accepts 7 or 4 damage
  respectively through Health. The ember's fixed origin is passed to the target's
  own modifier (including Ruins Sentinel front guard). A rejected wound never
  spends an ember. One accepted hit per ember; at most one accepted hit per target
  per 0.7 seconds from Censer. Cats, player and inactive actors are not candidates.
- Pausing freezes progression, hit gaps and expiry. Control loss, stage transitions,
  death and a new run clear unfinished distance and all marks. The held model is
  separate (044), as are hit-confirmed sound and animation polish (045).

The F5 journey uses fresh EN/RU profiles and the real staged upgrade choice, player
movement, Health, cat capture, pause and replay. It injects an XP threshold and
isolates combat actors solely as fixtures; this does not change ordinary progression.
The focused stage suite exercises real blocked movement, teleport/knockback, the
solid layer, rejected Health hits, Ruinsguard origin and an actual boss transition.
Headless tests do not establish native GPU readability, performance or play balance.
