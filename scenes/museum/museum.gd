extends Node3D
## 图鉴：一面展墙，每页 2 行 2 列展台，每个展台上一节侧视的车头车，车头微微朝向镜头。
## 左右大箭头按下即翻页，也能水平拖动翻页；翻页时相机平滑横移。
## 点车走 TapRouter 三层轮换：名字、线路（鸣笛、车灯闪）、颜色（腰带闪光）。点过的车记进 SaveStore，没看过的车头顶有一颗闪烁的小星光。

const SCENE_ID := "museum"
const COLUMNS := 2
const ROWS := 2
const PER_PAGE := COLUMNS * ROWS
const PAGE_SPAN := 20.0
const CAMERA_SIZE := 14.3
const CAMERA_Y := 0.9
const CAMERA_PITCH := -8.0
const COLUMN_X: Array[float] = [-3.7, 4.0]
const ROW_Y: Array[float] = [1.9, -4.7]
const EXHIBIT_YAW := -16.0
const TRAIN_SHIFT := -0.45
const STAND_SIZE := Vector3(6.0, 0.32, 2.1)
const STAND_BAND := 0.12
const ARROW_Y := 613.0
const TRAIN_HIT_MARGIN := 0.25
const TURN_TIME := 0.45
const SWIPE_PX := 110.0
const EDGE_DAMPING := 0.3
const SPARKLE_POS := Vector3(2.35, 3.0, 0.4)
const SPARKLE_COLOR := Geo.SAFETY
const SPARKLE_PERIOD := 1.4
const VOICE_NAME := "museum_name_"
const VOICE_LINE := "museum_line_"
const VOICE_COLOR := "museum_color_"
const VOICE_QUIZ := "museum_quiz_"
const ANIM_BLINK := "blink_"
const ANIM_BELT := "belt_"

var _vehicles: Array[Dictionary] = []
var _page := 0
var _pivot: Node3D
var _tween: Tween
var _router: TapRouter
var _arrows: PageArrows
var _swiper: PageSwiper
var _sparkles: Dictionary[String, Node3D] = {}
var _clock := 0.0
var _drag_from_x := 0.0
var _modes: QuizModes


func _ready() -> void:
	Stage.add_environment(self)
	_pivot = Stage.add_camera(self, Vector3(0.0, CAMERA_Y, 0.0), CAMERA_SIZE, CAMERA_PITCH, 0.0).get_parent() as Node3D
	_vehicles = ContentDB.vehicles_up_to(SaveStore.content_release())
	var shelf := Geo.group(self, "Shelf")
	var rows: Array[Dictionary] = []
	for i: int in _vehicles.size():
		rows.append(_build_exhibit(shelf, i))
	_router = TapRouter.new()
	_router.name = "TapRouter"
	add_child(_router)
	_router.setup(self, rows, ContentDB.miss_sfx(SCENE_ID))
	_router.hotspot_tapped.connect(_on_vehicle_tapped)
	TapRipple.attach(_router)
	TouchLog.add_to(self, _router)
	for i: int in _vehicles.size():
		_add_sparkle(shelf, i)
	_arrows = PageArrows.attach(self, ARROW_Y)
	_arrows.pressed.connect(_on_arrow_pressed)
	_swiper = PageSwiper.new()
	_swiper.name = "PageSwiper"
	add_child(_swiper)
	_swiper.started.connect(_on_drag_started)
	_swiper.dragged.connect(_on_dragged)
	_swiper.released.connect(_on_released)
	HomeButton.attach(self)
	_modes = QuizModes.attach(self, _router, SCENE_ID, mode_button_center())
	_modes.quiz.can_ask = can_ask
	var page_sfx := ContentDB.scene_sfx(SCENE_ID, "page")
	if not page_sfx.is_empty():
		SfxPool.preload_paths(PackedStringArray([page_sfx]))
	go_to_page(0, false)


