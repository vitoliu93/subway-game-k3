extends Node3D
## 轨道沙盒：一块空底板，左边一格车库里停着一列小车。底部托盘里每种块无限供应，拖出一块托盘里还在。
## 拖到底板空格就吸附；拖已放的块可以挪，拖回托盘就删掉；点已放的块顺时针转 90°。
## 道岔例外：点道岔是扳道岔，道岔放下时自动转到能接上相邻轨道的方向（拿起来放回原格换下一个方向）。
## 点车（或车库）出发、停车。车沿着连着的轨道走，到道岔按道岔方向走，到断头慢慢停下、鸣笛、说「前面没路啦」，
## 停在断头再点车就倒车。车压着的块不能转、不能挪、不能扳。
## 按下即触发：已放的块按下就转（或扳），手指再移动超过 16 像素才算拖，这时撤销刚才的转动（或扳动）。
## 位置相关的运动全部走 advance(delta)。设计见 docs/plans/sandbox.md。

## 底板上的一块。p 是它在 SandboxBoard 里的摆放；拖起来时不在底板上。
class Block:
	var p: Dictionary
	var piece: Dictionary
	var node: Node3D
	var target := Vector3.ZERO
	## 不取模的转角，点按旋转总是顺时针转。
	var turn := 0.0
	var fixed := false
	var tween: Tween

## 托盘里的一种块。
class TrayItem:
	var piece: Dictionary
	var node: Node3D

const SCENE_ID := "sandbox"
const TILE := 8.0
const TILE_PX := 166.0
const VIEW_HEIGHT := 1080.0
const CAMERA_PITCH := -65.0
const CAMERA_YAW := 0.0
const BOARD_CENTER_PX := Vector2(720.0, 425.0)
const BOARD_MARGIN := 0.12
const BOARD_COLOR := Color("#CFC8B8")
const CELL_COLOR := Color("#E4DED2")
const CELL_INSET := 0.3
const TRAY_Y_PX := 885.0
## 手指松在这条线以下算拖回托盘。
const TRAY_TOP_PX := 785.0
const TRAY_GAP_PX := 60.0
const LIFT := 3.0
const PICK_SCALE := 1.06
const SNAP_PX := 130.0
const GLIDE_RATE := 12.0
const TURN_TIME := 0.5
const TRAIN_HIT_MIN := 150.0
## 车速、加速度、减速度都按轨道自己的单位（未缩放）。
const CRUISE := 10.0
const ACCEL := 8.0
const DECEL := 6.0
## 车头停在断头前这么远。
const STOP_GAP := 0.8
## 前方剩这么长以上才算有路。
const MIN_GO := 1.0
const DEAD_EPS := 0.01
const LOOKAHEAD := 30.0
## 车尾后面留这么长的旧路径再裁。
const TRIM_KEEP := 2.0
const RUN_SFX_EVERY := 2.6
const IDLE_REPEAT := 15.0
const VOICE_START := "sandbox_start"
const VOICE_SWITCH := "sandbox_switch"
const VOICE_BUSY := "sandbox_busy"
const VOICE_DEAD_END := "sandbox_dead_end"
const VOICE_GO := "sandbox_go"
const VOICE_STOP := "sandbox_stop"
const VOICE_REVERSE := "sandbox_reverse"

var setup: Dictionary = {}
var board: SandboxBoard
var chain: TrackChain
var follower: BogieFollower
var blocks: Array[Block] = []
var tray: Array[TrayItem] = []
var vehicle: Dictionary = {}
## 孩子让车开着。
var running := false
## 车停在断头等着。
var at_dead_end := false
var speed := 0.0
## 车一共走了多远（轨道单位）。
var travelled := 0.0

var _camera: Camera3D
var _router: TapRouter
var _board_root: Node3D
var _blocks_root: Node3D
var _tray_root: Node3D
var _rails: Node3D
var _train: Node3D
var _grid_center := Vector2.ZERO
var _board_origin := Vector3.ZERO
var _drag := DragHold.new()
var _grab_offset := Vector3.ZERO
## 按下时块的样子：拖起来时撤销按下的转动或扳动，松手没放上去时回到这里。{ at, rot, state, turn }
var _pressed: Dictionary = {}
var _lifted := false
var _idle := 0.0
var _run_sfx_time := 0.0
var _serial := 0


