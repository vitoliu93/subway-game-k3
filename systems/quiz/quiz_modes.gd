class_name QuizModes
extends Node
## 场景的模式切换：探索（默认）、找一找、小任务。按 scenes.json 的 modes 建按钮和 Runner。
## 小任务可以有几个（scenes.json 的 tasks），每个一个按钮和一个 TaskRunner，task_index 是当前这个。
## 按钮在左下角从左往右排，按下进入模式并播 mode_<id>；再按一次回到探索。所有模式互斥。
## 模式期间 TapRouter.quiet 为 true，点到的东西由 Runner 决定播什么；回到探索后层级轮换照常。

enum Mode { EXPLORE, QUIZ, TASK }

const MARGIN := 80.0
const GAP := 40.0
const VOICE_PREFIX := "mode_"
const EXPLORE_VOICE := "mode_explore"
const FOUND_VOICES: Array[String] = ["quiz_found_1", "quiz_found_2", "quiz_found_3"]
const DONE_SUFFIX := "_done"
const CHEER_SFX := "cheer"

var mode := Mode.EXPLORE
var celebration: Celebration
var ring: HintRing
var quiz: QuizRunner
## 第一个小任务和它的按钮（旧接口）。
var task: TaskRunner
var quiz_button: ModeButton
var task_button: ModeButton
var tasks: Array[TaskRunner] = []
var task_buttons: Array[ModeButton] = []
var task_index := 0

var _router: TapRouter


## anchor 是第一个按钮的圆心；不给时放左下角。task_actor 为小任务执行动作的场景，没有小任务时不用给。
static func attach(scene_root: Node, router: TapRouter, scene_id: String, anchor := Vector2.INF, task_actor: Object = null) -> QuizModes:
	var modes := QuizModes.new()
	modes.name = "QuizModes"
	scene_root.add_child(modes)
	modes._build(scene_root, router, scene_id, anchor, task_actor)
	return modes


func _build(scene_root: Node, router: TapRouter, scene_id: String, anchor: Vector2, task_actor: Object) -> void:
	_router = router
	var kinds := ContentDB.scene_modes(scene_id)
	celebration = Celebration.attach(scene_root, ContentDB.scene_sfx(scene_id, CHEER_SFX))
	ring = HintRing.attach(scene_root, router)
	var at := anchor
	if at == Vector2.INF:
		var view := get_viewport().get_visible_rect().size
		at = Vector2(MARGIN + ModeButton.HIT_RADIUS, view.y - MARGIN - ModeButton.HIT_RADIUS)
	var voices: PackedStringArray = [ContentDB.voice(EXPLORE_VOICE)]
	if kinds.has("quiz"):
		quiz = QuizRunner.new()
		quiz.name = "QuizRunner"
		add_child(quiz)
		var found: PackedStringArray = []
		for id: String in FOUND_VOICES:
			found.append(ContentDB.voice(id))
		quiz.setup(scene_root, router, celebration, ring, found)
		quiz_button = ModeButton.attach(scene_root, ModeButton.Icon.QUIZ, at)
		quiz_button.pressed.connect(toggle.bind(Mode.QUIZ))
		voices.append(ContentDB.voice(VOICE_PREFIX + "quiz"))
		at.x += ModeButton.DIAMETER + GAP
	if kinds.has("task") and task_actor != null:
		for row: Dictionary in ContentDB.tasks(scene_id):
			var i := tasks.size()
			var id := str(row["id"])
			var runner := TaskRunner.new()
			runner.name = "TaskRunner" if i == 0 else "TaskRunner_" + id
			add_child(runner)
			runner.setup(router, task_actor, celebration, ring, row, ContentDB.voice(id + DONE_SUFFIX))
			runner.finished.connect(set_mode.bind(Mode.EXPLORE, false))
			var button := ModeButton.attach(scene_root, ModeButton.TASK_ICONS[str(row["icon"])], at)
			button.pressed.connect(toggle.bind(Mode.TASK, i))
			tasks.append(runner)
			task_buttons.append(button)
			voices.append(ContentDB.voice(VOICE_PREFIX + id))
			at.x += ModeButton.DIAMETER + GAP
		if not tasks.is_empty():
			task = tasks[0]
			task_button = task_buttons[0]
	VoiceQueue.preload_paths(voices)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if quiz != null:
		quiz.advance(delta)
	for runner: TaskRunner in tasks:
		runner.advance(delta)


func buttons() -> Array[ModeButton]:
	var result: Array[ModeButton] = []
	if quiz_button != null:
		result.append(quiz_button)
	result.append_array(task_buttons)
	return result


## 当前在跑的小任务；不在小任务模式时为 null。
func active_task() -> TaskRunner:
	return tasks[task_index] if mode == Mode.TASK and task_index < tasks.size() else null


## 按下模式按钮：已在这个模式（同一个小任务）就回到探索，否则进入。
func toggle(next: Mode, index := 0) -> void:
	var same := mode == next and (next != Mode.TASK or task_index == index)
	set_mode(Mode.EXPLORE if same else next, true, index)


func set_mode(next: Mode, speak := true, index := 0) -> void:
	if quiz != null:
		quiz.stop()
	for runner: TaskRunner in tasks:
		runner.stop()
	ring.clear()
	mode = next
	task_index = index if next == Mode.TASK else 0
	_router.quiet = next != Mode.EXPLORE
	if quiz_button != null:
		quiz_button.active = next == Mode.QUIZ
	for i: int in task_buttons.size():
		task_buttons[i].active = next == Mode.TASK and i == task_index
	match next:
		Mode.QUIZ:
			quiz.start()
		Mode.TASK:
			tasks[task_index].start()
	if speak:
		var key := EXPLORE_VOICE
		if next == Mode.QUIZ:
			key = VOICE_PREFIX + "quiz"
		elif next == Mode.TASK:
			key = VOICE_PREFIX + tasks[task_index].task_id
		VoiceQueue.play(ContentDB.voice(key))
