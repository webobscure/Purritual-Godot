extends Node3D
## A few dim, world-lit scraps of the curse drift off the shrinking cat.
## No screen overlay, bright emission, light, collision or random particles.
const N := 10
var _motes: Array[MeshInstance3D] = []
var _mist: Array[StandardMaterial3D] = []
func _ready() -> void:
	var pebble := SphereMesh.new()
	pebble.radial_segments=6; pebble.rings=3
	for i in N:
		var m := MeshInstance3D.new()
		m.mesh=pebble; m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color(.44,.40,.36,0.)
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness=1.
		m.material_override=mat; add_child(m); _motes.append(m); _mist.append(mat)
	hide()
func disperse(at: Vector3, radius: float, progress: float) -> void:
	visible=progress>0. and progress<1.
	if not visible:return
	global_position=at
	for i in N:
		var phase:=float(i)/N
		var time:=clampf((progress-phase*.34)/.66,0.,1.)
		var a:=TAU*phase+.8*time
		var r:=maxf(.14,radius*.48)*(.65+.35*phase)+.23*time
		_motes[i].position=Vector3(cos(a)*r,.12+time*(.7+.45*phase),sin(a)*r)
		var width:=lerpf(.038,.012,time)*lerpf(.8,1.3,phase)
		_motes[i].scale=Vector3(width,width*1.6,width)
		_motes[i].rotation.z=.22*sin(a)
		_mist[i].albedo_color.a=.26*sin(PI*time)
