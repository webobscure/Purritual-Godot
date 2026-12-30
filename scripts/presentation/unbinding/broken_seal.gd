extends MeshInstance3D
## The Five Guardians' inscription from the approved release film, held in
## one place as the actual guardian lowers and sheds the curse. The world
## plane never jumps at a cut, follows the kitten, casts a shadow or collides.
const Inscription := preload("res://scripts/presentation/unbinding/unravel.gdshader")
const FLOOR_Y := .038 # Between the arena's .029 m caps and .050 m ritual runes.
const SHADER_END := 4.12
var _ink := ShaderMaterial.new()

func configure(feet:Vector3, tint:Color) -> void:
	var mark:=PlaneMesh.new()
	mark.size=Vector2.ONE*8.91 # Original giant shot, 5.40 m × 1.65.
	mesh=mark
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ink.shader=Inscription
	_ink.set_shader_parameter("tint",tint)
	material_override=_ink
	global_position=Vector3(feet.x,FLOOR_Y,feet.z)

func sample_at(seconds:float, finish_at:float, quiet:bool) -> void:
	# Leave the approved drawing/engraving intact. Its final inward fade
	# meets the end of the actual transformation, not the old camera cut.
	# In reduced motion no animated ground lines or travelling light.
	visible=not quiet and seconds<finish_at
	if visible:
		_ink.set_shader_parameter("age",seconds*SHADER_END/finish_at)
