# Large text / Крупный текст

**Pause → Settings → Large text** (Пауза → Настройки → Крупный текст).
The choice changes the current screen immediately and applies on next launch.
It changes interface text, not the camera, aim coordinates, character hitboxes or gameplay timers.
If the local settings cannot be saved, the checkbox still applies for this session and its notice says so.

At 800×600 the grimoire moves the illustration into the chapter heading, leaving a full-width
column for the original instructions. Cards make room for text by reducing the decorative icon
and using smaller gutters. Ability cooldowns remain numeric. The bottom HUD docks move out of
the way of visible ritual/carry instructions and reclaim their positions when the stack shrinks.
Regular text remains the default.

**Regression:** on Linux, `GODOT=/path/to/godot ONLY=large_text_journey ./run_all_tests.sh`.
Use Godot 4.7.2 and import the project first. The runner uses disposable profiles and the normal
F5 clearing, not a harness scene. It covers English and Russian, live font gains, mouse, keyboard
and controller navigation, every current card/rank and folio, real cooldowns, switching scenes,
relaunch, unknown fields and a newer settings version. Geometry checks are not a substitute for
checking the actual fonts and perceived readability on each desktop platform.
