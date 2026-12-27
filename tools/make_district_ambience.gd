extends SceneTree
## Dev-only, reproducible original PCM. Run from the project directory:
## godot --headless --path . --script res://tools/make_district_ambience.gd
## No network/recording/music. The committed native resources retain the loop
## bounds exactly and avoid synthesizing ~706k frames on each game startup.
const Bank := preload("res://scripts/presentation/district_ambience_bank.gd")
const DEST := "res://assets/audio/districts/"
func _initialize()->void:
	call_deferred("_generate")
func _generate()->void:
	var start:=Time.get_ticks_msec()
	var generated:Dictionary=Bank.build()
	for id in Bank.IDS:
		var stream:AudioStreamWAV=generated[id]
		var target:=DEST+String(id)+".res"
		var result:=ResourceSaver.save(stream,target,ResourceSaver.FLAG_COMPRESS)
		if result!=OK:
			push_error("Unable to write original ambience %s: %s"%[target,error_string(result)])
			quit(1);return
		var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(stream.data)
		print("AMBIENCE_BAKE ",id," sha=",h.finish().hex_encode()," bytes=",stream.data.size())
	print("AMBIENCE_BAKE elapsed_ms=",Time.get_ticks_msec()-start)
	generated.clear()
	quit(0)
