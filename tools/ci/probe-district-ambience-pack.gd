extends SceneTree
## External verification-only probe. The exported runtime PCK excludes this
## file and all tests; its compiled autoload must load the actual baked WAVs.
const EXPECTED := {
	&"forest":"a43ad2545f841d64c17156826c05d4bcf19b76dbd7d67bc5ea7c38bcb3c2ebff",
	&"swamp":"0c04f637840170ef6f5c3c2ebf9aa3b4fdc05035e7c7f2eca9cba8afe6e6fce5",
	&"graveyard":"aa57731e6f6b9b2e7dd3b9c922771266b7f5223085b2c2f970b21777917c8e67",
	&"ruins":"fddc83f5f80c4f191b7f1396678da3067edca54f434f29961071af90dd04a800",
}
func _initialize()->void:
	call_deferred("_probe")
func _probe()->void:
	var mix:=root.get_node_or_null("AudioManager")
	if mix==null or not mix.has_method("district_ambience_stream") or mix.get_child_count()!=8:
		push_error("packed compiled AudioManager is missing the actual bank or original event pool");quit(1);return
	for id in EXPECTED:
		var stream:AudioStreamWAV=mix.district_ambience_stream(id)
		if stream==null or stream.loop_mode!=AudioStreamWAV.LOOP_FORWARD or stream.loop_begin!=0 or stream.loop_end!=176400 or stream.mix_rate!=22050 or stream.data.size()!=352800:
			push_error("packed WAV missing or incorrect loop: "+String(id));quit(1);return
		var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(stream.data)
		var sha:=h.finish().hex_encode()
		print("PACKED_AMBIENCE ",id," sha=",sha," frames=",stream.loop_end," length=",stream.get_length())
		if sha!=EXPECTED[id]:push_error("packed PCM differs from authored source");quit(1);return
	print("RESULT: ALL PASS (4 packed compiled AudioManager WAV loads)")
	quit(0)
