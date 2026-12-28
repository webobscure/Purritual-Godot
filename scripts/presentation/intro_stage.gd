extends Node3D
## Ash Road / Offering / Threshold. A hand-authored sequence; all five actor
## types are render-only GLB instances. There are no encounter or combat nodes.
const Hero := preload("res://scripts/presentation/cultist_model.gd")
const Staff := preload("res://scripts/presentation/ritual_staff_view.gd")
const StoryCat := preload("res://scripts/presentation/cat_model_view.gd")
const Feral := preload("res://assets/models/feral_readability/export/feral_ash.glb")
const GreatOne := preload("res://assets/models/great_one/export/great_one.glb")
const Roads := preload("res://scripts/presentation/intro_scenery.gd")
const SHARED_BLADE := "res://scripts/presentation/ash_katana_mesh.gd"
const ALTAR := Vector3(.35, .58, -.32)
var hero: Hero
var rig: Skeleton3D
var right_socket: BoneAttachment3D
var left_socket: BoneAttachment3D
var blade: Node3D
var staff: Staff
var camera: Camera3D
var foes: Array[Node3D] = []
var cats: Array[Node3D] = []
var boss: Node3D
var land: Roads
var bolt: MeshInstance3D
var slash: MeshInstance3D
var sigil: MeshInstance3D
var _players: Dictionary = {}
var _raised: OmniLight3D
var _face_key: OmniLight3D


func assemble() -> void:
	land = Roads.new()
	add_child(land)
	land.build()
	camera = Camera3D.new()
	camera.name = "FilmCamera"
	add_child(camera)
	camera.current = true
	hero = Hero.new()
	hero.model_path = "res://assets/models/cultist/export/cultist.glb"
	hero.name = "Cultist"
	add_child(hero)
	_register(hero)
	rig = hero.find_children("*","Skeleton3D",true,false)[0]
	right_socket = _socket("KatanaSocket", "dagger")
	left_socket = _socket("StaffSocket", "arm_L")
	blade = Node3D.new()
	blade.name = "AshBlade"
	right_socket.add_child(blade)
	if ResourceLoader.exists(SHARED_BLADE):
		var library := load(SHARED_BLADE)
		var official := MeshInstance3D.new()
		official.mesh = library.geometry()
		blade.add_child(official)
	else:
		land.prop_blade(blade) # cinematic can be cherry-picked without the drop system
	staff = Staff.new()
	left_socket.add_child(staff)
	for i in 2:
		var foe := Feral.instantiate() as Node3D
		foe.name = "Feral%d" % (i + 1)
		add_child(foe)
		foe.scale = Vector3.ONE * (1.13 if i == 0 else 1.24)
		for child in foe.find_children("*","MeshInstance3D",true,false):
			var mesh := child as MeshInstance3D
			for s in mesh.mesh.get_surface_count():
				var slot := mesh.mesh.surface_get_material(s).resource_name.trim_prefix("FR_")
				mesh.set_surface_override_material(s, FeralReadabilityView.material_for(slot, "ash"))
		_register(foe)
		foes.append(foe)
		var cat := StoryCat.new()
		cat.name = "PilgrimCat%d" % (i + 1)
		add_child(cat)
		cat.apply_look({}, &"orange_cat" if i == 0 else &"normal_cat")
		cat.scale = Vector3.ONE * 1.22
		cats.append(cat)
	boss = GreatOne.instantiate() as Node3D
	boss.name = "TheGreatOne"
	add_child(boss)
	_register(boss)
	# A native sculpt stores pigmentation in linear COLOR_0; glTF does not
	# consistently activate the material flag on every Godot rendering path.
	for me in boss.find_children("*","MeshInstance3D",true,false):
		var mi := me as MeshInstance3D
		if not mi.mesh is ArrayMesh: continue
		for surface in mi.mesh.get_surface_count():
			if (mi.mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR) == 0: continue
			var orig := mi.get_active_material(surface) as BaseMaterial3D
			if not orig: continue
			var own := orig.duplicate() as BaseMaterial3D
			own.vertex_color_use_as_albedo = true
			own.vertex_color_is_srgb = false
			if own.resource_name == "GreatOne_Eye" or orig.resource_name == "GreatOne_Eye":
				own.emission_enabled = true
				own.emission = Color("b18044")
				own.emission_energy_multiplier = .38
			mi.set_surface_override_material(surface,own)
	boss.position = Vector3(.6, .05, -6.5)
	boss.scale = Vector3.ONE * 1.02
	_face_key = OmniLight3D.new()
	_face_key.name = "MoonThroughGate"
	_face_key.light_color = Color("c4d2ec")
	_face_key.omni_range = 5.2
	_face_key.position = Vector3(-1.0,4.90,-3.84)
	add_child(_face_key)
	_raised = OmniLight3D.new()
	_raised.name = "AltarResponse"
	_raised.light_color = Color("ffc083")
	_raised.omni_range = 4.2
	_raised.position = ALTAR + Vector3.UP * .72
	add_child(_raised)
	bolt = land.jewel(self, Vector3.ZERO, .105, Color("9cf9db"))
	slash = land.sweep(self)
	sigil = land.ring(self, ALTAR + Vector3.UP * .02, .75, .018, Color("d79957"), .5)

