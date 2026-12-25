class_name CultistProtoView
extends CultistModel
## The static cultist visual prototype (Stage D12-B1) — NOT the production player view.
##
## The approved D12-B1.1 model, unrigged (assets/models/cultist_proto/export/cultist_proto.glb),
## with CultistModel's game materials. Since D12-B3 the game's player is the rigged build of
## the same model (PlayerView); this stays for the preview scene
## (scenes/dev/cultist_prototype_preview.tscn) and its test. Removing it is deleting this
## file, that scene, its test and the cultist_proto folder.

const MODEL := "res://assets/models/cultist_proto/export/cultist_proto.glb"

var _scarf_pivot: Node3D

func _init() -> void:
	model_path = MODEL

func _ready() -> void:
	super._ready()
	_rig_scarf()

## A gentle idle: the body breathes, the scarf's end sways. Presentation only.
func _process(delta: float) -> void:
	super._process(delta)
	_model.position.y = sin(_t * 1.8) * 0.012
	if _scarf_pivot != null:
		_scarf_pivot.rotation = Vector3(sin(_t * 1.3) * 0.05, 0.0, sin(_t * 1.1 + 0.6) * 0.06)

## The scarf's tail hangs from a pivot at its knot, so it can sway.
func _rig_scarf() -> void:
	var tail := _model.find_child("CultistProto_ScarfTail", true, false) as Node3D
	if tail == null:
		return
	var band := _model.find_child("CultistProto_ScarfBand", true, false) as Node3D
	_scarf_pivot = Node3D.new()
	_scarf_pivot.name = "ScarfPivot"
	tail.get_parent().add_child(_scarf_pivot)
	_scarf_pivot.position = Vector3(0.105, 0.80, -0.15)     # the knot, in the GLB's frame
	for n in [tail, band]:
		if n != null:
			var xf: Transform3D = n.transform
			n.get_parent().remove_child(n)
			_scarf_pivot.add_child(n)
			n.transform = _scarf_pivot.transform.affine_inverse() * xf
