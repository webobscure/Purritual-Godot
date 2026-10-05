extends Node
## The single scale contract for the whole prototype.
##
## The 2D game measures everything in pixels. Rather than invent new numbers and risk the
## 3D build feeling like a different game, every distance here is derived from the Phaser
## build's own balance values through ONE conversion factor.
##
## 50 px = 1 metre. That was chosen from the player, not picked for roundness:
## GameConfig.player.radius is 20 px, and a human is about 0.4 m in radius.
## Everything else then lands where it should:
##
##   player radius      20 px  ->  0.40 m   a person
##   cat radius         16 px  ->  0.32 m   a cat
##   boss bodyRadius   150 px  ->  3.00 m   a 6 m wide cat
##   PawSwipe reach    360 px  ->  7.20 m   clears a third of a compact arena
##   pit radius         92 px  ->  1.84 m
##   player speed      300 px/s -> 6.00 m/s
##
## If any of these stop feeling right, change PX_PER_M in one place, not the call sites.

const PX_PER_M: float = 50.0

## Pixels (2D game units) -> metres (3D world units).
func px(pixels: float) -> float:
	return pixels / PX_PER_M

## Metres -> pixels, for reporting back against the 2D build's numbers.
func to_px(metres: float) -> float:
	return metres * PX_PER_M

## Documented approximate sizes, for the README and for debug output.
func size_table() -> Dictionary:
	return {
		"player_radius_m": px(20.0),
		"player_height_m": 1.7,
		"cat_radius_m": px(16.0),
		"cat_height_m": 0.42,
		"great_one_body_radius_m": px(150.0),
		"great_one_height_m": 4.6,
		"paw_swipe_reach_m": px(360.0),
		"ritual_pit_radius_m": px(92.0),
		"arena_radius_m": 14.0,
	}