func _ready() -> void:
	setup = (ContentDB.scenes[SCENE_ID] as Dictionary).get("sandbox", {})
	Stage.add_environment(self)
	_camera = Stage.add_camera(self, Vector3.ZERO, VIEW_HEIGHT * TILE / TILE_PX, CAMERA_PITCH, CAMERA_YAW)
	_board_root = Geo.group(self, "Board")
	_blocks_root = Geo.group(self, "Blocks")
	_tray_root = Geo.group(self, "Tray")
	_preload_audio()
	_router = TapRouter.new()
	_router.name = "TapRouter"
	add_child(_router)
	var no_rows: Array[Dictionary] = []
	_router.setup(self, no_rows, ContentDB.miss_sfx(SCENE_ID))
	TapRipple.attach(_router)
	TouchLog.add_to(self, _router)
	HomeButton.attach(self)
	_build_board()
	_build_tray()
	_build_train()
	_voice(VOICE_START)


func _process(delta: float) -> void:
	advance(delta)


func router() -> TapRouter:
	return _router


# ---------- 坐标 ----------

## 屏幕点和水平面 y 的交点。
func ground(screen_pos: Vector2, y := 0.0) -> Vector3:
	var hit: Variant = Plane(Vector3.UP, y).intersects_ray(_camera.project_ray_origin(screen_pos), _camera.project_ray_normal(screen_pos))
	return hit if hit != null else Vector3.ZERO


func screen(world: Vector3) -> Vector2:
	return _camera.unproject_position(world)


func grid_to_world(g: Vector2, y := 0.0) -> Vector3:
	var d := (g - _grid_center) * TILE
	return _board_origin + Vector3(d.x, y, d.y)


## 屏幕点落在底板的哪一格（按块顶面算，可能在底板外）。
func cell_at(screen_pos: Vector2) -> Vector2i:
	var w := ground(screen_pos, BlockBuilder.PLATE_HEIGHT) - _board_origin
	var g := Vector2(w.x, w.z) / TILE + _grid_center
	return Vector2i(roundi(g.x), roundi(g.y))


## 格子中心（块顶面）的屏幕位置。
func cell_center(cell: Vector2i) -> Vector2:
	return screen(grid_to_world(Vector2(cell), BlockBuilder.PLATE_HEIGHT))


## 格子的屏幕矩形（块顶面）。
func cell_rect(cell: Vector2i) -> Rect2:
	var rect := Rect2()
	for i: int in 4:
		var corner := Vector2(cell) + Vector2(-0.5 if i & 1 else 0.5, -0.5 if i & 2 else 0.5)
		var p := screen(grid_to_world(corner, BlockBuilder.PLATE_HEIGHT))
		rect = Rect2(p, Vector2.ZERO) if i == 0 else rect.expand(p)
	return rect


## 节点按块外接框投影的屏幕矩形。
func node_rect(node: Node3D, piece: Dictionary) -> Rect2:
	var size := Vector2(TrackKit.local_size(piece)) * TILE * 0.5
	var rect := Rect2()
	var xf := node.global_transform
	for i: int in 4:
		var corner := Vector3(size.x * (1.0 if i & 1 else -1.0), BlockBuilder.PLATE_HEIGHT, size.y * (1.0 if i & 2 else -1.0))
		var p := screen(xf * corner)
		rect = Rect2(p, Vector2.ZERO) if i == 0 else rect.expand(p)
	return rect


func tray_rect(item: TrayItem) -> Rect2:
	return node_rect(item.node, item.piece)


func tray_item(piece_id: String) -> TrayItem:
	for item: TrayItem in tray:
		if str(item.piece["id"]) == piece_id:
			return item
	return null


func tray_center(piece_id: String) -> Vector2:
	return tray_rect(tray_item(piece_id)).get_center()


## 车厢网格投影的外接框。
func train_body_rect() -> Rect2:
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
	return rect


## 车的点击区：车厢外接框，不小于 TRAIN_HIT_MIN。
func train_rect() -> Rect2:
	var rect := train_body_rect()
	var size := Vector2(maxf(rect.size.x, TRAIN_HIT_MIN), maxf(rect.size.y, TRAIN_HIT_MIN))
	return Rect2(rect.get_center() - size * 0.5, size)


# ---------- 块 ----------

func block_of(p: Dictionary) -> Block:
	for block: Block in blocks:
		if is_same(block.p, p):
			return block
	return null


