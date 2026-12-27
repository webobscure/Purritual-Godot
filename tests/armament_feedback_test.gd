extends "res://tests/armaments_test.gd"
## Real stage, all three staged rank-one upgrades, actual input and accepted
## Health. Enemy fixtures freeze AI only. Audio clock/voice hold make admission
## receipts inspectable under fast headless fixed-FPS, but play() and buses are real.
const SICKLE := &"lunar_sickle"
const CENSER := &"pilgrim_censer"
const VOW := &"bell_of_the_vow"
var fx: Node
var cues: Array[Dictionary] = []
var previous_reduced := false
var previous_master := 100
var previous_effects := 100

func _run() -> void:
	get_window().size = Vector2i(1280,720)
	await _start()
	_quiet()
	previous_reduced = Accessibility.reduced
	previous_master = AudioManager.volume(&"master")
	previous_effects = AudioManager.volume(&"effects")
	AudioManager.choose_volume(&"master",100)
	AudioManager.choose_volume(&"effects",100)
	Accessibility.choose_reduced(false)
	fx = get_tree().get_first_node_in_group("effects").get_node("CombatFeedback/ArmamentFeedback")
	Events.armament_cue.connect(_receipt)
	for id in [SICKLE,CENSER,VOW]:
		check("actual UpgradeManager takes staged rank %s" % id, RunState.upgrades.take(UpgradeRegistry.get_upgrade(id)))
	check("six fixed world-space, depth-tested glyphs; no HUD/overlap node", fx.slots.size() == 6 and fx.get_child_count() == 6 and fx.slots.values().all(func(s: Dictionary) -> bool: return not s.node.material_override.no_depth_test and s.node.top_level))
	_bank_checks()
	await _sickle()
	await _censer()
	await _bell()
	_pool_checks()
	Accessibility.choose_reduced(previous_reduced)
	AudioManager.choose_volume(&"master",previous_master)
	AudioManager.choose_volume(&"effects",previous_effects)
	AudioManager.clock_override_ms = -1
	AudioManager.voice_ms_override = -1
	AudioManager.stop_all()
	Events.armament_cue.disconnect(_receipt)
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures == 0 else 1)

func _key(id: StringName, accepted: bool) -> String:
	return String(id) + ("_hit" if accepted else "_release")

func _receipt(id: StringName, accepted: bool, at: Vector3, amount: int, run: int) -> void:
	var event := _key(id,accepted)
	var voice_ok := false
	for i in AudioManager._voices.size():
		if AudioManager._voices[i].get("event", "") == event:
			var player: AudioStreamPlayer = AudioManager._players[i]
			voice_ok = player.stream == AudioManager._bank[event] and player.bus == &"Ritual Effects" and player.playing
			if voice_ok: break
	var slot: Dictionary = fx.slots[event]
	var muted := AudioServer.is_bus_mute(AudioServer.get_bus_index("Ritual Effects")) or AudioServer.is_bus_mute(0)
	cues.append({"key":event,"at":at,"amount":amount,"run":run,"voice":voice_ok,"muted":muted,
		"mark":slot.node.visible and slot.node.global_position.distance_to(at)<.002,"mesh":slot.node.mesh.get_instance_id()})

func _records(id: StringName, accepted: bool) -> Array:
	return cues.filter(func(c: Dictionary) -> bool: return c.key == _key(id,accepted))

func _reset_audio() -> void:
	AudioManager.stop_all()
	AudioManager.reset_stats()
	AudioManager.clock_override_ms = 10000
	AudioManager.voice_ms_override = 10000

func _bank_checks() -> void:
	var unique: Dictionary = {}
	var unique_meshes: Dictionary = {}
	var all_valid := true
	for key in fx.slots:
		var wave: AudioStreamWAV = AudioManager._bank[key]
		var peak := 0
		for i in range(0,wave.data.size(),2): peak = maxi(peak,absi(wave.data.decode_s16(i)))
		all_valid = all_valid and wave.get_length() > .07 and wave.get_length() < .28 and peak > 300 and peak < 20000 and wave.data.decode_s16(0) == 0
		unique[hash(wave.data)] = true
		unique_meshes[fx.slots[key].node.mesh.get_instance_id()] = true
	check("six distinct non-silent short source waveforms, bounded amplitude and distinct glyphs", all_valid and unique.size() == 6 and unique_meshes.size() == 6)

