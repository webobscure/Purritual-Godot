# PURRITUAL — playtest build / getting started (EN)

1. Choose the archive for your platform: Windows x86_64, Linux x86_64 or universal macOS (Intel and Apple Silicon).
2. Check the downloaded archive SHA256 against `BUILD.json` and `SHA256SUMS.txt` in this kit. Windows PowerShell: `Get-FileHash .\PURRITUAL-Windows-x86_64.zip -Algorithm SHA256`; macOS: `shasum -a 256 PURRITUAL-macOS-universal.zip`; Linux: `sha256sum PURRITUAL-Linux-x86_64.tar.gz`. If it differs, download again; do not run an unknown modified file.
3. Extract the entire archive into its own folder. On Windows run `PURRITUAL.exe` with its `.pck` alongside. On Linux run `./PURRITUAL` from the extracted folder (restore the executable bit only on the verified file if needed). On macOS open `PURRITUAL.app`. This is a test build, not a claim of notarization; if the operating system warns, verify the file and use its ordinary per-app opening flow only if you trust it; do not disable system security. No Godot editor, experimental flags, game account or network is required.
4. During an ordinary hunt, Esc → Settings → “Copy run report”, or Tab on a completed run → “Copy run report”. `version=` should match `version_prefix` in `BUILD.json`; seed/district/phase help reproduce issues. Nothing is sent automatically.
5. Follow `PLAYTEST_EN.md` and fill in `FEEDBACK.txt`, then send it manually. Do not include personal data.

All three platforms are built and their archive structure verified; native Windows/macOS play requires the corresponding machine. See the current build's testing notes for exact checks and limitations.
