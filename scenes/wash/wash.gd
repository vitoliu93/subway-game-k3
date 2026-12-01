extends Node3D
## 洗车：一辆脏的车头车开进洗车位，孩子在车上按住来回抹，海绵擦到哪里泥点就没了。
## 一个部件擦完闪一下、说「X干净啦」；全部擦完喷淋冲水、庆祝、鸣笛、开走，换下一辆。
## 泥点、部件、车型、刷子半径来自 scenes.json 的 wash 行。擦除在屏幕空间判定，不做射线拾取。
## 不走 TapRouter 的去抖：_input 读触摸，按在车上就吞掉；没按到车的交给空行的 TapRouter（涟漪、空白音效、触点日志）。

enum Phase { ARRIVING, WASHING, SPLASH, CHEER, LEAVING }

class Spot:
	var node: MeshInstance3D
	var part: int
	var clean := false
	var hop := 0.0

const SCENE_ID := "wash"
const SET_ID := "metro"
const CAMERA_TARGET := Vector3(0.0, 1.15, 0.0)
const CAMERA_SIZE := 6.6
const CAMERA_PITCH := -4.0
const ENTER_X := -12.0
const LEAVE_X := 12.0
const CRUISE := 6.0
const BRAKE := 4.0
const LEAVE_ACCEL := 5.0
## 车的投影框往外扩这么多像素也算按在车上，孩子按在车边上也能出海绵。
const CAR_MARGIN := 40.0
const SPLASH_TIME := 1.5
const CHEER_TIME := 2.4
const DONE_DELAY := 0.6
const IDLE_REPEAT := 10.0
const FLASH_TIME := 0.45
const FLASH_SCALE := 0.08
const HOP_TIME := 0.5
const FADE_TIME := 0.18
const SCRUB_EVERY := 0.28
const BUBBLE_EVERY_PX := 60.0
const VOICE_START := "wash_start"
const VOICE_DONE := "wash_done"
const VOICE_CLEAN := "wash_clean_%s"

var phase := Phase.ARRIVING
var round_index := 0
var vehicle: Dictionary = {}
var parts: Array[Dictionary] = []
var brush_px := 70.0
var spots: Array[Spot] = []
var rng := RandomNumberGenerator.new()

var _vehicle_ids: PackedStringArray = []
var _camera: Camera3D
var _router: TapRouter
var _celebration: Celebration
var _fx: WashFx
var _train: Node3D
var _train_box := AABB()
var _part_nodes: Array = []
var _flash: Dictionary = {}
var _drag := DragHold.new()
var _last_pos := Vector2.ZERO
var _since_bubble := 0.0
var _scrub_wait := 0.0
var _speed := 0.0
var _phase_time := 0.0
var _idle := 0.0
var _wash_time := 0.0


func _ready() -> void:
	var row: Dictionary = ContentDB.scenes[SCENE_ID]
	var setup: Dictionary = row.get("wash", {})
	brush_px = float(setup.get("brush_px", brush_px))
	for part: Variant in setup.get("parts", []):
		parts.append(part as Dictionary)
	var allowed := {}
	for v: Dictionary in ContentDB.vehicles_up_to(SaveStore.content_release()):
		allowed[v["id"]] = true
	for id: Variant in setup.get("vehicles", []):
		if allowed.has(id):
			_vehicle_ids.append(str(id))
	if _vehicle_ids.is_empty():
		_vehicle_ids = PackedStringArray(setup.get("vehicles", []))
	rng.randomize()
	Stage.add_environment(self)
	_camera = Stage.add_camera(self, CAMERA_TARGET, CAMERA_SIZE, CAMERA_PITCH, 0.0)
	_build_bay()
	_preload_audio()
	_router = TapRouter.new()
	_router.name = "TapRouter"
	add_child(_router)
	var no_rows: Array[Dictionary] = []
	_router.setup(self, no_rows, ContentDB.miss_sfx(SCENE_ID))
	TapRipple.attach(_router)
	TouchLog.add_to(self, _router)
	_fx = WashFx.attach(self)
	_celebration = Celebration.attach(self, ContentDB.scene_sfx(SCENE_ID, "cheer"))
	HomeButton.attach(self)
	start_round(0)


func _process(delta: float) -> void:
	advance(delta)


func router() -> TapRouter:
	return _router


func fx() -> WashFx:
	return _fx


