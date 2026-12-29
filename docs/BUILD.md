# Desktop test builds

Push to `main`, the default branch, then open
**Actions → PURRITUAL desktop builds → the run for your commit → Artifacts**.
A push with multiple commits builds its final SHA. Manual runs are available under
**Run workflow**. No GitHub Release is created; the public Actions run contains
all three artifacts for **3 days**. GitHub authentication may be required to
download artifacts. Standard GitHub-hosted runners are free for public
repositories, subject to GitHub's applicable service limits. One Ubuntu runner
builds all three; no Apple/Windows runner or personal access token is required.

| Download | How to play |
| --- | --- |
| `PURRITUAL-macOS-universal.zip` | Unzip in Finder, then open the app on Apple silicon or Intel. The app is ad-hoc signed, **not notarized**. A trusted test build may need approval in System Settings → Privacy & Security after the first launch attempt. Don't disable Gatekeeper globally. |
| `PURRITUAL-Windows-x86_64.zip` | Extract the whole folder and launch `PURRITUAL.exe`; keep the PCK (and any bundled DLLs) beside it. Not Authenticode-signed. |
| `PURRITUAL-Linux-x86_64.tar.gz` | Extract with `tar -xzf PURRITUAL-Linux-x86_64.tar.gz` in an empty directory and run `./PURRITUAL`. Keep the PCK next to the executable. |

## What CI checks

The workflow downloads the [official Godot 4.7.2 release](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable),
verifies both SHA-256 digests, and caches just the editor and desktop templates.
It imports a fresh project (no checked-in class cache), exports three release
packages, checks their formats, verifies both Mach-O architectures and the app's
executable permission, then unpacks and boots the distributed Linux game without
the editor or the source tree. Engine errors and timeouts fail the run before
publishing artifacts.

The archive verifier reads the actual compressed archives, checks Linux ELF and
Windows PE32+ x86_64 executable headers, both inner executable slices of the
macOS universal app, and the matching PCK placement. It validates the stored
PCK directory, limits, every entry digest, required remaps and absence of
test/source tools. Both compiled script manifests and complete PCK bytes must match
across all platforms: the Linux gameplay and asset checks cover only that exact pack.
The build output contains each package SHA-256 in `SHA256SUMS` and the
machine-readable `archive-verification.json` (exact archive/executable/PCK
digests, architectures and resource counts). The separate `asset-license-audit.json`
records each actual logical asset, imported resource digest and documented source basis;
unknown entries fail audit before package publication. See [Credits and distribution
provenance](CREDITS_LICENSE_AUDIT.md).

After the native Linux executable boots, an external QA script mounts the
**extracted, distributed PCK** in an empty directory using the pinned same-version
Godot host (no game source or embedded test backdoor). It opens the actual title and its language settings, starts Play through the first-view prologue, and exercises a real
Shift dash and movement, Escape pause with frozen cooldown, actual Settings
copy-report, offline credits and all bundled engine-license notices, and language selection, and a fresh second launch which must read
the saved Russian setting; it returns to English and resumes. Any assertion
failure, engine error, timeout or missing success marker fails packaging.
This is packaged-content input verification, separate from the native
executable startup check; neither is a rendered-frame/GPU test or a claim that
Windows/macOS executables have run. The developer regression suite remains
`run_all_tests.sh`.

Verify already downloaded archives (all three in a directory):
```bash
python3 tools/ci/verify-desktop-archives.py ./downloads --report ./archive-verification.json
```
For known archives, add `--expected-sha SHA.json`, where SHA.json is a map
from each exact archive filename to its known SHA-256 digest. Optional parser
negative tests mutate copies in memory rather than altering the downloads:
`python3 tools/ci/test-archive-verifier.py ./downloads`.

CI also boots a copy of the imported project with both the pilgrim-map and ritual-route classes
removed from Godot's generated class index (the cache that Project Manager Run may reuse
after a Git pull). New runtime script dependencies should use explicit path
preloads, especially in the main scene and autoloads; do not rely on a newly
indexed `class_name` being available before an editor scan. If the editor has not
imported new assets, open the project in Edit mode and wait for import before F5.

## Runtime files

`tools/ci/runtime.sparse` is the input to Git's **non-cone sparse checkout**.
It keeps test scenes, archived models, Blender sources and review captures out
of both the checkout and the package. Runtime shaders and gameplay code are
included, as are seven runtime dependencies under `scripts/dev` (six Feral
scripts and their shared `EnemyConceptView` material provider), current cat
assets and dynamically selected Feral variants. Add new runtime asset families,
import settings and global-class dependencies to the manifest when they fall
outside these paths. Exercise constructed `load()` paths in an exported build.
Literal `res://` references to absent scripts/scenes/models/textures also fail preflight.

For a local build on x86_64 Linux, use a **new disposable checkout**; do not
sparsify your working project. From an existing clone, the following uses only
local Git objects unless that clone is itself partial:

```bash
src=$(git rev-parse --show-toplevel)
work=$(mktemp -d)
git clone --local --no-checkout "$src" "$work/game"
git -C "$work/game" sparse-checkout set --no-cone --stdin < "$src/tools/ci/runtime.sparse"
git -C "$work/game" checkout --detach "$(git -C "$src" rev-parse HEAD)"
export XDG_DATA_HOME="$work/toolchain"
bash "$work/game/tools/ci/install-godot.sh"
GODOT="$XDG_DATA_HOME/bin/godot" bash "$work/game/tools/ci/export-desktop.sh" "$work/packages"
```

[Godot command-line exports](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html#exporting)
· [Godot macOS export and signing](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_macos.html)

### Local bug-report card

Choose **Pause → Settings → Copy run report** during play, or **Run recap → Copy run report** after the ritual. Paste the resulting line into a report yourself. The package version is the first 12 hexadecimal characters of its Git commit; an unstamped development checkout uses `source-unversioned`, not a release SHA. The five fields are game-only: version, seed, run mode, the district under the player, and level phase. A terminal card freezes those values at victory or defeat, even if the epilogue moves the player. The line uses the same IDs in English and Russian. Nothing is sent; on backends without clipboard support the line is selectable instead.
