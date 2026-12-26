extends RefCounted
## All geometry uses the builder's regular batching + static cylinder pipeline.
## Timber's +Z axis is along its length. Circle chains are used by physics,
## pathfinding and shooter LOS alike; no invisible encounter trigger or toll.
const PLAN := preload("res://scripts/world/forest_windfall.gd")

static func kind_spec(kind: StringName, t: Callable) -> Dictionary:
	var parts := []
	var circles := []
	var bark := Color("55372e")
	var wood := Color("e8ac73")
	var moss := Color("71885a")
	match kind:
		&"windfall_trunk":
			parts.append([Resources.cylinder(.59, .87, 5.9, 8), t.call(Vector3(0,.69,0), Vector3(PI/2,0,0)), bark, false])
			# Fresh broken heartwood, raised annual rings and splinters at one end.
			for face in [[.72, -2.96, wood], [.47, -2.99, bark.lightened(.20)], [.32,-3.02,wood]]:
				parts.append([Resources.cylinder(face[0],face[0],.035,9), t.call(Vector3(0,.68,face[1]),Vector3(PI/2,0,0)),face[2],false])
			for i in 5:
				var angle := TAU*i/5.0
				parts.append([Resources.cylinder(.018,.15,.65+i*.075,4),t.call(Vector3(.56*cos(angle),.70+.48*sin(angle),-3.13),Vector3(-1.48+.12*cos(angle),0,.20*sin(angle))),wood.darkened(.16),false])
			# A forked branch/root fan; moss lies along the spine, not across the path.
			for i in [-1,1]:
				parts.append([Resources.cylinder(.13,.31,1.52,6),t.call(Vector3(i*.43,.69,2.52),Vector3(1.05, i*.7,0)),bark,false])
			parts.append([Resources.sphere(.68,4,8),t.call(Vector3(0,1.28,-.45),Vector3.ZERO,Vector3(.80,.36,2.55)),moss,false])
			for i in range(-PLAN.LOG_END,PLAN.LOG_END+1): circles.append(Vector3(0, i*PLAN.LOG_SPACING,PLAN.LOG_RADIUS))
		&"windfall_claw":
			# Three parallel ivory claw cuts on a dark slate (danger) versus paired
			# moss-wrapped lanterns on the bank (shelter); distinct without hue/text.
			parts.append([Resources.sphere(.70,4,7),t.call(Vector3(0,.055,0),Vector3.ZERO,Vector3(1.1,.19,1.0)),bark.darkened(.5),false])
			for i in range(-1,2):
				parts.append([Resources.box(Vector3(.07,.04,.62-abs(i)*.08)),t.call(Vector3(i*.20,.19,0),Vector3(0,.32,0)),wood,true])
		&"windfall_lantern":
			for i in [-1,1]:
				var h := .50 if i==1 else .36
				parts.append([Resources.cylinder(.12,.17,h,6),t.call(Vector3(i*.23,h/2,0)),bark,false])
				parts.append([Resources.sphere(.16,4,6),t.call(Vector3(i*.23,h+.07,0)),Color("c8ec95"),true])
	return {"parts": parts, "colliders": circles, "footprint": 3.8 if not circles.is_empty() else .72,
		"scale": [1.0,1.0], "shadow": not circles.is_empty()}
