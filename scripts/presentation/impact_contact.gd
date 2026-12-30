extends RefCounted
## Pure, value-only presentation snapshot. A real hit's feedback should show on
## the near-facing body rim, not the centre of a giant boss or an offset child
## Area3D. Capture before Health callbacks can move, kill or remove that body.
## This does not decide whether a hit lands, and never changes gameplay reach.

const SURFACE_LIFT := 0.065

static func snapshot(target: Node3D, from: Vector3, aim: Vector3) -> Transform3D:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return Transform3D(Basis.IDENTITY, Vector3.INF)
	var centre := target.global_position
	if not centre.is_finite() or not from.is_finite():
		return Transform3D(Basis.IDENTITY, Vector3.INF)
	var away := (centre - from) * Vector3(1.0, 0.0, 1.0)
	if away.length_squared() <= 0.000001:
		away = aim * Vector3(1.0, 0.0, 1.0)
	if not away.is_finite() or away.length_squared() <= 0.000001:
		away = Vector3.FORWARD
	away = away.normalized()

	var radius := 0.40
	var height := 0.60
	if target.is_in_group("boss"):
		radius = Balance.boss_radius_for(target)
		# Contact on the lower flank, within the cultist's striking height,
		# rather than the centre of the Great One's 4.6 m body volume.
		height = 1.20
	elif "definition" in target:
		var definition := target.get("definition") as EnemyDefinition
		if definition != null:
			radius = definition.body_radius()
			height = clampf(float(definition.look.get("height", 1.15)) * 0.56, 0.42, 1.05)
	# Body and Area signals use the same Health owner's centre. The extra few
	# centimetres keep the small depth-tested ink from being embedded in the rim.
	var at := centre - away * (radius + SURFACE_LIFT) + Vector3.UP * height
	return Transform3D(Basis.looking_at(away, Vector3.UP), at)

## Optional, display-only sample of the exact approved Oracle. Capture only the
## current 35 bone transforms before synchronous Health listeners. Resolving
## the surface is deliberately deferred until damage is actually accepted.
static func capture_surface(target: Node3D, rim: Transform3D) -> Callable:
	if not is_instance_valid(target) or not target.is_in_group("boss") or not rim.origin.is_finite():
		return Callable()
	var model := target.get_node_or_null("ModelRoot/VeiledOracleModel")
	if model == null or not model.has_method("capture_hit_surface"): return Callable()
	return model.capture_hit_surface(rim)

static func accepted(rim: Transform3D, pending: Callable) -> Transform3D:
	return pending.call() if pending.is_valid() else rim
