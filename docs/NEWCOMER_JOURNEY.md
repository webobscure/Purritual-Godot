# First journey from F5 / Первый путь из F5

**Check / Проверка:** fresh local profile → all five grimoire pages → pause → practice → miss, recatch, successful throw → new ordinary hunt → one real hand offering → enemy defeat → Tab recap. The same path runs in English and Russian. On the Russian path the player can select Русский in the grimoire itself, even before the first run.

With a full Linux checkout and the project's pinned Godot editor:
```sh
export GODOT=/absolute/path/to/godot
"$GODOT" --headless --path . --import
ONLY=newcomer_journey ./run_all_tests.sh
```

The runner launches two processes with fresh temporary XDG directories. The observer checks the disposable directory before it enables the usual first-run guide on the otherwise noninteractive headless display. The release menu, saved preference, configured main scene and reload path are unchanged. No tutorial completion, energy, HP, positions or spawns are injected. Seed 42 makes the world repeatable. A program steers with real movement keys, E, mouse clicks and Tab and reads game state to check the outcome. It is not a human discoverability study, a native desktop playtest or a screenshot comparison.

**Для ручной проверки:** откройте игру в новом профиле, дочитайте гримуар. В паузе выберите «Учебная поляна». Подберите кота, бросьте мимо, подберите его снова и попадите в яму. Выйдите в новый забег: энергии в яме ещё нет. Сделайте первое настоящее подношение. После поражения откройте итог клавишей Tab: в нём одно подношение, а не два. Удалять личные сохранения для автоматического теста не нужно.
