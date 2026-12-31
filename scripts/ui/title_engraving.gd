extends Control
## Single still cinematic plate; the actual text and buttons remain native.
## Cover at every aspect, preserve right-hand character and doorway. No live
## 3D scene, timers, texture reload or animation.
const ART := preload("res://assets/ui/threshold_cinematic.png")
const NIGHT := Color("#071015")

func _ready() -> void:
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 resized.connect(queue_redraw)

func _draw() -> void:
 if size.x < 2 or size.y < 2:return
 draw_rect(Rect2(Vector2.ZERO,size),NIGHT)
 var native:=ART.get_size()
 var k:=maxf(size.x/native.x,size.y/native.y)
 var fit:=native*k
 draw_texture_rect(ART,Rect2(size.x-fit.x,(size.y-fit.y)*.5,fit.x,fit.y),false)
 # Natural negative space remains vivid. A restrained, static left shade
 # keeps the actual native type readable even in the 4:3 crop.
 var deep:=.68 if size.x/size.y<1.6 else .38
 var xs:=PackedFloat32Array([0.,.26,.43,.58])
 var alpha:=PackedFloat32Array([deep,deep*.84,deep*.45,0.])
 for i in 3:
  var left:=size.x*xs[i];var right:=size.x*xs[i+1]
  var a:=Color(NIGHT,alpha[i]);var b:=Color(NIGHT,alpha[i+1])
  draw_polygon(PackedVector2Array([Vector2(left,0),Vector2(right,0),Vector2(right,size.y),Vector2(left,size.y)]),PackedColorArray([a,b,b,a]))
