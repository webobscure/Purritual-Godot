extends Node3D
## Floating damage numbers. Listens on the event bus, so nothing has to know it exists.
##
## The player's and the boss's hits (Events.damage_number) show as they always did. Hits on
## enemies (Events.enemy_hit_number, Stage C2) are added up per enemy: a hit within
## MERGE_S of that enemy's last number joins it — the number grows instead of another one
## appearing — so a crowd under the swing, the sigils and the bolts shows one figure per
## enemy rather than dozens. An ordinary enemy hit is small and pale; a big one (a total of
## STRONG_AT or more) is large and gold. At most MAX_ENEMY_LABELS float at once; a hit that
## would need another is still dealt in full — only its number is not drawn. Presentation
## only: Health has already applied every point.

const MERGE_S := 0.35
const STRONG_AT := 20
const MAX_ENEMY_LABELS := 36

var shown: int = 0
var merged: int = 0
var skipped: int = 0
var _by_enemy: Dictionary = {}      # enemy instance id -> {label, total, until}
var _t: float = 0.0

func _ready() -> void:
	add_to_group("damage_numbers")
	Events.damage_number.connect(_spawn)
	Events.enemy_hit_number.connect(_enemy_hit)

func _process(delta: float) -> void:
	_t += delta
	for k in _by_enemy.keys():
		var e: Dictionary = _by_enemy[k]
		if _t > e["until"] or not is_instance_valid(e["label"]):
			_by_enemy.erase(k)

func enemy_labels() -> int:
	var n := 0
	for c in get_children():
		if c.has_meta("enemy_hit"):
			n += 1
	return n

## The total currently shown over `enemy` (tests).
func total_for(enemy: Node) -> int:
	var e: Dictionary = _by_enemy.get(enemy.get_instance_id(), {})
	return int(e.get("total", 0))

func _enemy_hit(enemy: Node3D, amount: int) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var id := enemy.get_instance_id()
	var e: Dictionary = _by_enemy.get(id, {})
	if not e.is_empty() and _t <= e["until"] and is_instance_valid(e["label"]):
		e["total"] += amount
		e["until"] = _t + MERGE_S
		var label: Label3D = e["label"]
		label.text = str(e["total"])
		_style(label, e["total"])
		label.scale = Vector3.ONE * 1.25
		merged += 1
		return
	if enemy_labels() >= MAX_ENEMY_LABELS:
		skipped += 1
		return
	var l := _make(enemy.global_position + Vector3.UP * 1.3, str(amount), Palette.DAMAGE_BOSS)
	l.set_meta("enemy_hit", true)
	_style(l, amount)
	_by_enemy[id] = {"label": l, "total": amount, "until": _t + MERGE_S}
	shown += 1

func _style(label: Label3D, total: int) -> void:
	if total >= STRONG_AT:
		label.font_size = 70
		label.modulate = Color(1.0, 0.78, 0.3, label.modulate.a)
	else:
		label.font_size = 44
		label.modulate = Color(0.95, 0.9, 0.8, minf(label.modulate.a, 0.8))

func _spawn(world_position: Vector3, amount: int, colour: Color) -> void:
	_make(world_position, str(amount), colour)

func _make(world_position: Vector3, text: String, colour: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = 0.006
	label.modulate = colour
	label.outline_size = 12
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	add_child(label)
	label.global_position = world_position + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))

	var seconds := Balance.DAMAGE_NUMBER_MS / 1000.0
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "global_position:y", label.global_position.y + 1.3, seconds)
	tween.tween_property(label, "scale", Vector3.ONE, 0.15)
	tween.tween_property(label, "modulate:a", 0.0, seconds).set_delay(seconds * 0.45)
	tween.chain().tween_callback(label.queue_free)
	return label
