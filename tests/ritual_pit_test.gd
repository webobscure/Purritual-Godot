extends Node3D
## The ritual pit's presentation around THE GREAT ONE: the arcs stand lower during the
## fight and the victory only, and the pit's light reaches the boss's fur through its own
## light rather than the pit light itself. Nothing here is gameplay; the pit's scoring is
## covered by the slice tests.

const PIT := preload("res://scripts/world/ritual_pit.gd")

var checks: int = 0
var failures: int = 0
var _pit: Node3D

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== RITUAL PIT — PRESENTATION ===")
	_pit = Node3D.new()
	_pit.set_script(PIT)
	add_child(_pit)
	_run()

func _seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _state(name: String) -> void:
	Events.level_state_changed.emit(name)
	await _seconds(PIT.ARC_BLEND_S + 0.15)

func _run() -> void:
	await get_tree().process_frame
	check("the arcs start at full height", is_equal_approx(_pit.arc_height(), 1.0))
	await _state("HUNT")
	check("HUNT: full height", is_equal_approx(_pit.arc_height(), 1.0), "%.2f" % _pit.arc_height())
	await _state("BOSS_SUMMON")
	check("BOSS_SUMMON: full height", is_equal_approx(_pit.arc_height(), 1.0), "%.2f" % _pit.arc_height())

	var ring: MeshInstance3D = _pit._rings[0]
	var glow := (ring.material_override as StandardMaterial3D).emission_energy_multiplier
	await _state("BOSS_FIGHT")
	check("BOSS_FIGHT: the arcs stand at %.1f" % PIT.FIGHT_ARC_HEIGHT,
		absf(_pit.arc_height() - PIT.FIGHT_ARC_HEIGHT) < 1e-3, "%.3f" % _pit.arc_height())
	var spin := ring.rotation.y
	await _seconds(0.5)
	check("and keep spinning", absf(ring.rotation.y - spin) > 0.01, "%.3f rad in 0.5 s" % absf(ring.rotation.y - spin))
	check("and keep their glow",
		is_equal_approx((ring.material_override as StandardMaterial3D).emission_energy_multiplier, glow))
	check("only their height changes: radius and upright tilt are kept",
		is_equal_approx(ring.scale.x, 1.0) and is_equal_approx(ring.scale.y, 1.0)
		and is_equal_approx(ring.rotation.x, PI * 0.5))
	await _state("VICTORY")
	check("VICTORY: still lowered", absf(_pit.arc_height() - PIT.FIGHT_ARC_HEIGHT) < 1e-3, "%.3f" % _pit.arc_height())
	await _state("HUNT")
	check("back to HUNT: full height again", is_equal_approx(_pit.arc_height(), 1.0), "%.3f" % _pit.arc_height())

	# The light split.
	var pit_light: OmniLight3D = _pit._pit_light
	var fur: OmniLight3D = _pit._fur_light
	var layer := GreatOneModel.FUR_LAYER
	check("the pit light reaches every layer but the boss's fur",
		pit_light.light_cull_mask & layer == 0 and pit_light.light_cull_mask | layer == 0xFFFFF)
	check("the pit's fur light reaches the fur and nothing else", fur.light_cull_mask == layer)
	check("the pit light still casts shadows; the fur light adds none",
		pit_light.shadow_enabled and not fur.shadow_enabled)
	check("the fur light sits below the core, out of reach of the boss", fur.position.y < -3.2)
	_pit.set_summon_progress(0.7)
	check("through the summon it follows the pit light: colour, range, a share of energy",
		fur.light_color == pit_light.light_color and is_equal_approx(fur.omni_range, pit_light.omni_range)
		and is_equal_approx(fur.light_energy, pit_light.light_energy * PIT.FUR_LIGHT_SHARE),
		"pit %.1f, fur %.1f" % [pit_light.light_energy, fur.light_energy])
	_pit.summon_finished()
	var model := GreatOneModel.new()
	add_child(model)
	await get_tree().process_frame
	var on_layer := true
	var meshes := 0
	for n in model.find_children("*", "MeshInstance3D", true, false):
		meshes += 1
		on_layer = on_layer and (n as VisualInstance3D).layers == layer
	check("every mesh of the boss draws on the fur layer alone", meshes > 0 and on_layer, "%d meshes" % meshes)

	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)
