# Wayfinding without colour

There is no extra HUD panel, and no colour filter needs to be enabled.

- **Home:** the little stepped altar has a doorway and stays upright. A separate nib points from the cultist to the actual pit. It still fades in between 13 and 18 m and disappears in the boss fight.
- **Danger:** a triangular, fanged sign over a loose cat means a Tiny Demon is close enough to threaten it. The sign grows and changes from amber to coral when the demon grabs or holds the cat; it doesn't flash. A melee wind-up has two inward teeth, *inside* the existing sector. The rim still describes the real strike. Radial and lunge warnings keep their different footprints.
- **Chosen route:** choosing a tablet stamps it with a split-tail seal. When its cat actually spawns, it wears the same seal beside the translated name. The unchosen tablet gets no stamp. A later fork restores both original engravings before it offers another choice.

All three drawings have dark rims and light inlays. Only the ordinary font label changes with language. The physical gate relief and upright cat badge share a contour, not a string or gameplay ID. None of the signs controls targeting, collision, rewards or damage.

## Regression gate

Run `ONLY=wayfinding_shapes_journey GODOT=/path/to/godot ./run_all_tests.sh` after a normal source import. On Linux the gate uses separate disposable profiles and the configured main scene for EN 800×600 and RU 1280×720. It walks to the seal, waits for a real reservation/spawn, and positions a production Tiny Demon as a late-wave fixture; only an actual AI claim produces the triangle. It checks projected signs and text, and compares 24×24 one-bit masks of their authored polygons with **no** hue, shading or words.

These viewport bounds and masks are headless geometry checks, not GPU captures or a human accessibility study. The existing `enemy_attack_tell_test` verifies actual danger extents/timing, and `second_fork_test` now also checks removing/reapplying the stamp on the opposite gate.
