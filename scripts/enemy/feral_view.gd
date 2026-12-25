extends "res://scripts/dev/feral_combat_adapter.gd"
## The Shadow Creature's EnemyView since D13-C5 — the Feral (D13-C4): the approved D13-C3
## combat candidate as it is — the Ash
## model, the approved B Hit, paw supports on the arena's ground — plus what a melee enemy
## shows in the game: EnemyView's wind-up ring and its Spectral Decoy thread.
##
## Presentation only. Enemy moves and turns the body; the model never moves the root and
## nothing here changes timing, damage or state.
##
## The candidate itself still lives in scripts/dev/: its preview scenes, tests and review
## tools refer to those paths. Moving it into scripts/enemy/ is a follow-up.

## The ground patches the paws stand on (raised discs in Arena/Ground), from the arena they
## were read from; read again when the arena changes (a restart builds a new one).
static var _arena: WeakRef = null
static var _patches: Array[Vector4] = []

func _ready() -> void:
	probe = _support_floor_at
	_read_ground()
	super._ready()
	_make_ring(look.get("eyes", Color("ff5c7a")))

func update(enemy: Enemy, delta: float) -> void:
	super.update(enemy, delta)
	if corpse:
		return
	_ring.visible = enemy.state == Enemy.State.WINDUP and enemy.windup_kind() in [&"melee", &"snatch"]
	if _ring.visible:
		_open_ring(enemy, enemy.windup_progress())
	_update_lure(enemy, delta)

## Mid-wind-up when the ritual took it: no ring, no thread.
func calm() -> void:
	_ring.visible = false
	if _lure != null: _lure.visible = false

func die() -> void:
	_ring.visible = false
	if _lure != null: _lure.visible = false
	super.die()

## As the D13-C scene's support_floor_at: a paw's 10 cm footprint on a raised patch stands
## on the patch; elsewhere the floor is 0.
func _support_floor_at(at: Vector3) -> float:
	var top := 0.0
	for patch in _patches:
		if Vector2(at.x - patch.x, at.z - patch.y).length() < patch.z + .10: top = maxf(top, patch.w)
	return top

func _read_ground() -> void:
	var scene := get_tree().current_scene
	var arena: Node = _arena.get_ref() if _arena != null else null
	if arena != null and arena.is_inside_tree():
		return
	_patches.clear()
	_arena = null
	arena = scene.find_child("Arena", true, false) if scene != null else null
	if arena == null or not arena.has_node("Ground"):
		return
	_arena = weakref(arena)
	for mesh in arena.get_node("Ground").find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh is CylinderMesh:
			var cylinder := mesh.mesh as CylinderMesh
			# Ground also contains grass cones: their tips are not floor surfaces.
			if absf(cylinder.top_radius - cylinder.bottom_radius) > .00001: continue
			_patches.append(Vector4(mesh.global_position.x, mesh.global_position.z, cylinder.top_radius, mesh.global_position.y + cylinder.height * .5))
