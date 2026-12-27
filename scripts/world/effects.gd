extends Node3D
## One-shot impact effects. Kept small and readable — the brief asks for enough feedback to
## judge feel, not a particle showcase.
##
## Pooled (Stage D5-C): a fixed set of emitters, made once, each with its own process
## material, sharing one mesh; a burst takes an idle emitter, or the oldest one showing
## something of the same or lower priority, or is dropped. Before, every burst made a new
## emitter, process material and mesh and freed them on a timer — at a hundred enemies that
## was several allocations per hit. At most FRAME_BUDGET bursts start in one frame; the
## rest of that frame's low-priority bursts are dropped, so a wide sweep reads as a few
## sparks, not a cloud.
##
## Priorities: LOW a repeated minor hit, MID a strong hit, a death, a cast, HIGH the player
## being hurt and anything of the boss's.

enum Priority { LOW, MID, HIGH }

const POOL := 32
const MAX_AMOUNT := 40
const FRAME_BUDGET := 10

var _emitters: Array[Dictionary] = []
var _mesh: SphereMesh
var _frame := -1
var _this_frame := 0
var _serial := 0
## Game time (pausable, like the particles): a pause holds a burst and its slot together.
var _clock := 0.0

## Counts, for tests and measurements.
var started := 0
var dropped := 0
var sparks := 0
var casts := 0

func _ready() -> void:
	add_to_group("effects")
	_mesh = SphereMesh.new()
	_mesh.radius = 0.07
	_mesh.height = 0.14
	_mesh.radial_segments = 6
	_mesh.rings = 4
	for i in POOL:
		var p := GPUParticles3D.new()
		p.process_material = ParticleProcessMaterial.new()
		p.draw_pass_1 = _mesh
		p.amount = MAX_AMOUNT
		p.one_shot = true
		p.explosiveness = 0.92
		p.emitting = false
		p.hide()
		# Each fixed slot owns its mutable ink; arbitrary spark tints cannot
		# grow the shared Resources cache during a long fight.
		p.material_override = Stylized.unique_emissive(Color.WHITE, 2.6)
		p.local_coords = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_emitters.append({"node": p, "until": 0.0, "priority": -1, "serial": 0})
	var feedback := CombatFeedback.new()
	feedback.name = "CombatFeedback"
	add_child(feedback)
	Accessibility.changed.connect(_quiet_old_particles)
	RunState.run_started.connect(clear)

func _quiet_old_particles() -> void:
	if not Accessibility.reduced: return
	for slot in _emitters:
		(slot["node"] as GPUParticles3D).hide()

func _process(delta: float) -> void:
	_clock += delta
	for slot in _emitters:
		if float(slot.until)>0.0 and _clock>=float(slot.until):_retire(slot)

func _retire(slot: Dictionary) -> void:
	var p:GPUParticles3D=slot.node
	p.emitting=false
	p.hide()
	slot.until=0.0
	slot.priority=-1

func clear() -> void:
	for slot in _emitters:_retire(slot)
	_clock=0.0;_frame=-1;_this_frame=0;_serial=0
	started=0;dropped=0;sparks=0;casts=0

func paw_impact(at: Vector3) -> void:
	_burst(at, Color(1.0, 0.64, 0.26), 34, 3.2, 0.42, -6.0, Vector3.UP, 70.0, Priority.HIGH)

## `from`: where the blow came from (sparks fly away from it); INF for no direction.
func player_hit(at: Vector3, from: Vector3 = Vector3.INF) -> void:
	var dir := Vector3.UP if not from.is_finite() else ((at - from) * Vector3(1, 0, 1)).normalized() + Vector3.UP * 0.5
	_burst(at, Color(1.0, 0.36, 0.34), 22, 2.6, 0.34, -6.0, dir.normalized(), 55.0, Priority.HIGH)

func boss_hit(at: Vector3) -> void:
	_burst(at, Color(1.0, 0.86, 0.55), 14, 2.0, 0.26, -6.0, Vector3.UP, 70.0, Priority.HIGH)

## A soft puff, where a cat blinked out and where it came back: legible, not a flash.
func puff(at: Vector3, colour: Color) -> void:
	_burst(at, colour, 18, 1.4, 0.45, 0.4, Vector3.UP, 70.0, Priority.MID)

## Sparks thrown off a struck body along `dir` (Stage D5-C). `strength` 0..1 scales the count
## and speed; a strong hit asks at MID priority, an ordinary one at LOW.
func spark(at: Vector3, colour: Color, dir: Vector3, strength: float = 0.5, priority: int = Priority.LOW) -> void:
	sparks += 1
	var d := dir if dir.length_squared() > 1e-4 else Vector3.UP
	_burst(at, colour, int(lerpf(6.0, 16.0, strength)), lerpf(2.4, 4.0, strength), 0.22, -9.0,
		(d.normalized() + Vector3.UP * 0.35).normalized(), 32.0, priority)

## A small flash of motes where a spell leaves the caster.
func cast(at: Vector3, colour: Color) -> void:
	casts += 1
	_burst(at, colour, 6, 1.2, 0.18, 0.0, Vector3.UP, 90.0, Priority.LOW)

func _burst(at: Vector3, colour: Color, amount: int, speed: float, life: float, gravity: float,
		dir: Vector3, spread: float, priority: int) -> void:
	var now := _clock
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_this_frame = 0
	if _this_frame >= FRAME_BUDGET and priority < Priority.HIGH:
		dropped += 1
		return
	var slot := _take(priority, now)
	if slot.is_empty():
		dropped += 1
		return
	_this_frame += 1
	started += 1
	_serial += 1
	var p: GPUParticles3D = slot["node"]
	var mat := p.process_material as ParticleProcessMaterial
	mat.direction = dir
	mat.spread = spread
	mat.initial_velocity_min = speed * 0.4
	mat.initial_velocity_max = speed
	mat.gravity = Vector3(0, gravity, 0)
	mat.scale_min = 0.04
	mat.scale_max = 0.13
	mat.color = colour
	var ink:=p.material_override as StandardMaterial3D
	ink.albedo_color=colour
	ink.emission=colour
	ink.emission_energy_multiplier=2.6*Accessibility.flash_gain()
	p.amount_ratio = clampf(float(amount) / MAX_AMOUNT, 0.05, 1.0) * (0.30 if Accessibility.reduced else 1.0)
	p.lifetime = life
	p.show()
	p.global_position = at
	p.restart()
	p.emitting = true
	slot["until"] = now + life + 0.1
	slot["priority"] = priority
	slot["serial"] = _serial

func _take(priority: int, now: float) -> Dictionary:
	var victim: Dictionary = {}
	for e in _emitters:
		if now >= float(e["until"]):
			return e
		if int(e["priority"]) > priority:
			continue
		if victim.is_empty() or int(e["priority"]) < int(victim["priority"]) \
				or (int(e["priority"]) == int(victim["priority"]) and int(e["serial"]) < int(victim["serial"])):
			victim = e
	return victim

## Emitters showing something now. For tests and measurements.
func active() -> int:
	var now := _clock
	var n := 0
	for e in _emitters:
		if now < float(e["until"]):
			n += 1
	return n
