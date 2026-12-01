extends Node3D
## 拼轨：底板上有一个环的空槽，1 段已经摆好，上面停着一列小车。托盘里放着缺的块（后几轮多 1 块干扰块）。
## 把块拖到底板上：松手时离形状相同的空槽够近就吸进去，自动转向，咔哒一声说「拼上啦」；
## 形状不对或太远就滑回托盘，说它的名字。摆上的块按端口配对连成闭合环后：轨道闪一下，鸣笛，
## 列车沿环跑两圈，停下，庆祝，下一轮。按下即拿起并报名字，不经过 TapRouter 的去抖。
## 位置相关的运动全部走 advance(delta)。

enum Phase { PLAY, CLOSED, RUN, CHEER }

## 一块轨道：托盘里的、已经拼上的、开局就摆好的。
class Block:
	var piece: Dictionary
	var node: Node3D
	var home := Vector3.ZERO
	var target := Vector3.ZERO
	var turn := 0.0
	## 拼进的槽位下标；还在托盘里为 -1。
	var slot := -1
	var fixed := false

## 一个槽位。block 是拼进来的块，空槽为 null。
class Slot:
	var placement: Dictionary
	var node: Node3D
	var position := Vector3.ZERO
	var turn := 0.0
	var block: Block = null

const SCENE_ID := "puzzle"
## 一格的世界边长和屏幕宽度。正交相机按它定大小。
const TILE := 8.0
const TILE_PX := 230.0
const VIEW_HEIGHT := 1080.0
const CAMERA_PITCH := -65.0
const CAMERA_YAW := 0.0
const BOARD_CENTER_PX := Vector2(720.0, 470.0)
const BOARD_MARGIN := 0.35
const BOARD_COLOR := Color("#D8D2C4")
const TRAY_Y_PX := 880.0
## 托盘整排的最大宽度：屏幕宽减去两边 80 像素边距，再各留 10 像素。
const TRAY_SPAN_PX := 1260.0
const TRAY_GAP_MAX_PX := 70.0
const LIFT := 3.0
const PICK_SCALE := 1.06
const SNAP_PX := 170.0
const GLIDE_RATE := 12.0
const CARS := 2
const TRAIN_HIT_MIN := 150.0
const FLASH_DELAY := 0.6
const FLASH_TIME := 1.2
const FLASH_STEP := 0.2
const RUN_SPEED := 16.0
const RUN_ACCEL := 10.0
const LAPS := 2
const BRAKE_DIST := 14.0
const RUN_LIMIT := 30.0
## 跑车音效长 3 秒、两头淡入淡出；车跑着时每隔这么久重播一次，刹车后不再播。
const RUN_SFX_EVERY := 2.6
const CHEER_TIME := 2.6
const IDLE_REPEAT := 10.0
const FLASH_TIMES := 3
const VOICE_START := "puzzle_start"
const VOICE_SNAP := "puzzle_snap"
const VOICE_GO := "puzzle_go"
const VOICE_DONE := "puzzle_done"

var phase := Phase.PLAY
var round_index := 0
var level: Dictionary = {}
var vehicle: Dictionary = {}
var slots: Array[Slot] = []
var blocks: Array[Block] = []
var follower: TrainFollower
var loop: TrackPath
## 跑圈已走过的距离（轨道自己的单位）。
var travelled := 0.0

var _camera: Camera3D
var _router: TapRouter
var _celebration: Celebration
var _board: Node3D
var _blocks_root: Node3D
var _train_root: Node3D
var _train: Node3D
var _grid_center := Vector2.ZERO
var _board_origin := Vector3.ZERO
var _drag := DragHold.new()
var _grab_offset := Vector3.ZERO
var _phase_time := 0.0
var _idle := 0.0
var _start_s := 0.0
var _braking := false
var _flashed := false
var _run_sfx_time := 0.0


func _ready() -> void:
	Stage.add_environment(self)
	_camera = Stage.add_camera(self, Vector3.ZERO, VIEW_HEIGHT * TILE / TILE_PX, CAMERA_PITCH, CAMERA_YAW)
	_board = Geo.group(self, "Board")
	_blocks_root = Geo.group(self, "Blocks")
	_train_root = Geo.group(self, "TrainHolder")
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