## 第 index 辆车开进来：搭车、撒泥点，从左边开到正中。
func start_round(index: int) -> void:
	round_index = index
	_drag.clear()
	_fx.sponge_visible = false
	_fx.spray = Rect2()
	_flash.clear()
	spots.clear()
	if _train != null:
		_train.get_parent().remove_child(_train)
		_train.queue_free()
	vehicle = ContentDB.vehicles[_vehicle_ids[index % _vehicle_ids.size()]]
	_train = Geo.group(self, "Car")
	var train := TrainBuilder.build_single_car(_train, vehicle, ContentDB.lines[str(vehicle["line_id"])])
	_train_box = MudKit.local_box(train)
	train.position.x = -_train_box.get_center().x
	_part_nodes.clear()
	for i: int in parts.size():
		var nodes := HotspotBinder.match_nodes(_train.get_child(0), str(parts[i]["node"]))
		_part_nodes.append(nodes)
		for d: Dictionary in MudKit.place(nodes, int(parts[i]["spots"]), rng):
			var spot := Spot.new()
			spot.part = i
			spot.node = MudKit.build_spot(d["node"], "Mud%d" % (spots.size() + 1), d["pos"], rng)
			spots.append(spot)
	_train.position.x = ENTER_X
	_speed = CRUISE
	_play_sfx("run")
	_set_phase(Phase.ARRIVING)


## 车停好，直接进入擦洗（测试和截图用）。
func skip_to_washing() -> void:
	_train.position.x = 0.0
	_speed = 0.0
	_begin_washing()


func advance(delta: float) -> void:
	_phase_time += delta
	_fx.advance(delta)
	_scrub_wait = maxf(0.0, _scrub_wait - delta)
	_animate_spots(delta)
	_animate_flash(delta)
	match phase:
		Phase.ARRIVING:
			var left := -_train.position.x
			_speed = minf(CRUISE, sqrt(2.0 * BRAKE * maxf(left, 0.0)))
			_train.position.x = minf(0.0, _train.position.x + maxf(_speed, 0.3) * delta)
			if _train.position.x >= 0.0:
				_begin_washing()
		Phase.WASHING:
			_wash_time += delta
			if spots_left() == 0 and _phase_time >= DONE_DELAY:
				_start_splash()
			elif _drag.is_empty():
				_idle += delta
				if _idle >= IDLE_REPEAT and not VoiceQueue.is_playing():
					_idle = 0.0
					_hint()
		Phase.SPLASH:
			if _phase_time >= SPLASH_TIME:
				_fx.spray = Rect2()
				_celebration.play(car_rect().get_center())
				_play_sfx("horn")
				_voice(VOICE_DONE)
				_set_phase(Phase.CHEER)
		Phase.CHEER:
			if _phase_time >= CHEER_TIME:
				_speed = 0.0
				_play_sfx("run")
				_set_phase(Phase.LEAVING)
		Phase.LEAVING:
			_speed += LEAVE_ACCEL * delta
			_train.position.x += _speed * delta
			if _train.position.x >= LEAVE_X:
				start_round(round_index + 1)


func spots_left() -> int:
	return spots.filter(func(s: Spot) -> bool: return not s.clean).size()


func spot_screen(i: int) -> Vector2:
	return _camera.unproject_position(spots[i].node.global_position)


## 车在屏幕上的投影框（随车移动）。
func car_rect() -> Rect2:
	var root := _train.get_child(0) as Node3D
	var rect := Rect2()
	for i: int in 8:
		var p := _camera.unproject_position(root.global_transform * _train_box.get_endpoint(i))
		rect = Rect2(p, Vector2.ZERO) if i == 0 else rect.expand(p)
	return rect


func touch_down(finger: int, pos: Vector2) -> bool:
	if not _drag.is_empty():
		return true
	if phase != Phase.WASHING or not car_rect().grow(CAR_MARGIN).has_point(pos):
		return false
	_drag.grab(_fx, finger, pos)
	_idle = 0.0
	_last_pos = pos
	_since_bubble = 0.0
	_fx.sponge_visible = true
	_fx.sponge_pos = pos
	_fx.burst(pos, 4)
	_scrub_sound()
	_scrub_at(pos)
	return true


func touch_move(finger: int, pos: Vector2) -> void:
	if not _drag.owns(finger):
		return
	_drag.move(finger, pos)
	_idle = 0.0
	_fx.sponge_pos = pos
	var step := pos - _last_pos
	var samples := maxi(1, ceili(step.length() / (brush_px * 0.5)))
	for k: int in samples:
		_scrub_at(_last_pos + step * float(k + 1) / samples)
	_since_bubble += step.length()
	if _since_bubble >= BUBBLE_EVERY_PX:
		_since_bubble = 0.0
		_fx.burst(pos, 2)
		_scrub_sound()
	_last_pos = pos


func touch_up(finger: int, _pos: Vector2) -> void:
	if not _drag.owns(finger):
		return
	_drag.clear()
	_fx.sponge_visible = false


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			if touch_down(touch.index, touch.position):
				get_viewport().set_input_as_handled()
		else:
			touch_up(touch.index, touch.position)
		return
	var drag := event as InputEventScreenDrag
	if drag != null:
		touch_move(drag.index, drag.position)


