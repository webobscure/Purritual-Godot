# Larger, high-contrast cursor · Крупный контрастный курсор

**Pause → Settings → Larger, high-contrast cursor** / **Пауза → Настройки → Крупный контрастный курсор**. Changes immediately. The same pointer follows the player into the clearing, practice and menus. Turn the option off to return to the system cursor during play and the original small ritual blade on choice cards.

Светлая середина видна на тёмной траве, чёрная окантовка — на светлой печати. Для удара и нажатия важен только наконечник, а не вся площадь стрелки. Над выбираемым текстом сохраняется I-образный указатель.

The OS still draws the pointer; there is no second sprite, hidden cursor, warped mouse or adjustment to input coordinates. The native arrow/pointing-hand shapes share the 48-pixel design at 1× (96 at 2×, capped at 128); the same transform places the tip at the native hotspot. The text beam has a center hotspot. The assets are generated on demand and cached by effective size/shape. Only the card modal retains ownership of mouse visibility.

The optional boolean `large_cursor` uses the existing versioned accessibility profile. Unknown keys survive writes. A newer/oversized/unreadable file is not rewritten: session changes are still possible and visibly marked as temporary.

**Test:** after importing with the pinned editor, run `ONLY=cursor_journey GODOT=/path/to/godot ./run_all_tests.sh`. This opens the ordinary game in isolated profiles, clicks the actual settings, compares the bitmap against the game's grass and seal colours, exercises real LMB/RMB aiming and card selection, and checks restart, opt-out and future files. These are native cursor *inputs* tested headlessly, not a photograph of the hardware pointer, a monitor measurement or a physical playtest.
