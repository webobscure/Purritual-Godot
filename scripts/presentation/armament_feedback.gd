extends Node3D
## Value-only presentation for committed actions and accepted contacts. No actor
## references, collision bodies, gameplay calls, timers, damage, RNG or HUD.
## Distinct quiet opening glyphs and bright compact hit stamps; an empty attack
## has ONLY the opening cue. One retained slot per phase/armament.
const IDS := [&"lunar_sickle", &"pilgrim_censer", &"bell_of_the_vow"]
const INKS := [Color("c4edff"), Color("a2f6d7"), Color("ffdd98")]
const LIGHT := Color("fff4de")
const RELEASE_S := 0.13
const HIT_S := 0.19
var slots: Dictionary = {}
var seen: Dictionary = {}
var sound_admitted: Dictionary = {}
var dropped := 0

static func cue_key(id: StringName, accepted: bool) -> String:
	return String(id) + ("_hit" if accepted else "_release")

func _ready() -> void:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.vertex_color_use_as_albedo = true
	ink.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	ink.billboard_keep_scale = true
	for style in IDS.size():
		for accepted in [false, true]:
			var key := cue_key(IDS[style], accepted)
			var mark := MeshInstance3D.new()
			mark.name = key
			mark.mesh = _geometry(style, accepted)
			mark.material_override = ink
			mark.top_level = true
			mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mark.custom_aabb = AABB(Vector3.ONE * -0.6, Vector3.ONE * 1.2)
			mark.hide()
			add_child(mark)
			slots[key] = {"node": mark, "age": 0.0, "frame": -1, "amount": 0,
				"accepted": accepted, "life": HIT_S if accepted else RELEASE_S}
	Events.armament_cue.connect(_cue)
	RunState.run_started.connect(clear)
	Events.level_state_changed.connect(_phase_changed)
	Accessibility.changed.connect(_sync_reduced)
	set_process(false)

func _phase_changed(_state: String) -> void:
	clear()

func _cue(id: StringName, accepted: bool, at: Vector3, amount: int, run_number: int) -> void:
	if run_number != RunState.run_number or not at.is_finite() or not IDS.has(id) \
			or (amount <= 0 if accepted else amount != 0):
		return
	var key := cue_key(id, accepted)
	seen[key] = int(seen.get(key, 0)) + 1
	var slot: Dictionary = slots[key]
	var frame := Engine.get_process_frames()
	if slot.frame == frame:
		dropped += 1
		return
	slot.frame = frame
	slot.age = 0.0
	slot.amount = amount
	var mark: MeshInstance3D = slot.node
	mark.global_position = at
	mark.show()
	_resize(slot)
	# Existing audio admission owns per-sound spacing, priority, eight voices and
	# both mute controls. Don't replay a dropped cue or alter the bus gain.
	if AudioManager.play(key):
		sound_admitted[key] = int(sound_admitted.get(key, 0)) + 1
	set_process(true)

func _process(delta: float) -> void:
	var live := false
	for slot in slots.values():
		var mark: MeshInstance3D = slot.node
		if not mark.visible:
			continue
		slot.age = float(slot.age) + maxf(delta, 0.0)
		if float(slot.age) >= float(slot.life):
			mark.hide()
			continue
		live = true
		_resize(slot)
	if not live:
		set_process(false)

func _resize(slot: Dictionary) -> void:
	var scale_factor := 0.86 if slot.accepted else 0.62
	if Accessibility.reduced:
		# Retain a smaller, static, non-flashing confirmation while reduced.
		scale_factor *= 0.78
	else:
		var age := float(slot.age)
		scale_factor *= lerpf(0.78, 1.0, smoothstep(0.0, 0.035, age)) * (1.0 - smoothstep(0.07, float(slot.life), age))
	(slot.node as MeshInstance3D).scale = Vector3.ONE * scale_factor

func _sync_reduced() -> void:
	for slot in slots.values():
		if (slot.node as MeshInstance3D).visible:
			_resize(slot)

func clear() -> void:
	for slot in slots.values():
		(slot.node as MeshInstance3D).hide()
		slot.age = 0.0
		slot.frame = -1
	set_process(false)

func marks_showing() -> int:
	var n := 0
	for slot in slots.values():
		if (slot.node as MeshInstance3D).visible:
			n += 1
	return n

static func _tri(v: PackedVector3Array, c: PackedColorArray, a: Vector2, b: Vector2, d: Vector2, colour: Color) -> void:
	for p in [a,b,d]:
		v.append(Vector3(p.x,p.y,0))
		c.append(colour)

static func _stroke(v: PackedVector3Array, c: PackedColorArray, a: Vector2, b: Vector2, w: float, colour: Color) -> void:
	var dir := (b-a).normalized()
	var n := Vector2(-dir.y,dir.x)*w
	var mid := a.lerp(b,0.5)
	_tri(v,c,a,mid+n,b,colour)
	_tri(v,c,a,b,mid-n,colour)

static func _diamond(v: PackedVector3Array, c: PackedColorArray, centre: Vector2, r: float, colour: Color) -> void:
	_tri(v,c,centre+Vector2(0,-r),centre+Vector2(r,0),centre+Vector2(0,r),colour)
	_tri(v,c,centre+Vector2(0,-r),centre+Vector2(0,r),centre+Vector2(-r,0),colour)

static func _geometry(style: int, accepted: bool) -> ArrayMesh:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var colour: Color = INKS[style] if accepted else INKS[style].darkened(0.21)
	match style:
		0: # blade arcs — hit adds its unmistakable crossing nick
			for i in 12:
				var a := -0.8 + float(i) * 2.45 / 12
				var b := -0.8 + float(i+1) * 2.45 / 12
				_stroke(v,c,Vector2(cos(a),sin(a))*.46,Vector2(cos(b),sin(b))*.46,.033,colour)
			if accepted:
				_stroke(v,c,Vector2(-.43,-.32),Vector2(.16,.29),.065,LIGHT)
		1: # incense curl — a contact has curling jade fragments around a spark
			for i in 10:
				var a := float(i) * 4.6 / 10
				var b := float(i+1) * 4.6 / 10
				_stroke(v,c,Vector2(cos(a),sin(a))*(.12+i*.026),Vector2(cos(b),sin(b))*(.12+(i+1)*.026),.043,colour)
			if accepted:
				for p in [Vector2(-.35,.17),Vector2(.39,.20),Vector2(-.10,-.43)]:
					_diamond(v,c,p,.072,colour)
		2: # resonating bronze — outward ringing brackets, hollow on release
			for side in [-1.0,1.0]:
				var a := Vector2(side*.12,.34)
				var b := Vector2(side*.19,-.04)
				var d := Vector2(side*.35,-.24)
				_stroke(v,c,a,b,.044,colour)
				_stroke(v,c,b,d,.044,colour)
				if accepted:
					_stroke(v,c,Vector2(side*.32,.20),Vector2(side*.47,.42),.038,LIGHT)
			_stroke(v,c,Vector2(-.35,-.24),Vector2(.35,-.24),.040,colour)
	if accepted:
		_diamond(v,c,Vector2.ZERO,0.095,LIGHT)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