func start_round(index: int) -> void:
	round_index = index
	level = PuzzleLevels.level(index)
	vehicle = PuzzleLevels.vehicle(index, SaveStore.content_release())
	_drag.clear()
	_clear_round()
	_layout_board()
	var fixed := int(level["fixed"])
	var fixed_block := _new_block(slots[fixed].placement["piece"], "Fixed")
	fixed_block.fixed = true
	_put_in_slot(fixed_block, fixed, true)
	_build_tray()
	_build_train(fixed_block)
	var voices: PackedStringArray = []
	for block: Block in blocks:
		voices.append(ContentDB.voice(str(block.piece["voice"])))
	VoiceQueue.preload_paths(voices)
	_idle = 0.0
	_set_phase(Phase.PLAY)
	_voice(VOICE_START)


## 屏幕点和水平面 y 的交点。
func ground(screen_pos: Vector2, y := 0.0) -> Vector3:
	var hit: Variant = Plane(Vector3.UP, y).intersects_ray(_camera.project_ray_origin(screen_pos), _camera.project_ray_normal(screen_pos))
	return hit if hit != null else Vector3.ZERO


func screen(world: Vector3) -> Vector2:
	return _camera.unproject_position(world)


func grid_to_world(g: Vector2, y := 0.0) -> Vector3:
	var d := (g - _grid_center) * TILE
	return _board_origin + Vector3(d.x, y, d.y)


func slot_center(slot: Slot) -> Vector2:
	return screen(slot.position)


## 块当前的屏幕矩形：整个外接框（含底板边距），按块现在的位置和朝向投影。
func block_rect(block: Block) -> Rect2:
	var size := Vector2(TrackKit.local_size(block.piece)) * TILE * 0.5
	var rect := Rect2()
	var xf := block.node.global_transform
	for i: int in 4:
		var corner := Vector3(size.x * (1.0 if i & 1 else -1.0), BlockBuilder.PLATE_HEIGHT, size.y * (1.0 if i & 2 else -1.0))
		var p := screen(xf * corner)
		rect = Rect2(p, Vector2.ZERO) if i == 0 else rect.expand(p)
	return rect


func block_center(block: Block) -> Vector2:
	return screen(block.node.global_position)


## 车的屏幕矩形：全部可见网格投影的外接框，不小于 TRAIN_HIT_MIN。
func train_rect() -> Rect2:
	var rect := Rect2()
	var first := true
	if _train == null:
		return rect
	for m: Node in _train.find_children("*", "MeshInstance3D", true, false):
		var mesh := m as MeshInstance3D
		if not mesh.is_visible_in_tree():
			continue
		var box := mesh.get_aabb()
		for i: int in 8:
			var p := screen(mesh.global_transform * box.get_endpoint(i))
			rect = Rect2(p, Vector2.ZERO) if first else rect.expand(p)
			first = false
	var size := Vector2(maxf(rect.size.x, TRAIN_HIT_MIN), maxf(rect.size.y, TRAIN_HIT_MIN))
	return Rect2(rect.get_center() - size * 0.5, size)


func tray_blocks() -> Array[Block]:
	var result: Array[Block] = []
	for block: Block in blocks:
		if block.slot < 0:
			result.append(block)
	return result


func empty_slots() -> Array[int]:
	var result: Array[int] = []
	for i: int in slots.size():
		if slots[i].block == null:
			result.append(i)
	return result


## 屏幕上这一点按中的块：托盘里的优先（它们可能被拖到底板上面）。没有时为 null。
func block_at(screen_pos: Vector2) -> Block:
	var held_block := held()
	if held_block != null and block_rect(held_block).has_point(screen_pos):
		return held_block
	for block: Block in tray_blocks():
		if block_rect(block).has_point(screen_pos):
			return block
	for block: Block in blocks:
		if block.slot >= 0 and block_rect(block).has_point(screen_pos):
			return block
	return null


func held() -> Block:
	return _drag.item as Block


