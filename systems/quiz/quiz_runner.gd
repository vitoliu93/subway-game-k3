class_name QuizRunner
extends Node
## 找一找：语音提问「车门在哪里？」，等孩子点。题目是热点行的 quiz（{ voice }）。
## 只出当前点得到的目标：场景的 can_ask 放行、热点在屏幕安全区里、点它的中心点到的是它自己。
## can_ask 只管选题；问出去的题只要目标还点得到就保留。
## 点对：目标弹跳、庆祝、「找到啦」，过一会儿出下一题。点错：播被点物体第 1 层，问题保留，2 秒后重问；
## 连错 3 次，目标闪一下。目标中途点不到了（列车开出画面、翻页）就换一题。时间全部走 advance。

signal asked(id: String)
signal found(id: String)
signal hinted(id: String)

enum State { IDLE, WAITING, ASKING, CELEBRATING }

const FIRST_DELAY := 1.6
const NEXT_DELAY := 1.8
const RETRY_DELAY := 0.5
const REPEAT_DELAY := 2.0
const HINT_AFTER := 3
const FOUND_SCALE := 1.35
const EDGE_MARGIN := 80.0

## (id: String) -> bool。场景决定此刻能不能问这个目标。
var can_ask: Callable = func(_id: String) -> bool: return true
## (candidates: PackedStringArray) -> String。测试里替换成固定选择。
var chooser: Callable = func(ids: PackedStringArray) -> String: return ids[randi() % ids.size()]
var state := State.IDLE
var target_id := ""
var misses := 0
## 这一题点了几次（含答对那次），事件日志用。
var taps := 0

var _scene_root: Node
var _router: TapRouter
var _celebration: Celebration
var _ring: HintRing
var _found_voices: PackedStringArray = []
var _wait := 0.0
var _repeat := -1.0


func setup(scene_root: Node, router: TapRouter, celebration: Celebration, ring: HintRing, found_voices: PackedStringArray) -> void:
	_scene_root = scene_root
	_router = router
	_celebration = celebration
	_ring = ring
	_found_voices = found_voices
	VoiceQueue.preload_paths(found_voices)
	_router.hotspot_tapped.connect(_on_tapped)


func start() -> void:
	target_id = ""
	misses = 0
	_repeat = -1.0
	_wait = FIRST_DELAY
	state = State.WAITING
	_preload_questions()


func stop() -> void:
	state = State.IDLE
	target_id = ""
	misses = 0
	_repeat = -1.0
	_ring.clear()


func question_voice(id: String) -> String:
	var quiz: Dictionary = _router.row(id).get("quiz", {})
	return str(quiz.get("voice", ""))


## 此刻能出的题。
func candidates() -> PackedStringArray:
	var result: PackedStringArray = []
	for id: String in _router.bound_ids():
		if not question_voice(id).is_empty() and can_ask.call(id) and reachable(id):
			result.append(id)
	return result


func reachable(id: String) -> bool:
	var pos := _router.aim(id)
	var view := _router.get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2.ONE * EDGE_MARGIN, view - Vector2.ONE * EDGE_MARGIN * 2.0)
	return pos != Vector2.INF and safe.has_point(pos)


func advance(delta: float) -> void:
	match state:
		State.WAITING, State.CELEBRATING:
			_wait -= delta
			if _wait <= 0.0:
				ask_next()
		State.ASKING:
			if not reachable(target_id):
				_ring.clear()
				target_id = ""
				state = State.WAITING
				_wait = RETRY_DELAY
				return
			if _repeat >= 0.0:
				_repeat -= delta
				if _repeat < 0.0:
					VoiceQueue.play(question_voice(target_id))


## 出下一题，尽量不和上一题相同。没有能出的题时过一会儿再试。
func ask_next() -> void:
	var ids := candidates()
	if ids.size() > 1 and ids.has(target_id):
		ids.remove_at(ids.find(target_id))
	if ids.is_empty():
		state = State.WAITING
		_wait = RETRY_DELAY
		return
	target_id = chooser.call(ids)
	misses = 0
	taps = 0
	_repeat = -1.0
	state = State.ASKING
	VoiceQueue.play(question_voice(target_id))
	asked.emit(target_id)


## 同一个问句算同一个答案（图鉴里同一条线路的车都算对）。
func is_answer(id: String) -> bool:
	return id == target_id or question_voice(id) == question_voice(target_id)


func _on_tapped(id: String, _layer: int) -> void:
	match state:
		State.ASKING:
			taps += 1
			if is_answer(id):
				_on_found(id)
			else:
				_on_wrong(id)
		State.WAITING:
			_play_name(id)


func _on_found(id: String) -> void:
	var hotspot := _router.hotspot(id)
	hotspot.play_feedback(FOUND_SCALE)
	var camera := _router.get_viewport().get_camera_3d()
	_celebration.play(camera.unproject_position(hotspot.center()))
	if not _found_voices.is_empty():
		VoiceQueue.play(_found_voices[randi() % _found_voices.size()])
	_ring.clear()
	_repeat = -1.0
	state = State.CELEBRATING
	_wait = NEXT_DELAY
	PlayLog.event(PlayLog.scene_of(_router), "quiz_found", {"target": target_id, "taps": taps})
	found.emit(id)


func _on_wrong(id: String) -> void:
	_play_name(id)
	_repeat = REPEAT_DELAY
	misses += 1
	if misses < HINT_AFTER:
		return
	misses = 0
	var hotspot := _router.hotspot(target_id)
	if hotspot != null:
		hotspot.flash()
	_ring.flash(target_id)
	hinted.emit(target_id)


func _play_name(id: String) -> void:
	var layers: Array = _router.row(id).get("layers", [])
	if not layers.is_empty():
		LayerPlayer.play(_scene_root, layers[0])


func _preload_questions() -> void:
	var voices: PackedStringArray = []
	for id: String in _router.bound_ids():
		var path := question_voice(id)
		if not path.is_empty():
			voices.append(path)
	VoiceQueue.preload_paths(voices)
