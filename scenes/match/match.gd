extends Node3D
## 配对：左边竖排 3 个线路牌，右边竖排 3 辆车头车（打乱）。把车头拖到对应的牌子上，或把牌子拖到车头上。
## 对：车头停到牌子右边，鸣笛、车灯闪、车头线路号亮出来，说「对，红色1号线」。错：滑回原位，说它的名字。
## 三对配完：庆祝，三列车一起往左开出画面，下一轮。按下即拿起并报名字，不经过 TapRouter 的去抖。
## 位置相关的运动（滑回、吸附、开出）全部走 advance(delta)。

enum Phase { PLAY, DONE, CHEER, DEPART }
enum Kind { SIGN, TRAIN }

## 一个可拖的东西：线路牌或车头车。pair 是它属于第几对（picked 的下标）。
class Piece:
	var kind: int
	var pair: int
	var node: Node3D
	var home := Vector3.ZERO
	var target := Vector3.ZERO
	var matched := false
	## 车头车：静止时相对原点的屏幕矩形，按它摆车鼻、算点击区。
	var rect := Rect2()
	## 让行的车头滑得快一些，赶在配好的车头滑进这一行之前离开。
	var rate := GLIDE_RATE
	## 让行时先往右滑出、再上下挪、再滑回原位，不从配好的车头上穿过去。target 到了就取下一个点。
	var path: Array[Vector3] = []

const SCENE_ID := "match"
const CAMERA_TARGET := Vector3(0.0, 0.0, 0.0)
const CAMERA_SIZE := 13.0
const CAMERA_PITCH := -8.0
const CAMERA_YAW := 0.0
const TRAIN_DEPTH := 40.0
const SIGN_DEPTH := 44.0
## 拿在手里的东西往镜头挪，压在别的东西上面。
const DRAG_DEPTH := 36.0
## 车头朝屏幕左边，再朝镜头转一点，露出车头正面。
const TRAIN_TURN_DEG := 32.0
const SIGN_X := 300.0
## 右边车头车的右沿对齐这里，长车头往左伸，不碰回首页按钮。
const TRAIN_RIGHT := 1195.0
const ROWS_Y: Array[float] = [320.0, 590.0, 860.0]
## 配好的车头，车鼻停在牌子右边这么远。
const SLOT_GAP := 30.0
const SIGN_HIT_RADIUS := 110.0
const TRAIN_HIT_MARGIN := 10.0
const TRAIN_HIT_MIN := 150.0
const SNAP_PX := 200.0
const PICK_SCALE := 1.1
const GLIDE_RATE := 12.0
const MAKE_WAY_RATE := 30.0
## 让行时往右滑出这么多设计像素，躲开配好的车头伸出来的车尾。
const MAKE_WAY_OUT_PX := 220.0
const ENTER_FROM_X := 1700.0
## 配完最后一对：至少等这么久，再等答对的台词播完，最多等 DONE_LIMIT。
const DONE_DELAY := 1.0
const DONE_LIMIT := 3.5
const CHEER_TIME := 1.8
const DEPART_ACCEL := 14.0
const DEPART_LIMIT := 4.0
const IDLE_REPEAT := 10.0
const FLASH_TIMES := 3
const VOICE_START := "match_start"
const VOICE_DONE := "match_done"
const VOICE_RIGHT := "match_right_%s"
const VOICE_SIGN := "sign_%s"
const VOICE_TRAIN := "museum_name_%s"

var phase := Phase.PLAY
var round_index := 0
var rounds: MatchRounds
## 本轮的线路：{ line, vehicle }。第 i 个牌子在第 i 行。
var picked: Array[Dictionary] = []
## 第 i 对的车头车在右边第 order[i] 行。配好一对后，占着那一行的车头换到空出来的行。
var order: Array[int] = []
var signs: Array[Piece] = []
var trains: Array[Piece] = []
var matched_count := 0

