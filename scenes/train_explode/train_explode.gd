extends Node3D
## 点读列车：一节车头车放大摆在画面中间。进场先「拆开」：车顶组件上浮，转向架和车轮下沉，车头前移，
## 驾驶台从车头里升出来，车钩后移，形成爆炸图；之后部件轻轻上下浮动。下方一排线路色圆点，按下即换车再拆一次。

const SCENE_ID := "train_explode"
const CAMERA_TARGET := Vector3(0.35, 0.65, 0.0)
const CAMERA_SIZE := 7.8
const CAMERA_PITCH := -14.0
const CAMERA_YAW := 22.0
const GROUND_Y := -1.35
const EXPLODE_TIME := 0.9
## 每组部件拆开后的位移、起动延迟（秒）、浮动相位组（同组一起浮动）。键是 Car1 下的节点名。
const PARTS := {
	"Roof": [Vector3(0.0, 0.7, 0.0), 0.0, 0],
	"Pantograph": [Vector3(0.0, 0.7, 0.0), 0.0, 0],
	"AirCon": [Vector3(0.0, 0.7, 0.0), 0.0, 0],
	"Head": [Vector3(0.6, 0.0, 0.0), 0.15, 1],
	"Cab": [Vector3(0.6, 1.8, 0.0), 0.3, 2],
	"Coupler": [Vector3(-0.6, 0.0, 0.0), 0.15, 3],
	"Bogies": [Vector3(0.0, -0.45, 0.0), 0.1, 4],
	"Wheels": [Vector3(0.0, -0.95, 0.0), 0.1, 5],
	## 腰带从车身侧面往外、往下飘出来，挡在车门下半截前面：点腰带不会点到车门，点车门中间仍是车门。
	"Stripe": [Vector3(0.0, -0.2, 0.35), 0.2, 6],
}
const BOB_HEIGHT := 0.035
const BOB_PERIOD := 2.6
const LINE_VOICE_PREFIX := "sign_"

var vehicle: Dictionary = {}
var line: Dictionary = {}
## 0 合拢，1 拆完。
var explode_time := 0.0
## 为 false 时部件不浮动（测试和截图用）。
var bobbing := true

var _vehicles: Array[Dictionary] = []
var _vehicle_index := 0
var _train: Node3D
var _train_players: Array[AnimationPlayer] = []
var _base: Dictionary[String, Vector3] = {}
var _clock := 0.0
var _router: TapRouter
var _buttons: LineButtons
var _modes: QuizModes


func _ready() -> void:
	Stage.add_environment(self)
	Stage.add_camera(self, CAMERA_TARGET, CAMERA_SIZE, CAMERA_PITCH, CAMERA_YAW)
	Geo.box(self, "Ground", Vector3(60.0, 0.1, 60.0), Vector3(0.0, GROUND_Y - 0.05, 0.0), Geo.GROUND)
	var scene_row: Dictionary = ContentDB.scenes[SCENE_ID]
	_vehicles = ContentDB.vehicles_in_release(str(scene_row["release"]))
	var first := str(scene_row["vehicle_id"])
	for i: int in _vehicles.size():
		if str(_vehicles[i]["id"]) == first:
			_vehicle_index = i
	_preload_audio()
	_router = TapRouter.new()
	_router.name = "TapRouter"
	add_child(_router)
	var no_rows: Array[Dictionary] = []
	_router.setup(self, no_rows, ContentDB.miss_sfx(SCENE_ID))
	TapRipple.attach(_router)
	TouchLog.add_to(self, _router)
	var line_rows: Array[Dictionary] = []
	for v: Dictionary in _vehicles:
		line_rows.append(ContentDB.lines[str(v["line_id"])])
	_buttons = LineButtons.attach(self, line_rows)
	_buttons.pressed.connect(_on_line_pressed)
	HomeButton.attach(self)
	_modes = QuizModes.attach(self, _router, SCENE_ID, mode_button_center())
	load_vehicle(_vehicle_index)


func _process(delta: float) -> void:
	advance(delta)


