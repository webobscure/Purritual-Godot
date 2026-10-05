class_name BlobShadow
## Soft contact shadow projected on the ground.
##
## A Decal rather than a mesh: it conforms to whatever it lands on, needs no depth sorting
## against the ground plane, and costs one projection. The texture is a single radial
## gradient shared by every user, so a dozen shadows are still one resource.
##
## Purely presentation. Nothing reads it, and it never blocks anything.

## Creates a shadow node. `radius` is in metres; `strength` is the darkest alpha.
static func create(radius: float, strength: float = 0.55) -> Decal:
	var decal := Decal.new()
	decal.name = "BlobShadow"
	decal.texture_albedo = Resources.blob_texture()
	# y is how far the projection reaches down; small, so it only catches the ground.
	decal.size = Vector3(radius * 2.0, 1.6, radius * 2.0)
	decal.modulate = Color(0.0, 0.0, 0.02, 1.0)
	decal.albedo_mix = strength
	decal.upper_fade = 0.2
	decal.lower_fade = 0.6
	decal.cull_mask = 1
	return decal
