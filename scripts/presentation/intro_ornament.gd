extends Control
## Thin engraved rule, with one filled diamond for the current chapter.
var plate := 0
func _draw() -> void:
	var y := size.y*.50
	var x := size.x*.50
	var u := clampf(size.x/1000.,.70,1.35)
	var bronze := Color("655343")
	var ink := Color("c29e70")
	for side: int in [-1,1]:
		draw_line(Vector2(x+side*35*u,y),Vector2(x+side*77*u,y),bronze,1.0,true)
	for j in 3:
		var mid := Vector2(x+(j-1)*15*u,y)
		var d := 3.6*u if j==plate else 2.5*u
		var points := PackedVector2Array([mid+Vector2(-d,0),mid+Vector2(0,-d),mid+Vector2(d,0),mid+Vector2(0,d)])
		if j == plate: draw_colored_polygon(points,ink)
		else:
			points.append(points[0])
			draw_polyline(points,bronze,1,true)
