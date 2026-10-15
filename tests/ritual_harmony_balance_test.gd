extends "res://tests/spectral_leash_balance_test.gd"
## Shared with the archived D3 arm. The observer's virtual window steers both policies;
## only D4 creates a real decoy. It never changes the production offering authority.
var diversity := false
var history: Array[Dictionary] = []
var virtual_ready := false
var virtual_unlock := false
var earned := 0
var spent := 0
var hold := 0.0
var ready_at := 0.0
var total_hold := 0.0
var path_m := 0.0
var selection_extra_m := 0.0
var selections := 0
var damage_taken := 0
var _last_at := Vector3.INF
var _observer_bound := false

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--diversity": diversity = true
	await super._ready()
	var h: Node = main.get("harmony") if "harmony" in main else null
	print("HARMONY_BALANCE " + JSON.stringify({"seed": seed_value, "policy": "diversity" if diversity else ("aggressive" if aggressive else "ordinary"),
		"arm": "D4" if h != null else "D3", "earned": earned, "spent": spent, "mean_hold_s": total_hold / maxi(1, spent),
		"targets": h.target_acquisitions if h != null else 0, "decoy_hits": h.decoy_hits if h != null else 0,
		"damage_taken": damage_taken, "path_m": path_m, "selection_extra_m": selection_extra_m,
		"selections": selections, "species_wait_s": 0.0, "virtual_actual_match": h == null or (h.state.earned == earned and h.state.spent == spent)}))

func target_score(cat: Node3D, distance: float) -> float:
	if not diversity or not virtual_unlock or virtual_ready: return distance
	var seen_species := {}
	for o in history: seen_species[o["species"]] = true
	# At most 2 m of distance preference and only within 12 m; no waiting for a species.
	if not seen_species.has(cat.definition.id) and player.global_position.distance_to(cat.global_position) <= 12.0:
		return distance - 2.0
	return distance

func target_selected(cat: Node3D) -> void:
	var best := INF
	for c in get_tree().get_nodes_in_group("cats"):
		if c.is_available(): best = minf(best, player.global_position.distance_to(c.global_position))
	selection_extra_m += maxf(0.0, player.global_position.distance_to(cat.global_position) - best)
	selections += 1

func _offering(o: Dictionary) -> void:
	super._offering(o)
	if o["after"] >= 155: return
	if not virtual_unlock:
		virtual_unlock = RunState.ledger.deliveries >= 3 and not RunState.blessings.order.is_empty()
	if not virtual_unlock or virtual_ready: return
	history.append({"species": o["species"], "manual": o["manual"]})
	if history.size() > 5: history.pop_front()
	var kinds := {}
	var hands := 0
	for x in history:
		kinds[x["species"]] = true
		if x["manual"]: hands += 1
	if kinds.size() >= 3 and hands >= 2:
		virtual_ready = true
		earned += 1
		hold = 0.0
		ready_at = main.waves.run_time

func _press(want: Vector3) -> void:
	if is_instance_valid(player) and is_instance_valid(main) and main.flow.state_name() == "HUNT":
		if not _observer_bound:
			_observer_bound = true
			player.health.damaged.connect(func(amount: int, _remaining: int, _source: Node) -> void: damage_taken += amount)
			Events.blessing_taken.connect(_observe_unlock)
		if _last_at != Vector3.INF: path_m += player.global_position.distance_to(_last_at)
		_last_at = player.global_position
		if virtual_ready:
			hold = main.waves.run_time - ready_at
			if player.global_position.distance_to(main.pit.global_position) <= 4.0:
				var h: Node = main.get("harmony") if "harmony" in main else null
				var used: bool = h.try_activate() if h != null else _baseline_ground_exists()
				if used:
					spent += 1
					total_hold += hold
					virtual_ready = false
					history.clear()
	super._press(want)

func _observe_unlock(_id: StringName, _level: int) -> void:
	virtual_unlock = RunState.ledger.deliveries >= 3 and not RunState.blessings.order.is_empty()

func _baseline_ground_exists() -> bool:
	# Same bounded placement rule, used solely to make the D3 reference policy spend at
	# equivalent opportunities. No world effect or game state is added to D3.
	var direction: Vector3 = player.last_move_direction.normalized()
	var at: Vector3 = player.global_position + direction * 2.5
	at.y = 0.0
	if at.distance_to(main.pit.global_position) < main.pit.pit_radius + 0.45:
		at = main.pit.global_position + direction * (main.pit.pit_radius + 0.70)
	for ring in range(-1, 8):
		for i in (1 if ring == -1 else 32):
			var p: Vector3 = at if ring == -1 else at + Vector3(cos(i * TAU / 32), 0, sin(i * TAU / 32)) * (ring + 1) * 0.25
			var d := p.distance_to(main.pit.global_position)
			if d >= main.pit.pit_radius + 0.45 and d <= 6.0 and World.is_free(p, 0.45): return true
	return false
