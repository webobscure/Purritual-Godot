extends Node3D
## The same credited, rigged C2 ordinary cat used by the game, never a scaled
## down god. Breed-specific post-clip ear/head/tail proportions, UV-baked
## pigmentation, existing grounded face targets and all ordinary poses.
const View := preload("res://scripts/presentation/cat_model_view.gd")
const Look := preload("res://scripts/presentation/cat_c2_look.gd")
const Relief := preload("res://scripts/bosses/feline_surface.gd")
const Bony := preload("res://scripts/presentation/unbinding/breed_pose.gd")
const LivingRest := preload("res://scripts/presentation/unbinding/living_rest.gd")
const PIGMENT := "res://assets/models/cats/unbinding/export/"
const TABBY := "res://assets/models/cats/c2_cat/export/orange_tabby_mask.png"
const LOOK := {
	&"great_one": [0,"#73747a","#6a6b71","#49494f","#bba46d",Vector3(1.08,.97,1.00),TABBY],
	&"veiled_oracle": [1,"#a28882","#8d716b","#7e6260","#93a181",Vector3(.80,1.055,1.02),PIGMENT+"sphynx_pigment.png"],
	&"briar_regent": [2,"#8e8275","#6a615c","#424244","#afaa7c",Vector3(1.18,1.025,1.12),TABBY],
	&"bengal_huntress": [3,"#b98b60","#99714e","#4e433d","#aabc84",Vector3(.91,.99,1.11),PIGMENT+"bengal_pigment.png"],
	&"lunar_guardian": [4,"#89929c","#87909a","#838b98","#82a98d",Vector3(.90,1.025,1.05),TABBY],
}
var cinematic := false
var boss_id:StringName
var age:=0.
var rig:Node
var pose:SkeletonModifier3D
var skeleton:Skeleton3D
var body:MeshInstance3D
var existing_view:Node3D
var rest_pose := LivingRest.new()

func configure(id:StringName)->void:
	assert(not is_inside_tree() and LOOK.has(id));boss_id=id

func _ready()->void:
	var spec:Array=LOOK[boss_id]
	if existing_view!=null:
		rig=existing_view
	else:
		rig=View.new();rig.name="LivingCat";add_child(rig)
	rig.apply_look({}, &"normal_cat") # Install the same approved anatomical target/whiskers as the living cats.
	# Scale only the portrait until it fills its close-up. The released actor
	# uses its original physical size, feet, AI, sockets and all play-state clips.
	rig.scale=Vector3(spec[5])*(1.68 if existing_view==null else 1.0)
	var base:=Color(spec[1]);var iris:=Color(spec[4])
	var p:Dictionary={"fur":base,"marking":Color(spec[2]),"patch":Color(spec[3]),"belly":base.lightened(.15),
		"muzzle":[base.lightened(.21),.55],"chest":[base.lightened(.10),.28],"socks":[base.lightened(.06),.20],
		"iris":iris,"iris_inner":iris.lightened(.18),"rim_boost":-.03,"roughness":.84 if int(spec[0])==1 else .94,"mask":spec[6]}
	var anatomy:Dictionary={"nose":Color("#785855") if int(spec[0])!=4 else Color("#5d6069"),"ear":Color("#ad8480")}
	var coat:=Look.make_coat(p,anatomy);var eye:=Look.make_eye(p,anatomy)
	if int(spec[0])==1:
		coat=ShaderMaterial.new();coat.shader=preload("res://scripts/presentation/unbinding/sphynx_skin.gdshader")
		coat.set_shader_parameter("face",load(Look.FELINE_DETAIL))
		coat.set_shader_parameter("folds",load(PIGMENT+"sphynx_pigment.png"))
		coat.set_shader_parameter("skin",base)
	for n in rig.find_children("*","MeshInstance3D",true,false):
		var mi:=n as MeshInstance3D;var ocular:=String(mi.name).begins_with("Eye")
		# Do not recolour accessories or turn whiskers into a second opaque body.
		if not ocular and mi.name!=&"Body":
			if mi.name==&"FelineWhiskers" and int(spec[0])==1:mi.hide()
			continue
		for i in mi.mesh.get_surface_count():mi.set_surface_override_material(i,eye if ocular else coat)
		var shape:=mi.find_blend_shape_by_name(&"ritual_feline")
		if shape>=0:mi.set_blend_shape_value(shape,1.)
		var volume:=mi.find_blend_shape_by_name(&"fat")
		if volume>=0:mi.set_blend_shape_value(volume,.11 if int(spec[0])==2 else (.04 if int(spec[0])==0 else 0.))
		if not ocular:body=mi
	skeleton=rig.find_children("*","Skeleton3D",true,false)[0]
	if int(spec[0])==2:_longhair(base)
	pose=Bony.new();pose.name="BreedPosture";pose.configure(skeleton,int(spec[0]));pose.cinematic=cinematic;skeleton.add_child(pose)

