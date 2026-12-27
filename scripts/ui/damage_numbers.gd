extends Node3D
## Retained, value-only floating damage numbers. Health has already accepted
## every amount. Enemy numbers preserve the existing per-enemy MERGE_S and
## 36-label low-priority cap; separate player/boss lanes cannot be crowded out.
## If a critical lane is saturated, accumulate the *new accepted amount* into
## its newest visible slot and refresh that reading, never discard it.
## No per-hit labels, tweens, timers or actor references survive the run.

const MERGE_S := 0.35
const STRONG_AT := 20
const MAX_ENEMY_LABELS := 36
const MAX_PLAYER_LABELS := 4
const MAX_BOSS_LABELS := 6
const PLAYER := &"player"
const BOSS := &"boss"
const ENEMY := &"enemy"

var shown: int = 0
var merged: int = 0
var skipped: int = 0
var critical_merged: int = 0
var critical_events: Dictionary = {PLAYER:0,BOSS:0}
var critical_amounts: Dictionary = {PLAYER:0,BOSS:0}
var _by_enemy: Dictionary = {} # instance id -> current mergeable slot
var _t: float = 0.0
var _serial := 0
var _pools: Dictionary = {ENEMY:[],PLAYER:[],BOSS:[]}

func _ready() -> void:
	add_to_group("damage_numbers")
	_build(ENEMY,MAX_ENEMY_LABELS)
	_build(PLAYER,MAX_PLAYER_LABELS)
	_build(BOSS,MAX_BOSS_LABELS)
	Events.damage_number.connect(_spawn)
	Events.enemy_hit_number.connect(_enemy_hit)
	RunState.run_started.connect(clear)
	set_process(false)

func _build(lane: StringName, count: int) -> void:
	for i in count:
		var label := Label3D.new()
		label.name = "%sDamage%d" % [String(lane).capitalize(),i]
		label.font_size = 64
		label.pixel_size = 0.006
		label.outline_size = 12
		label.outline_modulate = Color(0, 0, 0, 0.85)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.visible = false
		if lane==ENEMY:label.set_meta("enemy_hit",true)
		add_child(label)
		_pools[lane].append({"label":label,"lane":lane,"active":false,"id":0,"total":0,
			"until":0.0,"age":0.0,"serial":0,"origin":Vector3.ZERO,"colour":Color.WHITE,"pulse":0.0})

func _process(delta: float) -> void:
	_t += delta
	var live := false
	var seconds := Balance.DAMAGE_NUMBER_MS / 1000.0
	for slots in _pools.values():
		for slot in slots:
			if not slot.active:continue
			slot.age = float(slot.age)+delta
			if float(slot.age)>=seconds*1.45:
				_retire(slot)
				continue
			live=true
			var label: Label3D=slot.label
			label.global_position=(slot.origin as Vector3)+Vector3.UP*1.3*clampf(float(slot.age)/seconds,0.0,1.0)
			var colour:Color=slot.colour
			colour.a*=1.0-clampf((float(slot.age)-seconds*0.45)/seconds,0.0,1.0)
			label.modulate=colour
			slot.pulse=maxf(0.0,float(slot.pulse)-delta)
			label.scale=Vector3.ONE*(1.0+0.25*float(slot.pulse)/0.15)
	for id in _by_enemy.keys():
		var s:Dictionary=_by_enemy[id]
		if not s.active or _t>float(s.until):_by_enemy.erase(id)
	if not live:set_process(false)

func _retire(slot: Dictionary) -> void:
	if slot.lane==ENEMY and _by_enemy.get(slot.id,{})==slot:_by_enemy.erase(slot.id)
	slot.active=false
	var label: Label3D=slot.label
	label.hide()
	label.text=""
	label.scale=Vector3.ONE
	slot.total=0;slot.id=0;slot.age=0.0;slot.pulse=0.0

