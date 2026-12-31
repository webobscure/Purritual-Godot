extends RefCounted
## Local title and player-pause design system. The native control owns click,
## focus, keyboard and toggle state. No global Theme, animation, physics, or RNG.
const NIGHT := Color("#0c171c")
const PANEL := Color("#13272b")
const LIP := Color("#526969")
const GOLD := Color("#d4b481")
const BONE := Color("#f0e9d8")
const LOW := Color("#bfcac4")
const INK := Color("#18171a")
const MARK := preload("res://assets/ui/purritual_mark.svg")
const ICONS := {
 "Play": "<path fill='#e9cd9a' d='M17 10l23 14-23 14z'/>",
 "Resume": "<path fill='#e9cd9a' d='M17 10l23 14-23 14z'/>",
 "Settings": "<path d='M11 14h26M11 24h26M11 34h26M18 10v8M29 20v8M20 30v8'/>",
 "ReplayIntro": "<rect x='9' y='12' width='30' height='24' rx='2'/><path d='M15 12v24M33 12v24M20 18l9 6-9 6z'/>",
 "Quit": "<path d='M27 8H12v32h15M23 24h15m-6-6 6 6-6 6'/>",
 "Guide": "<path d='M24 13q-8-7-16-2v25q9-4 16 2 7-6 16-2V11q-8-5-16 2zM24 13v25M12 17l8 3m-8 3 8 3m8-6 8-3m-8 9 8-3'/>",
 "Practice": "<path d='m10 36 25-25 3-2-2 6-25 25zm-2-8 12 12M32 11l5 5M18 9l21 21M29 33l8-8'/>",
 "Bestiary": "<path d='M12 27V11l12 8 12-8v16q0 11-12 11T12 27zM18 27l3-2m6 0 3 2M21 32l3 2 3-2'/>",
 "Map": "<path d='m9 13 10-5 10 5 10-5v28l-10 5-10-5-10 5zM19 8v28m10-23v28m-6-23 4 7m-2-4 5-3'/>",
 "Trials": "<path d='M24 6 40 24 24 42 8 24zm0 7 9 11-9 11-9-11zm0 7v8'/>",
 "Equipment": "<path d='M24 8l15 7v11q-3 10-15 14Q12 36 9 26V15zM18 16l12 14m-12 0 12-14'/>",
 "Offerings": "<path d='M10 28q14-22 28 0L32 39H16zm14-19 6 9-6 5-6-5zm-14 19h28'/>",
 "History": "<path d='M13 10h22v28H13zM10 14h6m-6 8h6m-6 8h6m4-13h11m-11 7h11m-11 7h8'/>",
 "Restart": "<path d='M12 16q8-11 19-4 10 6 6 18-3 9-13 9-8 0-13-7M12 8v9h9'/>",
 "Replay": "<path d='M13 14h15l8 10-8 10H13v-8m3-8-6 6 6 6'/>",
 "Audio": "<path d='M10 20h8l10-9v26l-10-9h-8zm24-4q9 8 0 16m3-21q17 13 0 26'/>",
 "Graphics": "<rect x='7' y='10' width='34' height='24' rx='2'/><path d='M24 34v6m-8 0h16M15 18l6 8 12-10'/>",
 "Controls": "<path d='M13 16h22q5 1 7 16 0 5-5 4l-9-8h-8l-9 8q-5 1-5-4 3-15 7-16zm4 3v10m-5-5h10m10 0h2m4 5h2'/>",
 "Profile": "<path d='M11 9h26v30H11zm7 0v12h12V9M17 29h14v10H17z'/>",
 "Credits": "<path d='M24 7 28 18 40 18 30 25 34 37 24 30 14 37 18 25 8 18 20 18z'/>",
 "Back": "<path d='M15 24h22m-13-11L13 24l11 11'/>"
}
static var _icons: Dictionary = {}
static func glyph(id: String) -> Texture2D:
 if not ICONS.has(id):return null
 if _icons.has(id):return _icons[id]
 var xml: String = "<svg xmlns='http://www.w3.org/2000/svg' width='48' height='48' viewBox='0 0 48 48'><g fill='none' stroke='#e0c398' stroke-width='2.4' stroke-linecap='round' stroke-linejoin='round'>" + ICONS[id] + "</g></svg>"
 var image := Image.new()
 if image.load_svg_from_string(xml) != OK: return null
 var tex := ImageTexture.create_from_image(image)
 _icons[id] = tex
 return tex

## Distinct visual roles: luminous primary, almost unboxed navigation and
## small icon-first journal tiles. Every native button still owns its state.
static func face(bg: Color, edge: Color, pad: Vector4, thick: int=1, primary:=false) -> StyleBoxFlat:
 var f:=StyleBoxFlat.new()
 f.bg_color=bg;f.border_color=edge
 f.set_border_width_all(thick)
 if primary:
  f.border_width_left=maxi(thick,4);f.border_width_bottom=maxi(thick,2)
 f.set_corner_radius_all(2)
 f.content_margin_left=pad.x;f.content_margin_top=pad.y;f.content_margin_right=pad.z;f.content_margin_bottom=pad.w
 return f

