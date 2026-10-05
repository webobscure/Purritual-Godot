class_name Stylized
## Helpers for building presentable placeholder geometry without a modelling tool.
##
## Every mesh and material comes from the shared `Resources` cache, so identical parts
## across hundreds of props are one resource and can batch. Call sites are unchanged from
## the first pass; only the allocation behaviour differs.
##
## Presentation only — no gameplay code calls into this.

static func material(colour: Color, roughness: float = 0.92, rim: float = 0.0) -> StandardMaterial3D:
	if rim > 0.0:
		return Resources.emissive(colour, rim)
	return Resources.material(colour, roughness)

static func emissive(colour: Color, energy: float = 2.0) -> StandardMaterial3D:
	return Resources.emissive(colour, energy)

## A material nobody else shares. Use only when the instance will be animated at runtime
## (a hit flash, a pulsing core) — otherwise the shared cache is what you want.
static func unique_material(colour: Color, roughness: float = 0.92) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = roughness
	mat.metallic = 0.0
	mat.metallic_specular = 0.15
	return mat

static func unique_emissive(colour: Color, energy: float = 2.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.emission_enabled = true
	mat.emission = colour
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.6
	return mat

static func _instance(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	return node

static func sphere(radius: float, colour: Color, rings: int = 12, radial: int = 16) -> MeshInstance3D:
	return _instance(Resources.sphere(radius, rings, radial), Resources.material(colour))

static func box(size: Vector3, colour: Color) -> MeshInstance3D:
	return _instance(Resources.box(size), Resources.material(colour))

static func capsule(radius: float, height: float, colour: Color) -> MeshInstance3D:
	return _instance(Resources.capsule(radius, height), Resources.material(colour))

static func cylinder(top: float, bottom: float, height: float, colour: Color, segments: int = 12) -> MeshInstance3D:
	return _instance(Resources.cylinder(top, bottom, height, segments), Resources.material(colour))

static func cone(radius: float, height: float, colour: Color, segments: int = 10) -> MeshInstance3D:
	return cylinder(0.001, radius, height, colour, segments)

static func torus(inner: float, outer: float, colour: Color, emissive_energy: float = 0.0) -> MeshInstance3D:
	var mat: Material = Resources.emissive(colour, emissive_energy) if emissive_energy > 0.0 \
		else Resources.material(colour)
	return _instance(Resources.torus(inner, outer), mat)

## Places a child at a position, optionally scaled and rotated, in one call.
static func place(parent: Node3D, node: Node3D, pos: Vector3, scale_v := Vector3.ONE, rot := Vector3.ZERO) -> Node3D:
	parent.add_child(node)
	node.position = pos
	node.scale = scale_v
	node.rotation = rot
	return node
