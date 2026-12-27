class_name UpgradeIcon
extends Control
## A small, contrast-safe engraved inventory medallion. Geometry, not hue or
## rarity, identifies a perk; the shared rim is deliberately subordinate.
const Glyphs := preload("res://scripts/ui/upgrade_glyphs.gd")
const DISC := Color("180f1f")
const CONTRAST_FLOOR := 4.5

var icon: StringName = &"":
	set(value):
		icon=value
		queue_redraw()
var colour := Color(0.9, 0.8, 1.0):
	set(value):
		colour=value
		queue_redraw()

func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO: custom_minimum_size = Vector2(96,96)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

static func luminance(c: Color) -> float:
	var linear := c.srgb_to_linear()
	return .2126*linear.r+.7152*linear.g+.0722*linear.b

static func contrast(a: Color, b: Color) -> float:
	var light := luminance(a)
	var dark := luminance(b)
	return (maxf(light,dark)+.05)/(minf(light,dark)+.05)

static func visible_ink(source: Color) -> Color:
	var ink := Color(source.r,source.g,source.b,1.0)
	# If a very dark theme/rarity is ever used, keep the mark legible without
	# replacing the intended hue. The disc stays opaque; an actual silhouette
	# remains visible under low contrast and grayscale.
	if contrast(ink,DISC)>=CONTRAST_FLOOR:return ink
	var light := Color("fff4df")
	var low := 0.0
	var high := 1.0
	for i in 10:
		var mix := (low+high)*.5
		if contrast(ink.lerp(light,mix),DISC)>=CONTRAST_FLOOR:high=mix
		else:low=mix
	return ink.lerp(light,high)

func _draw() -> void:
	var r := minf(size.x,size.y)*.46
	if r<=0.0:return
	var center := size*.5
	var ink := visible_ink(colour)
	draw_circle(center,r,DISC,true,-1,true)
	# No thick fixed-size stroke: at compact/large-text card size the frame
	# must never compete with the identifying silhouette.
	draw_arc(center,r*.95,0.0,TAU,48,DISC.lerp(ink,.40),maxf(.75,r*.055),true)
	for primitive in Glyphs.shapes(icon):
		var pts := PackedVector2Array()
		for q: Vector2 in primitive[0]:pts.append(center+q*r*Glyphs.GLYPH_SCALE)
		draw_colored_polygon(pts,ink if primitive[1] else DISC)
