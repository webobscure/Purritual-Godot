extends "res://scripts/dev/feral_combat_adapter.gd"
const StaticDecor := preload("res://scripts/presentation/static_decor_batch.gd")
## The Shadow Creature's EnemyView since D13-C5 — the Feral (D13-C4): the approved D13-C3
## combat candidate as it is — the Ash
## model, the approved B Hit, paw supports on the arena's ground — plus what a melee enemy
## shows in the game: EnemyView's directional wind-up warning and its Spectral Decoy thread.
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
## Broadphase only: conservative bounds for the same original world-space
## circular supports. Every bucket retains original record order and exact
## Vector4 radius/top. If authored geometry is exceptional, use the complete
## original list rather than approximate it or allocate an unbounded grid.
const SUPPORT_CELL := 4.0
const SUPPORT_MARGIN := .001
const SUPPORT_MAX_COORD := 16384.0
const SUPPORT_MAX_REACH := 64.0
static var _patch_grid: Dictionary = {}
static var _grid_safe := true

func _ready() -> void:
	probe = _support_floor_at
	_read_ground()
	super._ready()

func update(enemy: Enemy, delta: float) -> void:
	super.update(enemy, delta)
	if corpse:
		return
	_update_attack_tell(enemy)
	_update_lure(enemy, delta)

## Mid-wind-up when the ritual took it: no ring, no thread.
func calm() -> void:
	clear_attack_tell()
	if _lure != null: _lure.visible = false

func die() -> void:
	clear_attack_tell()
	if _lure != null: _lure.visible = false
	super.die()

## As the D13-C scene's support_floor_at: a paw's 10 cm footprint on a raised patch stands
## on the patch; elsewhere the floor is 0.
func _support_floor_at(at: Vector3) -> float:
	var candidates: Array = _patches
	if _grid_safe and is_finite(at.x) and is_finite(at.z) and absf(at.x) <= SUPPORT_MAX_COORD and absf(at.z) <= SUPPORT_MAX_COORD:
		var cell := Vector2i(floori(at.x / SUPPORT_CELL), floori(at.z / SUPPORT_CELL))
		if not _patch_grid.has(cell): return 0.0
		candidates = _patch_grid[cell]
	var top := 0.0
	for patch: Vector4 in candidates:
		if Vector2(at.x - patch.x, at.z - patch.y).length() < patch.z + .10: top = maxf(top, patch.w)
	return top

func _index_patch(patch: Vector4) -> void:
	if not _grid_safe: return
	# Keep the entire original list for exceptional geometry or queries.
	if not patch.is_finite():
		_grid_safe = false
		return
	# The old maximum starts at zero; a finite nonpositive top never raises it.
	if patch.w <= 0.0: return
	var reach := patch.z + .10 + SUPPORT_MARGIN
	if reach <= 0.0 or reach > SUPPORT_MAX_REACH or absf(patch.x) + reach > SUPPORT_MAX_COORD or absf(patch.y) + reach > SUPPORT_MAX_COORD:
		_grid_safe = false
		return
	# Expand beyond each exact radius+0.10 before flooring cell boundaries.
	# The final circle test above is still the authoritative support decision.
	for x in range(floori((patch.x - reach) / SUPPORT_CELL), floori((patch.x + reach) / SUPPORT_CELL) + 1):
		for z in range(floori((patch.y - reach) / SUPPORT_CELL), floori((patch.y + reach) / SUPPORT_CELL) + 1):
			var cell := Vector2i(x, z)
			if not _patch_grid.has(cell): _patch_grid[cell] = []
			_patch_grid[cell].append(patch)

func _read_ground() -> void:
	var scene := get_tree().current_scene
	var arena: Node = _arena.get_ref() if _arena != null else null
	# The original cache is arena-scoped; not valid merely because an old
	# arena still lives for a deferred scene handoff.
	if arena != null and arena.is_inside_tree() and scene != null and scene.is_ancestor_of(arena):
		return
	_patches.clear()
	_patch_grid.clear()
	_grid_safe = true
	_arena = null
	arena = scene.find_child("Arena", true, false) if scene != null else null
	if arena == null or not arena.has_node("Ground"):
		return
	_arena = weakref(arena)
	for record in StaticDecor.records(arena.get_node("Ground")):
		if record.mesh is CylinderMesh:
			var cylinder := record.mesh as CylinderMesh
			# Ground also contains grass cones: their tips are not floor surfaces.
			if absf(cylinder.top_radius - cylinder.bottom_radius) > .00001: continue
			var at:Vector3=record.transform.origin
			var patch := Vector4(at.x,at.z,cylinder.top_radius,at.y+cylinder.height*.5)
			_patches.append(patch)
			_index_patch(patch)