func is_holding() -> bool:
	return _drag.is_dragging()


## 现在摆上的块（开局摆好的排第一）和它们的环遍历结果。
func current_trace() -> Dictionary:
	return TrackKit.trace(_placed())


func advance(delta: float) -> void:
	_phase_time += delta
	_glide(delta)
	match phase:
		Phase.PLAY:
			_idle += delta
			if _idle >= IDLE_REPEAT and _drag.is_empty() and not VoiceQueue.is_playing():
				_idle = 0.0
				_voice(VOICE_START)
				var hint := _hint_block()
				if hint != null:
					_hop(hint.node)
		Phase.CLOSED:
			var t := _phase_time - FLASH_DELAY
			if t >= 0.0 and not _flashed:
				_flashed = true
				_play_sfx("shine")
				for block: Block in blocks:
					if block.slot >= 0:
						_hop(block.node)
			_set_glow(t >= 0.0 and t < FLASH_TIME and int(t / FLASH_STEP) % 2 == 0)
			if t >= FLASH_TIME:
				_set_glow(false)
				_start_run()
		Phase.RUN:
			var before := follower.s
			follower.step(delta)
			travelled += fposmod(follower.s - before, loop.length())
			_run_sfx_time += delta
			if _run_sfx_time >= RUN_SFX_EVERY and not _braking:
				_run_sfx_time = 0.0
				_play_sfx("run")
			if not _braking and travelled >= LAPS * loop.length() - BRAKE_DIST:
				_braking = true
				follower.stop_at(_start_s)
			if _braking and not follower.is_stopping() or _phase_time >= RUN_LIMIT:
				follower.speed = 0.0
				_celebration.play(screen(_board_origin))
				_voice(VOICE_DONE)
				_set_phase(Phase.CHEER)
		Phase.CHEER:
			if _phase_time >= CHEER_TIME:
				start_round(round_index + 1)


## 手指按下、拖动、松开。_input 转进来，测试直接调。按中东西时返回 true（事件被吞掉）。
func touch_down(finger: int, screen_pos: Vector2) -> bool:
	if not _drag.is_empty():
		return true
	if train_rect().has_point(screen_pos):
		_play_sfx("horn")
		_flash_lights()
		return true
	var block := block_at(screen_pos)
	if block == null:
		return false
	_idle = 0.0
	_say_name(block)
	if phase != Phase.PLAY or block.slot >= 0:
		_hop(block.node)
		return true
	block.node.scale = Vector3.ONE * PICK_SCALE
	_drag.grab(block, finger, screen_pos)
	var at := ground(screen_pos)
	_grab_offset = Vector3(block.node.position.x - at.x, 0.0, block.node.position.z - at.z)
	block.node.position = ground(screen_pos, LIFT) + _grab_offset
	block.target = block.node.position
	return true


func touch_move(finger: int, screen_pos: Vector2) -> void:
	if not _drag.move(finger, screen_pos):
		return
	var block := _drag.item as Block
	block.node.position = ground(screen_pos, LIFT) + _grab_offset
	block.target = block.node.position


func touch_up(finger: int, screen_pos: Vector2) -> void:
	if not _drag.owns(finger):
		return
	var block := _drag.item as Block
	var dragging := _drag.dragging
	_drag.clear()
	block.node.scale = Vector3.ONE
	block.target = block.home
	block.turn = 0.0
	if dragging:
		var snapped := drop_slot(block, screen_pos) >= 0
		PlayLog.event(SCENE_ID, "puzzle_drop", {"piece": block.piece["id"], "result": "snap" if snapped else "back"})
		_drop_block(block, screen_pos)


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


## 松手：在形状相同的空槽里找离块中心（或手指）最近、在吸附半径内的。找不到就滑回托盘，说名字。
func _drop_block(block: Block, finger_pos: Vector2) -> void:
	var index := drop_slot(block, finger_pos)
	if index < 0:
		_say_name(block)
		return
	_put_in_slot(block, index, false)
	_play_sfx("snap")
	_voice(VOICE_SNAP)
	if current_trace()["closed"]:
		_close()


