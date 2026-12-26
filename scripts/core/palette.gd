class_name Palette
## Every colour in the slice, in one place.
##
## Direction: cold dark world, warm amber ritual, violet magic at the boss.
## The player and the cats must both separate from the ground, which is why they are the
## two lightest things in the scene after the pit.

# --- world ---------------------------------------------------------------------------
const SKY := Color(0.027, 0.023, 0.055)        # 0x07060e, the 2D render background
const GROUND_BASE := Color(0.128, 0.142, 0.132)
const GROUND_PATCH_A := Color(0.158, 0.188, 0.142)
const GROUND_PATCH_B := Color(0.092, 0.101, 0.112)
const GRASS := Color(0.196, 0.268, 0.166)
const STONE := Color(0.170, 0.165, 0.190)
const STONE_LIGHT := Color(0.225, 0.220, 0.245)
const BARK := Color(0.128, 0.110, 0.128)
const FOLIAGE := Color(0.094, 0.148, 0.122)
const BONE := Color(0.720, 0.700, 0.620)
const MUSHROOM_STEM := Color(0.80, 0.78, 0.72)
const MUSHROOM_CAP := Color(0.62, 0.30, 0.42)

const FAR_FOREST := Color(0.040, 0.048, 0.070)

# --- light -----------------------------------------------------------------------------
const MOONLIGHT := Color(0.58, 0.68, 1.0)
const AMBIENT := Color(0.34, 0.39, 0.56)
const CANDLE := Color(1.0, 0.74, 0.36)

# --- ritual ------------------------------------------------------------------------------
const RITUAL_WARM := Color(1.0, 0.52, 0.18)
const RITUAL_RUNE := Color(1.0, 0.62, 0.22)
const RITUAL_DEEP := Color(0.020, 0.015, 0.030)
const RITUAL_CHARGED := Color(1.0, 0.72, 0.30)

# --- magic / boss ------------------------------------------------------------------------
const MAGIC_VIOLET := Color(0.78, 0.44, 1.0)
# Phase auras. Balance.PHASES refers to these; there is no other copy.
const BOSS_AURA_P1 := Color(1.0, 0.769, 0.420)   # 0xffc46b
const BOSS_AURA_P2 := Color(1.0, 0.541, 0.169)   # 0xff8a2b
const BOSS_AURA_P3 := MAGIC_VIOLET              # concept sheet: violet

# --- characters ---------------------------------------------------------------------------
const PLAYER_ROBE := Color(0.175, 0.150, 0.240)
const PLAYER_ROBE_LIGHT := Color(0.285, 0.245, 0.360)
const PLAYER_TRIM := Color(0.62, 0.42, 0.26)
const PLAYER_EYES := Color(1.0, 0.85, 0.45)

# The procedural placeholder cat (CatView). The game no longer draws it; it survives as
# the comparison half of the model review scene, in its own colours.
const CAT_FUR := Color(0.74, 0.72, 0.78)          # lighter than the ground, as required
const CAT_FUR_PALE := Color(0.93, 0.91, 0.89)
const CAT_EYES := Color(0.890, 0.675, 0.247)      # 0xe3ac3f, the 2D eye colour
const CAT_NOSE := Color(0.78, 0.52, 0.54)

# The rigged COMMON CAT, from its concept sheet. tools/build_common_cat.py READS these —
# change a colour here and rebuild, there is no second copy. Its eyes are CAT_EYES above.
const COMMON_CAT_FUR := Color(0.93, 0.89, 0.83)      # cream
const COMMON_CAT_MARKING := Color(0.88, 0.58, 0.33)  # ginger patches, tail bands, ears
const COMMON_CAT_PINK := Color(0.86, 0.56, 0.58)     # nose, inner ears

# --- THE GREAT ONE (BossRegistry palette) ---------------------------------------------------
# The only copy. tools/build_great_one.py READS these for the model's materials, and
# GreatOneModel tints the eyes from GREAT_ONE_EYES — change a colour here and rebuild.
const GREAT_ONE_BODY := Color(0.949, 0.890, 0.800)   # 0xf2e3cc
const GREAT_ONE_ACCENT := Color(0.906, 0.780, 0.627) # 0xe7c7a0
const GREAT_ONE_EYES := Color(0.890, 0.675, 0.247)   # 0xe3ac3f
const GREAT_ONE_NOSE := Color(0.72, 0.45, 0.45)
const GREAT_ONE_MUZZLE := Color(0.98, 0.955, 0.912)
# The warm key GreatOneModel lights its own fur with, and nothing else. The arena's
# moonlight and ambient are blue, and a cream albedo under blue light reads lilac; this
# puts back the warmth without touching the arena's lighting.
const GREAT_ONE_FUR_KEY := Color(1.0, 0.72, 0.44)

# --- world zones (src/world/Zone.ts palettes) ------------------------------------------------
# Ground, ground variation, two decor tones and an accent per zone, from the 2D build's zone
# table. WorldLayout reads these; there is no other copy.
const ZONE_FOREST_GROUND := Color("12241c")
const ZONE_FOREST_GROUND_ALT := Color("18301f")
const ZONE_FOREST_DECOR := Color("1d3f2c")
const ZONE_FOREST_DECOR_ALT := Color("2a5c3d")
const ZONE_FOREST_ACCENT := Color("53d68f")
const ZONE_GRAVEYARD_GROUND := Color("1b1a26")
const ZONE_GRAVEYARD_GROUND_ALT := Color("232232")
const ZONE_GRAVEYARD_DECOR := Color("3c3a4d")
const ZONE_GRAVEYARD_DECOR_ALT := Color("5c5a70")
const ZONE_GRAVEYARD_ACCENT := Color("9fb6ff")
const ZONE_RUINS_GROUND := Color("241d16")
const ZONE_RUINS_GROUND_ALT := Color("2e251c")
const ZONE_RUINS_DECOR := Color("4a3d2c")
const ZONE_RUINS_DECOR_ALT := Color("6b5a42")
const ZONE_RUINS_ACCENT := Color("ffc93c")
const ZONE_SWAMP_GROUND := Color("17251f")
const ZONE_SWAMP_GROUND_ALT := Color("1d3026")
const ZONE_SWAMP_DECOR := Color("2b4433")
const ZONE_SWAMP_DECOR_ALT := Color("d94f6e")
const ZONE_SWAMP_ACCENT := Color("b6ff6b")
const PATH_EARTH := Color(0.165, 0.150, 0.135)

# --- UI --------------------------------------------------------------------------------------
const UI_TEXT := Color(0.93, 0.91, 0.86)
const UI_DIM := Color(0.62, 0.60, 0.58)
const UI_HP := Color(0.86, 0.32, 0.34)
const UI_BOSS_HP := Color(0.95, 0.62, 0.26)
const UI_ENERGY := RITUAL_WARM
const UI_PANEL := Color(0.03, 0.03, 0.05, 0.72)
const DAMAGE_PLAYER := Color(1.0, 0.45, 0.42)
const DAMAGE_BOSS := Color(1.0, 0.88, 0.58)

# Shared UI/cursor inks: the native pointer must not load cards or gameplay autoloads.
const HUD_COPPER := Color(0.78, 0.50, 0.25)
const HUD_BONE := Color(0.93, 0.88, 0.78)
const HUD_VIOLET := Color(0.74, 0.56, 1.0)
const HUD_OUTLINE := Color(0.03, 0.015, 0.02, 0.9)
