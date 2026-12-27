extends RefCounted
## Pure presentation palette / height hierarchy. Lower only verified
## non-colliding decorative cover. Neither layout sampling nor a solid
## collider is altered. The visual marks stay in world depth and within
## their real original boundaries (the established Rootsnare warning's
## existing depth-independent safety contract is unchanged elsewhere).
const LOW_COVER := {
	&"grass":.44, &"dry_grass":.44, &"reeds":.32, &"mushroom":.60,
	&"crossroad_forest":.28, &"crossroad_swamp":.28,
	&"crossroad_grave":.28, &"crossroad_ruins":.28
}
const MARSH_WARNING := Color("f6c66c")
const MARSH_LIVE := Color("ff8065")
const MARSH_INSET := Color("361b27")
const MARSH_BED := Color("582b30")
const MARSH_HATCH := Color("ffd2a0")
const MARSH_REMNANT := Color("83615d")
const CATCH_INSET := Color("1e162b")
const XP_COOL := Color("57d7cf")
const XP_PALE := Color("d3f0e5")

## A visual-only Y transformation, applied AFTER placement/footprints were
## planned. Never lower even a configured cover kind if it gains a collider.
static func decor_transform(kind:StringName, original:Transform3D, colliders:Array) -> Transform3D:
	var factor:float=LOW_COVER.get(kind,1.0) if colliders.is_empty() else 1.0
	if is_equal_approx(factor,1.0):return original
	return Transform3D(Basis.IDENTITY.scaled(Vector3(1,factor,1)),Vector3.ZERO)*original

