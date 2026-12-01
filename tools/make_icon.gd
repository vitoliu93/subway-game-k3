extends SceneTree
## 生成占位应用图标 assets/icon.png（1024×1024，不透明）。
## 用法：godot --headless --path . -s tools/make_icon.gd

const SIZE := 1024
const OUT := "res://assets/icon.png"


func _initialize() -> void:
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	img.fill(Color.html("#E3002B"))
	img.fill_rect(Rect2i(192, 352, 640, 320), Color.WHITE)
	img.fill_rect(Rect2i(256, 416, 160, 112), Color.html("#E3002B"))
	img.fill_rect(Rect2i(608, 416, 160, 112), Color.html("#E3002B"))
	var err := img.save_png(OUT)
	print("icon: ", error_string(err))
	quit(0 if err == OK else 1)
