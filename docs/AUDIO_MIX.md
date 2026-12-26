# Sound groups · Группы звука

Open **Pause → Settings → Audio** (Пауза → Настройки → Звук). Each row has minus and plus buttons, stepping by 10 percentage points. At 0% the actual bus is muted. Master changes all output without changing either group's saved level; raising Master restores that mix. Changes apply immediately. A newer, damaged or oversized preference file is left intact; a message then identifies a session-only choice.

**Окружение** — звуки самой поляны: отклик алтаря на новый этап, призыв босса, мяуканье у ямы и в финале. **Звуковые эффекты** — ловля, бросок, оружие, попадания и способности. Общая громкость не меняет выбранный баланс групп. При полной тишине границы опасных зон и время атак остаются прежними.

## Implementation

`AudioManager` uses two child buses, `Ritual Environment` and `Ritual Effects`, sent to `Master`. Existing sound streams, relative voice levels, cap and priority, pause ownership and the master limiter are unchanged. The *caller* selects a world cue via `play_environment`; ordinary `play` selects an effect. This matters when an altar stage and an Oracle attack use the same pulse. There is no music or continuous ambient track added. Every admitted voice is assigned a bus before playing, including reused pool slots. Zero uses the mixer mute bit, not a bypass of events or combat.

On Linux, `ONLY=audio_mix_journey GODOT=/path/to/godot ./run_all_tests.sh` runs independent F5 launches on a disposable preferences file. It checks localized controls, real bus levels and routing, cold restart, silent vs normal telegraph geometry, attack timing and actual damage. The headless test does not measure speaker output or perceived loudness.
