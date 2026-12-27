extends Node
## Measure the real generated collision and tell geometry, not only a
## decorative formula. Example arrow endpoints are checked against the
## live combat overlap helpers with the stock player capsule.
const Diagram:=preload("res://scripts/bestiary/boss_movement_diagram.gd")
const Roster:=preload("res://scripts/bosses/boss_roster.gd")
const Oracle:=preload("res://scripts/bosses/veiled_oracle.gd")
const OracleTell:=preload("res://scripts/bosses/oracle_ring_tell.gd")
const Briar:=preload("res://scripts/bosses/briar_regent.gd")
const BriarTell:=preload("res://scripts/bosses/briar_lane_tell.gd")
const Bengal:=preload("res://scripts/bosses/bengal_huntress.gd")
const BengalTell:=preload("res://scripts/bosses/bengal_jump_tell.gd")
const Lunar:=preload("res://scripts/bosses/lunar_guardian.gd")
const LunarTell:=preload("res://scripts/bosses/lunar_arc_tell.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1
	print("[%s] %s"%["PASS" if ok else "FAIL",label])
func _xyz(v:Vector2)->Vector3:return Vector3(v.x,0,v.y)
func _mesh_points(m:MeshInstance3D,surface:=0)->PackedVector2Array:
	var pts:=PackedVector2Array()
	var arrays:=m.mesh.surface_get_arrays(surface)
	for p:Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var world:=m.global_transform*p
		pts.append(Vector2(world.x,world.z))
	return pts
func _radial(pts:PackedVector2Array)->Vector2:
	var lo:=INF;var hi:=0.
	for p in pts:lo=minf(lo,p.length());hi=maxf(hi,p.length())
	return Vector2(lo,hi)
func _bounds(pts:PackedVector2Array)->Rect2:
	var rect:=Rect2(pts[0],Vector2.ZERO)
	for p in pts:rect=rect.expand(p)
	return rect
func _path(s:Dictionary)->PackedVector2Array:return Diagram.shape_geometry(s).path
func _scene(id:StringName)->Node3D:
	var actor:Node3D=load(Roster.definition(id).scene).instantiate()
	actor.process_mode=Node.PROCESS_MODE_DISABLED
	add_child(actor)
	return actor

func _ready()->void:
	var old_run:=RunState.run_number
	var cat_rng:=RunState.rng(RunState.STREAM_CATS_SPAWN)
	var before:=cat_rng.state
	var ids:=Roster.eligible(false).map(func(d:Dictionary):return d.id)
	check(ids.size()==5 and ids.all(func(id):return not Diagram.specs(id).is_empty()) and Diagram.specs(&"unknown").is_empty(),"all five released distinct boss pages have diagram specs; unknown empty")
	var player_r:=Balance.player_radius()

	# Great One's real collider is a rectangular box, NOT the design-source wedge.
	var great:=_scene(Roster.GREAT_ONE)
	var s:Dictionary=Diagram.specs(Roster.GREAT_ONE)[0]
	var hitbox:Area3D=great.hitbox
	var c:CollisionShape3D=hitbox.get_node("CollisionShape3D")
	var shape:BoxShape3D=c.shape as BoxShape3D
	var mark:MeshInstance3D=great.telegraph
	var bm:BoxMesh=mark.mesh as BoxMesh
	var actual:=Rect2(-c.position.z-shape.size.z*.5,-shape.size.x*.5,shape.size.z,shape.size.x)
	var g:=Diagram.shape_geometry(s)
	check(shape!=null and bm!=null and actual.is_equal_approx(g.mark_bounds) and bm.size.x==shape.size.x and bm.size.z==shape.size.z and great.body_radius==s.body,"Great One actual BoxShape3D and ground BoxMesh match diagram rectangle %.3f × %.3f m"%[actual.size.x,actual.size.y])
	var path:PackedVector2Array=g.path
	check(actual.has_point(path[0]) and not actual.grow(player_r).has_point(path[-1]),"Great One suggested sidestep leaves actual rectangular contact plus stock capsule")

	# Oracle's two generated meshes, exact physical radii and live overlap.
	var oracle_tell:=OracleTell.new();add_child(oracle_tell)
	var oracle_specs:=Diagram.specs(Roster.ORACLE)
	for i in 2:
		s=oracle_specs[i]
		oracle_tell.begin(Vector3.ZERO,i==1,Color.WHITE)
		var m:=oracle_tell.get_node("OuterSeal" if i==1 else "InnerSeal") as MeshInstance3D
		var radii:=_radial(_mesh_points(m))
		path=_path(s)
		check(radii.is_equal_approx(Vector2(s.inner,s.outer)) and oracle_tell.inner_radius==s.inner and oracle_tell.outer_radius==s.outer,
			"Oracle real committed %s mesh radial range %s"%[s.kind,radii])
		check(Oracle.circle_overlaps_seal(_xyz(path[0]),player_r,Vector3.ZERO,s.inner,s.outer) and not Oracle.circle_overlaps_seal(_xyz(path[-1]),player_r,Vector3.ZERO,s.inner,s.outer) and path[-1].length()>float(s.body)+player_r,
			"Oracle %s starting example overlaps, endpoint avoids actual disc/ring and boss body"%s.kind)

	# Regent's actual retained paw capsule with maximum unobstructed length.
	var briar_tell:=BriarTell.new();add_child(briar_tell)
	s=Diagram.specs(Roster.REGENT)[0]
	var from:=Vector3(s.start,0,0);var to:=Vector3(s.end,0,0)
	briar_tell.begin(from,to,Vector3.RIGHT,Color.WHITE)
	var lane:=PackedVector2Array()
	for node in ["Lane","Heel","Toe"]:
		lane.append_array(_mesh_points(briar_tell.get_node(node)))
	var measured:=_bounds(lane);g=Diagram.shape_geometry(s);path=g.path
	check(measured.is_equal_approx(g.mark_bounds) and is_equal_approx(from.distance_to(to),Balance.BRIAR_CHARGE_M) and is_equal_approx(s.radius,1.35),
		"Regent real strip and semicircle tips give same max capsule %s"%measured)
	check(Briar.swept_paw_hit(from,to,_xyz(path[0]),_xyz(path[0]),player_r) and not Briar.swept_paw_hit(from,to,_xyz(path[-1]),_xyz(path[-1]),player_r),
		"Regent lateral path leaves actual swept-paw overlap; shorter terrain-clipped lane not a new promise")

	# Bengal's primary and separate counter ground tells, different real
	# measured radius but common schematic frame so scale is not misleading.
	var bengal_tell:=BengalTell.new();add_child(bengal_tell)
	var bengal_specs:=Diagram.specs(Roster.BENGAL)
	for i in 2:
		s=bengal_specs[i];var r:float=s.radius
		bengal_tell.begin(Vector3.ZERO,r,Color.WHITE,i)
		var m:=bengal_tell.get_node("CounterChevrons" if i==1 else "LandingClaws") as MeshInstance3D
		var radii:=_radial(_mesh_points(m))
		path=_path(s)
		check(is_equal_approx(radii.y,r) and bengal_tell.owns_commit(Vector3.ZERO,r,i),"Bengal real committed %s outline radius %.2f m"%[s.kind,r])
		check(Bengal.overlaps_landing(_xyz(path[0]),player_r,Vector3.ZERO,r) and not Bengal.overlaps_landing(_xyz(path[-1]),player_r,Vector3.ZERO,r),"Bengal %s example leaves exact fixed landing footprint"%s.kind)
	check(Diagram.shape_geometry(bengal_specs[0]).frame==Diagram.shape_geometry(bengal_specs[1]).frame and bengal_specs[0].radius>bengal_specs[1].radius,"Bengal drawings share metres-to-pixels frame; counter is truly smaller")

	# Lunar: actual committed tell surface geometry includes the same full
	# radial sweep and the true bright starting band. Both lips must match.
	var lunar_tell:=LunarTell.new();add_child(lunar_tell)
	var lunar_specs:=Diagram.specs(&"lunar_guardian")
	for i in 2:
		s=lunar_specs[i]
		lunar_tell.begin(Vector3.ZERO,0.,s.gap_half,s.inner,s.outer,Color.WHITE,s.thickness,s.kind)
		var m:=lunar_tell.get_node("CrescentFootprint") as MeshInstance3D
		var pts:=_mesh_points(m)
		var radii:=_radial(pts)
		var min_angle:=PI
		var left:=false;var right:=false
		for point in pts:
			var a:=wrapf(point.angle(),-PI,PI)
			min_angle=minf(min_angle,absf(a))
			left=left or absf(a-float(s.gap_half))<.001
			right=right or absf(a+float(s.gap_half))<.001
		var launch:=_radial(_mesh_points(m,5))
		path=_path(s)
		check(radii.is_equal_approx(Vector2(s.inner,s.outer)) and is_equal_approx(min_angle,s.gap_half) and left and right and launch.is_equal_approx(Vector2(s.inner,float(s.inner)+float(s.thickness))) and is_equal_approx(lunar_tell.launch_width,s.thickness),
			"Lunar real %s sector %.1f° gap, %.2f m start band, measured radii %s"%[s.kind,rad_to_deg(2.*s.gap_half),s.thickness,radii])
		check(Lunar.circle_overlaps_arc(_xyz(path[0]),player_r,Vector3.ZERO,s.inner,s.outer,0.,s.gap_half) and not Lunar.circle_overlaps_arc(_xyz(path[-1]),player_r,Vector3.ZERO,s.inner,s.outer,0.,s.gap_half),
			"Lunar %s example starts in swept sector; endpoint leaves true radial lips with stock capsule clearance"%s.kind)
	check(Diagram.shape_geometry(lunar_specs[0]).frame==Diagram.shape_geometry(lunar_specs[1]).frame and lunar_specs[0].gap_half>lunar_specs[1].gap_half and lunar_specs[0].speed<lunar_specs[1].speed,"Lunar same metre frame, narrower faster actual profile")

	# Actual diagram drawing and caption controls at compact sidebar size.
	var ui:=Diagram.new();add_child(ui)
	ui.size=Vector2(246,110)
	for id:StringName in ids:
		ui.set_folio(id,true);ui.arrange(1.0,true)
		var valid:bool=ui.visible and ui.cards.size()==ui.picture_rects.size()
		for i in ui.cards.size():
			var points:=ui.projected_points(i)
			valid=valid and points.size()>8 and Array(points).all(func(point:Vector2):return ui.picture_rects[i].grow(.1).has_point(point))
		check(valid,"actual diagram projection fits compact measured sidebar for "+String(id))
	ui.set_folio(Roster.BENGAL,false)
	check(not ui.visible and ui.boss_key==&"" and ui.cards.is_empty() and ui.picture_rects.is_empty() and ui.header.text=="" and ui.captions.all(func(l:Label):return l.text==""),"sealed transition hides and clears every prior shape and label")
	check(RunState.run_number==old_run and cat_rng.state==before,"diagram/render checks never consume existing gameplay RNG or start a run")
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	get_tree().quit(0 if failures==0 else 1)
