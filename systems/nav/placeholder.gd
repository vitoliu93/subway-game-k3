class_name Placeholder
extends RefCounted
## 还没做内容的场景：地面、正中一个图标（取 scenes.json 的 hub_icon）、回首页按钮。

const CAMERA_TARGET := Vector3(0.0, 1.0, 0.0)
const CAMERA_SIZE := 7.0
const CAMERA_PITCH := -30.0
const CAMERA_YAW := 25.0
const ICON_SCALE := 1.4


static func build(scene_root: Node3D, scene_id: String) -> void:
	Stage.add_environment(scene_root)
	Stage.add_camera(scene_root, CAMERA_TARGET, CAMERA_SIZE, CAMERA_PITCH, CAMERA_YAW)
	Geo.box(scene_root, "Ground", Vector3(40.0, 0.1, 40.0), Vector3(0.0, -0.05, 0.0), Geo.GROUND)
	var row: Dictionary = ContentDB.scenes.get(scene_id, {})
	var icon := HubIcons.build(scene_root, str(row.get("hub_icon", "")))
	icon.scale = Vector3.ONE * ICON_SCALE
	HomeButton.attach(scene_root)