func clear() -> void:
	_by_enemy.clear()
	for slots in _pools.values():
		for slot in slots:_retire(slot)
	_t=0.0;_serial=0
	shown=0;merged=0;skipped=0;critical_merged=0
	critical_events={PLAYER:0,BOSS:0};critical_amounts={PLAYER:0,BOSS:0}
	set_process(false)

func active_count(lane: StringName = &"") -> int:
	var n:=0
	var lists:Array=_pools.values() if lane.is_empty() else [_pools.get(lane,[])]
	for slots in lists:
		for slot in slots:
			if slot.active:n+=1
	return n

func enemy_labels() -> int:return active_count(ENEMY)

## Exact sum of the numbers currently shown in a dedicated high-priority lane.
func critical_total(lane: StringName) -> int:
	var n:=0
	for slot in _pools.get(lane,[]):
		if slot.active:n+=int(slot.total)
	return n

func total_for(enemy: Node) -> int:
	if not is_instance_valid(enemy):return 0
	var s:Dictionary=_by_enemy.get(enemy.get_instance_id(),{})
	return int(s.get("total",0))

func _idle(lane: StringName) -> Dictionary:
	for slot in _pools[lane]:
		if not slot.active:return slot
	return {}

func _enemy_hit(enemy: Node3D, amount: int) -> void:
	if not is_instance_valid(enemy) or amount<=0:return
	var id := enemy.get_instance_id()
	var slot: Dictionary=_by_enemy.get(id,{})
	if not slot.is_empty() and slot.active and _t<=float(slot.until):
		slot.total+=amount
		slot.until=_t+MERGE_S
		_style(slot)
		(slot.label as Label3D).text=str(slot.total)
		slot.pulse=0.15
		(slot.label as Label3D).scale=Vector3.ONE*1.25
		merged+=1
		return
	slot=_idle(ENEMY)
	if slot.is_empty():
		skipped+=1
		return
	_start(slot,enemy.global_position+Vector3.UP*1.3,amount,Palette.DAMAGE_BOSS)
	slot.id=id;slot.until=_t+MERGE_S
	_style(slot)
	_by_enemy[id]=slot
	shown+=1

func _style(slot: Dictionary) -> void:
	var label:Label3D=slot.label
	if int(slot.total)>=STRONG_AT:
		label.font_size=70
		slot.colour=Color(1.0,0.78,0.3,(slot.colour as Color).a)
	else:
		label.font_size=44
		slot.colour=Color(0.95,0.9,0.8,minf((slot.colour as Color).a,0.8))
	var c:Color=slot.colour
	var seconds:=Balance.DAMAGE_NUMBER_MS/1000.0
	c.a*=1.0-clampf((float(slot.age)-seconds*.45)/seconds,0.0,1.0)
	label.modulate=c

func _spawn(world_position: Vector3, amount: int, colour: Color) -> void:
	if amount<=0 or not world_position.is_finite():return
	# All production direct numbers are actual enemy-boss or player wounds.
	# Reserve the HP/wound channel by the existing authored colour.
	var lane:=PLAYER if colour==Palette.DAMAGE_PLAYER else BOSS
	critical_events[lane]+=1
	critical_amounts[lane]+=amount
	var slot:=_idle(lane)
	if slot.is_empty():
		for s in _pools[lane]:
			if slot.is_empty() or int(s.serial)>int(slot.serial):slot=s
		amount+=int(slot.total)
		critical_merged+=1
	_start(slot,world_position,amount,colour)

func _start(slot: Dictionary, world_position: Vector3, total: int, colour: Color) -> void:
	_serial+=1
	slot.active=true;slot.serial=_serial;slot.age=0.0;slot.total=total;slot.pulse=0.0
	# Preserve the old cosmetic RNG consumption on every newly displayed
	# enemy/direct hit; RunState's named gameplay streams are never touched.
	slot.origin=world_position+Vector3(randf_range(-0.3,0.3),0,randf_range(-0.3,0.3))
	slot.colour=colour
	var label:Label3D=slot.label
	label.text=str(total);label.font_size=64;label.scale=Vector3.ONE
	label.modulate=colour;label.global_position=slot.origin;label.show()
	set_process(true)