func _socket(label: String, bone: String) -> BoneAttachment3D:
	var mount := BoneAttachment3D.new()
	mount.name = label
	rig.add_child(mount)
	mount.bone_name = bone
	return mount

func _register(actor: Node3D) -> void:
	var ap: AnimationPlayer = actor.find_children("*","AnimationPlayer",true,false)[0]
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_players[actor] = ap

func _clip(actor: Node3D, id: StringName, t: float, loop := true) -> void:
	var ap: AnimationPlayer = _players[actor]
	if not ap.has_animation(id): return
	if ap.assigned_animation != id or not ap.is_playing(): ap.play(id,0)
	var length := ap.get_animation(id).length
	var phase := fposmod(maxf(t,0), maxf(length,.001)) if loop else clampf(t,0,maxf(length-.001,0))
	ap.seek(phase,true)

func _staff_pose(show_tools: bool, cast_weight: float, reduced: bool, time: float) -> void:
	blade.visible = show_tools
	if not show_tools:
		staff.place(Transform3D.IDENTITY, Staff.Mode.HIDDEN)
		return
	var arm := rig.find_bone("arm_L")
	var pose_now := rig.global_transform * rig.get_bone_global_pose(arm)
	var grip := pose_now * Vector3(0,.2776,0)
	var front := -hero.global_basis.z.normalized()
	var out := hero.global_basis.x.normalized()
	# The right wrist's socket fixes the hilt; keep the blade outside the cloak.
	# During the cut its arc is intentionally different from the rigid staff.
	var cut := smoothstep(1.72,1.94,time)*(1.0-smoothstep(1.98,2.24,time))
	var axis_r := (front*(.81+cut*.40) + Vector3.UP*(.60-cut*1.16) - out*.24).normalized()
	var along_r := (-out).slide(axis_r).normalized()
	if right_socket.global_basis.determinant() > .0001:
		blade.global_basis = Basis(axis_r.cross(along_r),axis_r,along_r)
	var gesture := pose_now.basis.y.normalized().dot(front)
	var axis := (Vector3.UP + out * .38 + front * (.08 + gesture * .38 + cast_weight * 1.15)).normalized()
	var z := front.slide(axis).normalized()
	var x := axis.cross(z).normalized()
	staff.place(Transform3D(Basis(x,axis,z),grip), Staff.Mode.HELD)
	staff.set_glow_enabled(not reduced)