func block_at_cell(cell: Vector2i) -> Block:
	if not board.inside(cell):
		return null
	var p := board.occupant(cell)
	return block_of(p) if not p.is_empty() else null


## 直接摆一块（不出声）。放不下时返回 null。
func place(piece_id: String, at: Vector2i, rot := 0, state := 0) -> Block:
	var piece: Dictionary = ContentDB.track_pieces.get(piece_id, {})
	if piece.is_empty() or not board.fits(piece, at, rot):
		return null
	var block := _new_block(piece, "Block%d" % blocks.size())
	block.p = board.add(piece, at, rot, state)
	_settle(block, true)
	if TrackKit.is_switch(piece):
		BlockBuilder.show_switch_state(block.node, piece, state)
	_refresh_path()
	return block


## 车压着的块（从车尾到车头）。
func occupied() -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	if follower == null:
		return none
	return chain.blocks_between(follower.tail_s(), follower.nose_s())


func is_occupied(p: Dictionary) -> bool:
	for other: Dictionary in occupied():
		if is_same(other, p):
			return true
	return false


func held() -> Block:
	return _drag.item as Block


func is_holding() -> bool:
	return _drag.is_dragging()


## 车头前方还有多长的路（到断头前 STOP_GAP 为止）。
func remaining() -> float:
	return chain.length() - STOP_GAP - follower.nose_s()


# ---------- 运行 ----------

func advance(delta: float) -> void:
	_glide(delta)
	_idle += delta
	if _idle >= IDLE_REPEAT and _drag.is_empty() and not running and not VoiceQueue.is_playing():
		_idle = 0.0
		if blocks.size() <= 1:
			_voice(VOICE_START)
			_hop(tray[0].node)
	_step_train(delta)


func _step_train(delta: float) -> void:
	if follower == null:
		return
	chain.refresh(follower.nose_s())
	var room := maxf(remaining(), 0.0)
	var target := CRUISE if running else 0.0
	speed = move_toward(speed, target, (ACCEL if speed < target else DECEL) * delta)
	speed = minf(speed, sqrt(2.0 * DECEL * room))
	var ds := minf(speed * delta, room)
	if ds > 0.0:
		follower.move(ds)
		travelled += ds
	var cut := chain.trim(follower.tail_s() - TRIM_KEEP)
	if cut > 0.0:
		follower.shift(-cut)
	if speed > 1.0:
		_run_sfx_time += delta
		if _run_sfx_time >= RUN_SFX_EVERY:
			_run_sfx_time = 0.0
			_play_sfx("run")
	if running and remaining() <= DEAD_EPS:
		running = false
		at_dead_end = true
		speed = 0.0
		_play_sfx("horn")
		_voice(VOICE_DEAD_END)


## 点车：跑着就停；停着、前面有路就走；停在断头、前面还是没路就倒车。
func tap_train() -> void:
	_idle = 0.0
	if running:
		running = false
		_voice(VOICE_STOP)
		return
	chain.refresh(follower.nose_s())
	if remaining() > MIN_GO:
		_start(VOICE_GO)
		return
	if not at_dead_end and speed > 0.0:
		return
	var end := chain.reverse(follower.tail_s(), follower.nose_s())
	follower.reverse(end - follower.car_s(follower.car_count() - 1))
	chain.refresh(follower.nose_s())
	if remaining() > MIN_GO:
		_start(VOICE_REVERSE)
	else:
		_play_sfx("horn")
		_voice(VOICE_DEAD_END)


func _start(voice_id: String) -> void:
	running = true
	at_dead_end = false
	_run_sfx_time = 0.0
	_play_sfx("horn")
	_play_sfx("run")
	_voice(voice_id)


func _refresh_path() -> void:
	if follower != null:
		chain.refresh(follower.nose_s())


# ---------- 输入 ----------

## 手指按下、拖动、松开。_input 转进来，测试直接调。按中东西时返回 true（事件被吞掉）。
func touch_down(finger: int, screen_pos: Vector2) -> bool:
	if not _drag.is_empty():
		return true
	if train_body_rect().has_point(screen_pos):
		tap_train()
		return true
	for item: TrayItem in tray:
		if tray_rect(item).has_point(screen_pos):
			_grab_new(item, finger, screen_pos)
			return true
	var block := block_at_cell(cell_at(screen_pos))
	if block != null:
		_press_block(block, finger, screen_pos)
		return true
	if train_rect().has_point(screen_pos):
		tap_train()
		return true
	return false


