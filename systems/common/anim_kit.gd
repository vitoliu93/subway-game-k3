class_name AnimKit
extends RefCounted
## 用代码建动画。每个动画一个 AnimationPlayer，互不打断。
## tracks 的键是相对场景根的属性路径（如 "Train/Car1/Door1/Left:position:x"），值是 [[时间, 值], ...]。


static func add(scene_root: Node, anim_name: String, length: float, tracks: Dictionary) -> AnimationPlayer:
	var anim := Animation.new()
	anim.length = length
	for path: String in tracks:
		var keys: Array = tracks[path]
		var index := anim.add_track(Animation.TYPE_VALUE)
		anim.track_set_path(index, NodePath(path))
		for key: Array in keys:
			anim.track_insert_key(index, float(key[0]), key[1])
		if typeof(keys[0][1]) == TYPE_BOOL:
			anim.value_track_set_update_mode(index, Animation.UPDATE_DISCRETE)
	var library := AnimationLibrary.new()
	library.add_animation(anim_name, anim)
	var player := AnimationPlayer.new()
	player.name = "Anim_" + anim_name
	scene_root.add_child(player)
	player.add_animation_library("", library)
	return player
