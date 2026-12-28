# The unbinding
On a genuine victory, the defeated boss loses its seal and becomes an ordinary cat of the corresponding breed. The actual character portrait and its recovered body share a spot in a separate lit 3D chamber. The chamber is purely presentational. The real result, history and bestiary update through the existing terminal path, before the epilogue opens.

| Released encounter | Recovered cat | Closing gesture |
|---|---|---|
| The Great One | Scottish Fold | A folded-ear cat tests its step. |
| The Veiled Oracle | Sphynx | A lean, bare-skinned cat lifts its chin and listens. |
| The Briar Regent | Maine Coon | A tufted, long-coated cat shakes its ruff. |
| The Bengal Huntress | Bengal | A spotted cat follows a drifting mote. |
| The Lunar Guardian | Russian Blue | A silver-blue cat turns its head into the light. |

The interactive cat released back into the clearing keeps that appearance but has the former reward kitten's ordinary behavior and rules. No inventory or progress is granted by the film. Escape, Enter, the button or controller A/B/Start skip it. The scene also ends automatically. Reduced motion uses two fixed framings instead of the tracking shot. R retains its existing restart behavior. Normal and reduced timings are 7.15 and 4.35 seconds.

**Repeatable check:** on a disposable Linux setup, import the project with Godot 4.7.2, then run `GODOT=/path/to/godot bash tools/ci/test-unbinding.sh`. Alternatively select `ONLY=unbinding_journey` in the project regression runner. The driver boots the configured main scene, uses the ordinary seeded roster (2, 17, 4, 1, 0), supplies ritual energy to shorten the hunt, and applies one lethal accepted hit to the real boss. These are fixtures for the result/visual pipeline, not evidence that a human completed five fights or that balance changed. Also checks skip, reduced motion, controller, completion, recap, mid-film restart, pause, duplicate notifications, abandonment, defeat, developer and trial exclusion. The fixture also clicks Pause → Practice Clearing → Start and verifies that a late boss notification in the actual separate practice yard cannot open or record an ending. The boss display is the currently shipped artwork. The ordinary cat is the same in-project C2 rig based on Jonas Dichelle’s CC BY 3.0 source credited in Settings → Credits. New work: post-animation breed proportions and movement, UV-baked Bengal rosettes / Sphynx folds, the stage and lighting. No additional third-party asset, decoder, music track or online dependency. The two pigment maps can be rebuilt with `python3 tools/build_unbinding_masks.py` (NumPy, Pillow, SciPy).
