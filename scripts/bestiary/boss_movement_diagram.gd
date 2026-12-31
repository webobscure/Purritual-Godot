extends Control
## Small, noninteractive top-down marks, drawn in metre-space from the actual
## attack contracts. This is a field sketch, not the live simulation or a
## safety oracle. Only a discovered divinity receives its specs/text.
const FILL := Color("75413e")
const BAND := Color("c57868")
const EDGE := Color("e6ad82")
const BONE := Color("f5e6bf")
const BODY := Color("82776d")
const BORDER := Color("65544a")
const PAPER := Color("292127")
const SAMPLES := 64
var boss_key: StringName = &""
var cards: Array[Dictionary] = []
var header := Label.new()
var captions: Array[Label] = []
var picture_rects: Array[Rect2] = []
var _scale_ui := 1.0

func _ready() -> void:
	name = "BossMovementDiagram"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	_label(header)
	for i in 2:
		var caption := Label.new()
		_label(caption)
		captions.append(caption)
	hide()

func _label(l: Label) -> void:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_color", BONE)
	add_child(l)

## Static catalogue values only, no RunState / actor / archive mutation.
static func specs(id: StringName) -> Array[Dictionary]:
	var body: float
	match id:
		&"great_one":
			body = Balance.boss_body_radius()
			var reach := Balance.paw_reach()
			return [{"kind":&"box","body":body,"start":body,"end":reach,"half":reach*sin(Balance.PAW_SWIPE_SPREAD_RAD*.5)}]
		&"veiled_oracle":
			body = Balance.ORACLE_RADIUS
			return [{"kind":&"disc","body":body,"inner":0.0,"outer":Balance.ORACLE_INNER_RADIUS},
				{"kind":&"ring","body":body,"inner":Balance.ORACLE_INNER_RADIUS,"outer":Balance.ORACLE_OUTER_RADIUS}]
		&"briar_regent":
			return [{"kind":&"capsule","body":Balance.BRIAR_RADIUS,"start":Balance.BRIAR_PAW_OFFSET,
				"end":Balance.BRIAR_PAW_OFFSET+Balance.BRIAR_CHARGE_M,"radius":Balance.BRIAR_LANE_RADIUS}]
		&"bengal_huntress":
			return [{"kind":&"leap","body":0.0,"radius":Balance.BENGAL_LANDING_RADIUS},
				{"kind":&"counter","body":0.0,"radius":float(Balance.BENGAL_COUNTER.radius)}]
		&"lunar_guardian":
			return [_lunar(Balance.LUNAR_GUARDIAN_WAVE),_lunar(Balance.LUNAR_GUARDIAN_NARROW_WAVE)]
	return []

static func _lunar(w: Dictionary) -> Dictionary:
	return {"kind":w.kind,"body":Balance.LUNAR_GUARDIAN_RADIUS,"inner":float(w.start),"outer":float(w.limit),
		"gap_half":float(w.gap_half),"thickness":float(w.thickness),"speed":float(w.speed)}

func set_folio(id: StringName, revealed: bool) -> void:
	# Do not retain the last god's specs, captions, or render geometry while
	# a sealed or non-divinity folio is open.
	boss_key = id if revealed else &""
	cards = specs(boss_key)
	picture_rects.clear()
	visible = not cards.is_empty()
	if not visible:
		boss_key = &""
		header.text = ""
		for l in captions:
			l.text = ""
			l.hide()
		queue_redraw()
		return
	header.text = tr("Example arrows · follow live marks")
	for i in captions.size():
		captions[i].visible = i < cards.size()
		captions[i].text = _caption(cards[i]) if i < cards.size() else ""
	queue_redraw()

func _caption(s: Dictionary) -> String:
	match s.kind:
		&"box": return tr("Hammer strike %.1f × %.1f m") % [2.*float(s.half),float(s.end)-float(s.start)]
		&"disc": return tr("Disc R %.1f m") % float(s.outer)
		&"ring": return tr("Ring %.1f–%.1f m") % [s.inner,s.outer]
		&"capsule": return tr("Lane: up to %.1f m") % (float(s.end)-float(s.start))
		&"leap": return tr("Leap R %.2f m") % float(s.radius)
		&"counter": return tr("Counter R %.2f m") % float(s.radius)
		&"wide": return tr("Wide gap %d°") % roundi(rad_to_deg(float(s.gap_half)*2.))
		&"narrow": return tr("Narrow gap %d°") % roundi(rad_to_deg(float(s.gap_half)*2.))
	return ""

func arrange(k: float, large: bool) -> void:
	if not visible or cards.is_empty(): return
	_scale_ui = k
	var w := size.x/k
	var h := size.y/k
	var header_h := 19.0 if large else 17.0
	var cap_h := 19.0 if large else 17.0
	var margin := 5.0
	var split := 4.0
	var card_w := (w-2.*margin-split*(cards.size()-1))/cards.size()
	_fit_label(header,Rect2(margin,0.,w-2.*margin,header_h),14.0 if large else 13.0,k)
	picture_rects.clear()
	for i in cards.size():
		var x := margin+i*(card_w+split)
		_fit_label(captions[i],Rect2(x,header_h,card_w,cap_h),14.0 if large else 13.0,k)
		picture_rects.append(Rect2(Vector2(x,header_h+cap_h+2.)*k,
			Vector2(card_w,maxf(1.,h-header_h-cap_h-4.))*k))
	queue_redraw()

