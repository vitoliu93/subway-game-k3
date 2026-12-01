extends SceneTree
## 加载场景、跑若干帧、存 PNG。headless 用空渲染器，截不出图，必须开窗口跑。
## 用法：godot --path . -s tools/screenshot.gd -- <场景> <输出.png> [帧数]
## 输出路径是相对路径时，相对项目根目录。

const DEFAULT_FRAMES := 10


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <scene.tscn> <out.png> [frames]")
		quit(2)
		return
	var packed := load(args[0]) as PackedScene
	if packed == null:
		push_error("screenshot: cannot load %s" % args[0])
		quit(1)
		return
	var out_path := args[1]
	if out_path.is_relative_path() and not out_path.contains("://"):
		out_path = ProjectSettings.globalize_path("res://").path_join(out_path)
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var frames := int(args[2]) if args.size() > 2 else DEFAULT_FRAMES
	root.add_child(packed.instantiate())
	for i: int in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var err := root.get_texture().get_image().save_png(out_path)
	if err != OK:
		push_error("screenshot: save failed (%s)" % error_string(err))
		quit(1)
		return
	print("saved ", out_path)
	quit(0)