func touch_move(finger: int, screen_pos: Vector2) -> void:
	if not _drag.move(finger, screen_pos):
		return
	var block := _drag.item as Block
	if not _lifted and board.has(block.p) and is_occupied(block.p):
		_drag.clear()
		_hop(block.node)
		_voice(VOICE_BUSY)
		return
	if not _lifted:
		_lift(block)
	block.node.position = ground(screen_pos, LIFT) + _grab_offset
	block.target = block.node.position


func touch_up(finger: int, screen_pos: Vector2) -> void:
	if not _drag.owns(finger):
		return
	var block := _drag.item as Block
	var dragging := _drag.dragging
	_drag.clear()
	block.node.scale = Vector3.ONE
	if not dragging:
		if not board.has(block.p):
			_delete(block, false)
		return
	_drop(block, screen_pos)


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


## 从托盘拿一块新的：按下就拿在手里、报名字。没拖就松手，这块消失。
func _grab_new(item: TrayItem, finger: int, screen_pos: Vector2) -> void:
	_idle = 0.0
	var block := _new_block(item.piece, "Block%d" % blocks.size())
	block.p = TrackKit.placement(item.piece, Vector2i.ZERO, 0)
	block.p["fixed"] = false
	block.node.global_position = item.node.global_position
	block.node.scale = Vector3.ONE * PICK_SCALE
	_voice(str(item.piece["voice"]))
	_drag.grab(block, finger, screen_pos)
	_pressed = {}
	_lifted = true
	var at := ground(screen_pos)
	_grab_offset = Vector3(block.node.position.x - at.x, 0.0, block.node.position.z - at.z)
	block.node.position = ground(screen_pos, LIFT) + _grab_offset
	block.target = block.node.position


## 按下已放的块：车库就是点车；车压着就跳一下说「车在上面」；道岔扳一下；别的块转 90°。
func _press_block(block: Block, finger: int, screen_pos: Vector2) -> void:
	_idle = 0.0
	if block.fixed:
		tap_train()
		return
	if is_occupied(block.p):
		_hop(block.node)
		_voice(VOICE_BUSY)
		return
	_pressed = {"at": block.p["at"], "rot": block.p["rot"], "state": TrackKit.state_of(block.p), "turn": block.turn}
	if TrackKit.is_switch(block.piece):
		_throw(block)
	else:
		_turn(block)
	_drag.grab(block, finger, screen_pos)
	_lifted = false


## 扳道岔：状态换到下一条 route，亮路带换过去，拨杆弹过去，扳道声，「道岔扳过去啦」。
func _throw(block: Block) -> void:
	var options := TrackKit.routes_from(block.piece, TrackKit.switch_port(block.piece)).size()
	var state := (TrackKit.state_of(block.p) + 1) % options
	block.p["state"] = state
	BlockBuilder.show_switch_state(block.node, block.piece, state)
	var lever := block.node.get_node("Lever") as Node3D
	var to := lever.rotation
	lever.rotation = BlockBuilder.lever_rotation(block.piece, (state + options - 1) % options)
	_kill_tween(block)
	block.tween = create_tween()
	block.tween.tween_property(lever, "rotation", to, TURN_TIME).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_play_sfx("throw")
	_voice(VOICE_SWITCH)
	_refresh_path()


## 点按旋转：顺时针转 90°（转不下就多转），弹性动画加咔哒。哪个方向都放不下就跳一下。
func _turn(block: Block) -> void:
	var to := board.turned(block.p)
	if to.is_empty():
		_hop(block.node)
		return
	var quarters := posmod(int(to["rot"]) - int(block.p["rot"]), 4)
	block.p["at"] = to["at"]
	block.p["rot"] = to["rot"]
	block.turn -= PI * 0.5 * quarters
	block.target = grid_to_world(TrackKit.center(block.p))
	_kill_tween(block)
	block.tween = create_tween()
	block.tween.tween_property(block.node, "rotation:y", block.turn, TURN_TIME).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_play_sfx("turn")
	_refresh_path()