func pose(t: float, reduced: bool) -> void:
	var track := t < 5.65
	var offering := t >= 5.65 and t < 10.85
	var reveal := not track and not offering
	# I: keep his path and the path of the blade in the same screen direction.
	var hx := lerpf(-9.0,-.96,clampf(t / 5.65,0,1))
	hero.position = Vector3(hx, .06, .48)
	hero.rotation.y = -PI*.5
	if track:
		var slash_time := t - 1.7
		if slash_time >= 0 and slash_time < .55:
			_clip(hero,&"attack",slash_time*1.35,false)
		elif t >= 3.65 and t < 4.35:
			_clip(hero,&"attack",(t-3.65)*1.3,false)
		else:
			_clip(hero,&"run",t*1.45)
	for i in 2:
		var hit := 1.95 if i == 0 else 4.22
		var point := -5.73 if i == 0 else -.63
		var yoff := .46 if i == 0 else .30
		foes[i].visible = track and t < hit + 1.5
		foes[i].rotation.y = -PI*.5
		foes[i].position = Vector3(point + maxf(hit-t,0)*.79, .06, yoff)
		if t < hit:
			_clip(foes[i],&"run",t*1.55)
		else:
			_clip(foes[i],&"death",(t-hit)*1.3,false)
			foes[i].position.x += .25*smoothstep(hit,hit+.38,t)
	# II: sheath both weapons; an offering is placed, not attacked. The second
	# pilgrim runs in on the ground and jumps onto the stone under its own power.
	for cat in cats: cat.visible = not track
	if offering:
		hero.position.x = lerpf(-1.64,-.91,smoothstep(5.65,7.12,t))
		hero.rotation.y = -1.14
		if t < 7.45: _clip(hero,&"carry",t-5.65)
		elif t < 8.53: _clip(hero,&"offer",(t-7.45)*.91,false)
		else: _clip(hero,&"idle",t)
	var p := smoothstep(7.57,8.35,t)
	var first_at := ALTAR + Vector3(-.26,.025,-.03)
	var arm_mid := (hero.to_global(Vector3(0,.58,-.38)))
	cats[0].position = arm_mid.lerp(first_at,p) + Vector3.UP * sin(p*PI)*.18
	cats[0].rotation.y = -.72
	cats[0].set_pose("carried" if t < 7.62 else "idle")
	var q := smoothstep(8.60,9.54,t)
	var foot := Vector3(lerpf(-2.10,-.44,smoothstep(6.12,8.62,t)),.06,.02)
	cats[1].position = foot.lerp(ALTAR + Vector3(.28,.025,.19),q) + Vector3.UP * sin(q*PI)*.34
	cats[1].rotation.y = -1.52 if q < 1 else -.25
	cats[1].set_pose("run" if t < 9.5 else "alert", .85)
	var power := smoothstep(7.8,8.55,t)*.45 + smoothstep(9.15,10.3,t)*.55
	_raised.light_energy = power*(.35 if reduced else .65)
	sigil.visible = power>.02
	sigil.scale = Vector3.ONE*maxf(.001,power)
	# III: a reverse shot reveals the boss behind the ritual gate. The cultist
	# remains in the foreground with a weapon in either hand. No battle is started.
	boss.visible = reveal
	_face_key.light_energy = (1.8 + smoothstep(10.85,13.2,t)*1.20) if reveal else 0.0
	if reveal:
		hero.position = Vector3(-1.61,.06,.55)
		hero.rotation.y = -.21
		_clip(hero,&"idle",t)
		boss.rotation.y = -.12
		if t < 14.4: _clip(boss,&"idle",t)
		else: _clip(boss,&"paw_swipe_windup",clampf((t-14.4)*.50,0,.8),false)
	_staff_pose(not offering, smoothstep(3.54,4.0,t)*(1-smoothstep(4.08,4.44,t)), reduced,t)
	var v := clampf((t-3.98)/.24,0,1)
	bolt.visible = track and t >= 3.98 and t < 4.23
	bolt.position = staff.tip_position().lerp(foes[1].position+Vector3.UP*.51,v)
	bolt.scale = Vector3.ONE * (.7 if reduced else 1)
	slash.visible = not reduced and t >= 1.82 and t < 2.07
	slash.position = hero.position + Vector3(.53,.61,.07)
	slash.rotation = Vector3(-.65,2.7 + (t-1.82)*8,-.4)
	land.rim.light_energy = .48 if not reveal else lerpf(.32,.65,smoothstep(10.85,13.4,t))
	var eye: Vector3
	var look: Vector3
	if track:
		# Close tracking, opening into a wider two-shot to show impact.
		var wide := smoothstep(.60,1.54,t)
		var ahead := .34 + .30 * smoothstep(3,4,t)
		var x := hx
		eye = Vector3(x+2.10,1.15+wide*.46,3.15+wide*.66)
		look = Vector3(x+ahead,.68,.12)
		camera.fov = 42.0
		if reduced:
			# One still camera for this whole action, with room for both hits.
			eye = Vector3(-3.85,2.52,9.20)
			look = Vector3(-4.55,.61,.12)
			camera.fov = 48.0
	elif offering:
		var ease := 0.50 if reduced else smoothstep(5.65,10.85,t)
		eye = Vector3(1.05,1.41+ease*.30,3.2-ease*.28)
		look = Vector3(-.36+ease*.20,.65,-.10)
		camera.fov = 43
	else:
		var k := .38 if reduced else smoothstep(10.85,16.35,t)
		eye = Vector3(lerpf(.18,-.08,k),lerpf(1.42,1.25,k),lerpf(4.82,3.98,k))
		look = Vector3(lerpf(-.10,.34,k),lerpf(1.66,2.00,k),-4.85)
		camera.fov = 52.0
		if t >= 14.15:
			# Cut on the paw lifting. The final image is the actual boss's face,
			# not an extreme enlargement of the hero's back.
			var drift := .35 if reduced else smoothstep(14.15,16.55,t)
			eye = Vector3(-.72 + drift*.30,2.95 + drift*.12,-.93 - drift*.64)
			look = Vector3(.50,3.55,-5.70)
			camera.fov = 36.0
	camera.position = eye
	camera.look_at(look)
