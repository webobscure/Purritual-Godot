# Packaged run report reproduction (093)

This diagnostic replays a recorded control stream against **an immutable,
already-exported Linux desktop archive's PCK**. It uses the official pinned
Godot **editor** binary as an external headless host because the native release
executable does not expose the editor's external GDScript runner. It does not
read a source checkout's resources, build a replacement package, modify the
PCK, embed a test entry point, or claim to automate the native release
executable's graphical UI. Native archive structure and boot are independently
checked by the archive smoke gate.

```sh
GODOT=/path/to/pinned/Godot tools/ci/test-packaged-run-report.sh \
  /path/to/PURRITUAL-Linux-x86_64.tar.gz /new/path/to/evidence
```

The runner extracts only the archive's single `PURRITUAL.pck` member, verifies
archive, pack and input hashes, and starts the packed project's configured
clearing scene twice, using the same fixed window, seed, fixed simulation tick
rate, and two completely fresh temporary profiles/empty working directories.
No actual player's profile, credentials, network or platform achievement
adapter is used.

The first run's controller reads the real terrain and actors to navigate;
the only simulated controls are movement Input actions, actual E presses,
normal UI clicks/ESC, and the explicit developer fixture described below.
The second run applies the immutable input tape on the same simulation-frame
indices without reading actor positions to choose the next action. Both runs
capture actual cat birth/capture/throw/accepted offering events, the actual
level-state and boss-spawn events, and the report shown after clicking the real
Settings **Copy run report** button. Since headless has no clipboard, the
report's shipped selected-text fallback is verified. Reports contain only the
game's stable version, seed, mode, district and phase fields.

This is a **shortened developer diagnostic**, not a natural whole-length run
or a win/defeat test: the existing shipped `--dev` launch mode suppresses
first-run guide and achievement recording, F1 opens the developer overlay, K
clears enemies when needed, and F2 is pressed 15 times **between two genuine
timer-born Normal Cat manual deliveries**. The first accepted offering brings
energy to 3, F2 contributes 150 without adding any offering, and the last
accepted E-thrown cat brings it from 153 to the true cap 155 (raw 3, credited 2).
There is no F3, boss override, visual teleport, forced cat, direct health
write, forced level state, or fabricated receipt. The final ritual naturally
emits the summon and fight states, and a real actor is observed.

The result comparison excludes process-specific instance IDs, real elapsed
milliseconds and graphics data. It requires the complete semantic event
sequence, receipt identities/amounts, boss ID and both actual report lines to
match byte-for-byte; the exact input tape is preserved. This demonstrates
repeatability on the same package and pinned test host, **not** identical
simulation frames across hardware or platforms. The runner exits nonzero
for runtime errors/warnings, failed observations, missing output, hash changes
or differing semantic results. Archive smoke must still independently exercise
actual release executables on their relevant systems.