func _sickle() -> void:
	_place_player(Vector3(0,0,10),Vector3.RIGHT)
	await _ticks(4)
	var w: Node = p.weapons.weapon(SICKLE)
	_reset_audio()
	var rng := RunState.rng(RunState.STREAM_UPGRADES).state
	await _tap_mouse(MOUSE_BUTTON_RIGHT,p.global_position+Vector3.RIGHT*6)
	for i in 45:
		if w.active: break
		await _ticks(1)
	var released := _records(SICKLE,false)
	check("real empty RMB launches one blade and one actual release voice/mark at body origin", w.active and released.size()==1 and released[0].voice and released[0].mark and released[0].amount==0 and absf(released[0].at.y-.72)<.01)
	await _ticks(100)
	check("empty flight retires without fabricated hit signal/voice", not w.active and _records(SICKLE,true).is_empty() and not AudioManager.playing_events().has(_key(SICKLE,true)))
	await _cooldown()
	check("presentation generated no extra upgrade RNG", RunState.rng(RunState.STREAM_UPGRADES).state == rng)
	var a := _dummy(Vector3.RIGHT*2.7)
	var blocked := _dummy(Vector3.RIGHT*4.4)
	blocked.health.grant_invulnerability(99999)
	await _ticks(4)
	_reset_audio()
	await _tap_mouse(MOUSE_BUTTON_RIGHT,p.global_position+Vector3.RIGHT*6)
	await _ticks(100)
	var hit := _records(SICKLE,true)
	check("accepted outbound/recall contacts each add one genuine 8 cue, rejected target adds none", a.health.hp==68 and blocked.health.hp==100 and hit.size()==2 and hit.all(func(c:Dictionary)->bool:return c.amount==8 and c.mark and c.at.distance_to(a.global_position)<1.1))
	check("contact sound admitted via real WAV Effects voice, not at blocked target", hit.size()==2 and hit[0].voice and fx.sound_admitted.get(_key(SICKLE,true),0)>0 and _records(SICKLE,false).size()==2)
	a.queue_free(); blocked.queue_free()
	await _ticks(4)

func _censer() -> void:
	_place_player(Vector3(0,0,10),Vector3.RIGHT)
	await _ticks(4)
	var w: Node = p.weapons.weapon(CENSER)
	_reset_audio()
	Accessibility.choose_reduced(true)
	AudioManager.choose_volume(&"effects",0)
	Input.action_press("move_right")
	for i in 45:
		await _ticks(1)
		if w.deployments>0:break
	Input.action_release("move_right")
	var key := _key(CENSER,false)
	var mark: Dictionary = {}
	for m in w.marks:
		if m.active: mark=m; break
	var rec := _records(CENSER,false)
	check("actual walking ember emits exactly one deployment cue on muted real Effects bus", rec.size()==1 and rec[0].voice and rec[0].muted and rec[0].mark and rec[0].amount==0 and not mark.is_empty() and rec[0].at.distance_to(mark.at+Vector3.UP*.34)<.005)
	if mark.is_empty(): return
	var size: Vector3 = fx.slots[key].node.scale
	var ttl: float = fx.slots[key].age
	Pause.request(&"feedback_test")
	await _ticks(20)
	check("paused reduced cue freezes and stays legible", fx.slots[key].age==ttl and fx.slots[key].node.scale==size and fx.slots[key].node.visible)
	Pause.release(&"feedback_test")
	await _ticks(2)
	check("reduced mode static glyph does not pulse or grow", fx.slots[key].node.scale==size and size.x<.6)
	var e := _dummy(mark.at+Vector3.BACK*.7-p.global_position)
	e.health.grant_invulnerability(99999)
	await _ticks(5)
	check("invulnerable overlap keeps ember, makes no hit cue", e.health.hp==100 and mark.active and _records(CENSER,true).is_empty())
	e.health._invuln_left = 0
	await _ticks(3)
	var hits := _records(CENSER,true)
	check("real accepted 7 extinguishes ember, distinct confirmed glyph/audio even when muted", e.health.hp==93 and not mark.active and hits.size()==1 and hits[0].amount==7 and hits[0].voice and hits[0].muted and hits[0].mark and hits[0].mesh!=rec[0].mesh and hits[0].at.distance_to(e.global_position)<1.1)
	e.queue_free()
	await _ticks(4)
	AudioManager.choose_volume(&"effects",100)
	Accessibility.choose_reduced(false)

