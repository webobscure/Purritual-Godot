# PURRITUAL

This directory is the root of the standalone PURRITUAL Git repository, a Godot 4.7 GDScript 3D project. Read `AGENTS.md` for the directory layout, coding conventions, and test workflow. Its statement that Git metadata is absent predates repository extraction; this project now has its own `.git`.

## Project boundaries

- Work from this directory, not the former `Catdex/godot-prototype/` path.
- The production TypeScript/Phaser game remains in the separate Catdex repository. Do not import its source or modify it as part of PURRITUAL work.
- `project.godot` and `scenes/world/ritual_clearing.tscn` are the project and main scene.
- Current handoff: read `CLAUDE_HANDOFF.md` first. This checkpoint includes D7-A, the visible player dagger, WARDING PULSE, and the accepted AudioManager exit repair. D10 is an unfinished read-only boss audit: finish its report before proposing new attacks or phases. The old D1-B/D2-B milestone restriction is superseded by this handoff.
- Keep gameplay timing independent of animation; centralize balance in `scripts/core/balance.gd` and scale conversion in `scripts/core/scale.gd`.

## Local commands

Run from the repository root:

```bash
/Applications/Godot.app/Contents/MacOS/Godot --editor --path .
/Applications/Godot.app/Contents/MacOS/Godot --path .
./run_tests.sh res://tests/world_test.tscn
ONLY='enemy|main' ./run_all_tests.sh
./run_all_tests.sh
```

The test runners accept `GODOT=/path/to/Godot`. Prefer focused tests while developing; run the full regression when the change requires it. `npm run dev:renderer` belongs to the separate web project.

## Local state and history

Preserve ignored Godot caches, Blender backups, and `.omc/` state unless the user explicitly requests changes. Never move or delete `~/.claude/projects/` as part of repository maintenance. Earlier Claude sessions may remain associated with the old absolute path; Git extraction does not migrate them.
