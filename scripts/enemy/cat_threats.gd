class_name CatThreats
extends Node3D
## Which cats a Tiny Demon may go after, and who has called which: one index for every
## demon, rebuilt REFRESH_S apart, so no demon searches the cats every tick.
##
## A cat is up for theft when it is loose and could be caught right now (a Ghost in its
## ethereal phase cannot), is no rarer than the demon will take (Golden, Legendary, never
## is), is not by the pit, and is within NEAR_PLAYER_M of the player — a theft happens where
## the player can see it and answer it, never across the map. One demon per cat (claims); at most MAX_STOLEN cats in
## demons' hands at once. A cat under threat — claimed by a demon close to it, being grabbed,
## or held — shows a warning mark above it; nothing else does.

const RescuePrompt := preload("res://scripts/presentation/rescue_prompt.gd")
const Glyph := preload("res://scripts/presentation/wayfinding_glyphs.gd")
const REFRESH_S := 0.4
const PIT_CLEARANCE := 3.0
const MAX_STOLEN := 2
const WARN_RADIUS := 7.0
const NEAR_PLAYER_M := 16.0

var _candidates: Array = []         # cats, by serial
var _claims: Dictionary = {}        # cat instance id -> demon
var _claimed_by: Dictionary = {}    # demon instance id -> cat
var _left: float = 0.0
var _marks: Dictionary = {}         # cat instance id -> MeshInstance3D

var _prompt: RescuePrompt

static func of(tree: SceneTree) -> CatThreats:
	var found := tree.get_first_node_in_group("cat_threats") as CatThreats
	if found == null:
		found = CatThreats.new()
		tree.current_scene.add_child(found)
	return found

func _ready() -> void:
	add_to_group("cat_threats")
	Events.cat_freed.connect(_on_freed)

func _on_freed(cat: Node3D, _by: Node3D) -> void:
	var id := cat.get_instance_id()
	var mark: MeshInstance3D = _marks.get(id)
	if is_instance_valid(mark):
		mark.hide()
		mark.queue_free()
		_marks.erase(id)
	if is_instance_valid(_prompt) and _prompt.cat_id == id: _prompt.dismiss()

func stolen_count() -> int:
	var n := 0
	for c in get_tree().get_nodes_in_group("cats"):
		if c.has_method("is_stolen") and c.is_stolen():
			n += 1
	return n

func may_steal(cat: Node3D, max_rarity: int) -> bool:
	if cat == null or not is_instance_valid(cat) or not cat.is_inside_tree():
		return false
	if not cat.can_be_caught() or cat.is_rescue_protected() or cat.definition.rarity > max_rarity:
		return false
	var pit := get_tree().get_first_node_in_group("ritual_pit") as Node3D
	if pit != null:
		var d := Vector2(cat.global_position.x - pit.global_position.x, cat.global_position.z - pit.global_position.z).length()
		if d < Balance.pit_radius() + PIT_CLEARANCE:
			return false
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null and cat.global_position.distance_to(player.global_position) > NEAR_PLAYER_M:
		return false
	# SALT CIRCLE (Stage D1): loose cats this close to the player are under their protection.
	# Asked here, so it holds for a demon choosing, keeping its claim, and closing its grab.
	var salt: float = BlessingRules.at(BlessingRules.SALT_RADIUS_M, BlessingRegistry.SALT_CIRCLE)
	if salt > 0.0 and player != null and cat.global_position.distance_to(player.global_position) <= salt:
		return false
	return World.is_inside(cat.global_position, 1.0)

## The nearest unclaimed cat within `radius` of `at` that `demon` may take, claimed for it;
## null if none (or too many are already stolen).
func claim_nearest(demon: Node3D, at: Vector3, radius: float, max_rarity: int) -> Node3D:
	_refresh_if_due()
	if stolen_count() >= MAX_STOLEN:
		return null
	var best: Node3D = null
	var best_d := radius
	for cat in _candidates:
		if not is_instance_valid(cat) or not cat.is_inside_tree() or cat.is_queued_for_deletion():
			continue # a cached candidate can disappear before the next 0.4s refresh
		var owner = _claims.get(cat.get_instance_id())
		if (owner != null and owner != demon) or not may_steal(cat, max_rarity):
			continue
		var d: float = cat.global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = cat
	if best != null:
		release_claim(demon)
		_claims[best.get_instance_id()] = demon
		_claimed_by[demon.get_instance_id()] = best
	return best

func claim_of(demon: Node3D) -> Node3D:
	var c: Node3D = _claimed_by.get(demon.get_instance_id())
	return c if c != null and is_instance_valid(c) else null

