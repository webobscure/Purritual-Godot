extends "res://scripts/enemy/enemy_view.gd"
## Distinct low-poly ossuary figure, with an articulated bell hand. A crescent
## of separate mint glyphs identifies invocation, not a red damage area.
const DistrictMotion:=preload("res://scripts/enemy/district_actor_motion.gd")
var _load_swing:=DistrictMotion.new()
var _clapper:MeshInstance3D
var _arm: Node3D
var _bell: Node3D
var _summon_mark: Node3D
var _runes: Array[MeshInstance3D] = []
var _mark_ink: StandardMaterial3D

func _piece(parent: Node3D, name: String, mesh: Mesh, pos: Vector3, mat: Material, dims := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name=name
	n.mesh=mesh
	n.material_override=mat
	n.position=pos
	n.scale=dims
	n.rotation=rot
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

func _build() -> void:
	var bone := _body_material(look.get("body",Color("c6bea4")),look.get("accent",Color("3b6c66")))
	var cloak := _flat_lit(Color("263e43"))
	var trim := _flat_lit(Color("648c80"))
	var hollow := _flat_lit(Color("192c32"))
	var brass := _flat_lit(Color("c3a25d"))
	var edge := _flat_lit(Color("e5c27b"))
	_pivot=Node3D.new()
	_pivot.name="Pivot"
	add_child(_pivot)
	# Tattered cassock / narrow rib cage. Skull and jaw distinct from the ranged
	# bony staff cultist; split visible shoulder and bone hand around the bell.
	_piece(_pivot,"Cassock",Resources.cylinder(.22,.40,.72,7),Vector3(0,.39,.03),cloak)
	_body=_piece(_pivot,"Ribcage",Resources.capsule(.23,.54),Vector3(0,.94,-.02),bone,Vector3(.96,1,.74))
	for i in 3:
		_piece(_pivot,"Rib%d"%i,Resources.box(Vector3(.34-i*.03,.042,.08)),Vector3(0,.80+i*.12,-.175),trim)
	_piece(_pivot,"Skull",Resources.sphere(.23,7,9),Vector3(0,1.42,-.07),bone,Vector3(.93,1.12,.86))
	_piece(_pivot,"Jaw",Resources.box(Vector3(.24,.12,.17)),Vector3(0,1.27,-.13),bone)
	_piece(_pivot,"Hood",Resources.cylinder(.055,.30,.40,7),Vector3(0,1.57,.055),cloak,Vector3(1,1,.93),Vector3(-.2,0,0))
	for hand in [-1,1]:
		_piece(_pivot,"Socket",Resources.sphere(.082,6,8),Vector3(hand*.091,1.43,-.244),hollow)
		var eye := _piece(_pivot,"Eye",Resources.sphere(.042,6,8),Vector3(hand*.091,1.44,-.299),Resources.emissive(look.get("eyes",Color("a7ffcf")),2.0))
		_eyes.append(eye)
	_piece(_pivot,"LeftSleeve",Resources.capsule(.10,.48),Vector3(-.34,.93,-.03),cloak,Vector3.ONE,Vector3(0,0,-.55))
	_piece(_pivot,"LeftHand",Resources.sphere(.10,6,8),Vector3(-.47,.72,-.06),bone)
	_arm=Node3D.new()
	_arm.name="BellArm"
	_pivot.add_child(_arm)
	_arm.position=Vector3(.28,1.11,-.06)
	_piece(_arm,"UpperBone",Resources.capsule(.075,.40),Vector3(.12,-.15,-.015),bone,Vector3.ONE,Vector3(0,0,.62))
	_piece(_arm,"Forearm",Resources.capsule(.067,.37),Vector3(.265,-.17,-.16),bone,Vector3.ONE,Vector3(PI*.48,0,0))
	_piece(_arm,"Grip",Resources.sphere(.091,6,8),Vector3(.267,-.17,-.33),bone)
	_bell=Node3D.new()
	_bell.name="BronzeBell"
	_arm.add_child(_bell)
	_bell.position=Vector3(.267,-.17,-.33)
	_piece(_bell,"Loop",Resources.box(Vector3(.075,.13,.09)),Vector3(0,-.07,0),edge)
	_piece(_bell,"Crown",Resources.cylinder(.115,.17,.13,9),Vector3(0,-.165,0),brass)
	_piece(_bell,"FlaredBronze",Resources.cylinder(.16,.29,.29,10),Vector3(0,-.365,0),brass)
	_piece(_bell,"ThickLip",Resources.cylinder(.30,.305,.06,10),Vector3(0,-.525,0),edge)
	_piece(_bell,"Mouth",Resources.cylinder(.25,.25,.014,10),Vector3(0,-.560,0),hollow)
	_clapper=_piece(_bell,"Clapper",Resources.sphere(.075,6,8),Vector3(0,-.574,0),edge)
	_tail=_piece(_pivot,"UnusedTail",Resources.box(Vector3(.05,.05,.05)),Vector3.ZERO,cloak)
	_tail.hide()
	_eye_material=_eyes[0].material_override
	_summon_mark=Node3D.new()
	_summon_mark.name="CallGlyphs"
	_summon_mark.top_level=true
	add_child(_summon_mark)
	_mark_ink=StandardMaterial3D.new()
	_mark_ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_mark_ink.albedo_color=Color("78baac")
	# Separated hollow lozenges at the caster's feet, no filled danger zone or
	# directional attack line. Their appearance is stable in reduced motion.
	for i in 6:
		var angle := TAU*i/6.0
		var token:=Node3D.new()
		_summon_mark.add_child(token)
		token.position=Vector3(cos(angle)*1.0,.045,sin(angle)*1.0)
		token.rotation.y=angle+.7
		for d in [-1,1]:
			var r:=_piece(token,"Rune",Resources.box(Vector3(.06,.018,.25)),Vector3(.09*d,0,0),_mark_ink,Vector3.ONE,Vector3(0,.58*d,0))
			_runes.append(r)
	_summon_mark.hide()

func warning_visible(kind: StringName) -> bool:
	return is_instance_valid(_summon_mark) and _summon_mark.is_visible_in_tree() if kind==&"bell_summon" else super.warning_visible(kind)

func clear_attack_tell() -> void:
	super.clear_attack_tell()
	if is_instance_valid(_summon_mark): _summon_mark.hide()

func _update_attack_tell(enemy: Enemy) -> void:
	if enemy.windup_kind()!=&"bell_summon" or not enemy.active or enemy.is_stunned():
		if is_instance_valid(_summon_mark): _summon_mark.hide()
		super._update_attack_tell(enemy)
		return
	super.clear_attack_tell()
	_summon_mark.global_position=enemy.global_position
	_summon_mark.show()
	var progress:=enemy.windup_progress()
	_mark_ink.albedo_color=Color("78baac").lerp(Color("d2f3c7"),progress)
	for i in _runes.size():
		_runes[i].visible=i<2+floori(progress*10.0)

func update(enemy: Enemy,dt: float) -> void:
	super.update(enemy,dt)
	if _dying:return
	var w := enemy.windup_progress() if enemy.windup_kind()==&"bell_summon" else 0.0
	var lift := lerpf(0.0,-1.15,w)
	_arm.rotation.x=lerpf(_arm.rotation.x,lift,minf(dt*14.0,1.0))
	# The hand lifts the loop; a weighted bell hangs below it. The clapper
	# trails the shell so the old whole-object side-to-side wiggle is gone.
	var local_velocity:=enemy.model_root.global_basis.inverse()*enemy.velocity
	var rest:=Vector2(-_pivot.rotation.x-_arm.rotation.x,0)*.66
	var angles:=_load_swing.hang(local_velocity,dt,rest,Vector2(.065*sin(_t*11.0)*w,.10*sin(_t*9.0)*w),Accessibility.reduced)
	_bell.rotation=Vector3(angles.x,0,angles.y)
	var tip:=Vector3(_load_swing.swing_speed.y*.025,0,-_load_swing.swing_speed.x*.025).limit_length(.072) if not Accessibility.reduced else Vector3.ZERO
	_clapper.position=Vector3(0,-.574,0)+tip