var _camera: Camera3D
var _router: TapRouter
var _celebration: Celebration
var _signs_root: Node3D
var _trains_root: Node3D
var _drag := DragHold.new()
var _grab_offset := Vector3.ZERO
var _phase_time := 0.0
var _idle := 0.0
var _depart_speed := 0.0


func _ready() -> void:
	Stage.add_environment(self)
	_camera = Stage.add_camera(self, CAMERA_TARGET, CAMERA_SIZE, CAMERA_PITCH, CAMERA_YAW)
	_signs_root = Geo.group(self, "Signs")
	_trains_root = Geo.group(self, "Trains")
	rounds = MatchRounds.from_scene(SCENE_ID, SaveStore.content_release())
	rounds.rng.randomize()
	_preload_audio()
	_router = TapRouter.new()
	_router.name = "TapRouter"
	add_child(_router)
	var no_rows: Array[Dictionary] = []
	_router.setup(self, no_rows, ContentDB.miss_sfx(SCENE_ID))
	TapRipple.attach(_router)
	TouchLog.add_to(self, _router)
	_celebration = Celebration.attach(self, ContentDB.scene_sfx(SCENE_ID, "cheer"))
	HomeButton.attach(self)
	start_round(0)


func _process(delta: float) -> void:
	advance(delta)


func router() -> TapRouter:
	return _router


## 开始第 index 轮。lines 不为空时用它代替随机挑选（测试和截图用），train_order 同理。
func start_round(index: int, lines: Array[Dictionary] = [], train_order: Array[int] = []) -> void:
	round_index = index
	picked = lines if not lines.is_empty() else rounds.pick(index)
	order = train_order.duplicate() if not train_order.is_empty() else rounds.order(picked.size())
	matched_count = 0
	_drag.clear()
	_depart_speed = 0.0
	for piece: Piece in signs + trains:
		_drop(piece.node)
	signs.clear()
	trains.clear()
	var voices: PackedStringArray = []
	for i: int in picked.size():
		var line: Dictionary = picked[i]["line"]
		var vehicle: Dictionary = picked[i]["vehicle"]
		var sign := Piece.new()
		sign.kind = Kind.SIGN
		sign.pair = i
		sign.node = LineSign.build(_signs_root, "Sign%d" % (i + 1), line)
		sign.node.rotation_degrees.x = CAMERA_PITCH
		sign.home = _world(Vector2(SIGN_X, ROWS_Y[i]), SIGN_DEPTH)
		sign.target = sign.home
		sign.node.position = sign.home
		signs.append(sign)
		trains.append(_build_train(i, vehicle, line))
		voices.append(ContentDB.voice(VOICE_SIGN % line["id"]))
		voices.append(ContentDB.voice(VOICE_RIGHT % line["id"]))
		voices.append(ContentDB.voice(VOICE_TRAIN % vehicle["id"]))
	VoiceQueue.preload_paths(voices)
	_idle = 0.0
	_set_phase(Phase.PLAY)
	_voice(VOICE_START)


## 第 i 对的牌子、车头。
func sign_piece(pair: int) -> Piece:
	return signs[pair]


func train_piece(pair: int) -> Piece:
	return trains[pair]


func sign_center(piece: Piece) -> Vector2:
	return _camera.unproject_position(piece.node.position)


## 车头车当前的屏幕矩形（不含点击区外扩）。
func train_rect(piece: Piece) -> Rect2:
	return Rect2(_camera.unproject_position(piece.node.position) + piece.rect.position, piece.rect.size)


## 车头车的点击区：外扩一点，不小于 TRAIN_HIT_MIN。
func train_hit_rect(piece: Piece) -> Rect2:
	var r := train_rect(piece).grow(TRAIN_HIT_MARGIN)
	var size := Vector2(maxf(r.size.x, TRAIN_HIT_MIN), maxf(r.size.y, TRAIN_HIT_MIN))
	return Rect2(r.get_center() - size * 0.5, size)


## 车鼻：车头车矩形左边中点。
func nose(piece: Piece) -> Vector2:
	var r := train_rect(piece)
	return Vector2(r.position.x, r.get_center().y)


