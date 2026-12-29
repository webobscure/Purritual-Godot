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

const DISTRICT_ART:=preload("res://assets/models/bellringer/export/bellringer.res")
static var _bone:StandardMaterial3D

# Preserve bone surface after inherited damage flash and death.
func _body_material(_body_col:Color,_accent:Color)->StandardMaterial3D:
	if _bone==null:
		_bone=DISTRICT_ART.get_item_mesh(DISTRICT_ART.find_item_by_name("Ribcage")).surface_get_material(0)
	return _bone

func _asset_piece(parent:Node3D,key:String,at:=Vector3.ZERO)->MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.name=key
	part.mesh=DISTRICT_ART.get_item_mesh(DISTRICT_ART.find_item_by_name(key))
	part.material_override=part.mesh.surface_get_material(0)
	part.position=at
	part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

func _build()->void:
	_pivot=Node3D.new()
	_pivot.name="Pivot"
	add_child(_pivot)
	_body=_asset_piece(_pivot,"Ribcage")
	for key:String in ["Cassock","Skull","Jaw","Pall","LeftSleeve","LeftHand"]:
		_asset_piece(_pivot,key)
	_eyes.append(_asset_piece(_pivot,"Eye-1",Vector3(-.115,1.459,-.126)))
	_eyes.append(_asset_piece(_pivot,"Eye1",Vector3(.019,1.459,-.126)))
	_eye_material=_eyes[0].material_override
	_arm=Node3D.new()
	_arm.name="BellArm"
	_pivot.add_child(_arm)
	_arm.position=Vector3(.28,1.11,-.06)
	for key:String in ["UpperBone","Forearm","Grip"]:
		_asset_piece(_arm,key)
	_bell=Node3D.new()
	_bell.name="BronzeBell"
	_arm.add_child(_bell)
	_bell.position=Vector3(.267,-.17,-.33)
	for key:String in ["Loop","FlaredBronze","BellWear"]:
		_asset_piece(_bell,key)
	_clapper=_asset_piece(_bell,"Clapper",Vector3(0,-.574,0))
	_tail=MeshInstance3D.new()
	_tail.name="UnusedTail"
	_tail.hide()
	_pivot.add_child(_tail)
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