func _scrub_at(pos: Vector2) -> void:
	for i: int in spots.size():
		if not spots[i].clean and spot_screen(i).distance_to(pos) <= brush_px:
			_clean(i)


func _clean(i: int) -> void:
	var spot := spots[i]
	spot.clean = true
	_play_sfx("pop")
	var part := spot.part
	if spots.any(func(s: Spot) -> bool: return s.part == part and not s.clean):
		return
	var hotspot := str(parts[part]["hotspot"])
	_voice(VOICE_CLEAN % hotspot)
	PlayLog.event(SCENE_ID, "wash_part", {"part": hotspot})
	for node: Node3D in _part_nodes[part]:
		_flash[node] = 0.0
	if spots_left() == 0:
		PlayLog.event(SCENE_ID, "wash_done", {"seconds": snappedf(_wash_time, 0.1)})
		_phase_time = 0.0


func _begin_washing() -> void:
	_idle = 0.0
	_wash_time = 0.0
	_voice(VOICE_START)
	_set_phase(Phase.WASHING)


func _start_splash() -> void:
	_drag.clear()
	_fx.sponge_visible = false
	var rect := car_rect()
	_fx.spray = Rect2(Vector2(rect.position.x, 0.0), Vector2(rect.size.x, rect.end.y))
	_play_sfx("splash")
	_set_phase(Phase.SPLASH)


## 没人动：一块没擦的泥点跳一下，重播提示。
func _hint() -> void:
	for spot: Spot in spots:
		if not spot.clean:
			spot.hop = HOP_TIME
			break
	_voice(VOICE_START)


func _animate_spots(delta: float) -> void:
	for spot: Spot in spots:
		var s := 1.0
		if spot.clean:
			s = maxf(0.0, spot.node.scale.x - delta / FADE_TIME)
		elif spot.hop > 0.0:
			spot.hop = maxf(0.0, spot.hop - delta)
			s = 1.0 + 0.6 * sin(PI * spot.hop / HOP_TIME)
		spot.node.scale = Vector3.ONE * s
		spot.node.visible = s > 0.0


func _animate_flash(delta: float) -> void:
	for node: Variant in _flash.keys():
		var t := float(_flash[node]) + delta
		var n := node as Node3D
		if t >= FLASH_TIME or not is_instance_valid(n):
			if is_instance_valid(n):
				n.scale = Vector3.ONE
			_flash.erase(node)
			continue
		_flash[node] = t
		n.scale = Vector3.ONE * (1.0 + FLASH_SCALE * sin(PI * t / FLASH_TIME))


func _scrub_sound() -> void:
	if _scrub_wait > 0.0:
		return
	_scrub_wait = SCRUB_EVERY
	_play_sfx("scrub")


## 洗车位：地面、两根立柱和上方喷淋管，都在车后面。不放后墙：车的影子投在墙上是一片锯齿。
func _build_bay() -> void:
	Geo.box(self, "Ground", Vector3(60.0, 0.1, 20.0), Vector3(0.0, -0.05, 0.0), Geo.GROUND)
	Geo.box(self, "Floor", Vector3(7.6, 0.02, 3.0), Vector3(0.0, 0.01, 0.0), Color("#C9D6DC"))
	for x: float in [-3.9, 3.9]:
		Geo.box(self, "Post%s" % ("L" if x < 0.0 else "R"), Vector3(0.3, 3.7, 0.3), Vector3(x, 1.85, -1.4), Geo.METAL)
	Geo.box(self, "Pipe", Vector3(8.1, 0.25, 0.25), Vector3(0.0, 3.6, -1.4), Geo.METAL_DARK)
	for i: int in 7:
		Geo.cylinder(self, "Nozzle%d" % (i + 1), 0.09, 0.2, Vector3(-3.0 + i, 3.42, -1.4), Geo.METAL)


func _set_phase(next: Phase) -> void:
	phase = next
	_phase_time = 0.0


func _voice(id: String) -> void:
	VoiceQueue.play(ContentDB.voice(id))


func _play_sfx(key: String) -> void:
	var path := ContentDB.scene_sfx(SCENE_ID, key)
	if not path.is_empty():
		SfxPool.play(path)


func _preload_audio() -> void:
	var voices := PackedStringArray([ContentDB.voice(VOICE_START), ContentDB.voice(VOICE_DONE)])
	for part: Dictionary in parts:
		voices.append(ContentDB.voice(VOICE_CLEAN % str(part["hotspot"])))
	VoiceQueue.preload_paths(voices)
	var scene_row: Dictionary = ContentDB.scenes[SCENE_ID]
	SfxPool.preload_paths(PackedStringArray((scene_row.get("sfx", {}) as Dictionary).values()))