## 屏幕上这一点按中的东西，牌子优先；没有时为 null。
func piece_at(screen_pos: Vector2) -> Piece:
	for sign: Piece in signs:
		if screen_pos.distance_to(sign_center(sign)) <= SIGN_HIT_RADIUS:
			return sign
	for train: Piece in trains:
		if train_hit_rect(train).has_point(screen_pos):
			return train
	return null


func is_holding() -> bool:
	return _drag.is_dragging()


func held() -> Piece:
	return _drag.item as Piece


func advance(delta: float) -> void:
	_phase_time += delta
	_glide(delta)
	match phase:
		Phase.PLAY:
			_idle += delta
			if _idle >= IDLE_REPEAT and _drag.is_empty() and not VoiceQueue.is_playing():
				_idle = 0.0
				_voice(VOICE_START)
				for train: Piece in trains:
					if not train.matched:
						_hop(train.node)
						break
		Phase.DONE:
			if _phase_time >= DONE_LIMIT or _phase_time >= DONE_DELAY and not VoiceQueue.is_playing():
				_celebration.play(get_viewport().get_visible_rect().size * 0.5)
				_voice(VOICE_DONE)
				_set_phase(Phase.CHEER)
		Phase.CHEER:
			if _phase_time >= CHEER_TIME:
				_play_sfx("run")
				_set_phase(Phase.DEPART)
		Phase.DEPART:
			_depart_speed += DEPART_ACCEL * delta
			var gone := true
			for train: Piece in trains:
				train.node.position.x -= _depart_speed * delta
				train.target = train.node.position
				if train_rect(train).end.x > 0.0:
					gone = false
			if gone or _phase_time >= DEPART_LIMIT:
				start_round(round_index + 1)


## 手指按下、拖动、松开。_input 转进来，测试直接调。按中东西时返回 true（事件被吞掉）。
func touch_down(finger: int, screen_pos: Vector2) -> bool:
	if not _drag.is_empty():
		return true
	if phase != Phase.PLAY:
		return false
	var piece := piece_at(screen_pos)
	if piece == null:
		return false
	_idle = 0.0
	_say_name(piece)
	if piece.matched:
		_hop(piece.node)
		return true
	piece.node.scale = Vector3.ONE * PICK_SCALE
	piece.path.clear()
	_drag.grab(piece, finger, screen_pos)
	_grab_offset = piece.node.position - _world(screen_pos, _depth(piece))
	piece.node.position = _world(screen_pos, DRAG_DEPTH) + _grab_offset
	piece.target = piece.node.position
	return true


func touch_move(finger: int, screen_pos: Vector2) -> void:
	if not _drag.move(finger, screen_pos):
		return
	var piece := _drag.item as Piece
	piece.node.position = _world(screen_pos, DRAG_DEPTH) + _grab_offset
	piece.target = piece.node.position


func touch_up(finger: int, screen_pos: Vector2) -> void:
	if not _drag.owns(finger):
		return
	var piece := _drag.item as Piece
	var dragging := _drag.dragging
	_drag.clear()
	piece.node.scale = Vector3.ONE
	piece.target = piece.home
	if dragging:
		var target := _drop_target(piece, screen_pos)
		var result := "none" if target == null else ("snap" if target.pair == piece.pair else "wrong")
		var item := "%s:%s" % ["train" if piece.kind == Kind.TRAIN else "sign", picked[piece.pair]["line"]["id"]]
		PlayLog.event(SCENE_ID, "match_drop", {"item": item, "result": result})
		_drop_piece(piece, screen_pos)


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


## 松手：找离得最近、在吸附半径内、还没配好的目标。没有目标就安静地滑回去。
func _drop_piece(piece: Piece, screen_pos: Vector2) -> void:
	var target := _drop_target(piece, screen_pos)
	if target == null:
		return
	if target.pair != piece.pair:
		_say_name(piece)
		return
	_match(piece.pair)