func _fit_label(l: Label, rect: Rect2, physical_font: float, k: float) -> void:
	var font := l.get_theme_font("font")
	var fs := maxi(1,roundi(physical_font*k))
	while fs>1 and font.get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>rect.size.x*k-2.*k:
		fs-=1
	l.add_theme_font_size_override("font_size",fs)
	l.position = rect.position*k
	l.size = rect.size*k

## The renderer uses these exact metre vertices and the same projection in
## its geometry tests. Ring/sector strips avoid a self-intersecting hole.
static func _arc(r: float, a: float, b: float, center := Vector2.ZERO, n := SAMPLES) -> PackedVector2Array:
	var pts:=PackedVector2Array()
	for i in range(n+1):
		pts.append(center+Vector2.from_angle(lerpf(a,b,float(i)/n))*r)
	return pts

static func _ring(lo: float, hi: float, first: float, last: float) -> Array[PackedVector2Array]:
	var strips: Array[PackedVector2Array] = []
	var n:=SAMPLES
	for i in n:
		var a:=Vector2.from_angle(lerpf(first,last,float(i)/n))
		var b:=Vector2.from_angle(lerpf(first,last,float(i+1)/n))
		strips.append(PackedVector2Array([a*lo,a*hi,b*hi,b*lo]))
	return strips

static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out:=points.duplicate()
	if not out.is_empty() and not out[0].is_equal_approx(out[-1]):out.append(out[0])
	return out

## Example player-centre paths have an outside endpoint with stock capsule
## clearance. They never promise that other hazards/obstacles are safe.
static func shape_geometry(s: Dictionary) -> Dictionary:
	var fills: Array[PackedVector2Array] = []
	var outlines: Array[PackedVector2Array] = []
	var bands: Array[PackedVector2Array] = []
	var path:=PackedVector2Array()
	var body:float=s.body
	var body_outline:=_arc(body,0.,TAU) if body>0. else PackedVector2Array()
	var mark_bounds:=Rect2()
	var clearance:=Balance.player_radius()+.32
	match s.kind:
		&"box":
			var pts:=PackedVector2Array([Vector2(s.start,-s.half),Vector2(s.end,-s.half),Vector2(s.end,s.half),Vector2(s.start,s.half)])
			fills.append(pts);outlines.append(_closed(pts))
			var x:=lerpf(s.start,s.end,.53)
			path=PackedVector2Array([Vector2(x,0),Vector2(x,float(s.half)+clearance)])
			mark_bounds=Rect2(s.start,-s.half,float(s.end)-float(s.start),2.*float(s.half))
		&"capsule":
			var r:float=s.radius
			var pts:=_arc(r,-PI*.5,PI*.5,Vector2(s.end,0),32)
			pts.append_array(_arc(r,PI*.5,PI*1.5,Vector2(s.start,0),32))
			fills.append(pts);outlines.append(_closed(pts))
			var x:=lerpf(s.start,s.end,.54)
			path=PackedVector2Array([Vector2(x,0),Vector2(x,r+clearance)])
			mark_bounds=Rect2(float(s.start)-r,-r,float(s.end)-float(s.start)+2.*r,2.*r)
		&"disc", &"ring":
			var lo:float=s.inner;var hi:float=s.outer
			if lo>0.:
				fills.append_array(_ring(lo,hi,0.,TAU))
				outlines.append(_arc(lo,0.,TAU))
				path=PackedVector2Array([Vector2((lo+hi)*.5,0),Vector2(lo-clearance,0)])
			else:
				var disc:=_arc(hi,0.,TAU)
				disc.remove_at(disc.size()-1)
				fills.append(disc)
				path=PackedVector2Array([Vector2(maxf(body+.25,hi*.8),0),Vector2(hi+clearance,0)])
			outlines.append(_arc(hi,0.,TAU))
			mark_bounds=Rect2(-hi,-hi,2.*hi,2.*hi)
		&"leap", &"counter":
			var r:float=s.radius
			var disc:=_arc(r,0.,TAU)
			disc.remove_at(disc.size()-1)
			fills.append(disc)
			outlines.append(_arc(r,0.,TAU))
			path=PackedVector2Array([Vector2(0.,-.18),Vector2(r+clearance,-.18)])
			mark_bounds=Rect2(-r,-r,2.*r,2.*r)
		&"wide", &"narrow":
			var half:float=s.gap_half;var lo:float=s.inner;var hi:float=s.outer
			fills.append_array(_ring(lo,hi,half,TAU-half))
			outlines.append(_arc(lo,half,TAU-half))
			outlines.append(_arc(hi,half,TAU-half))
			for a in [half,-half]:
				outlines.append(PackedVector2Array([Vector2.from_angle(a)*lo,Vector2.from_angle(a)*hi]))
			bands.append_array(_ring(lo,minf(hi,lo+float(s.thickness)),half,TAU-half))
			# Actual committed STARTING band, within its full swept sector.
			# Turn toward the centre of its open lips before the band moves.
			var example_r:=lerpf(lo,hi,.60)
			path=_arc(example_r,half+.36,0.,Vector2.ZERO,10)
			mark_bounds=Rect2(-hi,-hi,2.*hi,2.*hi)
	# Compared cards use one common metre scale so the ring/disc and
	# primary/counter/gap widths cannot be distorted independently.
	var frame:Rect2
	match s.kind:
		&"box":frame=Rect2(-body-.45,-body-.45,float(s.end)+body+.9,2.*body+.9)
		&"capsule":frame=Rect2(-body-.45,-body-.45,float(s.end)+body+float(s.radius)+.9,2.*body+.9)
		&"disc",&"ring":frame=Rect2(Vector2.ONE*(-Balance.ORACLE_OUTER_RADIUS-.85),Vector2.ONE*(2.*Balance.ORACLE_OUTER_RADIUS+1.7))
		&"leap",&"counter":frame=Rect2(Vector2.ONE*(-Balance.BENGAL_LANDING_RADIUS-clearance-.45),Vector2.ONE*(2.*(Balance.BENGAL_LANDING_RADIUS+clearance+.45)))
		&"wide",&"narrow":frame=Rect2(Vector2.ONE*(-float(s.outer)-.55),Vector2.ONE*(float(s.outer)*2.+1.1))
	return {"fills":fills,"outlines":outlines,"bands":bands,"path":path,"body_outline":body_outline,"frame":frame,"mark_bounds":mark_bounds}

