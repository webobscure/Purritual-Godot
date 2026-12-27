# 099 — Credits and distribution provenance / Авторы и состав дистрибутива

## Player-facing notices

Pause → Settings → **Credits** / Пауза → Настройки → **Авторы**. The existing final Settings row is split horizontally rather than adding menu height. A separate offline folio has two localized tabs: game assets and Godot/bundled libraries. Read-only wrapped selectable text, page-up/down, keyboard/pad/mouse, explicit copy (truthful select-all fallback when the display has no clipboard) and Back return to the same Settings button and one existing pause. No website is opened, no profile text is read/copied, no network/telemetry, no extra gameplay pause, and no clipboard write except the explicit Copy action. The notice uses the actual running engine's `Engine.get_license_text()`, `Engine.get_copyright_info()` and `Engine.get_license_info()` to preserve MIT/Expat, every reported copyright/file-pattern group and each complete bundled license text verbatim. UI labels and project narrative are EN/RU; legal text remains original.

## Ordinary cat — confirmed corroboration and remaining source record

**Credit:** “Rigged and animated Cat” by **Jonas Dichelle (JonasDichelle)**, Blend Swap #86110; **Creative Commons Attribution 3.0**. Original listed URL: <http://www.blendswap.com/blends/view/86110>. Current corroborating listing: <https://blendswap.com/blend/18519>. License deed: <https://creativecommons.org/licenses/by/3.0/>. Credit includes modification and no-endorsement notice; no rights are asserted over the original creator's work beyond that reported license.

Evidence available on 27 December 2026:

- The tracked [source license record](../assets/models/cats/c2_cat/LICENSE_NOTES.md), read by repository connector (blob `c04b5fb1d916e7ff9f8e205d834fe8504c257fa1`), records `86110 - LICENSE.html` inside the original ZIP as the title, old URL, upload timestamp 2016-09-28, Blender 2.77/Cycles, and CC BY 3.0. It records the unchanged original `cat.blend` as 27,746,776 bytes, SHA-256 `fda4b80f1a06e67a1cc04396b858085faa5cd9742f28d9bde9837aaeab2727fa`. It documents the old listing's 404 in October and the original uploader's Skater Cat film/video ID `dsc3bmn9UdI`, whose channel is JonasDichelle.
- The current [Blend Swap listing #18519](https://blendswap.com/blend/18519) matches the **exact title and film/video ID** and names the uploader JonasDichelle. The independent published [2018 engine-development article](https://skrolli.fi/content/uploads/2018/12/Pelimoottori_harrastusprojektina_Skrolli20184.html) identifies the old #86110 URL, Jonas Dichelle and CC BY 3.0. These corroborate the historical repo record strongly; the old/new pages are retained as distinct links rather than silently replacing the old identifier. This is not a new download or contact of the author.
- The original license HTML/ZIP are **not present** in the inspected cloud runtime tree or package. We do not recreate or claim to possess that original evidence. The owner should retain/provide the original `86110 - LICENSE.html` (and source ZIP or identity confirmation if needed) in the source-asset records before commercial distribution. The original source itself need not ship inside the game PCK. No claim of independent legal clearance, endorsement, or blanket permission for every original asset is made.

The earlier D5 notes saying uploader verification/credit had not been completed describe the historical October state. The live credits and corroborated links now address the visible attribution/modification issue, but the missing original license record remains a material release-provenance concern. No Steam publication or external contact was made.

Modifications are explicitly noted: evaluated/baked clean rig, re-keyed and new animation clips, source geometry re-proportioned, source zone mask and shader materials, Fat morph, variants, Orange mask, the seven-type grounded anatomical target/face-detail adaptation and smaller feline eyes. No original blend source or source video was included, downloaded anew, or changed by this pass.

## Asset inventory / Основания использования

`tools/ci/audit-packed-assets.py` first invokes the independently verified PCK v4 structural parser (checks all paths/extents/MD5/remaps), then inventories **actual logical assets and their imported payload SHA-256s**. Exact allowlist and basis are explicit; any unknown/missing logical or orphan generated imported asset fails until reviewed. The known source basis refers to recorded project authorship/build provenance, **not an independent guarantee** of ownership. All engine/library notices are exposed in-game; selected system fonts are not redistributed. The source-code, generated geometry, shaders and UI glyphs are project-created code/native art per the recorded build pipelines.

| Actual packed logical assets | Recorded basis |
| --- | --- |
| C2 cat GLB + initial calico zone-mask PNG | Original source derivative, CC BY 3.0, Jonas Dichelle, on-screen attribution; missing source license HTML noted above. |
| Orange tabby mask + ritual feline detail atlas | Original project-generated UV art, applied to the inherited C2 model's UV layout; credited as modifications of that derivative, not stand-alone third-party source. |
| Common Cat GLB, Cultist GLB | Project model/rig procedural authored pipelines in COMMON_CAT_RIG.md and D12 design/build reports. |
| Feral Hit Ash GLB and four Feral Readability variants | Project-authored D13 model/animation/material/geometry pipelines. |
| Great One GLB, Bengal coat PNG, original Fold fur micrograin PNG | Project Great One procedural lofted rig/build and original model/texture revision; BENGAL_HUNTRESS_MODEL.md. The documentation identifies the owner's cat as a visual reference, not a third-party asset. |
| Four district ambience `.res` | Original tool-generated nonmusical PCM; AUDIO_MIX.md; no sampled external music or recordings in packed entries. Other event sounds are procedural WAV/tone/noise code. |
| Game scenes, scripts, shaders, locale, built-in UI glyphs | Project code and authored procedural presentation; no separate font/stock-image packs found. |
| Godot official platform templates, generated macOS icon/InfoPlist/metadata | Godot engine + compiled bundled copyright/license notices accessed by the Engine APIs; official pinned engine templates; not credited as project original. |

## Verification scope

Historical public CI run 52109745241 commit `7f03ef3aec2e...`: all three verified archives have byte-identical PCK SHA-256 `c5c2abd0272cb293269419b9e0f94f182a6c134ad1c2a8f5874cd14b0834ac4b`, with 549 entries / 242 compiled scripts / 13 scenes; the actual extracted historical PCK inventory has 16 logical assets and 12 imported payloads. It predates the new feline atlas, Fold micrograin and credits page, so it is **not the current build**. Its archive verifier listed Linux binary+PCK, Windows binary+PCK, macOS standard signed app bundle/metadata/icon. No tests/docs/tools/working scenes, source assets, local profile, credentials-named file, or logs found. No claim that this path inventory alone proves arbitrary code has no secrets.

The independent 099 source-only Linux **export-pack**, freshly imported from the exact selected `runtime.sparse` cohort in the cloud, has SHA-256 `58d4b4955a497a4fef9504797a718f6a74e94e8bff10cd6c8798ec119495650d`, 563 entries / 247 compiled scripts / 13 scenes, 18 explicit logical assets and 14 imported payloads. The credits compiled script/remap are present. All 18 asset paths have known recorded basis; every imported payload is attributable to a reviewed remap. A structurally valid renamed unknown asset and a modified payload digest are both rejected. This is a local development PCK with source-unversioned report ID, not a three-platform release or commercial rights clearance. Normal/large layout and actual input tested in both languages on source F5 (293/294 passing checks).

For exact current exported `PURRITUAL.pck`:

```bash
python3 tools/ci/audit-packed-assets.py /path/to/actual/PURRITUAL.pck --report assets-audit.json
```

Historical reference only: use `--historical-092`, which requires the older exact asset cohort and does not claim presence of credits. For a new desktop build, run the ordinary three-archive verifier too; this explicit asset inventory is not a replacement for archive/native execution checks. The final package provenance gate must preserve the original source record and document any newly introduced material before distribution. The credits screen alone is not a commercial-release authorization.