func _drop_target(piece: Piece, screen_pos: Vector2) -> Piece:
	var candidates: Array[Piece] = []
	var points: Array[Vector2] = []
	for other: Piece in (signs if piece.kind == Kind.TRAIN else trains):
		if other.matched:
			continue
		candidates.append(other)
		points.append(sign_center(other) if other.kind == Kind.SIGN else train_hit_rect(other).get_center())
	var best := DragHold.nearest(screen_pos, points, SNAP_PX)
	if piece.kind == Kind.TRAIN:
		var by_nose := DragHold.nearest(nose(piece), points, SNAP_PX)
		if by_nose >= 0 and (best < 0 or nose(piece).distance_to(points[by_nose]) < screen_pos.distance_to(points[best])):
			best = by_nose
	return candidates[best] if best >= 0 else null


func _match(pair: int) -> void:
	var sign := signs[pair]
	var train := trains[pair]
	sign.matched = true
	train.matched = true
	sign.target = sign.home
	train.target = slot_position(pair, train)
	_clear_row(pair, order[pair])
	var number := train.node.get_node_or_null("Car1/Head/Number") as Node3D
	if number != null:
		number.visible = true
	_flash_lights(train.node)
	_hop(sign.node)
	_play_sfx("snap")
	_play_sfx("horn")
	_voice(VOICE_RIGHT % picked[pair]["line"]["id"])
	matched_count += 1
	if matched_count == picked.size():
		_set_phase(Phase.DONE)


## 第 row 行要停配好的车头：还没配的车头里原位在这一行的，挪到 free_row（刚配好的车头空出来的行）。
## 这样配好的车头所在行永远没有别的车头。隔一行挪时，中间行是没配的车头就两辆一起顺移一行（同速，不相撞）；
## 中间行是配好的车头就从右边绕过去。
func _clear_row(row: int, free_row: int) -> void:
	var mover := _unmatched_in(row)
	if mover == null:
		return
	if absi(free_row - row) < 2:
		_move_home(mover, free_row, false)
		return
	var middle := (row + free_row) / 2
	var middle_train := _unmatched_in(middle)
	if middle_train == null:
		_move_home(mover, free_row, true)
	else:
		_move_home(middle_train, free_row, false)
		_move_home(mover, middle, false)


func _unmatched_in(row: int) -> Piece:
	for piece: Piece in trains:
		if not piece.matched and order[piece.pair] == row:
			return piece
	return null


func _move_home(piece: Piece, row: int, detour: bool) -> void:
	order[piece.pair] = row
	piece.home = _home_at(piece, row)
	piece.rate = MAKE_WAY_RATE
	piece.path.clear()
	piece.target = piece.home
	if detour:
		var out := _world(Vector2(MAKE_WAY_OUT_PX, 0.0), TRAIN_DEPTH) - _world(Vector2.ZERO, TRAIN_DEPTH)
		piece.target = piece.node.position + out
		piece.path = [piece.home + out, piece.home]


## 配好的车头停的位置：车鼻在第 pair 个牌子右边。
func slot_position(pair: int, train: Piece) -> Vector3:
	var sign_right := SIGN_X + SIGN_HIT_RADIUS + SLOT_GAP
	var origin := Vector2(sign_right, ROWS_Y[pair]) - Vector2(train.rect.position.x, train.rect.get_center().y)
	return _world(origin, TRAIN_DEPTH)


func _build_train(pair: int, vehicle: Dictionary, line: Dictionary) -> Piece:
	var piece := Piece.new()
	piece.kind = Kind.TRAIN
	piece.pair = pair
	var holder := Geo.group(_trains_root, "Train%d" % (pair + 1))
	var train := TrainBuilder.build(holder, vehicle, line, 1, -1.0)
	train.rotation_degrees.y = 180.0 + TRAIN_TURN_DEG
	var number := train.get_node_or_null("Car1/Head/Number") as Node3D
	if number != null:
		number.visible = false
	piece.node = holder
	holder.position = _world(Vector2(TRAIN_RIGHT, ROWS_Y[0]), TRAIN_DEPTH)
	piece.rect = _measure(holder)
	piece.home = _home_at(piece, order[pair])
	piece.target = piece.home
	holder.position = piece.home + (_world(Vector2(ENTER_FROM_X, 0.0), TRAIN_DEPTH) - _world(Vector2(TRAIN_RIGHT, 0.0), TRAIN_DEPTH))
	return piece