## 松手时会吸进的槽位下标；没有时 -1。
func drop_slot(block: Block, finger_pos: Vector2) -> int:
	var ids: Array[int] = []
	var points: Array[Vector2] = []
	for i: int in empty_slots():
		if str(slots[i].placement["piece"]["id"]) == str(block.piece["id"]):
			ids.append(i)
			points.append(slot_center(slots[i]))
	var center := block_center(block)
	var best := DragHold.nearest(center, points, SNAP_PX)
	if best < 0:
		best = DragHold.nearest(finger_pos, points, SNAP_PX)
	return ids[best] if best >= 0 else -1


func _put_in_slot(block: Block, index: int, instant: bool) -> void:
	var slot := slots[index]
	slot.block = block
	block.slot = index
	block.target = slot.position
	block.turn = slot.turn
	if instant:
		block.node.position = slot.position
		block.node.rotation.y = slot.turn


func _close() -> void:
	_flashed = false
	_set_phase(Phase.CLOSED)


## 用摆上的块生成闭合 TrackPath，列车换到环上，起步。
func _start_run() -> void:
	var placed := _placed()
	var trace := TrackKit.trace(placed)
	var pts := PackedVector2Array()
	for g: Vector2 in TrackKit.loop_points(placed, trace["steps"]):
		var w := grid_to_world(g)
		pts.append(Vector2(w.x, w.z))
	loop = BlockBuilder.create_track(_board, "Loop", pts, Vector3(0.0, BlockBuilder.TRACK_Y, 0.0), true)
	for child: String in ["Rails", "Sleepers"]:
		(loop.get_node(child) as Node3D).visible = false
	var s := follower.s
	_drop(follower)
	follower = TrainFollower.attach(loop, _train, _car_spacing(), TrainBuilder.WHEEL_RADIUS)
	follower.set_process(false)
	follower.s = s
	_start_s = follower.s
	travelled = 0.0
	_braking = false
	_run_sfx_time = 0.0
	follower.accelerate_to(RUN_SPEED, RUN_ACCEL)
	_play_sfx("horn")
	_play_sfx("run")
	_voice(VOICE_GO)
	_set_phase(Phase.RUN)


## 摆上的块（开局摆好的排第一）。
func _placed() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var fixed := int(level["fixed"])
	result.append(slots[fixed].placement)
	for i: int in slots.size():
		if i != fixed and slots[i].block != null:
			result.append(slots[i].placement)
	return result


func _clear_round() -> void:
	if follower != null:
		_drop(follower)
	follower = null
	loop = null
	_train = null
	for root: Node3D in [_board, _blocks_root, _train_root]:
		for child: Node in root.get_children():
			_drop(child)
	slots.clear()
	blocks.clear()


## 底板和槽位：全部槽位格子的外接框居中放在 BOARD_CENTER_PX。
func _layout_board() -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for row: Variant in level["slots"]:
		for c: Vector2i in TrackKit.cells(PuzzleLevels.slot_placement(row)):
			lo = lo.min(Vector2(c))
			hi = hi.max(Vector2(c))
	_grid_center = (lo + hi) * 0.5
	_board_origin = ground(BOARD_CENTER_PX)
	var size := (hi - lo + Vector2.ONE + Vector2.ONE * BOARD_MARGIN * 2.0) * TILE
	Geo.box(_board, "Base", Vector3(size.x, 0.2, size.y), _board_origin + Vector3(0.0, -0.1, 0.0), BOARD_COLOR)
	var index := 0
	for row: Variant in level["slots"]:
		var slot := Slot.new()
		slot.placement = PuzzleLevels.slot_placement(row)
		slot.position = grid_to_world(TrackKit.center(slot.placement))
		slot.turn = deg_to_rad(-90.0 * int(slot.placement["rot"]))
		slot.node = BlockBuilder.build_slot(_board, "Slot%d" % index, slot.placement["piece"], TILE)
		slot.node.position = slot.position
		slot.node.rotation.y = slot.turn
		slots.append(slot)
		index += 1