## 拖起来：撤销按下时的转动或扳动，从底板上拿下来。块和按下的那一点保持相对位置。
func _lift(block: Block) -> void:
	_lifted = true
	if board.has(block.p) and not _pressed.is_empty():
		var thrown := TrackKit.state_of(block.p) != int(_pressed["state"])
		block.p["at"] = _pressed["at"]
		block.p["rot"] = _pressed["rot"]
		block.p["state"] = _pressed["state"]
		block.turn = float(_pressed["turn"])
		_kill_tween(block)
		block.node.rotation.y = block.turn
		if TrackKit.is_switch(block.piece):
			BlockBuilder.show_switch_state(block.node, block.piece, int(_pressed["state"]))
		if thrown:
			VoiceQueue.stop()
		board.remove(block.p)
		_refresh_path()
	block.node.position = grid_to_world(TrackKit.center(block.p))
	block.node.scale = Vector3.ONE * PICK_SCALE
	var at := ground(_drag.start)
	_grab_offset = Vector3(block.node.position.x - at.x, 0.0, block.node.position.z - at.z)


## 松手：松在托盘上就删掉；附近有能放下的空位就吸进去（道岔自动转向）；都不是就回原处（新块消失）。
func _drop(block: Block, finger_pos: Vector2) -> void:
	var from_board := not _pressed.is_empty()
	if finger_pos.y >= TRAY_TOP_PX:
		_delete(block, true)
		return
	var at := drop_anchor(block, finger_pos)
	if at.x == -1000:
		if from_board:
			board.blocks.append(block.p)
			_settle(block, false)
			_refresh_path()
		else:
			_delete(block, true)
		return
	var rot := int(block.p["rot"])
	if TrackKit.is_switch(block.piece):
		var again := from_board and at == (_pressed["at"] as Vector2i)
		rot = board.switch_rot(block.piece, at, rot, again)
	block.p["at"] = at
	block.turn -= PI * 0.5 * posmod(rot - int(block.p["rot"]), 4)
	block.p["rot"] = rot
	board.blocks.append(block.p)
	_settle(block, false)
	_play_sfx("snap")
	_refresh_path()


## 松手时会吸进的 at；没有时 x 为 -1000。先按块中心找，再按手指找。
func drop_anchor(block: Block, finger_pos: Vector2) -> Vector2i:
	var rot := int(block.p["rot"])
	var anchors := board.free_anchors(block.piece, rot)
	var points: Array[Vector2] = []
	for at: Vector2i in anchors:
		points.append(screen(grid_to_world(TrackKit.center(TrackKit.placement(block.piece, at, rot)), BlockBuilder.PLATE_HEIGHT)))
	var best := DragHold.nearest(screen(block.node.global_position), points, SNAP_PX)
	if best < 0:
		best = DragHold.nearest(finger_pos, points, SNAP_PX)
	return anchors[best] if best >= 0 else Vector2i(-1000, -1000)


func _delete(block: Block, with_sound: bool) -> void:
	board.remove(block.p)
	blocks.erase(block)
	_kill_tween(block)
	if with_sound:
		_play_sfx("remove")
	_drop_node(block.node)
	_refresh_path()


# ---------- 搭建 ----------

func _build_board() -> void:
	var size: Array = setup["board"]
	board = SandboxBoard.create(Vector2i(int(size[0]), int(size[1])))
	_grid_center = Vector2(board.size - Vector2i.ONE) * 0.5
	_board_origin = ground(BOARD_CENTER_PX)
	var extent := (Vector2(board.size) + Vector2.ONE * BOARD_MARGIN * 2.0) * TILE
	Geo.box(_board_root, "Base", Vector3(extent.x, 0.2, extent.y), _board_origin + Vector3(0.0, -0.1, 0.0), BOARD_COLOR)
	for y: int in board.size.y:
		for x: int in board.size.x:
			var tile := TILE - CELL_INSET
			Geo.box(_board_root, "Cell_%d_%d" % [x, y], Vector3(tile, 0.04, tile), grid_to_world(Vector2(x, y), 0.02), CELL_COLOR)
	var garage: Dictionary = setup["garage"]
	var piece: Dictionary = ContentDB.track_pieces[str(garage["piece"])]
	var at: Array = garage["at"]
	var block := _new_block(piece, "Garage")
	block.fixed = true
	block.p = board.add(piece, Vector2i(int(at[0]), int(at[1])), int(garage["rot"]))
	block.p["fixed"] = true
	BlockBuilder.add_garage(block.node, piece, TILE)
	_settle(block, true)