func _wait_bell(w: Node) -> void:
	for i in 200:
		if w.ready_to_ring() and not p.is_swinging():break
		await _ticks(1)

func _bell() -> void:
	_place_player(Vector3(0,0,10),Vector3.FORWARD)
	await _ticks(2)
	var w:Node = p.weapons.weapon(VOW)
	await _wait_bell(w)
	_reset_audio()
	await _tap_mouse(MOUSE_BUTTON_LEFT,p.global_position+Vector3.FORWARD*2)
	await _ticks(35)
	var rec := _records(VOW,false)
	check("real ready empty swing spends vow, only tap/release voice and mark", w.committed_ready_swings==1 and w.bonus_hits==0 and rec.size()==1 and rec[0].voice and rec[0].mark and _records(VOW,true).is_empty())
	await _wait_bell(w)
	var blocked := _dummy(Vector3(0,0,-1.05))
	blocked.health.grant_invulnerability(99999)
	var late := _dummy(Vector3(0,0,3.8))
	late.health.damage_modifier = func(amount:int,_origin:Vector3)->int:return amount/2
	await _ticks(3)
	_reset_audio()
	AudioManager.choose_volume(&"master",0)
	await _tap_mouse(MOUSE_BUTTON_LEFT,blocked.global_position)
	for i in 24:
		if p.attack_area.is_open() and p.attack_area._already_hit.has(blocked.get_instance_id()):break
		await _ticks(1)
	check("same real charged window rejects invulnerable target without hit sound or mark", blocked.health.hp==100 and w.window_prepared() and _records(VOW,true).is_empty())
	late.global_position = p.global_position+Vector3(.4,0,-1.05)
	await _ticks(28)
	var hits := _records(VOW,true)
	check("one same-transaction mitigated 11 accepted, authentic bronze confirmation at body rim", late.health.hp==89 and blocked.health.hp==100 and w.bonus_hits==1 and hits.size()==1 and hits[0].amount==11 and hits[0].voice and hits[0].mark and hits[0].muted and hits[0].at.distance_to(late.global_position)<1.1)
	check("legacy dagger contact retained actual accepted amount, no duplicate Health wound", _hits(late,11)==1 and _records(VOW,false).size()==2)
	AudioManager.choose_volume(&"master",100)
	blocked.queue_free();late.queue_free()
	await _ticks(4)

func _pool_checks() -> void:
	# Direct presentation injection ONLY to stress the allocation guard; the
	# combat checks above never synthesize cue events.
	fx.clear()
	_reset_audio()
	var before: int = fx.dropped
	var run := RunState.run_number
	for i in 10:
		for id in [SICKLE,CENSER,VOW]:
			fx._cue(id,false,Vector3.ZERO,0,run)
			fx._cue(id,true,Vector3.ZERO,7,run)
	check("60 same-frame presentation requests reuse six glyphs/six voices; duplicates throttled", fx.marks_showing()==6 and fx.get_child_count()==6 and fx.dropped-before==54 and AudioManager.admitted==6 and AudioManager.active_voices()<=AudioManager.MAX_VOICES)
	var seen_before: int = fx.seen[_key(SICKLE,true)]
	fx._cue(SICKLE,true,Vector3.ZERO,0,run)
	fx._cue(SICKLE,true,Vector3.ZERO,7,run-1)
	fx._cue(SICKLE,true,Vector3.INF,7,run)
	check("stale run, nonfinite contact and nonaccepted amount cannot yield cue", fx.seen[_key(SICKLE,true)]==seen_before)
	# The new transient sounds cannot cut a critical cue, even when all are
	# requested repeatedly under the existing manager's priority/spacing rules.
	fx.clear()
	_reset_audio()
	AudioManager.play("boss_summon")
	for i in 12:
		for id in [SICKLE,CENSER,VOW]:
			fx._cue(id,false,Vector3.ZERO,0,run)
			fx._cue(id,true,Vector3.ZERO,7,run)
	check("new cue storm preserves critical voice and fixed eight-voice limit", AudioManager.instances("boss_summon")==1 and AudioManager.active_voices()<=8 and AudioManager._players.size()==8)
	main.flow.debug_force_summon()
	check("actual phase transition clears existing transient presentation", fx.marks_showing()==0)