## 车头车在右边第 row 行的原位：右沿对齐 TRAIN_RIGHT，竖直居中在这一行。
func _home_at(piece: Piece, row: int) -> Vector3:
	return _world(Vector2(TRAIN_RIGHT - piece.rect.end.x, ROWS_Y[row] - piece.rect.get_center().y), TRAIN_DEPTH)


## 节点下全部网格投到屏幕上的外接矩形，减去节点原点的屏幕位置。
func _measure(node: Node3D) -> Rect2:
	var origin := _camera.unproject_position(node.global_position)
	var rect := Rect2()
	var first := true
	for m: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := m as MeshInstance3D
		if not mesh.is_visible_in_tree():
			continue
		var box := mesh.get_aabb()
		for i: int in 8:
			var p := _camera.unproject_position(mesh.global_transform * box.get_endpoint(i)) - origin
			if first:
				rect = Rect2(p, Vector2.ZERO)
				first = false
			else:
				rect = rect.expand(p)
	return rect


func _glide(delta: float) -> void:
	var held_piece := _drag.item as Piece if _drag.is_dragging() else null
	for piece: Piece in signs + trains:
		if piece == held_piece or phase == Phase.DEPART and piece.kind == Kind.TRAIN:
			continue
		var k := 1.0 - exp(-piece.rate * delta)
		if not piece.path.is_empty() and piece.node.position.distance_to(piece.target) < 0.05:
			piece.target = piece.path.pop_front()
		if piece.node.position.distance_to(piece.target) < 0.005:
			piece.node.position = piece.target
			piece.rate = GLIDE_RATE
		else:
			piece.node.position = piece.node.position.lerp(piece.target, k)


func _world(screen_pos: Vector2, depth: float) -> Vector3:
	return _camera.project_position(screen_pos, depth)


func _depth(piece: Piece) -> float:
	return SIGN_DEPTH if piece.kind == Kind.SIGN else TRAIN_DEPTH


func _say_name(piece: Piece) -> void:
	var entry: Dictionary = picked[piece.pair]
	if piece.kind == Kind.SIGN:
		_voice(VOICE_SIGN % entry["line"]["id"])
	else:
		_voice(VOICE_TRAIN % entry["vehicle"]["id"])


func _set_phase(next: Phase) -> void:
	phase = next
	_phase_time = 0.0


func _hop(node: Node3D) -> void:
	node.scale = Vector3.ONE
	var tween := create_tween()
	tween.tween_property(node, "scale", Vector3.ONE * 1.12, 0.08)
	tween.tween_property(node, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## 车灯闪几下：每盏灯放大再缩回。材质是共用的，不改材质。
func _flash_lights(node: Node3D) -> void:
	var lights := node.find_child("Headlight", true, false) as Node3D
	if lights == null:
		return
	for lamp: Node in lights.get_children():
		var tween := create_tween()
		for i: int in FLASH_TIMES:
			tween.tween_property(lamp, "scale", Vector3(1.5, 2.2, 2.2), 0.12)
			tween.tween_property(lamp, "scale", Vector3.ONE, 0.18)


func _voice(id: String) -> void:
	VoiceQueue.play(ContentDB.voice(id))


func _play_sfx(key: String) -> void:
	var path := ContentDB.scene_sfx(SCENE_ID, key)
	if not path.is_empty():
		SfxPool.play(path)


func _preload_audio() -> void:
	VoiceQueue.preload_paths(PackedStringArray([ContentDB.voice(VOICE_START), ContentDB.voice(VOICE_DONE)]))
	var scene_row: Dictionary = ContentDB.scenes[SCENE_ID]
	SfxPool.preload_paths(PackedStringArray((scene_row.get("sfx", {}) as Dictionary).values()))


func _drop(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.queue_free()
