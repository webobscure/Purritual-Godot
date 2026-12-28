extends Node3D
## Presentation-only regression for the three first-run special enemies. Their
## unchanged real combat/warning tests remain independent of gait logic.
const ENEMY:=preload("res://scenes/entities/enemy.tscn")
const SCULPT:=preload("res://assets/models/processional/export/actors.res")
const VIEW:=preload("res://scripts/enemy/processional_enemy_view.gd")
var checks:=0
var failures:=0

func check(label:String,ok:bool,detail:Variant="")->void:
	checks+=1
	if not ok:failures+=1
	print("  [%s] %s %s"%["PASS" if ok else "FAIL",label,str(detail)])

func _actor(id:StringName)->Enemy:
	var e:Enemy=ENEMY.instantiate()
	e.definition=EnemyRegistry.get_enemy(id)
	add_child(e)
	e.set_physics_process(false)
	e.state=Enemy.State.CHASE
	return e

func _ready()->void:
	RunState.begin_run(RunState.Mode.RUN,1811)
	var pieces:=SCULPT.get_item_list()
	var triangles:=0
	var good:=pieces.size()==28
	for id in pieces:
		var mesh:=SCULPT.get_item_mesh(id) as ArrayMesh
		good=good and mesh!=null and mesh.get_surface_count()==1
		if mesh==null:continue
		var arr:=mesh.surface_get_arrays(0)
		var normals:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
		var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var ids:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
		for n in normals:good=good and n.is_finite() and n.length_squared()>.97
		for v in verts:good=good and v.is_finite()
		triangles+=int(ids.size()/3.)
		check("opaque vertex-pigmented material: "+SCULPT.get_item_name(id),mesh.surface_get_material(0) is StandardMaterial3D and mesh.surface_get_material(0).vertex_color_use_as_albedo and mesh.surface_get_material(0).transparency==BaseMaterial3D.TRANSPARENCY_DISABLED)
	check("28 baked contoured parts, finite positions and unit normals",good,pieces.size())
	check("detailed shared geometry remains bounded",triangles>=10000 and triangles<=20000,triangles)
	for id:StringName in [&"fast_shadow",&"skeleton_cultist",&"tiny_demon"]:
		var enemy:=_actor(id)
		var other:=_actor(id)
		var view=enemy._view
		var tag:=String(id)+" "
		check(tag+"actual enemy selects its F5 sculpted presentation",view.get_script()==VIEW)
		check(tag+"same species shares exact baked mesh and material identity",view._body.mesh==other._view._body.mesh and view._body.material_override==other._view._body.material_override)
		check(tag+"two real opposing limbs and floor contacts",view._arms.size()==2 and view._feet.size()==2 and view._thigh.size()==2 and view._shin.size()==2)
		check(tag+"no per-enemy light and only torso casts new silhouette",view.find_children("*","Light3D",true,false).is_empty() and view._body.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and view._feet[0].cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var at:=enemy.global_transform
		var collider:Shape3D=enemy.get_node("Collision").shape
		var hp:int=enemy.health.hp
		for i in 80:view.update(enemy,1./60)
		var idle0:Vector3=view._feet[0].global_position
		var idle1:Vector3=view._feet[1].global_position
		for i in 60:view.update(enemy,1./60)
		check(tag+"breathing does not lift either idle foot off the actor floor",view._feet[0].global_position.is_equal_approx(idle0) and view._feet[1].global_position.is_equal_approx(idle1) and absf(idle0.y-enemy.position.y)<.001 and absf(idle1.y-enemy.position.y)<.001)
		check(tag+"only view changes, not actual transform, body shape, health or state",at.is_equal_approx(enemy.global_transform) and collider==enemy.get_node("Collision").shape and hp==enemy.health.hp and enemy.state==Enemy.State.CHASE)
		var speed:float=enemy.definition.chase_speed()*.75
		# Two steady paths: forwards then sideways, so both forward and lateral
		# stance compensation must work. Real actor velocity; translate manually
		# as a controlled flat-ground trajectory without the AI steering it.
		for direction:Vector3 in [Vector3.FORWARD,Vector3.RIGHT]:
			enemy.velocity=direction*speed
			var last:=[Vector3.ZERO,Vector3.ZERO]
			var planted:=[false,false]
			var samples:=0
			var peak_slip:=0.0
			var lifted:=0.0
			var link_error:=0.0
			for i in 100:
				enemy.position+=enemy.velocity/60.
				view.update(enemy,1./60)
				for k in 2:
					var f:Node3D=view._feet[k]
					var now:=f.global_position
					var stance:=absf(now.y-enemy.position.y)<.00001
					if i>25 and planted[k] and stance:
						samples+=1
						peak_slip=maxf(peak_slip,now.distance_to(last[k]))
					lifted=maxf(lifted,now.y-enemy.position.y)
					var shin:Node3D=view._shin[k]
					var thigh:Node3D=view._thigh[k]
					link_error=maxf(link_error,absf(shin.basis.y.length()-view._lower_length))
					link_error=maxf(link_error,absf(thigh.basis.y.length()-view._upper_length))
					last[k]=now
					planted[k]=stance
			check(tag+"steady planted foot moves <1mm between world frames",samples>12 and peak_slip<.001,[direction,samples,peak_slip])
			check(tag+"swing lifts only its returning foot; bounded joint lengths",lifted>.03 and lifted<.18 and link_error<.003,[lifted,link_error])
		if id==&"skeleton_cultist":
			check("crozier is held by the hand; charge orb physically follows grip",view._orb.get_parent().name=="CrookedCrozier" and view._orb.get_parent().get_parent()==view._arms[1])
		view.flash()
		for i in 35:view.update(enemy,1./60)
		check(tag+"flinch clears back to original baked body material",view._body.material_override==view._body.mesh.surface_get_material(0))
		enemy.free();other.free()
	await get_tree().process_frame
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
