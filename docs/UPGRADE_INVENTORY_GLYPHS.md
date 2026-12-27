# Roadmap 084 — distinct cult inventory engravings

The original 18 upgrade definition IDs, title/description localization keys,
stats, levels, weights, eligibility and random streams are unchanged. Only two
previously shared **presentation** keys become unique: Lunar Sickle
(`lunar_sickle`) no longer reuses Wide Swing's `arc`, and Bell of the Vow
(`bell_of_the_vow`) no longer reuses Quick Recovery's `hourglass`.

Original vector silhouettes use the same normalized medallion drawing in
the actual level-up cards and earned equipment row. Sword, claw strokes,
running boot, shield-heart, fan, hourglass, paw, splayed hand, cradle, squared
magnet, orbit, sharp bolt, ward, etched grave seal, split fangs, crescent,
incense bowl and bell remain identifiable without rarity hue. The two base
equipment rows use distinct diagonal dagger and hooked staff. The existing
blessing rows keep their text/tooltip and show no stale upgrade mark.

Geometry is scaled with icon size, not thick fixed-pixel strokes. The
subordinate rim is excluded from identification; large silhouette masses
and negative space survive the smallest large-text card. An opaque dark disc
and hue-preserving lightening only if needed ensure at least 4.5:1 contrast
against the disc, including deliberately dark input colors. Card copy, rank
guidance, loading, ownership, focus/input and pause boundaries are untouched.
Equipment merely enumerates what is owned; no new offer draw or grant.

## Gates

- `tests/upgrade_glyph_test.tscn`: validate all 20 known glyphs/aliases,
  every authored polygon triangulable/rim-contained; sample exact normalized
  polygons at 16,18,22,28,40 physical pixels, 4x coverage then binary
  monochrome masks. For each size all 190 distinct pairs must have
  intersection-over-union < .63 and occupied area 6–42%; the common frame
  is excluded. No screenshot claim: this is direct raster geometry
  measurement of the actual authored shapes. Contrast check includes all
  live rarity inks, bright white and three deliberately dark tints.
- `tools/ci/test-upgrade-glyphs.sh`: ordinary configured real F5, seeds 42
  EN / 83 RU, named isolated profiles. Explicit narrow pool of three actual
  eligible cards and XP checkpoint accelerates presentation, with true
  seeded offer selection and actual number keys taking all 18 ranks. All 54
  real visible card cells per locale are measured with large text on 850×480
  and additional normal/large windows 800×600/1280×720. The real pause
  equipment opens every actual row/page (20 glyphs), measures nonoverlap and
  correct owned ID/title/rank, then clears marks on the empty Blessings tab.
  No direct grant or fabricated card; waves alone isolated for repeatability.
  The actual minimum measured card side is 18.18 px, row side 22.31 px, both
  languages. Tests cover down to 16 px conservatively.
- The studio atlas preview is derived from these exact polygons, with 18 px
  grayscale cells enlarged nearest-neighbor for inspection; it is **not**
  captured gameplay or a claim of GPU rendering under a headless runner.
