extends SceneTree
# Original mono PCM WAV (Python scipy writes canonical 44-byte PCM16 RIFF), no generated game audio work.
func _initialize()->void:
	var names:=["armor_iron","armor_crystal","armor_briar","armor_blades","armor_moon","kitten_call"]
	for key: String in names:
		var b:=FileAccess.get_file_as_bytes(OS.get_environment("SOURCE_WAV")+"/"+key+".wav")
		assert(b.slice(0,4).get_string_from_ascii()=="RIFF")
		assert(b.slice(8,12).get_string_from_ascii()=="WAVE" and b.slice(12,16).get_string_from_ascii()=="fmt ")
		assert(b.decode_u16(20)==1 and b.decode_u16(22)==1 and b.decode_u32(24)==22050 and b.decode_u16(34)==16)
		assert(b.slice(36,40).get_string_from_ascii()=="data" and b.decode_u32(40)==b.size()-44)
		var pcm:=AudioStreamWAV.new()
		pcm.format=AudioStreamWAV.FORMAT_16_BITS
		pcm.mix_rate=22050
		pcm.data=b.slice(44)
		var dest: String = OS.get_environment("DEST_RES")+"/"+key+".res"
		assert(ResourceSaver.save(pcm,dest,ResourceSaver.FLAG_COMPRESS)==OK)
		var again:=ResourceLoader.load(dest,"AudioStreamWAV",ResourceLoader.CACHE_MODE_IGNORE) as AudioStreamWAV
		assert(again.data==pcm.data and again.mix_rate==22050 and again.get_length()==pcm.get_length())
		print("B2 native ",key," ",pcm.get_length()," ",pcm.data.size())
	quit()
