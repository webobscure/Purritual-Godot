extends Control
## Painted in logical canvas coordinates. A deterministic woodcut: no gameplay
## RNG, external font, video decoder, music, animation or per-frame allocation.
const INK := Color("#151219")
const BRASS := Color("#b28660")
const MARK := preload("res://assets/ui/purritual_mark.svg")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _ridge(rect: Rect2, heights: Array, tint: Color) -> void:
	var p := PackedVector2Array([Vector2(rect.position.x, rect.end.y)])
	for i in heights.size():
		p.append(Vector2(lerpf(rect.position.x, rect.end.x, float(i) / (heights.size()-1)), rect.position.y + rect.size.y * float(heights[i])))
	p.append(rect.end)
	draw_colored_polygon(p, tint)

func _tree(foot: Vector2, height: float, tint: Color) -> void:
	var p := PackedVector2Array([foot + Vector2(0, -height)])
	for s in [1.0, -1.0]:
		var steps := [1,2,3,4,5] if s > 0 else [5,4,3,2,1]
		for k: int in steps:
			var f := k / 5.0
			var tip := foot + Vector2(s * height * (.025 + .155*f), -height*(1.0-f)*.94)
			var notch := foot + Vector2(s * height * .062*f, -height*(1.0-f)*.94 - height*.043)
			if s>0:
				p.append(notch); p.append(tip)
			else:
				p.append(tip); p.append(notch)
	draw_colored_polygon(p, tint)

func _draw() -> void:
	if size.x < 2 or size.y < 2: return
	var w := size.x
	var h := size.y
	var s := minf(w/1600.,h/900.)
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	# Dusk gathers in front of the copper disc, not behind the text.
	var c := Vector2(w*.755, h*.455)
	var r := minf(w*.173,h*.275)
	for j in range(52,0,-1):
		var k := j/52.
		draw_circle(c,r*(1.+k*.74),Color("#35232e").lerp(INK,k),true,-1.,true)
	draw_circle(c,r,Color("#412c32"),true,-1.,true)
	for i in 97:
		var a := TAU*i/96. - PI/2.
		var v := Vector2.from_angle(a)
		var long_tick := i%8==0
		draw_line(c+v*(r+7*s),c+v*(r+(21 if long_tick else 12)*s),Color(BRASS,.78 if long_tick else .48),1.3*s,true)
	for k in [1.0,.963,.847]:
		draw_arc(c,r*k,0,TAU,132,Color(BRASS,.57 if k==1.0 else .30),1.5*s,true)
	# Geometric eclipse paths. Only the original site seal is raster imported.
	for i in 6:
		var a := i*TAU/6.-PI*.5
		var b := a+TAU/3.
		draw_line(c + Vector2.from_angle(a)*r*.845,c+Vector2.from_angle(b)*r*.845,Color(BRASS,.20),1.2*s,true)
	# The seal (unchanged) sits inside a dark, framed medallion.
	draw_circle(c,r*.479,Color("#231c24"),true,-1.,true)
	draw_arc(c,r*.485,0,TAU,96,Color(BRASS,.72),2.*s,true)
	var d := r*.87
	draw_texture_rect(MARK,Rect2(c-Vector2.ONE*d*.5,Vector2.ONE*d),false)
	# Two folded hills and sparse cut-out conifers give the sigil a landscape.
	var hill := Rect2(0,h*.53,w,h*.47)
	_ridge(hill,[.66,.58,.64,.48,.55,.42,.46,.25,.32,.13,.23,.09,.19,.02,.15,.07],Color("#261e29"))
	for i in 39:
		var x := w*(.395+.63*float(i)/39.)
		var t := fmod((i*37+11)*.61803,1.)
		var y := h*(.84-.18*float(i)/39.+.032*sin(i*.91))
		_tree(Vector2(x,y),(25.+t*78.)*s,Color("#241d27"))
	_ridge(hill,[.85,.88,.79,.70,.65,.60,.63,.54,.48,.41,.49,.35,.37,.31,.38,.28],Color("#211b24"))
	for i in 20:
		var x := w*(.48+.575*i/20.)
		var t := fmod((i*19+3)*.417,1.)
		_tree(Vector2(x,h*(.918-.13*i/20.+.015*cos(i))), (40.+t*101.)*s,Color("#1c1821"))
	_ridge(hill,[.91,.92,.89,.83,.76,.80,.72,.69,.58,.54,.62,.48,.42,.53,.44,.47],Color("#1b171e"))
	# Broken rectangular rule with tiny, cut-diamond terminals.
	var inset := Vector2(40,38)*s
	draw_rect(Rect2(inset,size-2.*inset),Color(BRASS,.41),false,1.3*s,true)
	for side in [0,1]:
		for end in [0,1]:
			var p := Vector2(size.x-inset.x if side else inset.x, size.y-inset.y if end else inset.y)
			draw_line(p,p+Vector2(-30 if side else 30,0)*s,BRASS,2.4*s,true)
			draw_line(p,p+Vector2(0,-29 if end else 29)*s,BRASS,2.4*s,true)
			draw_circle(p,3.8*s,BRASS,true,-1.,true)
