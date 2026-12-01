class_name LayerPlayer
extends RefCounted
## 播放热点的一层内容：语音打断旧语音，音效不被打断，动画交给场景里的 AnimationPlayer。


static func play(scene_root: Node, layer: Dictionary) -> void:
	if layer.has("voice"):
		VoiceQueue.play(str(layer["voice"]))
	if layer.has("sfx"):
		SfxPool.play(str(layer["sfx"]))
	if layer.has("anim"):
		_play_anim(scene_root, str(layer["anim"]))


static func preload_rows(rows: Array[Dictionary], miss_sfx: PackedStringArray) -> void:
	var voices: PackedStringArray = []
	var sfx: PackedStringArray = miss_sfx.duplicate()
	for row: Dictionary in rows:
		for layer: Dictionary in row["layers"]:
			if layer.has("voice"):
				voices.append(str(layer["voice"]))
			if layer.has("sfx"):
				sfx.append(str(layer["sfx"]))
	VoiceQueue.preload_paths(voices)
	SfxPool.preload_paths(sfx)


static func _play_anim(scene_root: Node, anim: String) -> void:
	for node: Node in scene_root.find_children("*", "AnimationPlayer", true, false):
		var player := node as AnimationPlayer
		if player.has_animation(anim):
			player.play(anim)
			return
	push_warning("LayerPlayer: animation %s not found" % anim)