## 托盘：块按表里顺序从左到右，按原尺寸摆，整排居中。
func _build_tray() -> void:
	var tray: Array = level["tray"]
	var widths: Array[float] = []
	var total := 0.0
	for id: Variant in tray:
		var w := float(TrackKit.local_size(PuzzleLevels.piece(str(id))).x) * TILE_PX
		widths.append(w)
		total += w
	var gap := minf(TRAY_GAP_MAX_PX, (TRAY_SPAN_PX - total) / maxf(tray.size() - 1, 1))
	var x := 720.0 - (total + gap * (tray.size() - 1)) * 0.5
	for i: int in tray.size():
		var block := _new_block(PuzzleLevels.piece(str(tray[i])), "Tray%d" % (i + 1))
		block.home = ground(Vector2(x + widths[i] * 0.5, TRAY_Y_PX))
		block.target = block.home
		block.node.position = block.home
		x += widths[i] + gap


func _new_block(piece: Dictionary, node_name: String) -> Block:
	var block := Block.new()
	block.piece = piece
	block.node = BlockBuilder.build_block(_blocks_root, node_name, piece, TILE)
	blocks.append(block)
	return block


## 列车停在开局摆好的那块上，车身居中。
func _build_train(on: Block) -> void:
	var line: Dictionary = ContentDB.lines.get(str(vehicle.get("line_id", "")), {})
	if vehicle.is_empty() or line.is_empty():
		return
	_train = TrainBuilder.build(_train_root, vehicle, line, CARS)
	var track := BlockBuilder.track(on.node)
	follower = TrainFollower.attach(track, _train, _car_spacing(), TrainBuilder.WHEEL_RADIUS)
	follower.set_process(false)
	follower.s = clampf((track.length() + _car_spacing() * (CARS - 1)) * 0.5, follower.min_s(), follower.max_s())


func _car_spacing() -> float:
	return TrainBuilder.layout(vehicle).car_length + TrainBuilder.CAR_GAP


## 提示跳一下的块：托盘里第一块能拼进某个空槽的。
func _hint_block() -> Block:
	var wanted := {}
	for i: int in empty_slots():
		wanted[str(slots[i].placement["piece"]["id"])] = true
	for block: Block in tray_blocks():
		if wanted.has(str(block.piece["id"])):
			return block
	return null


func _glide(delta: float) -> void:
	var held_block := _drag.item as Block if _drag.is_dragging() else null
	var k := 1.0 - exp(-GLIDE_RATE * delta)
	for block: Block in blocks:
		if block == held_block:
			continue
		if block.node.position.distance_to(block.target) < 0.005:
			block.node.position = block.target
		else:
			block.node.position = block.node.position.lerp(block.target, k)
		block.node.rotation.y = lerp_angle(block.node.rotation.y, block.turn, k)
		if absf(angle_difference(block.node.rotation.y, block.turn)) < 0.001:
			block.node.rotation.y = block.turn


func _set_glow(on: bool) -> void:
	for block: Block in blocks:
		if block.slot < 0:
			continue
		for glow: Node3D in BlockBuilder.glows(block.node):
			glow.visible = on


func _say_name(block: Block) -> void:
	_voice(str(block.piece["voice"]))


func _set_phase(next: Phase) -> void:
	phase = next
	_phase_time = 0.0


func _hop(node: Node3D) -> void:
	node.scale = Vector3.ONE
	var tween := create_tween()
	tween.tween_property(node, "scale", Vector3.ONE * 1.08, 0.08)
	tween.tween_property(node, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## 车灯闪几下：每盏灯放大再缩回。材质是共用的，不改材质。
func _flash_lights() -> void:
	if _train == null:
		return
	var lights := _train.find_child("Headlight", true, false) as Node3D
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
	var voices: PackedStringArray = []
	for id: String in [VOICE_START, VOICE_SNAP, VOICE_GO, VOICE_DONE]:
		voices.append(ContentDB.voice(id))
	VoiceQueue.preload_paths(voices)
	var scene_row: Dictionary = ContentDB.scenes[SCENE_ID]
	SfxPool.preload_paths(PackedStringArray((scene_row.get("sfx", {}) as Dictionary).values()))


func _drop(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.queue_free()
