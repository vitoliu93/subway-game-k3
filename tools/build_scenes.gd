extends SceneTree
## 用 GDScript 生成 .tscn，禁止手写场景文件。
## 用法：godot --headless --path . -s tools/build_scenes.gd [-- --force]
## 已存在的场景默认跳过，因为每次生成的 id 都不同。根节点脚本变了才需要 --force。

const SCENES: Dictionary[String, String] = {
	"res://scenes/hub/hub.tscn": "res://scenes/hub/hub.gd",
	"res://scenes/platform/platform.tscn": "res://scenes/platform/platform.gd",
	"res://scenes/train_explode/train_explode.tscn": "res://scenes/train_explode/train_explode.gd",
	"res://scenes/museum/museum.tscn": "res://scenes/museum/museum.gd",
	"res://scenes/drive/drive.tscn": "res://scenes/drive/drive.gd",
	"res://scenes/parent/parent.tscn": "res://scenes/parent/parent.gd",
	"res://scenes/count/count.tscn": "res://scenes/count/count.gd",
	"res://scenes/match/match.tscn": "res://scenes/match/match.gd",
	"res://scenes/puzzle/puzzle.tscn": "res://scenes/puzzle/puzzle.gd",
	"res://scenes/linemap/linemap.tscn": "res://scenes/linemap/linemap.gd",
	"res://scenes/sandbox/sandbox.tscn": "res://scenes/sandbox/sandbox.gd",
	"res://scenes/wash/wash.tscn": "res://scenes/wash/wash.gd",
}


func _initialize() -> void:
	var failed := false
	var force := OS.get_cmdline_user_args().has("--force")
	for scene_path: String in SCENES:
		if not force and FileAccess.file_exists(scene_path):
			continue
		var root := Node3D.new()
		root.name = scene_path.get_file().get_basename().to_pascal_case()
		root.set_script(load(SCENES[scene_path]))
		var packed := PackedScene.new()
		var err := packed.pack(root)
		if err == OK:
			err = ResourceSaver.save(packed, scene_path)
		root.free()
		if err != OK:
			push_error("build_scenes: %s failed (%s)" % [scene_path, error_string(err)])
			failed = true
		else:
			print("built ", scene_path)
	quit(1 if failed else 0)