## 托盘：每种块一个，按原尺寸摆，未旋转，整排居中。
func _build_tray() -> void:
	var ids: Array = setup["tray"]
	var widths: Array[float] = []
	var total := 0.0
	for id: Variant in ids:
		var w := float(TrackKit.local_size(ContentDB.track_pieces[str(id)]).x) * TILE_PX
		widths.append(w)
		total += w
	var x := 720.0 - (total + TRAY_GAP_PX * (ids.size() - 1)) * 0.5
	for i: int in ids.size():
		var item := TrayItem.new()
		item.piece = ContentDB.track_pieces[str(ids[i])]
		item.node = BlockBuilder.build_block(_tray_root, "Tray_%s" % ids[i], item.piece, TILE)
		item.node.position = ground(Vector2(x + widths[i] * 0.5, TRAY_Y_PX))
		tray.append(item)
		x += widths[i] + TRAY_GAP_PX
	var voices: PackedStringArray = []
	for item: TrayItem in tray:
		voices.append(ContentDB.voice(str(item.piece["voice"])))
	VoiceQueue.preload_paths(voices)


## 列车停在车库正中，车头朝出口。
func _build_train() -> void:
	_rails = Geo.group(self, "Rails", _board_origin + Vector3(0.0, BlockBuilder.TRACK_Y, 0.0))
	_rails.scale = Vector3.ONE * BlockBuilder.TRACK_SCALE
	var unit := TILE / BlockBuilder.TRACK_SCALE
	chain = TrackChain.create(board, _grid_center, unit, LOOKAHEAD)
	var garage := blocks[0]
	chain.start(garage.p, 0)
	vehicle = ContentDB.vehicles.get(str(setup["vehicle"]), {})
	var line: Dictionary = ContentDB.lines.get(str(vehicle.get("line_id", "")), {})
	if vehicle.is_empty() or line.is_empty():
		return
	_train = TrainBuilder.build(_rails, vehicle, line, int(setup["cars"]))
	follower = BogieFollower.attach(_train, TrainBuilder.layout(vehicle), TrainBuilder.WHEEL_RADIUS)
	follower.path = chain.path
	var first: Dictionary = chain.segments[0]
	follower.s = float(first["length"]) * 0.5 + follower.spacing * (follower.car_count() - 1) * 0.5
	follower.apply()
	chain.refresh(follower.nose_s())


func _new_block(piece: Dictionary, node_name: String) -> Block:
	var block := Block.new()
	block.piece = piece
	_serial += 1
	block.node = BlockBuilder.build_block(_blocks_root, node_name if node_name == "Garage" else "Block%d" % _serial, piece, TILE)
	blocks.append(block)
	return block


## 块落到它摆放的位置：instant 时直接到位，否则滑过去。转角按 rot 定。
func _settle(block: Block, instant: bool) -> void:
	block.target = grid_to_world(TrackKit.center(block.p))
	if instant:
		block.turn = -PI * 0.5 * int(block.p["rot"])
		block.node.position = block.target
		block.node.rotation.y = block.turn
		return
	_kill_tween(block)
	block.tween = create_tween()
	block.tween.tween_property(block.node, "rotation:y", block.turn, TURN_TIME * 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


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


func _kill_tween(block: Block) -> void:
	if block.tween != null and block.tween.is_valid():
		block.tween.kill()
	block.tween = null


func _hop(node: Node3D) -> void:
	node.scale = Vector3.ONE
	var tween := create_tween()
	tween.tween_property(node, "scale", Vector3.ONE * 1.08, 0.08)
	tween.tween_property(node, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _voice(id: String) -> void:
	VoiceQueue.play(ContentDB.voice(id))


func _play_sfx(key: String) -> void:
	var path := ContentDB.scene_sfx(SCENE_ID, key)
	if not path.is_empty():
		SfxPool.play(path)


func _preload_audio() -> void:
	var voices: PackedStringArray = []
	for id: String in [VOICE_START, VOICE_SWITCH, VOICE_BUSY, VOICE_DEAD_END, VOICE_GO, VOICE_STOP, VOICE_REVERSE]:
		voices.append(ContentDB.voice(id))
	VoiceQueue.preload_paths(voices)
	var scene_row: Dictionary = ContentDB.scenes[SCENE_ID]
	SfxPool.preload_paths(PackedStringArray((scene_row.get("sfx", {}) as Dictionary).values()))


func _drop_node(node: Node3D) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.visible = false
	node.queue_free()
