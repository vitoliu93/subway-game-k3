extends SceneTree
## 模拟孩子：乱点、点偏、驾驶四种推法、总答错。设计见 docs/plans/simchild.md。
## 用法：godot --headless --path . -s tools/sim_child.gd [-- random offset drive wrong]
## 本文件只装错误钩子和超时看门狗，步骤在 tools/sim_child_driver.gd（自动加载就绪后才加载，理由同 tools/smoke.gd）。

const DRIVER := "sim_child_driver.gd"
const TIME_LIMIT_S := 600.0


class ErrorCatcher extends Logger:
	var script_errors := 0
	var lines: Array[Dictionary] = []
	## 出错时正在跑的画像和场景，由执行体设置。
	var where := ""
	var _mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		_mutex.lock()
		if error_type == ERROR_TYPE_SCRIPT:
			script_errors += 1
		lines.append({"where": where, "type": ["error", "warning", "script", "shader"][error_type], "line": "%s %s (%s:%d %s)" % [code, rationale, file, line, function]})
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass


var _catcher := ErrorCatcher.new()
var _started_ms := 0
var _done := false


func _initialize() -> void:
	OS.add_logger(_catcher)
	_started_ms = Time.get_ticks_msec()
	_start()


func _start() -> void:
	await process_frame
	var path := (get_script() as Script).resource_path.get_base_dir().path_join(DRIVER)
	var driver := (load(path) as GDScript).new() as Node
	driver.name = "SimChildDriver"
	driver.set("catcher", _catcher)
	root.add_child(driver)
	driver.connect("finished", _finish)
	driver.call("run", OS.get_cmdline_user_args())


func _process(_delta: float) -> bool:
	if not _done and float(Time.get_ticks_msec() - _started_ms) / 1000.0 > TIME_LIMIT_S:
		print("sim: time limit %.0f s, stuck at %s" % [TIME_LIMIT_S, _catcher.where])
		_done = true
		quit(2)
	return false


func _finish(problems: PackedStringArray) -> void:
	if _done:
		return
	_done = true
	if problems.is_empty():
		print("sim: no problems")
		quit(0)
		return
	print("sim: %d problems" % problems.size())
	for p: String in problems:
		print("  PROBLEM ", p)
	quit(1)