func router() -> TapRouter:
	return _router


func modes() -> QuizModes:
	return _modes


## 底下一排线路按钮占满了左下角，模式按钮放在那排上面。
func mode_button_center() -> Vector2:
	var r := ModeButton.HIT_RADIUS
	return Vector2(QuizModes.MARGIN + r, _buttons.row_rect().position.y - QuizModes.GAP - r)


func buttons() -> LineButtons:
	return _buttons


func vehicle_count() -> int:
	return _vehicles.size()


func vehicle_index() -> int:
	return _vehicle_index


## 换成第 index 辆车，从合拢状态重新拆开。
func load_vehicle(index: int) -> void:
	_vehicle_index = posmod(index, _vehicles.size())
	vehicle = _vehicles[_vehicle_index]
	line = ContentDB.lines[str(vehicle["line_id"])]
	_drop(_train)
	for player: AnimationPlayer in _train_players:
		_drop(player)
	_train = TrainBuilder.build_single_car(self, vehicle, line)
	_train_players = TrainBuilder.add_animations(self, _train, vehicle)
	_base.clear()
	var car1 := _train.get_node("Car1")
	for part: String in PARTS:
		var node := car1.get_node_or_null(part) as Node3D
		if node != null:
			_base[part] = node.position
	explode_time = 0.0
	_buttons.select(_vehicle_index)
	_router.rebind(ContentDB.hotspots_for(SCENE_ID, str(vehicle["hotspot_set"])))
	_place_parts()
	var path := ContentDB.scene_sfx(SCENE_ID, "explode")
	if not path.is_empty():
		SfxPool.play(path)


## 直接拆完并停住浮动（测试和截图用）。
func skip_explode() -> void:
	explode_time = EXPLODE_TIME + _max_delay()
	bobbing = false
	_place_parts()


func advance(delta: float) -> void:
	explode_time += delta
	_clock += delta
	_place_parts()


func _on_line_pressed(index: int) -> void:
	load_vehicle(index)
	VoiceQueue.play(ContentDB.voice(LINE_VOICE_PREFIX + str(line["id"])))


func _place_parts() -> void:
	var car1 := _train.get_node("Car1")
	for part: String in _base:
		var spec: Array = PARTS[part]
		var t := clampf((explode_time - float(spec[1])) / EXPLODE_TIME, 0.0, 1.0)
		var bob := 0.0
		if bobbing:
			bob = sin(_clock * TAU / BOB_PERIOD + float(spec[2]) * 1.3) * BOB_HEIGHT * t
		(car1.get_node(part) as Node3D).position = _base[part] + (spec[0] as Vector3) * _ease_out_back(t) + Vector3.UP * bob
		if part == "Stripe":
			_show_door_stripes(car1, t <= 0.0)


## 车门门板上各有一小段腰带。腰带飘出去以后藏起来，车身上不留两条腰带。
func _show_door_stripes(car1: Node, on: bool) -> void:
	for leaf: Node in car1.find_children("Stripe", "MeshInstance3D", true, false):
		if leaf.get_parent() != car1:
			(leaf as Node3D).visible = on


func _max_delay() -> float:
	var result := 0.0
	for part: String in PARTS:
		result = maxf(result, float(PARTS[part][1]))
	return result


## 带一点回弹的缓出，拆开的部件冲过一点再落定。
func _ease_out_back(t: float) -> float:
	const S := 1.4
	var u := t - 1.0
	return 1.0 + (S + 1.0) * u * u * u + S * u * u


func _preload_audio() -> void:
	var voices: PackedStringArray = []
	for v: Dictionary in _vehicles:
		voices.append(ContentDB.voice(LINE_VOICE_PREFIX + str(v["line_id"])))
	VoiceQueue.preload_paths(voices)
	var scene_row: Dictionary = ContentDB.scenes[SCENE_ID]
	SfxPool.preload_paths(PackedStringArray((scene_row.get("sfx", {}) as Dictionary).values()))


## 先摘下再释放，新节点才能用回同一个名字。
func _drop(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.queue_free()