func _process(delta: float) -> void:
	_clock += delta
	var pulse := 0.5 + 0.5 * sin(_clock * TAU / SPARKLE_PERIOD)
	for id: String in _sparkles:
		var sparkle := _sparkles[id]
		if sparkle.visible and not sparkle.has_meta("fading"):
			sparkle.scale = Vector3.ONE * lerpf(0.7, 1.15, pulse)
			sparkle.rotation.z = _clock * 0.8


func router() -> TapRouter:
	return _router


func modes() -> QuizModes:
	return _modes


## 左下角压着底排的车，模式按钮放在两排之间、左箭头右边。
func mode_button_center() -> Vector2:
	var x := PageArrows.MARGIN + PageArrows.DIAMETER + QuizModes.GAP + ModeButton.HIT_RADIUS
	return Vector2(x, ARROW_Y)


## 找一找只问当前页上的车。
func can_ask(vehicle_id: String) -> bool:
	return ids_on_page(_page).has(vehicle_id)


func arrows() -> PageArrows:
	return _arrows


func swiper() -> PageSwiper:
	return _swiper


func vehicle_ids() -> PackedStringArray:
	var ids: PackedStringArray = []
	for v: Dictionary in _vehicles:
		ids.append(str(v["id"]))
	return ids


func page() -> int:
	return _page


func page_count() -> int:
	return maxi(1, ceili(float(_vehicles.size()) / PER_PAGE))


func ids_on_page(index: int) -> PackedStringArray:
	var ids := vehicle_ids()
	return ids.slice(index * PER_PAGE, mini((index + 1) * PER_PAGE, ids.size()))


func view_x() -> float:
	return _pivot.position.x


## 没看过的车有星光，看过后星光淡出。
func sparkle(vehicle_id: String) -> Node3D:
	return _sparkles.get(vehicle_id)


## 翻一页。到头了不动，返回 false。
func turn(step: int) -> bool:
	var target := _page + step
	if target < 0 or target >= page_count():
		return false
	go_to_page(target)
	PlayLog.event(SCENE_ID, "page", {"page": target})
	var path := ContentDB.scene_sfx(SCENE_ID, "page")
	if not path.is_empty():
		SfxPool.play(path)
	return true


