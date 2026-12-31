# Guardian release Foley — original B2

B2 replaces only the five armour-break one-shots and freed-kitten call. It does NOT replace the boss defeat impact, victory breath, caught-cat cue, music, mixer, trigger clock or actor. One original voice per real cue; Effects and Environment remain separately routed at the existing gain and breed pitch. Reduced motion/skip/reset keep their original code and timing.

Great One: heavy bent bronze and rolling stone fragments. Oracle: obsidian crazing and short irregular chips. Regent: stressed dry root fibres and a falling clasp. Bengal: two distinctly rough, serrated metal releases. Lunar: icy shell crack, short broad resonance and fading chips, deliberately no pitched chime/melody. Kitten: soft irregular glottal pulse with moving resonators, breath and a single falling vowel, not a live recording.

All six are deterministic, original sample-free phonation / non-musical Foley, mono PCM16 at 22,050 Hz. Armour lasts 1.34 s; call 0.610 s, same as the existing branch. No external samples, model/provider, music or voices. Offline assets are small and preloaded once, preserving the original in-game playback. AudioStreamWAV resources preserve the exact PCM; packed and source byte hashes are pinned by the existing shipping audit. All legacy cue synthesis remains the original code.

## Regenerate (authoring only)

Use python3 tools/audio/bake_guardian_foley_b2.py /absolute/work/stems with NumPy 2.3.5 / SciPy 1.17.0; use a writable scratch directory with minimal Godot project to run tools/audio/bake_guardian_foley_b2.gd as a SceneTree script under Godot 4.7.2. Set SOURCE_WAV and DEST_RES to absolute stems/resource directories. Six PCM streams must byte-match the generated samples; update explicit resource baselines only after reviewing a deliberate change. Runtime and sparse export need neither Python nor these authoring files.

The B2.1 cue set is included in the release following audio validation.

Approved B2.1 technical correction: kitten-only post-limiter zero-frequency offset removal with 12 ms silent-edge taper. No material Foley, vocal pitch/formants, gain setting, cue timing or duration changes. Approval audio B2 remains archived separately.
