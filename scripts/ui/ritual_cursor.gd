class_name RitualCursor
extends RefCounted
## One native forged-steel cursor across all scenes, gameplay and choices.
## The sharpened point is always the exact hotspot. No aiming-mode artwork,
## extra HUD sprite, cursor warp, altered input or per-frame updates.
const SIZE := 32
const HOTSPOT := Vector2(2,2)
const DISPLAY_SCALE := .78
const REGULAR_PIXELS := 25
const LARGE_SIZE := 48
const MAX_NATIVE_SIZE := 128
const LARGE_TIP := Vector2(3,3)
const DARK := Color("#121212")
const LIGHT := Color("#fafafa")
const OXIDE := Color("#090d0f")
const STEEL := Color("#0b1114")
const SILVER := Color("#cad0ce")
const SHADOW := Color("#0c1012")
const FACET := Color("#293337")
# Original lance-shaped die: asymmetric pointed blade, stepped guard and
# angular pommel. Dark center, narrow pale bevel, even darker outer rim.
const DIE := [Vector2(0,0),Vector2(.1,17.4),Vector2(5,13),Vector2(7.2,17.8),Vector2(6.2,18.4),Vector2(7,20),Vector2(8.5,19),Vector2(10.2,22),Vector2(13.5,20.2),Vector2(11.8,17.1),Vector2(13.4,16.3),Vector2(12.5,14.8),Vector2(11,15.5),Vector2(8.9,11.3),Vector2(16.4,10.7)]
const BEVEL := [Vector2(.65,1.8),Vector2(.72,15.8),Vector2(5.25,11.3),Vector2(8.05,17.95),Vector2(7.3,18.65),Vector2(8.75,18.25),Vector2(10.45,20.8),Vector2(12.35,19.85),Vector2(10.75,16.7),Vector2(12.3,16),Vector2(10.5,16.2),Vector2(7.65,10.55),Vector2(14.55,10.1)]
const CORE := [Vector2(1.95,4.8),Vector2(1.95,12.65),Vector2(5.3,9.6),Vector2(10.4,19.5),Vector2(10.95,19.15),Vector2(6.5,9.1),Vector2(11.3,9.0)]
const RIDGE := [Vector2(1.95,4.8),Vector2(1.95,12.65),Vector2(3.35,11.35),Vector2(3.35,5.75)]
static var _textures:Dictionary={}
static var _large_textures:Dictionary={}
static var _active:=false
static var _large:=false
static var _mode_before:Input.MouseMode=Input.MOUSE_MODE_VISIBLE
static var _applied_scale:=0
static var _applied_large:=false
static var _apply_count:=0

static func _screen(screen:int)->int:
	return clampi(screen,1,4)

static func hotspot(screen:int=1)->Vector2i:
	return Vector2i((HOTSPOT*DISPLAY_SCALE*_screen(screen)).floor())

static func _native_px(screen:int)->int:
	return mini(LARGE_SIZE*_screen(screen),MAX_NATIVE_SIZE)

static func large_hotspot(screen:int=1,text_pointer:=false)->Vector2i:
	var px:=_native_px(screen)
	if text_pointer:return Vector2i(px/2,px/2)
	return Vector2i((LARGE_TIP*(float(px)/LARGE_SIZE)).round())

## Identical normalized silhouette in both modes. Large contrast retains the
## same dark shell and core, replacing the subtle steel colours with white/black.
static func _blade(px:int,hs:Vector2i,large:bool)->Image:
	var img:=Image.create(px*2,px*2,false,Image.FORMAT_RGBA8)
	var k:=float(px*2)/REGULAR_PIXELS
	var o:=Vector2(hs*2)
	_fill_shape(img,DIE,k,o,DARK if large else OXIDE)
	_fill_shape(img,BEVEL,k,o,LIGHT if large else SILVER)
	_fill_shape(img,CORE,k,o,DARK if large else STEEL)
	if not large:_fill_shape(img,RIDGE,k,o,FACET)
	img.resize(px,px,Image.INTERPOLATE_BILINEAR)
	img.set_pixelv(hs,LIGHT if large else SILVER)
	return img

static func image(screen:int=1)->Image:
	return _blade(REGULAR_PIXELS*_screen(screen),hotspot(screen),false)

static func screen_scale()->int:
	return _screen(roundi(DisplayServer.screen_get_scale()))

static func texture()->ImageTexture:
	var k:=screen_scale()
	if not _textures.has(k):_textures[k]=ImageTexture.create_from_image(image(k))
	return _textures[k]