func _process(dt:float)->void:
	# A live released cat keeps its ordinary gait and its own clock. The
	# portrait instead follows the director exactly once per frame.
	if not cinematic:
		age+=dt;pose.moment=age

func prepare_rest() -> void:
	rest_pose.prepare(rig,skeleton)
	pose.rest_amount=1.

func gesture(t:float)->void:
	pose.moment=t
	if cinematic:
		var amount := 1. - smoothstep(4.65,6.35,t)
		if Accessibility.reduced: amount = 0.
		rest_pose.set_amount(amount)
		pose.rest_amount = amount

func finish_rest() -> void:
	rest_pose.finish()
	pose.rest_amount = 0.


## Guard-hair forms rooted in the original +Z C2 rest-space skin. The
## hair bends back from the temples/ears. No collar, spikes or ornaments.
func _longhair(ink:Color)->void:
	var head:=Relief.new()
	for side:float in [-1.,1.]:
		for i in 6:
			var u:=float(i)/5.
			var start:=Vector3(side*(.80+.08*sin(PI*u)),1.45+.50*u,3.42-.30*u)
			var end:=start+Vector3(side*(.28+.07*u),-.25-.27*(1.-u),-.25-.09*u)
			_lock(head,start,end,.16,ink.lightened(.15+.035*(1.-u)))
	_attach_relief(head,"Head","TempleRuff")
	for idx in 2:
		var side:=1. if idx==0 else -1.
		var tuft:=Relief.new()
		var ear_bone:="Ear.002" if idx==0 else "Ear.004"
		# Ear-end joints are ABOVE the grounded morph. Position at
		# its actual skin tip (C2 rest coordinates), not at the bone.
		var root:=Vector3(side*1.17,3.32,3.735)
		for i in 4:
			var d:=.027*(float(i)-1.5)
			var start:=root+Vector3(side*(.008+d),-.03,-.01+d)
			_lock(tuft,start,start+Vector3(side*(.13+d),.30+.045*cos(float(i)),.055+d),.040,ink.darkened(.17))
		_attach_relief(tuft,ear_bone,"LynxTuft")
func _lock(s:RefCounted,a:Vector3,b:Vector3,width:float,ink:Color)->void:
	s.sweep([a,a.lerp(b,.25),a.lerp(b,.58),a.lerp(b,.86),b],[width*.67,width,width*.70,width*.23,.002],[width*.42,width*.62,width*.5,width*.18,.002],[ink,ink,ink,ink.darkened(.055)],10)
func _attach_relief(s:RefCounted,bone_name:String,tag:String)->void:
	var i:=skeleton.find_bone(bone_name)
	var socket:=BoneAttachment3D.new();skeleton.add_child(socket);socket.bone_name=bone_name
	var mi:=MeshInstance3D.new();mi.name=tag;mi.mesh=s.mesh()
	var mat:=StandardMaterial3D.new();mat.vertex_color_use_as_albedo=true;mat.roughness=.94
	mi.material_override=mat;socket.add_child(mi);mi.transform=skeleton.get_bone_global_rest(i).affine_inverse()