static func paint(b: BaseButton,id:String="",primary:=false,subtle:=false)->void:
 var pad:=Vector4(14,7,14,7)
 var text:=BONE
 var bg:=Color("#213b3d",.94) if primary else Color("#162529",.84)
 if subtle:bg=Color.TRANSPARENT
 for state in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
  var tone:=bg
  var edge:=GOLD if primary else Color(LIP,.63)
  var width:=1
  if subtle:edge=Color.TRANSPARENT;width=0
  match state:
   "hover":tone=Color("#2b4649",.93);edge=GOLD;width=1
   "pressed":tone=Color("#3c3528",.95);edge=GOLD;width=1
   "hover_pressed":tone=Color("#4b4432",.97);edge=GOLD;width=1
   "disabled":tone=Color(NIGHT,.65);edge=Color("#56636a",.55);width=1
   "focus":
    var outline:=face(Color.TRANSPARENT,GOLD,pad,2)
    if subtle:
     outline.set_border_width_all(0);outline.border_width_left=4;outline.border_width_bottom=2
    outline.draw_center=false
    b.add_theme_stylebox_override(state,outline)
    continue
  b.add_theme_stylebox_override(state,face(tone,edge,pad,width,primary))
 b.add_theme_color_override("font_color",text)
 b.add_theme_color_override("font_focus_color",Color("#fff0ce"))
 b.add_theme_color_override("font_hover_color",Color("#fff0ce"))
 b.add_theme_color_override("font_pressed_color",text)
 b.add_theme_color_override("font_hover_pressed_color",text)
 b.add_theme_color_override("font_disabled_color",LOW)
 b.add_theme_color_override("font_outline_color",Color("#071014",.85))
 b.add_theme_constant_override("outline_size",2 if subtle else 1)
 b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
 b.custom_minimum_size.y=maxf(56.,b.custom_minimum_size.y)
 if b is Button and not b is CheckButton and not b is CheckBox and ICONS.has(id):
  b.icon=glyph(id);b.icon_alignment=HORIZONTAL_ALIGNMENT_LEFT
  b.vertical_icon_alignment=VERTICAL_ALIGNMENT_CENTER
  b.add_theme_constant_override("icon_max_width",38)
  b.add_theme_constant_override("h_separation",15)
  b.alignment=HORIZONTAL_ALIGNMENT_LEFT

static func nav(b:Button,id:String,major:=false)->void:
 paint(b,id,major,not major)
 b.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
 b.custom_minimum_size=Vector2(490,88) if major else Vector2(365,57)
 b.add_theme_constant_override("icon_max_width",44 if major else 33)
 b.add_theme_constant_override("h_separation",18 if major else 12)

static func tile(b:Button,id:String)->void:
 paint(b,id)
 # Icon-leading journal and category cards. Unlike tall vertical banners,
 # the glyph and title share a single compact native hit target.
 b.icon_alignment=HORIZONTAL_ALIGNMENT_LEFT
 b.vertical_icon_alignment=VERTICAL_ALIGNMENT_CENTER
 b.alignment=HORIZONTAL_ALIGNMENT_LEFT
 b.add_theme_constant_override("icon_max_width",42)
 b.add_theme_constant_override("h_separation",15)
 b.custom_minimum_size.y=maxf(b.custom_minimum_size.y,68.)
 var normal:=b.get_theme_stylebox("normal") as StyleBoxFlat
 normal.bg_color=Color("#1a3034",.88)
 normal.border_color=Color("#79918b",.55)
 normal.border_width_bottom=2

static func plate(pad: Vector4) -> StyleBoxFlat:
 var s:=face(Color("#0c1a20",.91),Color("#8d826a",.73),pad,1)
 return s

## Native player-pause glass, not a second full screen cover. The frozen arena
## remains visible around it and through its low-alpha edges.
static func mount_frame(col: Control) -> void:
 col.draw.connect(func():
  var r:=Rect2(Vector2(-22,-17),col.size+Vector2(44,34))
  col.draw_style_box(plate(Vector4.ZERO),r)
  for sx in [-1,1]:
   for sy in [-1,1]:
    var p:=r.get_center()+Vector2((r.size.x*.5-2)*sx,(r.size.y*.5-2)*sy)
    col.draw_line(p,p+Vector2(-sx*36,0),GOLD,2,true)
    col.draw_line(p,p+Vector2(0,-sy*19),GOLD,2,true)
  )
 col.resized.connect(col.queue_redraw)

static func header(stack: Control, title: Label, caption: Label=null) -> HBoxContainer:
 var bar := HBoxContainer.new()
 bar.add_theme_constant_override("separation",18)
 stack.add_child(bar)
 var emblem := TextureRect.new()
 emblem.name="MenuSeal";emblem.texture=MARK;emblem.custom_minimum_size=Vector2(56,56)
 emblem.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
 emblem.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
 emblem.mouse_filter=Control.MOUSE_FILTER_IGNORE
 bar.add_child(emblem)
 title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
 bar.add_child(title)
 if caption!=null:
  caption.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
  bar.add_child(caption)
 return bar

static func section(stack: Control, words: String, px:=22) -> Label:
 var text:=Label.new();text.text=words
 text.add_theme_font_size_override("font_size",px)
 text.add_theme_color_override("font_color",GOLD)
 stack.add_child(text)
 return text

static func separator(stack: Control) -> void:
 var sep:=HSeparator.new();sep.mouse_filter=Control.MOUSE_FILTER_IGNORE
 sep.add_theme_constant_override("separation",4)
 var rule:=StyleBoxLine.new();rule.color=Color("#8eaaa4",.35);rule.thickness=1
 sep.add_theme_stylebox_override("separator",rule)
 stack.add_child(sep)

static func sheet(page: Control) -> void:
 var keys := ["Audio","Graphics","Controls","Local profile","Credits","Back to settings"]
 for b: BaseButton in page.find_children("*","BaseButton",true,false):
  if not b is Button or b.name==&"BindConfirm" or b.has_theme_stylebox_override("normal"):continue
  if b.text in keys:paint(b,{"Local profile":"Profile","Back to settings":"Back"}.get(b.text,b.text))
  else:paint(b)
