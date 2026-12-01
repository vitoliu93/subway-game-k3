extends Node3D
## 首页：scenes.json 里带 hub_icon 的场景排成大入口，按家长区的内容范围（SaveStore.content_release）过滤。
## 4 个以内排两列，6 个以内排三列，8 个以内排四列（7 个是 4+3），9 个排成 3×3，10 个排成 5 列 2 行。
## 点按走 TapRouter：按下即弹跳、播入口语音，语音播完再进场景。

const SCENE_ID := "hub"
## 入口数上限到列数、相机大小。
const LAYOUTS: Array[Vector3] = [Vector3(4, 2, 12.0), Vector3(6, 3, 16.0), Vector3(8, 4, 20.0), Vector3(9, 3, 19.0), Vector3(10, 5, 24.0)]
const CELL := Vector2(5.6, 5.8)
const PEDESTAL := Vector3(4.6, 0.4, 3.6)
const CAMERA_TARGET := Vector3(0.0, 1.25, -0.12)
const CAMERA_PITCH := -50.0
const CAMERA_YAW := 0.0
const MIN_ENTER_DELAY := 0.45
const MAX_ENTER_DELAY := 2.0

var _router: TapRouter
var _leaving := false
var _columns := 2


func _ready() -> void:
	Nav.boot(SCENE_ID)
	var scenes := ContentDB.hub_entries(SaveStore.content_release())
	var layout := layout_for(scenes.size())
	_columns = int(layout.y)
	Stage.add_environment(self)
	Stage.add_camera(self, CAMERA_TARGET, layout.z, CAMERA_PITCH, CAMERA_YAW)
	Geo.box(self, "Ground", Vector3(60.0, 0.1, 60.0), Vector3(0.0, -0.05, 0.0), Geo.GROUND)
	var entries := Geo.group(self, "Entries")
	var rows: Array[Dictionary] = []
	for i: int in scenes.size():
		var scene := scenes[i]
		var id := str(scene["id"])
		var entry := Geo.group(entries, id, _cell_position(i, scenes.size()))
		Geo.box(entry, "Pedestal", PEDESTAL, Vector3(0.0, PEDESTAL.y * 0.5, 0.0), Color.html(str(scene["hub_color"])))
		HubIcons.build(entry, str(scene["hub_icon"])).position.y = PEDESTAL.y
		rows.append({"id": id, "node": "Entries/" + id, "layers": [{"voice": ContentDB.hub_voice(id)}]})
	_router = TapRouter.new()
	_router.name = "TapRouter"
	add_child(_router)
	_router.setup(self, rows, ContentDB.miss_sfx(SCENE_ID))
	_router.hotspot_tapped.connect(_on_entry_tapped)
	TouchLog.add_to(self, _router)


## 入口数对应的（上限, 列数, 相机大小）；超过最后一档按最后一档排。
static func layout_for(count: int) -> Vector3:
	for layout: Vector3 in LAYOUTS:
		if count <= int(layout.x):
			return layout
	return LAYOUTS[-1]


func router() -> TapRouter:
	return _router


func _cell_position(index: int, count: int) -> Vector3:
	var rows := ceili(float(count) / _columns)
	var col := index % _columns
	var row := floori(float(index) / _columns)
	var cols_in_row := mini(_columns, count - row * _columns)
	var x := (col - (cols_in_row - 1) * 0.5) * CELL.x
	var z := (row - (rows - 1) * 0.5) * CELL.y
	return Vector3(x, 0.0, z)


func _on_entry_tapped(scene_id: String, _layer: int) -> void:
	if _leaving:
		return
	_leaving = true
	_router.set_process_unhandled_input(false)
	await get_tree().create_timer(_enter_delay()).timeout
	Nav.go(scene_id)


func _enter_delay() -> float:
	var stream := VoiceQueue.current_stream()
	var length := stream.get_length() if stream != null else 0.0
	return clampf(length, MIN_ENTER_DELAY, MAX_ENTER_DELAY)
