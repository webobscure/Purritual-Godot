extends Node
## Measure the shared authored vector polygons as supersampled monochrome
## silhouettes at compact physical sizes, excluding common decorative rims.
const Glyphs := preload("res://scripts/ui/upgrade_glyphs.gd")
const Icon := preload("res://scripts/ui/upgrade_icon.gd")
var checks:=0
var failures:=0
func check(label:String,ok:bool)->void:
	checks+=1
	if not ok:failures+=1
	print("[%s] %s"%["PASS" if ok else "FAIL",label])

func _raster(id:StringName, pixels:int)->PackedByteArray:
	var out:=PackedByteArray()
	out.resize(pixels*pixels)
	# Exact draw-space size r=46% of side, plus shared glyph inset. A 4x
	# coverage raster acknowledges real compact edge antialiasing.
	var scale:=pixels*.46*Glyphs.GLYPH_SCALE
	var center:=Vector2.ONE*pixels*.5
	for y in pixels:
		for x in pixels:
			var covered:=0
			for sy in 4:
				for sx in 4:
					var pt:=(Vector2(x+(sx+.5)/4.0,y+(sy+.5)/4.0)-center)/scale
					if Glyphs.contains(id,pt):covered+=1
			out[y*pixels+x]=1 if covered>=8 else 0
	return out

func _mass(mask:PackedByteArray)->int:
	var total:=0
	for v in mask:total+=v
	return total

func _iou(a:PackedByteArray,b:PackedByteArray)->float:
	var shared:=0
	var union:=0
	for i in a.size():
		if a[i] or b[i]:union+=1
		if a[i] and b[i]:shared+=1
	return float(shared)/maxi(1,union)

func _ready()->void:
	var actual: Array[StringName]=[]
	for d:UpgradeDefinition in UpgradeRegistry.all():actual.append(d.icon)
	var unique: Dictionary={}
	for id in actual:unique[id]=true
	check("18 actual definitions identify 18 distinct authored glyphs",actual.size()==18 and Array(actual).all(func(x):return x in Glyphs.ICONS) and unique.size()==18)
	# Key semantics retained; two former aliases are now intentionally unique.
	check("wide-swing fan / lunar crescent and recovery time / actual vow bell distinct",UpgradeRegistry.get_upgrade(&"wide_swing").icon==&"arc" and UpgradeRegistry.get_upgrade(&"lunar_sickle").icon==&"lunar_sickle" and UpgradeRegistry.get_upgrade(&"quick_recovery").icon==&"hourglass" and UpgradeRegistry.get_upgrade(&"bell_of_the_vow").icon==&"bell_of_the_vow")
	for id in Glyphs.ICONS:
		var valid:=true
		for primitive in Glyphs.shapes(id):
			var pts:PackedVector2Array=primitive[0]
			valid=valid and pts.size()>=3 and not Geometry2D.triangulate_polygon(pts).is_empty()
			for p in pts:valid=valid and p.is_finite() and p.length()*Glyphs.GLYPH_SCALE<.96
		check("authored %s polygons are finite, triangulable, rim-contained"%id,valid)
	var palette: Array[Color]=[Color("100c15"),Color("312d38"),Color("634956"),Color.WHITE]
	for c in LevelUpScreen.RARITY_COLOURS.values():palette.append(c.lerp(RitualCard.GOLD_BRIGHT,.45))
	var contrast_ok:=true
	var min_contrast:=100.0
	for source in palette:
		var ink:=Icon.visible_ink(source)
		var ratio:=Icon.contrast(ink,Icon.DISC)
		var l:=Icon.luminance(ink)
		var bg:=Icon.luminance(Icon.DISC)
		var mono:float=(l+.05)/(bg+.05)
		min_contrast=minf(min_contrast,ratio)
		contrast_ok=contrast_ok and ratio>=4.5 and mono>=4.5 and ink.a==1.0 and (ink==source if Icon.contrast(source,Icon.DISC)>=4.5 else true)
	check("actual and intentionally dark palette retains >=4.5:1 grayscale/colour contrast; already legible ink unchanged (min %.3f)"%min_contrast,contrast_ok)
	for px in [16,18,22,28,40]:
		var masks:Dictionary={}
		var min_mass:=1.0
		var max_mass:=0.0
		for id in Glyphs.ICONS:
			var mask:=_raster(id,px)
			masks[id]=mask
			var coverage: float=float(_mass(mask))/(px*px)
			min_mass=minf(min_mass,coverage)
			max_mass=maxf(max_mass,coverage)
		var max_iou:=0.0
		var pair:Array=[]
		var count:=0
		for i in Glyphs.ICONS.size():
			for j in range(i+1,Glyphs.ICONS.size()):
				var a:=Glyphs.ICONS[i];var b:=Glyphs.ICONS[j]
				var iou:=_iou(masks[a],masks[b])
				count+=1
				if iou>max_iou:max_iou=iou;pair=[a,b]
		print("GLYPH_MASK px=",px," pairs=",count," min coverage=",min_mass," max coverage=",max_mass," max IoU=",max_iou," pair=",pair)
		check("%d px: all silhouettes preserve occupied mass yet open space"%px,min_mass>=.06 and max_mass<=.42)
		check("%d px: all 190 monochrome pair masks distinct, worst IoU < .63"%px,max_iou<.63 and count==190)
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
