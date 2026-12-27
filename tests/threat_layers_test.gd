extends Node
## Measure real authored geometry before/after presentation transform, without
## any world planning or stat changes. Exact material contrast and shape
## constraints are evaluated independently of GPU/render-driver availability.
const Layers := preload("res://scripts/presentation/threat_layers.gd")
var checks:=0
var failures:=0
var _probe:XpField
func check(label:String,ok:bool)->void:
	checks+=1
	if not ok:failures+=1
	print("[%s] %s"%["PASS" if ok else "FAIL",label])
func lum(c:Color)->float:
	var x:=c.srgb_to_linear()
	return .2126*x.r+.7152*x.g+.0722*x.b
func contrast(a:Color,b:Color)->float:
	var x:=lum(a);var y:=lum(b)
	return (maxf(x,y)+.05)/(minf(x,y)+.05)
func _mesh_aabb(mesh:Mesh)->AABB:
	return mesh.get_aabb()
func _xp(value:int,time:float,phase:float,reduced:bool,pulled:bool,at:=Vector3.ZERO)->Dictionary:
	var capture:Array=[]
	Accessibility.reduced=reduced
	_probe._pos=PackedVector3Array([at])
	_probe._val=PackedInt32Array([value])
	_probe._phase=PackedFloat32Array([phase])
	_probe._pulled=PackedByteArray([int(pulled)])
	_probe._t=time
	_probe._draw_orbs(capture)
	return capture[0]
func _ready()->void:
	var builder:=WorldBuilder.new()
	for kind: StringName in Layers.LOW_COVER:
		var spec:=WorldBuilder._kind_spec(kind)
		var rendered:=builder._make_kind(kind)
		var ok:bool=spec.colliders.is_empty()
		var measured:=0.0
		for which in ["mesh","emissive_mesh"]:
			var old_parts:=Array(spec.parts).filter(func(p):return p[3]==(which=="emissive_mesh"))
			if old_parts.is_empty():
				ok=ok and rendered[which]==null
				continue
			var before:=WorldBuilder._merge(old_parts).get_aabb()
			var after: AABB=rendered[which].get_aabb()
			ok=ok and absf(before.size.x-after.size.x)<.001 and absf(before.size.z-after.size.z)<.001 and absf(before.position.x-after.position.x)<.001 and absf(before.position.z-after.position.z)<.001 and absf(after.size.y-before.size.y*Layers.LOW_COVER[kind])<.001 and absf(after.position.y-before.position.y*Layers.LOW_COVER[kind])<.001
			measured=maxf(measured,after.end.y)
		check("%s: original XZ extent, only real merged render Y reduced; no collider (top %.3fm)"%[kind,measured],ok)
		if String(kind).begins_with("crossroad"):
			check("walkable mosaic top below cat bracket, no raised false obstacle",measured<.075)
	for kind in [&"pine",&"giant_mushroom",&"crypt",&"wall",&"statue",&"arch",&"gravestone",&"rock",&"pillar"]:
		var spec:=WorldBuilder._kind_spec(kind)
		var ok:bool=not spec.colliders.is_empty()
		for part in spec.parts:ok=ok and Layers.decor_transform(kind,part[1],spec.colliders)==part[1]
		var real:=builder._make_kind(kind)
		var plain:=Array(spec.parts).filter(func(x):return not x[3])
		ok=ok and real.mesh.get_aabb().is_equal_approx(WorldBuilder._merge(plain).get_aabb())
		check("%s: physical obstacle retains exact original visible geometry"%kind,ok)
	check("even a nominal cover kind cannot be lowered if a collider is ever added",Layers.decor_transform(&"reeds",Transform3D.IDENTITY,[Vector3(0,0,.4)])==Transform3D.IDENTITY)
	builder.free()
	var min_contrast:=minf(contrast(Layers.MARSH_WARNING,Layers.MARSH_INSET),contrast(Layers.MARSH_LIVE,Layers.MARSH_INSET))
	check("warning/live true dark-inset contrast exceeds 4.5:1 (%.3f)"%min_contrast,min_contrast>=4.5 and Layers.MARSH_WARNING!=Layers.MARSH_LIVE)
	var thermal_distance:=Vector3(Layers.MARSH_LIVE.r-Layers.XP_COOL.r,Layers.MARSH_LIVE.g-Layers.XP_COOL.g,Layers.MARSH_LIVE.b-Layers.XP_COOL.b).length()
	check("warm danger and cool loot hue separated; grayscale also uses ring vs faceted point (RGB distance %.3f)"%thermal_distance,thermal_distance>.7)
	var old_reduced:=Accessibility.reduced
	RunState.begin_run(RunState.Mode.RUN,42)
	_probe=XpField.new()
	add_child(_probe)
	_probe.set_physics_process(false)
	var stable:Color=_xp(1000,0,0,true,false).color
	var colors_ok:=true
	var brightest:=0.0
	for i in 200:
		var t:=float(i)*.09
		var quiet:=_xp(1000,t,.74,true,false)
		var moving:=_xp(1000,t,.74,false,true)
		var normal:=_xp(1000,t,.74,false,false)
		colors_ok=colors_ok and quiet.transform.origin==Vector3.ZERO and moving.transform.origin==Vector3.ZERO and quiet.color==stable and absf(normal.transform.origin.y)<=.04501
		var c:Color=normal.color
		brightest=maxf(brightest,maxf(c.r,maxf(c.g,c.b)))
		colors_ok=colors_ok and c.a==1.0 and c.g>c.r and c.b>c.r
	check("reduced motion is static; normal bob and brightness bounded, never white glare (max %.3f)"%brightest,colors_ok and brightest<=1.12)
	var transforms_ok:=true
	for value in [1,2,10,100,1000]:
		var expected:=clampf(1.0+.42*log(float(value))/log(2.0),1.0,2.8)
		var at:=Vector3(3.2,.35,7.3)
		var quiet:Transform3D=_xp(value,7.2,.98,true,false,at).transform
		var moving:Transform3D=_xp(value,7.2,.98,false,true,at).transform
		transforms_ok=transforms_ok and quiet.origin==at and moving.origin==at and quiet.basis.get_scale().is_equal_approx(Vector3.ONE*expected)
	check("actual XP draw transform preserves original value scale, XZ/physical height and pulled location",transforms_ok)
	_probe.free()
	Accessibility.reduced=old_reduced
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