func go_to_page(index: int, animate := true) -> void:
	_page = clampi(index, 0, page_count() - 1)
	_arrows.show_sides(_page > 0, _page < page_count() - 1)
	if _tween != null:
		_tween.kill()
	var target := _page_x(_page)
	if not animate:
		_pivot.position.x = target
		return
	_tween = create_tween()
	_tween.tween_property(_pivot, "position:x", target, TURN_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 立刻停在当前页（测试和截图用）。
func settle() -> void:
	go_to_page(_page, false)


func _page_x(index: int) -> float:
	return float(index) * PAGE_SPAN


func _pixels_per_unit() -> float:
	return get_viewport().get_visible_rect().size.y / CAMERA_SIZE


func _on_arrow_pressed(step: int) -> void:
	_swiper.cancel()
	turn(step)


## 翻页动画没播完就拖时，从相机当前位置接着走，不跳回整页。
func _on_drag_started() -> void:
	if _tween != null:
		_tween.kill()
	_drag_from_x = _pivot.position.x


func _on_dragged(dx: float) -> void:
	var x := _drag_from_x - dx / _pixels_per_unit()
	var last := _page_x(page_count() - 1)
	if x < 0.0:
		x *= EDGE_DAMPING
	elif x > last:
		x = last + (x - last) * EDGE_DAMPING
	_pivot.position.x = x


func _on_released(dx: float) -> void:
	if absf(dx) >= SWIPE_PX and turn(-1 if dx > 0.0 else 1):
		return
	go_to_page(_page)


func _on_vehicle_tapped(vehicle_id: String, _layer: int) -> void:
	if not SaveStore.is_seen(vehicle_id):
		SaveStore.mark_seen(vehicle_id)
	var star := sparkle(vehicle_id)
	if star == null or not star.visible or star.has_meta("fading"):
		return
	star.set_meta("fading", true)
	var fade := create_tween()
	fade.tween_property(star, "scale", Vector3.ONE * 1.6, 0.15)
	fade.tween_property(star, "scale", Vector3.ONE * 0.01, 0.25)
	fade.tween_callback(star.hide)


func _cell(index: int) -> Vector3:
	var slot := index % PER_PAGE
	return Vector3(_page_x(index / PER_PAGE) + COLUMN_X[slot % COLUMNS], ROW_Y[slot / COLUMNS], 0.0)


## 一个展台：台座（正面一条线路色）、车头车、车灯和腰带动画。返回这辆车的热点行。
func _build_exhibit(shelf: Node3D, index: int) -> Dictionary:
	var vehicle := _vehicles[index]
	var id := str(vehicle["id"])
	var line: Dictionary = ContentDB.lines[str(vehicle["line_id"])]
	var line_color := Color.html(str(line["color"]))
	var exhibit := Geo.group(shelf, id, _cell(index))
	exhibit.rotation_degrees.y = EXHIBIT_YAW
	Geo.box(exhibit, "Stand", STAND_SIZE, Vector3(0.0, -STAND_SIZE.y * 0.5, 0.0), Geo.WHITE)
	Geo.box(exhibit, "StandBand", Vector3(STAND_SIZE.x + 0.02, STAND_BAND, 0.02), Vector3(0.0, -STAND_SIZE.y * 0.5, STAND_SIZE.z * 0.5 + 0.01), line_color)
	var train := TrainBuilder.build_single_car(exhibit, vehicle, line)
	train.position.x = TRAIN_SHIFT
	train.set_meta("hit_margin", TRAIN_HIT_MARGIN)
	var base := "Shelf/%s/Train/Car1/" % id
	AnimKit.add(self, ANIM_BLINK + id, 1.6, {
		base + "Head/Headlight:visible": [[0.0, false], [0.2, true], [0.4, false], [0.6, true], [0.8, false], [1.0, true]],
	})
	AnimKit.add(self, ANIM_BELT + id, 1.6, {
		base + "Stripe/Glow:visible": [[0.0, true], [0.3, false], [0.5, true], [0.8, false], [1.0, true], [1.6, false]],
	})
	var line_id := str(line["id"])
	return {
		"id": id,
		"node": "Shelf/%s/Train" % id,
		"layers": [
			_layer(VOICE_NAME + id, "", ""),
			_layer(VOICE_LINE + line_id, "horn", ANIM_BLINK + id),
			_layer(VOICE_COLOR + line_id, "belt", ANIM_BELT + id),
		],
		"quiz": {"voice": ContentDB.voice(VOICE_QUIZ + line_id)},
	}


func _layer(voice_id: String, sfx_key: String, anim: String) -> Dictionary:
	var layer := {"voice": ContentDB.voice(voice_id)}
	var sfx := ContentDB.scene_sfx(SCENE_ID, sfx_key) if not sfx_key.is_empty() else ""
	if not sfx.is_empty():
		layer["sfx"] = sfx
	if not anim.is_empty():
		layer["anim"] = anim
	return layer


## 八角星：四根长短相间的光条交叉，自发光。挂在展台上、车外，不算进车的点击区。
func _add_sparkle(shelf: Node3D, index: int) -> void:
	var id := str(_vehicles[index]["id"])
	var star := Geo.group(shelf.get_node(id), "Sparkle", SPARKLE_POS)
	for k: int in 4:
		var length := 0.7 if k % 2 == 0 else 0.4
		var ray := Geo.box(star, "Ray%d" % (k + 1), Vector3(0.1, length, 0.04), Vector3.ZERO, SPARKLE_COLOR, true)
		ray.rotation_degrees.z = 45.0 * k
	Geo.box(star, "Core", Vector3(0.22, 0.22, 0.05), Vector3.ZERO, SPARKLE_COLOR, true).rotation_degrees.z = 45.0
	star.visible = not SaveStore.is_seen(id)
	_sparkles[id] = star
