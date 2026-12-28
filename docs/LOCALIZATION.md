# English / Русский

Before a run: **Settings → Interface language**. During a run: **Esc → Settings → Interface language**. Both native names remain legible.
The language button on the first-run grimoire works before the first hunt. The selection
applies immediately, independently of the current run, and survives relaunches in
`user://language.cfg`. Without a valid saved choice, Russian-system players start in
Russian and all other system locales in English. A write failure changes only this session.

## Adding content

* Treat a complete English message as a gettext `msgid`. Put its complete Russian
  translation in `scripts/i18n/ru.po` in the same change. A plain Godot Label, Button or
  Label3D retains the English source in `.text` and localizes the displayed message
  automatically. Do not compare translated labels to infer gameplay state.
* For formatted or drawn text, **translate before** substituting or drawing:
  `label.text = tr("LEVEL %d") % level`. Localize enum display names and inserted nouns
  separately. Use one template per sentence; avoid assembling phrases out of translated
  words. Preserve argument types/order, signs, numbers and units. Do not localize IDs,
  physical key bindings, save data, RNG inputs, state transitions or event payloads.
* Gameplay shortcuts use `Hints.text("{interact} CATCH")` (preload
  `res://scripts/ui/input_hints.gd`), not literal keys. Keep the same named tokens
  in both languages; the Russian sentence can reorder them. Subscribe to
  `Hints.watch_changes(callback)` and `Language.changed` for cached labels.
  Physical key names come from the actual layout; only standard mouse abbreviations
  have localized glyphs. With a controller, explain right-stick aim instead of
  substituting a shoulder button into instructions about a cursor. Fixed UI navigation
  like Tab/Enter is independent of gameplay bindings.
  On Linux, run `GODOT=/path/to/godot bash tools/ci/test-newcomer.sh --input-hints`
  for real settings capture, grimoire and practice input in EN and RU.
* Redraw cached/composed text from its underlying values on `Language.changed`;
  keep any active selections or pause ownership intact. Measure translated strings at
  the actual font/size, including Cyrillic and compact windows.
* The catalog check runs before desktop packaging. It checks duplicate/missing entries,
  format compatibility, common UI sinks and content registries. It cannot infer arbitrary
  strings assembled in code: add a runtime assertion (and a source check where practical)
  for a new UI surface. Run `python3 tools/ci/check-localization.py` and
  `ONLY=localization GODOT=/path/to/godot ./run_all_tests.sh`. Headless regression
  wrappers deliberately start in English, not the developer’s saved language. On Linux,
  `GODOT=/path/to/godot bash tools/ci/test-locale-relaunch.sh` verifies two cold starts
  using an isolated native profile and the actual production settings path.
* Only developer overlays, diagnostic log output and standalone dev/capture scene controls
  are out of scope. The normal games, gameplay HUD and encounter/bestiary prose are not.
