extends RefCounted
## Hostile actor validation for the D17 armaments. No overlap body, impulse,
## target RNG or alternate damage channel: both use the same real Health.

static func valid_enemy(target: Node3D) -> bool:
	if not is_instance_valid(target):
		return false
	var enemy := target as Enemy
	return is_instance_valid(enemy) and enemy.is_inside_tree() and not enemy.is_queued_for_deletion() \
		and enemy.active and not enemy.is_dead() and not enemy.is_leaving() \
		and not enemy.is_in_group("cats") and not enemy.is_in_group("player") \
		and enemy.definition != null and is_instance_valid(enemy.health) and enemy.health.is_alive()

static func valid_boss(target: Node3D) -> bool:
	if not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion() \
			or not target.is_in_group("boss") or target is Enemy \
			or target.is_in_group("cats") or target.is_in_group("player"):
		return false
	if not ("_fight_active" in target) or not bool(target.get("_fight_active")):
		return false
	var h := target.get_node_or_null("Health") as Health
	return is_instance_valid(h) and h.is_alive()

static func valid(target: Node3D, phase: String) -> bool:
	if phase == "HUNT":
		return valid_enemy(target)
	if phase == "BOSS_FIGHT":
		return valid_boss(target)
	return false

static func radius(target: Node3D) -> float:
	return (target as Enemy).definition.body_radius() if target is Enemy else Balance.boss_radius_for(target)

static func health_from(node: Node) -> Health:
	var probe := node
	while is_instance_valid(probe):
		var h := probe.get_node_or_null("Health") as Health
		if h != null:
			return h
		probe = probe.get_parent()
	return null
