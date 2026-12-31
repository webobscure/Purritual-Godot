# Sound groups · Группы звука

Open **Pause → Settings → Audio** (Пауза → Настройки → Звук). Each row has minus and plus buttons, stepping by 10 percentage points. At 0% the actual bus is muted. Master changes all output without changing either group's saved level; raising Master restores that mix. Changes apply immediately. A newer, damaged or oversized preference file is left intact; a message then identifies a session-only choice.

**Окружение** — тихие звуки четырёх районов и звуки самой поляны: отклик алтаря на новый этап, призыв босса, мяуканье у ямы и в финале. **Звуковые эффекты** — ловля, бросок, оружие, попадания и способности. Общая громкость не меняет выбранный баланс групп. При полной тишине границы опасных зон и время атак остаются прежними.

## Implementation

`AudioManager` uses three child buses, `Ritual Environment`, `Ritual Effects` and `Ritual Music`, sent to `Master`. The eight event voices share one pool and the master limiter. The *caller* selects a world cue via `play_environment`; ordinary `play` selects an effect. The altar stage uses Environment. The Oracle's staff uses Effects. The [score](RITUAL_SCORE.md) has independent gain. District beds are separate, quiet nonmelodic room tone, not event voices. Every admitted voice is assigned a bus before playing, including reused pool slots. Zero uses the mixer mute bit, not a bypass of events or combat.

On Linux, `ONLY=audio_mix_journey GODOT=/path/to/godot ./run_all_tests.sh` runs independent F5 launches on a disposable preferences file. It checks localized controls, real bus levels and routing, cold restart, silent vs normal telegraph geometry, attack timing and actual damage. The headless test does not measure speaker output or perceived loudness.


## Combat · Боевые эффекты

The accepted attack starts one airy sweep. Its LOW voice has a 160 ms
minimum interval and a two-voice cap. Health publishes a default impact
only on acceptance. The hitbox requests one per open window even across
different damage amounts. Practice, ordinary enemies and bosses use the
same gate. Player injury still follows the player's own damaged listener.

The fan suppresses default knocks and sends one existing ritual contact
after the first accepted hit, including a lethal one. The release and
impact are separate events. The impact PCM starts with 68 ms of silence
for clarity. No timer changes damage or schedules a delayed callback.
Each boss already owns its defeat cue. The level notification only drives
the state change and victory feedback.

`scripts/audio/combat_sfx.gd` synthesizes eight original mono PCM16 effects
at startup using local seeded noise, filters and decaying resonances.
No recordings, external services, score edits, new assets or runtime
manifest entries. The existing warning bank keeps its priority and −10 dB
gain over −12 dB ordinary effects.

Run `ONLY='combat_audio|impact_feedback|combat_feedback|hostile_warning|audio_priority' ./run_all_tests.sh`.
PCM bounds and event counts supplement listening to the exported pack.

## Boss weapons · Оружие боссов

The existing [warning](HOSTILE_WARNING_AUDIO.md) plays once when an attack commits.
The controller checks the remaining time on each physics tick. Crossing the lead
time starts the weapon swing. A skipped windup cannot queue a late sound.

| Weapon | Lead | Release | Accepted contact |
|---|---:|---|---|
| Hammer | 225 ms | Iron and stone on hitbox opening | Dense low knock |
| Staff | 310 ms | Hollow plant for the disc, inward rush for the ring | Brittle crack |
| Lance | 320 ms | Air and flexing wood on charge start | Splitting shaft |
| Twin katanas | 245 ms before landing | Two edges on grounded touchdown | Closely spaced cuts |
| Bow | 720 ms | String snap on wave launch | Arrow strike |

The player's `Health.wound_accepted` selects the weapon contact by encounter,
wound kind and run. It is layered with the common injury response. The
contact has 52 ms of attack separation inside its PCM. A dodge or an
invulnerable player still hears the weapon release. Damage, cancellation and
the landing or projectile clocks belong entirely to the controllers.

`scripts/audio/boss_weapon_sfx.gd` renders the 16 original one-shots at
startup using private seeded noise, short reflections and damped resonances.
All use the existing Effects pool. Critical warnings retain priority over
HIGH swings and releases and MEDIUM contact layers. No score, recording,
external generator, new bus or sparse-checkout entry is required.

