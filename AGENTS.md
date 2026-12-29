# Repository Guidelines

## Project Structure & Module Organization
PURRITUAL is an isolated Godot 4.7 3D prototype using GDScript, with no third-party addons or C# dependencies.

- `project.godot` defines autoloads and the main scene, `scenes/ui/title_menu.tscn`; Play enters `scenes/world/ritual_clearing.tscn`.
- `scripts/` groups gameplay by domain: `core/`, `player/`, `cat/`, `combat/`, `ritual/`, `progression/`, and others. Presentation code lives in `presentation/`.
- `scenes/` contains world, entity, and development scenes; `shaders/` contains rendering code.
- `tests/` contains standalone regression scenes and their GDScript drivers.
- `assets/models/` stores Blender sources, exported GLBs, and review images. `tools/` contains Blender Python tooling; `docs/` documents rigs, migration decisions, and technical debt.

## Build, Test, and Development Commands
Run commands from this directory. Examples assume `godot` is on `PATH`; the test scripts otherwise default to the macOS Godot application binary. Set `GODOT=/path/to/Godot` to override it.

- `godot --editor --path .` opens the editor; press **F5** to play.
- `godot --path .` runs the configured main scene.
- `godot --headless --path . --import` refreshes imported assets after model exports.
- `./run_tests.sh res://tests/world_test.tscn` runs one headless suite.
- `./run_all_tests.sh` runs all regression gates and the main-scene smoke check.
- `ONLY='enemy|main' ./run_all_tests.sh` selects suites by scene-name regex.

Desktop export presets are included; see `docs/BUILD.md` for the runtime-only checkout, local packaging, and GitHub Actions downloads.

## Coding Style & Naming Conventions
Follow existing GDScript: tabs for indentation, explicit types where useful, `snake_case` files/functions/variables, `PascalCase` classes/nodes, and `UPPER_SNAKE_CASE` constants. Prefix private implementation members with `_`. No formatter or linter configuration is present.

Keep balance values in `scripts/core/balance.gd` and pixel-to-metre conversion in `scale.gd`. Gameplay timing and damage must remain independent of visual animation progress. Preserve isolation from the production Phaser project.

## Testing Guidelines
Tests use custom scene-based checks, without an external framework or numeric coverage target. Add paired `<feature>_test.gd` and `<feature>_test.tscn` files; register new suites in `run_all_tests.sh`. Follow existing `checks:`/`RESULT:` output and use `TestExit.quit` with a nonzero failure status. Run focused suites during development and the full regression before review.

## Commit & Pull Request Guidelines
This standalone project has its own Git history. Use concise imperative subjects describing one focused change. Use `fix/` or `feature/` for new branches; never create `codex/` branches. PR descriptions should explain behavior changes, list validation commands and results, link relevant issues, and include screenshots or clips for visual changes. Exclude generated `.godot/`, `.omc/`, `*.blend1`, and `__pycache__/` files.

## Player-facing text: English **and** Russian
Every player-facing addition ships in both languages in the same commit, including new
weapons, item ranks, enemies, tutorials, world signs, reward feedback and settings. See
[the localization guide](docs/LOCALIZATION.md). Keep save IDs, event payloads, debug
output and controls stable. Run `python3 tools/ci/check-localization.py` and the
`localization_test` regression; do not rely on an English fallback as a translation.

## Audio and video work
For combat sound, Russian/English narration, boss-arena flicker, or trailer edits, start with the [media assignment and acceptance checks](docs/AUDIO_VIDEO_HANDOFF.md). Keep gameplay authoritative; deliver the tested change and bilingual media for review, not automatic publication.
