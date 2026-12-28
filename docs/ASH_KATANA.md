# The ash katana / Пепельная катана

**EN.** The ash katana is an ultra-rare find in a single ordinary hunt, never starting equipment. A defeated normal wave enemy may leave a silver blade with a bronze guard inside a pale seal. Step up with both hands free and press Interact to take it; walking past leaves your dagger alone. It replaces the melee primary for manual clicks and automatic swings. Your ritual staff is unchanged. Switch either way in Pause → Equipment → Weapons. A new run starts with the dagger again.

**RU.** Пепельная катана может выпасть из обычного врага во время охоты. Увидишь клинок в светлом кольце: подойди без кота в руках и нажми кнопку взаимодействия. Если пройти мимо, кинжал останется у тебя. Катана заменяет основной клинок для ЛКМ и автоатаки; посох остаётся во второй руке. Переключать клинки можно в меню паузы: «Снаряжение» → «Оружие». В следующем забеге снова начнёшь с кинжалом.

## Eligibility and chance

The native wave director tags admitted enemies before their spawn event. Only an observed real death in the live, ordinary clearing's HUNT with positive XP can roll. Clear/relocation, boss, bell summons, practice, dev/trial and explicit spawner fixtures do not qualify. The roll belongs to **(run seed, separate loot tag, stable enemy serial)**, not kill order. It does not consume any wave, offer, XP, cat or visual RNG. If a thin enemy dies inside registered scenery, the seal takes the nearest clear ring, toward the pilgrim first, instead of trapping an ultra-rare find in stone. Chance per eligible enemy: **1/2,000 (0.05%)**; cap one physical relic per run, even if ignored. It isn't in the upgrade deck, bestiary species pool or persisted profile.

10,000 sequential seeds, actual Godot production RNG and first-find guard:

| Eligible enemies defeated | 11 | 20 | 25 | 50 | 100 | 200 |
|---|---:|---:|---:|---:|---:|---:|
| Runs with at least one drop | 57 | 103 | 123 | 249 | 493 | 970 |
| Measured % | 0.57 | 1.03 | 1.23 | 2.49 | 4.93 | 9.70 |

For comparison the independent-roll model is `1 − (1 − 1/2000)^n`; 100 eligible kills gives 4.88%. A short, repeatable real F5 early-hunt pilot (physical movement, cast, autoattack, first XP card, standard HP/waves, no dodge or immune fixtures) died after 11, 11 and 20 ordinary kills at 26.99, 26.50 and 39.60 hunt seconds for seeds 111, 222, 333. These are **three short combat-seeking runs, not a population-wide human kill-count estimate**. A long player hunt can see significantly more opportunities; there is no pity guarantee.

## Tradeoff

Same base reach (1.92 m) and no free second attacks, no extra invulnerability, no carry/dash/staff buff. Existing melee synergies and real enemy mitigation still apply. The click priority, hit-per-target gate and committed cooldown are shared. Damage per hit ×1.75; cooldown ×1.60; wind-up 130 ms instead of 70; sweep width set by 92° instead of 110°. Baseline: dagger 12 at 2.2/s, katana 21 at 1.375/s. Longer gaps and a narrower coverage make a miss cost more. Only the player's primary slot changes; existing extra armament damage is not multiplied.

**Measured HP, not just tooltip arithmetic.** Four matched-build, 600-physics-tick melee comparisons at 60 Hz. Each pair uses the same real hostile Health and player; the stationary target's HP/pose and the build/ranks are controlled fixtures. No damage injected to obtain these DPS samples. First attacks are ready; this is a sustained single-target test, not a promise about human play or boss TTK.

| Same upgrades with either primary | Dagger hits × damage = HP | Katana hits × damage = HP | Difference |
|---|---:|---:|---:|
| None | 22 × 12 = 264 | 14 × 21 = 294 | +11.4% |
| Frenzy III | 29 × 12 = 348 | 18 × 21 = 378 | +8.6% |
| Frenzy III + Ritual Strength III | 29 × 17 = 493 | 18 × 30 = 540 | +9.5% |
| Frenzy III + Ritual Strength V | 29 × 21 = 609 | 18 × 37 = 666 | +9.4% |

## Reproduce

From an imported runtime checkout plus tests, with the pinned Godot 4.7.2 editor, run:

```sh
GODOT=/path/to/godot ONLY='ash_katana_' bash run_all_tests.sh
```

The EN/RU F5 journey waits for normal timer-driven wave actors. It only stages their positions for repeatable aiming. A real left-click kills the first, the actual drop appears in the world, physical Interact equips it, another real left-click changes a second hostile's HP, Equipment switches back, and R starts clean. Seed 1016's first eligible serial is a known winning roll; 1017 is a negative control. Optional `--katana-cohort` in the same disposable journey runs the observational two-minute-or-death pilot from any explicit seed; `--katana-capture` on a disposable visible display takes additional native game and inspection-camera frames. No player or developer item-grant command ships.
