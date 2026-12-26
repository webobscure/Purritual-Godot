# Motion and flashes · Движение и вспышки

**Pause → Settings → Reduce shake and flashes** (Пауза → Настройки → Без тряски, меньше вспышек). Applies immediately and survives a restart. This is a reduced-effects option, not a medical safety certification or a global brightness adjustment.

* Camera impacts stay centered. Hurt no longer paints the screen edges red; the health readout, flinch and a dim, continuous cloth tint remain.
* Heavy ritual lights, the summon's scene-wide change in brightness, weapon trails, particles and hit glows have lower peaks. A vanishing decoy sinks instead of strobing. Cards stay in place instead of flying across the menu; their selection outline is still visible.
* Do not dim all materials or disable combat effects globally. Attack geometry, warning outlines, charges, physical movement, hit-stop, collision windows, camera framing and modal ownership remain unchanged. Decorative effects can still fade, and the camera still follows the player.

**Для игрока.** Камера не дрожит при ударах. Здоровье, контуры опасных зон и выбранные карты остаются видимыми. Карты не летают по экрану, вспышки попаданий и призыва приглушены. Окно для уклонения и урон не меняются.

## Changing settings

The presentation-only `Accessibility` autoload reads `user://accessibility_v1.json`. A write succeeds via a temporary file and rename; preserve other keys of a known version. Do not silently overwrite an unrecognized, oversized or unreadable file: let the player change the current session, and show that the choice wasn't persisted. A new gameplay-visible label needs English and Russian in the same commit.

## Testing

On Linux, point `GODOT` at the project's pinned editor and run `ONLY=motion_journey ./run_all_tests.sh`. This opens the ordinary F5 scene with an isolated profile, changes the checkbutton through input, and compares an actual Oracle disc in the two modes (production boss placed in range as a fixture). The warning and hurt-window frame counts, damage and hit-stop requests must match. Also checks actual camera displacement, shader strength, rendered-material values, persistent and newer profiles, EN/RU controls and card selection. Headless checks do **not** substitute for checking comfort, actual display luminance or readability on a person's own monitor.