static func _fill_shape(dst: Image, vertices: Array, k: float, origin: Vector2, colour: Color) -> void:
	for y in dst.get_height():
		var at := (float(y) + 0.5 - origin.y) / k
		var cuts := PackedFloat32Array()
		for i in vertices.size():
			var a: Vector2 = vertices[i]
			var b: Vector2 = vertices[(i + 1) % vertices.size()]
			if (a.y > at) == (b.y > at): continue
			cuts.append(origin.x + k * (a.x + (b.x-a.x) * (at-a.y) / (b.y-a.y)))
		cuts.sort()
		for i in range(0, cuts.size()-1, 2):
			var x0 := clampi(ceili(cuts[i] - 0.5), 0, dst.get_width())
			var x1 := clampi(ceili(cuts[i+1] - 0.5), 0, dst.get_width())
			if x1 > x0: dst.fill_rect(Rect2i(x0,y,x1-x0,1), colour)

static func large_image(screen: int = 1, text_pointer := false) -> Image:
	if not text_pointer: return _blade(_native_px(screen),large_hotspot(screen),true)
	var px := _native_px(screen)
	var hs := large_hotspot(screen, text_pointer)
	var img := Image.create(px * 2, px * 2, false, Image.FORMAT_RGBA8)
	var k := float(px * 2) / float(LARGE_SIZE)
	if text_pointer:
		var outer := [Vector2(-9,-18), Vector2(9,-18), Vector2(9,-12), Vector2(3,-12),
			Vector2(3,12), Vector2(9,12), Vector2(9,18), Vector2(-9,18),
			Vector2(-9,12), Vector2(-3,12), Vector2(-3,-12), Vector2(-9,-12)]
		var inner := [Vector2(-7,-16), Vector2(7,-16), Vector2(7,-14), Vector2(1,-14),
			Vector2(1,14), Vector2(7,14), Vector2(7,16), Vector2(-7,16),
			Vector2(-7,14), Vector2(-1,14), Vector2(-1,-14), Vector2(-7,-14)]
		_fill_shape(img, outer, k, Vector2(hs * 2), DARK)
		_fill_shape(img, inner, k, Vector2(hs * 2), LIGHT)
	img.resize(px, px, Image.INTERPOLATE_BILINEAR)
	return img

static func _large_texture(screen:int,beam:bool)->ImageTexture:
	var key:=_native_px(screen)*2+int(beam)
	if not _large_textures.has(key):_large_textures[key]=ImageTexture.create_from_image(large_image(screen,beam))
	return _large_textures[key]

static func uses_large_cursor()->bool:
	return _large

## Startup prewarms one retained pointer. No role-switch subscriptions needed.
static func prepare_regular_cursor()->void:
	var k:=screen_scale()
	if _large:
		_large_texture(k,false)
		_large_texture(k,true)
	else:texture()

static func set_large_cursor(on:bool)->void:
	if _large==on and _applied_scale!=0:return
	_large=on
	prepare_regular_cursor()
	_apply()

static func refresh_scale()->void:
	prepare_regular_cursor()
	_apply()

static func _apply()->void:
	var k:=screen_scale()
	if _applied_scale==k and _applied_large==_large:return
	_applied_scale=k
	_applied_large=_large
	_apply_count+=1
	var pointer:=_large_texture(k,false) if _large else texture()
	var tip:=large_hotspot(k) if _large else hotspot(k)
	# Every game pointer shape is the same exact texture and tip. Special text
	# insertion retains its established I-beam accessibility behaviour.
	for shape in [Input.CURSOR_ARROW,Input.CURSOR_POINTING_HAND,Input.CURSOR_CROSS]:
		Input.set_custom_mouse_cursor(pointer,shape,Vector2(tip))
	if _large:Input.set_custom_mouse_cursor(_large_texture(k,true),Input.CURSOR_IBEAM,Vector2(large_hotspot(k,true)))
	else:Input.set_custom_mouse_cursor(null,Input.CURSOR_IBEAM)

## Headless witness of the bitmap requested of the OS, not physical capture.
static func applied_cursor()->Dictionary:
	var k:=_applied_scale
	if k==0:return {}
	return {"role":"unified","size":_native_px(k) if _applied_large else REGULAR_PIXELS*k,"hotspot":large_hotspot(k) if _applied_large else hotspot(k),"dpi":k,"large":_applied_large,"updates":_apply_count}

## Original choice owner still controls visibility and restores the same
## prior Input.mouse_mode; choice transitions do not reinstall any bitmap.
static func set_active(on:bool)->void:
	if on==_active:return
	_active=on
	if on:
		_mode_before=Input.mouse_mode
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	else:Input.mouse_mode=_mode_before

static func is_active()->bool:
	return _active

static func release_window()->void:
	for shape in [Input.CURSOR_ARROW,Input.CURSOR_POINTING_HAND,Input.CURSOR_CROSS,Input.CURSOR_IBEAM]:
		Input.set_custom_mouse_cursor(null,shape)
	_textures.clear()
	_large_textures.clear()
	_applied_scale=0
	_applied_large=false
	_apply_count=0
	_active=false
	_large=false