func release_claim(demon: Node3D) -> void:
	var c = _claimed_by.get(demon.get_instance_id())
	_claimed_by.erase(demon.get_instance_id())
	if c != null and is_instance_valid(c):
		_claims.erase(c.get_instance_id())
	else:
		for k in _claims.keys():
			if _claims[k] == demon:
				_claims.erase(k)

func claimant_of(cat: Node3D) -> Node3D:
	var d = _claims.get(cat.get_instance_id())
	return d if d != null and is_instance_valid(d) else null

## A claim is only intent. A completed player/leash claim invalidates it immediately,
## including the demon's local goal, even while its grab is winding up.
func release_cat_claim(cat: Node3D) -> void:
	var d := claimant_of(cat)
	if d != null:
		release_claim(d)
		d.forget_cat_target(cat)

func _refresh_if_due() -> void:
	if _left > 0.0 and not _candidates.is_empty():
		return
	_left = REFRESH_S
	_candidates = []
	for c in get_tree().get_nodes_in_group("cats"):
		if c.has_method("is_available") and c.is_available():
			_candidates.append(c)
	_candidates.sort_custom(func(a, b) -> bool: return a.serial < b.serial)

## On physics ticks, as the demons that ask it: its refreshes and dropped claims fall on the
## same ticks for one seed (frame time would not).
func _physics_process(delta: float) -> void:
	_left -= delta
	# Claims on cats or demons that are gone are dropped.
	for k in _claims.keys():
		var d = _claims[k]
		if d == null or not is_instance_valid(d) or d.is_dead() or d.is_leaving():
			_claims.erase(k)
	for k in _claimed_by.keys():
		var c = _claimed_by[k]
		if c == null or not is_instance_valid(c):
			_claimed_by.erase(k)
	_update_marks()

## The warning: above a cat that is held, being grabbed, or claimed by a demon within
## WARN_RADIUS. One shared glyph per active claim; none for cats nobody is after.
func _update_marks() -> void:
	var want := {}
	for c in get_tree().get_nodes_in_group("cats"):
		if not is_instance_valid(c):
			continue
		var threat := ""
		if c.has_method("is_stolen") and c.is_stolen():
			threat = "held"
		else:
			var d := claimant_of(c)
			if d != null and d.global_position.distance_to(c.global_position) < WARN_RADIUS:
				threat = "grab" if d.is_grabbing() else "near"
		if threat != "":
			want[c.get_instance_id()] = [c, threat]
	for k in _marks.keys():
		if not want.has(k):
			_marks[k].queue_free()
			_marks.erase(k)
	for k in want:
		var c: Node3D = want[k][0]
		var mark: MeshInstance3D = _marks.get(k)
		if mark == null:
			mark = Glyph.sign_node(Glyph.THREAT, .42)
			mark.name = "TheftWarning"
			add_child(mark)
			_marks[k] = mark
		# Steady at both stages. A grab/held cat gets a larger sign, not a
		# flashing colour or a pulsing letter. Leave room for a chosen-cat seal.
		var urgent: bool = want[k][1] != "near"
		var glyph := Glyph.mesh_for(Glyph.THREAT, true, urgent)
		if mark.mesh != glyph:
			mark.mesh = glyph
		mark.scale = Vector3.ONE * (.50 if urgent else .42)
		mark.global_position = c.global_position + Vector3.UP * 2.30

	_update_rescue_prompt(want)

func _update_rescue_prompt(want: Dictionary) -> void:
	var held := []
	for id in want:
		if want[id][1] == "held": held.append(want[id][0])
	if held.is_empty():
		if is_instance_valid(_prompt): _prompt.dismiss()
		return
	var cam := get_viewport().get_camera_3d()
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if cam == null or player == null:
		if is_instance_valid(_prompt): _prompt.dismiss()
		return
	# Both cats retain their theft triangles; only one gets words.
	held.sort_custom(func(a: Node3D,b: Node3D) -> bool:
		var da := a.global_position.distance_squared_to(player.global_position)
		var db := b.global_position.distance_squared_to(player.global_position)
		return da < db if not is_equal_approx(da,db) else a.serial < b.serial)
	if not is_instance_valid(_prompt):
		_prompt = RescuePrompt.new()
		add_child(_prompt)
	for cat: Node3D in held:
		if _prompt.present(cat, _marks[cat.get_instance_id()], cam): return
	_prompt.dismiss()

func mark_count() -> int:
	return _marks.size()
