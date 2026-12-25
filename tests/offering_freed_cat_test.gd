extends "res://tests/ritual_blessing_test.gd"
## QA-only reproduction: real capture, free carried cat, call the two actual
## offering observers, then the original unmodified Ghost Whisperer free case.
func _ready() -> void:
	print("=== FREED HELD CAT GUARD / ORIGINAL BLESSING FIXTURE ===")
	await _start()
	var p: CharacterBody3D = _main.player
	p.control_enabled = true
	p.auto_attack = false
	p.global_position = Vector3(0,0,6.5)
	p.velocity = Vector3.ZERO
	p.model_root.rotation = Vector3.ZERO
	var c: Node3D = _cat(CatRegistry.NORMAL,p.global_position+Vector3(0.7,0,0))
	c.set_physics_process(false)
	await _ticks(2)
	p._try_catch()
	for i in 80:
		if p.is_carrying(): break
		await _ticks(1)
	check("actual accepted capture creates live held cat and valid offering aid",
		p.is_carrying() and c.get_parent()==p.carry_anchor and p._offering_aim.state==&"lined_up"
		and p._offering_aim.dot_count>0)
	var energy: int = _main.pit.energy
	c.free()
	var ownership: bool = p.is_carrying()
	# The variable now refers to an invalid freed instance. Never assign to a
	# typed Node before validating, and never mutate gameplay's old ownership.
	p._offering_aim.refresh(p)
	check("refresh directly on the freed tracked node clears old aim without touching ownership/energy",
		not is_instance_valid(p._carried_cat) and p.is_carrying()==ownership and _main.pit.energy==energy
		and p._offering_aim.state==&"hidden" and p._offering_aim.dot_count==0)
	p._offering_aim.reset(p)
	check("reset directly on freed tracked node is safe, hidden, and doesn't resurrect old ID",
		p._offering_aim.state==&"hidden" and p._offering_aim.dot_count==0 and p._offering_aim._blocked_cat_id==-1
		and p.is_carrying()==ownership)
	await _ticks(2)
	check("actual following physics ticks keep aid hidden, no stale object mutation",
		p._offering_aim.state==&"hidden" and _main.pit.energy==energy and not is_instance_valid(p._carried_cat))
	await _end()
	var gone := await _whisper_try(true,"free")
	check("the original blessed Ghost capture-and-queue_free path still removes whisper ring",
		gone["caught"] and gone["rings_after_free"]==0,str(gone))
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
