# The ritual score · Музыка ритуала

A small original score for PURRITUAL, not a collection of room sounds. Three
independent stereo Vorbis streams at 32 kHz, none embedded in a movie. No
recordings, samples, external composition/model, downloaded impulse responses,
vocals or soundfonts were used. All pitch events, synthesis, placement and the
synthetic room are in `tools/audio/render_ritual_score.py`. The two repeating
tracks are composed on a circle (sustains and reverb wrap across the boundary).
The victory cue has a written ending and intentionally does not repeat.

| Track | Where | Duration | Integrated / true peak |
| --- | --- | ---: | --- |
| Порог · Threshold | Title, prologue replay, hunt, ritual complete and practice yard. Unequal bow entrances and distant struck resonances. |64 s|−25.1 LUFS / −13.7 dBTP|
| Пепельный венец · Ashen Crown | Summoning, boss fight and rehearsal. The same stone-room colour, a lower floor and an uneven muted pulse. |48 s|−23.2 LUFS / −11.5 dBTP|
| Первый вдох · First Breath | Victory / release. Bow tension relaxes into a glass overtone and then silence. |26 s|−23.6 LUFS / −13.1 dBTP|

**Playback.** Two persistent decks, up to 1.35 seconds of overlap on a scene
or state change; duplicate requests do not restart a track. The same cue
continues beneath the prologue whether watched or skipped. The coda ends once,
defeat fades out, and restarting a run returns to exploration. Menus reached
by pausing run at 70% music level, rather than freezing the transport. An
admitted HIGH/CRITICAL sound on an audible SFX bus briefly lowers music;
ordinary swings never pulse the whole mix. Music takes no pooled SFX voice and
does not read game RNG. Reduced Effects remains a visual choice; Music / Музыка
and Master independently control the score, with a genuine mixer mute at zero.
Under Settings → Audio / Настройки → Звук, Music has its own saved
pair of level buttons, also in the pause menu. Old preferences without `volume_music`
use 100%; the old master/FX/environment settings remain intact.

**Build/verify** (source Python 3, NumPy/SciPy and FFmpeg/libvorbis; no
runtime synthesis, no additional game dependencies):

```sh
python3 tools/audio/render_ritual_score.py --output /tmp/ritual-render
python3 tools/audio/analyze_ritual_score.py
GODOT=/path/to/godot tools/ci/test-ritual-score.sh
GODOT=/path/to/godot tools/ci/test-ritual-score.sh /path/to/desktop.pck
```

Decoded Ogg SHA-256 values depend on decoder/build. The shipped file hashes:

- `threshold.ogg`: `8543f701e41223ce0af322e1a3f076fb86160dcb6d2aa1157985f25e93f509e2`
- `ashen_crown.ogg`: `145934c24f29aa5f3faa566e471a5fda7ab47a0f82127d10a7cf85f1823c99cf`
- `first_breath.ogg`: `50d9f48ad2b83e50152681f071cf66a09cab4e9fb3f5efe88dfe6dfa0e8e4b47`