static func _project(pts:PackedVector2Array, frame:Rect2, picture:Rect2) -> PackedVector2Array:
	var m:=minf(picture.size.x/frame.size.x,picture.size.y/frame.size.y)
	var origin:=picture.get_center()-frame.get_center()*m
	var out:=PackedVector2Array()
	for p in pts:out.append(origin+p*m)
	return out

func projected_points(i:int) -> PackedVector2Array:
	if i<0 or i>=cards.size() or i>=picture_rects.size():return PackedVector2Array()
	var g:=shape_geometry(cards[i])
	var out:=PackedVector2Array()
	for group in [g.fills,g.outlines,g.bands]:
		for poly in group:out.append_array(_project(poly,g.frame,picture_rects[i]))
	var path:=_project(g.path,g.frame,picture_rects[i])
	out.append_array(path)
	if path.size()>1:
		var tip:=path[-1]
		var forward:=(tip-path[-2]).normalized()
		var back:=tip-forward*5.2*_scale_ui
		var across:=forward.orthogonal()*3.4*_scale_ui
		out.append_array(PackedVector2Array([tip,back+across,back-across]))
		for v in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			out.append(path[0]+v*2.2*_scale_ui)
	out.append_array(_project(g.body_outline,g.frame,picture_rects[i]))
	return out

func _draw() -> void:
	if not visible or cards.is_empty() or picture_rects.size()!=cards.size():return
	draw_rect(Rect2(Vector2.ZERO,size),PAPER,true)
	draw_rect(Rect2(Vector2.ZERO,size),BORDER,false,_scale_ui)
	for i in cards.size():
		var s:=cards[i]
		var g:=shape_geometry(s)
		var picture:=picture_rects[i]
		if not g.body_outline.is_empty():
			var outline:=_project(g.body_outline,g.frame,picture)
			var filled:=outline.duplicate()
			filled.remove_at(filled.size()-1)
			draw_colored_polygon(filled,Color("3b3330"))
			draw_polyline(outline,BODY,1.3*_scale_ui,true)
		for poly:PackedVector2Array in g.fills:
			draw_colored_polygon(_project(poly,g.frame,picture),FILL)
		for poly:PackedVector2Array in g.bands:
			draw_colored_polygon(_project(poly,g.frame,picture),BAND)
		for poly:PackedVector2Array in g.outlines:
			draw_polyline(_project(poly,g.frame,picture),EDGE,1.25*_scale_ui,true)
		var path:=_project(g.path,g.frame,picture)
		if path.size()>1:
			draw_polyline(path,BONE,2.0*_scale_ui,true)
			draw_circle(path[0],2.2*_scale_ui,BONE,true,-1.,true)
			var tip:=path[-1]
			var forward:=(tip-path[-2]).normalized()
			var back:=tip-forward*5.2*_scale_ui
			var across:=forward.orthogonal()*3.4*_scale_ui
			draw_colored_polygon(PackedVector2Array([tip,back+across,back-across]),BONE)
		if i<cards.size()-1:
			var x:=picture.end.x+2.0*_scale_ui
			draw_line(Vector2(x,picture.position.y),Vector2(x,picture.end.y),BORDER,_scale_ui)