Run `ONLY='boss_weapon_audio|combat_audio|hostile_warning' ./run_all_tests.sh`.
The boss suite exercises the five live controllers with and without
invulnerability and verifies contact order, voice counts and Effects routing.

## District ambience (081) · Звуковая среда районов

The four districts have original low-level, nonmusical textures: air and
foliage (forest), wet gurgles/droplets (swamp), dry gusts near stone
(graveyard), and damp hollow air (ruins). These are filtered private-seeded
noise, irregular rounded grains and diffuse reflections, never a sequence
of notes or an external recording. `district_ambience_bank.gd` produces four
8-second mono 22.05 kHz signed 16-bit streams, with a circular continuation
crossfade, DC removal and bounded PCM level. The original generator is kept in source, and `tools/make_district_ambience.gd`
bakes the four compressed native WAV resources. The bank loads directly
from those resources (including the exported PCK), then is reused across
runs. No procedural synthesis runs during startup or a border crossing.

Real `World.zone_at(player.global_position)` in HUNT controls the bedding.
A .22s dwell prevents border chatter; two scene-local players fade in/out
over 1.35s with a linear-sum cap of 1. Reversals reuse the still-playing
slot; a third request waits for a slot to reach zero. The clearing,
rehearsal and summon have no district bed. Terminal and scene exit release
both playbacks; R creates only a new two-player controller. Pause freezes
both the mixer interpolation and the playback. These beds don't occupy or
steal the existing eight event voices, don't emit gameplay events, and
never sample the world/run RNG.

The existing Environment volume and Master mute apply on their actual buses;
mute leaves the loop identity intact. Reduced Effects also scales the bed
quietly to 45% without a restart. Base gain is -22 dB before PCM level;
an admitted LOW/MEDIUM/HIGH/CRITICAL one-shot attenuates ambience to
52/34/23/13% (respectively), immediately on admission, with a short hold and
smooth recovery. The strike/tell's own priority, stream, bus and volume are
unchanged. No new setting or preference field is added.

В лесу слышна листва, на болоте — бульканье воды, на кладбище — сухой ветер
между камнями, в руинах — глухой воздух сводов. При пересечении настоящей
границы района фон плавно сменяется; на поляне и во время призыва фон
затихает. Громкость окружения регулируется в прежних настройках, пауза
останавливает фон, а боевые сигналы имеют приоритет. Это оригинальный
немелодический фон, не музыка.

`ONLY=district_ambience GODOT=/path/to/godot ./run_all_tests.sh` launches
actual F5 in EN and RU with disposable profiles. It measures the PCM,
real physical keyboard border crossings, reuse/fade/priority, mixer mute,
reduced effects, restart and pause. Linux headless verifies the actual
streams and mixing graph, not speaker output or perceived loudness.


### Verified engineering scope

Actual ordinary Godot 4.7.2 F5, two locale profiles: 61 EN + 62 RU
checks. The same 114.74 m keyboard route through the actual seed-42
borders gave 421 positive two-bed sample ticks, no duplicate IDs, gain
sum <= 1, maximum per-tick weight step 0.012346 and maximum actor
step 0.108 m. The former playback remained the same object on a real
reverse crossing; real mute/unmute, reduced effects, summon, R and
R while paused retained/released precisely the required resources.
A separate 19-check actual F5 terminal probe used the existing accepted
Health path; global stop-all released an active loop, and terminal defeat
prevented any later loop admission. Under a synthetic event storm the
original critical voice retains -12 dB and its bus, the bed ducked to
-39.721 dB; the real physical LMB swing also kept its original voice.

A fresh Linux runtime sparse checkout includes the four `.res` files;
the actual compiled export pack's `AudioManager` loaded all four 176400-frame
streams with the exact authored PCM SHA-256 and forward-loop metadata.
To reproduce after building a Linux PCK, from an isolated profile:

```bash
godot --headless --main-pack /path/PURRITUAL.pck \
  --script /absolute/repository/tools/ci/probe-district-ambience-pack.gd
```

This is headless stream/mixer/physical-input evidence, not a headphone or
speaker listening test. No new musical content or imported recordings.
