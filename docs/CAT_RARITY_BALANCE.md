# 060 — Rarities without a dead end

This step adds regression coverage, not another rarity table or catch mechanic. The existing RUN target is 155, cap is 11, and ordinary timer interval is 5.2 s. The practice slice stays separate. Normal remains a Common worth 3, with no sacrifice effect/bonus, no unique exclusion or native-region requirement. Every deficit from 1 to 155 can be covered by `ceil(deficit / 3)` Normal offerings (52 from an empty altar). The final accepted offering credits only the room remaining in the actual pit. This is an energy-economy result, **not** a promise of survival, a particular spawn, a guaranteed route, or a full 52-cat uninterrupted human playthrough.

## Probability checks

`cat_rarity_balance_test` computes the unconditional per-kind probability independently of the two runtime rolls: rarity weight × eligible kind weight / all eligible weights in that rarity, normalized across the released kinds. Dormant species still occupy their original denominator. Test uses actual CatRegistry.pick, four deterministic seeds (14/31/42/83), six territory inputs (four districts, clearing and unknown), three stages (0%, 50%, 99%), and Luck 0 / 0.5. There are 4,000 draws for each of the 36 combinations (144,000 total); the complete test prints both expected and observed percentages for all seven released species. Four generated map centre/clearing lookups verify actual territory IDs. The Mushroom Cat is eligible only in swamp; no locked/dormant kind is observed.

Expected / observed **Normal** share with baseline Luck 0, in percent:

| District | Early | Mid | Late |
| --- | ---: | ---: | ---: |
| Forest | 76.29 / 75.20 | 69.64 / 68.65 | 64.15 / 62.80 |
| Swamp | 61.74 / 60.27 | 54.53 / 52.50 | 48.92 / 47.48 |
| Graveyard | 68.59 / 67.58 | 61.40 / 60.10 | 55.68 / 53.83 |
| Ruins | 73.44 / 72.47 | 65.63 / 64.28 | 59.44 / 57.83 |

Across the tested combinations including Luck +0.5, the smallest expected Normal share is 38.48% (late swamp; observed 36.70%), and the smallest expected Common + Uncommon share is 70.64% (late ruins; observed 69.92%). All released-kind observations matched the independent expectation to within 3.062 standard deviations. The practical regression diagnostic checks Normal > 1/3 and Common + Uncommon > 65% analytically; it does not prescribe a rebalance. In particular, a speculative initial Normal > 40% diagnostic was stricter than the actual established late-swamp distribution, not evidence of a dead end. No odds or old tests were changed.

## Real F5 and explicit stage checkpoints

`tools/ci/test-normal-ritual.sh` uses configured F5, EN seed 14 / RU seed 31, separate disposable profiles and the real ordinary timer. The diagnostic driver reads the terrain and nearest available Normal but steers only through ordinary player inputs; it never creates/removes/relocates a cat, teleports the player, changes HP, selects rare offerings, or edits a draw/seed. Enemies are isolated after HUNT, so the journey is not a wave-balance proof. Both runs leave the optional route unchosen: the first ten live ordinary slots fill, and after another six game seconds no extra cat has been added and the marked-cat slot remains reserved.

Each journey accepts seven actual timer-born Normal cats, through real E capture, carrying, real E ballistic throw and exactly one manual receipt with the same serial. Two early offerings generate 6 energy. **Test-only checkpoint** uses the actual non-offering `pit.add_energy` path to jump 6 → 77 without fabricating a ledger event or receipt. Two mid offerings reach 83. Second checkpoint 83 → 148. Three late offerings reach 151, 154 and finally 155; the last raw value 3 contributes only 1 actual energy. Ledger has exactly 7 actual deliveries and closes; 19 actual credit plus 136 fixture credit. Any mandatory blessing is answered through the actual menu, deliberately selecting a blessing that does not alter Normal capture or energy (no snare, no general-purpose Normal-capture modifier or energy bonus); stock stats remain unchanged. Actual BOSS_SUMMON is required.

The unchanged expanded-pilgrimage regression additionally exercises real marked normal quarry/capture/throw over connected districts, the full 11-cat remote cap fixture, quiet/offscreen Normal-only migration (same serial/kind/RNG/event count, no result or energy), pause freezing, available-local-cat suppression, and the distant marked reservation consuming only its retained slot. Both finite near-seal chapters always offer a Normal or Fat, instead of requiring a rare quarry; the four seed maps check legal offered kinds and candidates. This does not promise that every future random capped population contains a Normal. The existing refuge tests keep their physical mouth/rest/exit and obstruction/stall fallback proof. A normal cat is not removed or awarded by the refuge; the real catch and offering remain separate.

These checks are part of `run_all_tests.sh`: `cat_rarity_balance_test` plus Linux `normal_ritual_journey`. Existing expanded, marked route and refuge regressions remain intact.
