extends SceneTree
## 检查每个热点的场景存在、node 路径在场景里找得到。带 vehicle_id 的场景连同该车型的 set 热点一起检查。场景文件约定为 res://scenes/<id>/<id>.tscn。
## 用法：godot --headless --path . -s tools/check_hotspots.gd [-- <内容目录>]


func _initialize() -> void:
	await process_frame
	var db: Node = root.get_node("ContentDB")
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not db.load_dir(args[0]):
		for message: String in db.errors:
			printerr(message)
		quit(1)
		return
	var problems: PackedStringArray = []
	for hotspot: Dictionary in db.hotspots.values():
		if hotspot.has("scene") and not db.scenes.has(str(hotspot["scene"])):
			problems.append("%s: unknown scene %s" % [hotspot["id"], hotspot["scene"]])
	for scene_id: String in db.scenes:
		var rows: Array[Dictionary] = db.hotspots_for(scene_id, db.scene_hotspot_set(scene_id))
		if rows.is_empty():
			continue
		var path := "res://scenes/%s/%s.tscn" % [scene_id, scene_id]
		if not ResourceLoader.exists(path):
			problems.append("%s: scene file missing %s" % [scene_id, path])
			continue
		var instance := (load(path) as PackedScene).instantiate()
		root.add_child(instance)
		await process_frame
		for missing: String in HotspotBinder.missing_nodes(instance, rows):
			problems.append("%s: node not found %s" % [scene_id, missing])
		for missing: String in HotspotBinder.missing_anims(instance, rows):
			problems.append("%s: animation not found %s" % [scene_id, missing])
		instance.queue_free()
	for problem: String in problems:
		printerr(problem)
	print("hotspots OK" if problems.is_empty() else "FAIL: %d problem(s)" % problems.size())
	quit(0 if problems.is_empty() else 1)
