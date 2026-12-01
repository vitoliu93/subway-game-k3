class_name TaskRunner
extends Node
## 小任务：按顺序点完几步（站台是关门、发车、到站、开门）。步骤来自 scenes.json 的 task：{ hotspot, action, voice }。
## 每步播一句提示，要点的东西套一个慢闪光圈。点对：场景执行动作，做完进下一步。
## 点错：目标闪一下；on_wrong 为 name 时报点到的东西的名字，否则重播提示。
## 场景（actor）要提供：task_hold(on, 任务 id) 暂停或恢复自动流程，task_ready(任务 id) 能不能开始，task_do(action)，task_busy() 动作是否还在做。

signal step_started(index: int)
signal finished

enum State { IDLE, WAITING, PROMPT, BUSY }

const FIRST_DELAY := 1.6

var state := State.IDLE
var step := 0
var steps: Array[Dictionary] = []
var task_id := ""
## 点错时报名字（true）还是重播提示（false）。
var say_name_on_wrong := false

var _router: TapRouter
var _actor: Object
var _celebration: Celebration
var _ring: HintRing
var _done_voice := ""
var _wait := 0.0


func setup(router: TapRouter, actor: Object, celebration: Celebration, ring: HintRing, task: Dictionary, done_voice: String) -> void:
	task_id = str(task["id"])
	say_name_on_wrong = str(task.get("on_wrong", "prompt")) == "name"
	var task_steps: Array[Dictionary] = []
	for row: Variant in task.get("steps", []):
		task_steps.append(row as Dictionary)
	_router = router
	_actor = actor
	_celebration = celebration
	_ring = ring
	steps = task_steps
	_done_voice = done_voice
	var voices: PackedStringArray = [done_voice]
	for row: Dictionary in steps:
		voices.append(ContentDB.voice(str(row["voice"])))
	VoiceQueue.preload_paths(voices)
	_router.hotspot_tapped.connect(_on_tapped)


func start() -> void:
	step = 0
	_wait = FIRST_DELAY
	state = State.WAITING
	_actor.task_hold(true, task_id)


func stop() -> void:
	if state == State.IDLE:
		return
	state = State.IDLE
	_ring.clear()
	_actor.task_hold(false, task_id)


func target_id() -> String:
	return str(steps[step]["hotspot"]) if state != State.IDLE and step < steps.size() else ""


func advance(delta: float) -> void:
	match state:
		State.WAITING:
			_wait -= delta
			var ready: bool = step > 0 or _actor.task_ready(task_id)
			if _wait <= 0.0 and ready and _router.hotspot(target_id()) != null:
				_prompt()
		State.BUSY:
			if not _actor.task_busy():
				step += 1
				if step >= steps.size():
					_finish()
				else:
					state = State.WAITING


func _prompt() -> void:
	state = State.PROMPT
	_ring.show_loop(target_id())
	VoiceQueue.play(ContentDB.voice(str(steps[step]["voice"])))
	step_started.emit(step)


func _on_tapped(id: String, _layer: int) -> void:
	if state != State.PROMPT:
		return
	if id == target_id():
		_ring.clear()
		state = State.BUSY
		_actor.task_do(str(steps[step]["action"]))
		return
	var hotspot := _router.hotspot(target_id())
	if hotspot != null:
		hotspot.flash()
	VoiceQueue.play(_name_voice(id) if say_name_on_wrong and _name_voice(id) != "" else ContentDB.voice(str(steps[step]["voice"])))


## 热点第 1 层的台词（名字）；没有时为空。
func _name_voice(id: String) -> String:
	var layers: Array = _router.row(id).get("layers", [])
	return str((layers[0] as Dictionary).get("voice", "")) if not layers.is_empty() else ""


func _finish() -> void:
	var hotspot := _router.hotspot(str(steps[-1]["hotspot"]))
	var camera := _router.get_viewport().get_camera_3d()
	var at := _router.get_viewport().get_visible_rect().size * 0.5
	if hotspot != null and camera != null:
		at = camera.unproject_position(hotspot.center())
	_celebration.play(at)
	VoiceQueue.play(_done_voice)
	stop()
	finished.emit()
