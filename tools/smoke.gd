extends SceneTree
## 整机冒烟：从主场景启动，用 Input.parse_input_event 注入真实触摸，走完各场景的输入链。
## 用法：godot --path . --resolution 720x540 -s tools/smoke.gd
## 不能加 --headless：headless 用空渲染器，截不出图。窗口要小于 1440×1080，坐标换算才测得到。
##
## 坐标：parse_input_event 注入的触摸坐标是窗口像素。根视口按拉伸变换 root.get_final_transform()
## 把它换成 1440×1080 画面坐标，再分发给 _input / _unhandled_input。所以脚本里的目标点都按画面坐标算，
## 注入前换成窗口坐标。720×540 窗口里画面点 (720, 540) 对应窗口点 (360, 270)。
##
## 本文件只装错误钩子和超时看门狗。-s 脚本在自动加载之前编译，引用不到 SaveStore、Nav 等名字，
## 所以具体步骤放在 tools/smoke_driver.gd，等自动加载就绪后再加载。
## 存档改用测试专用文件（内容范围设为全部），触点日志改写测试专用文件，不碰真实存档和日志。
## 截图存到 tmp/screenshots/smoke/。任何断言失败、脚本错误或超时都以非零退出码结束。

## 执行体和本文件放在同一目录。用导出的 pck 跑时（pck 里没有 tools/），本文件按绝对路径传给 -s，执行体也按绝对路径找。
const DRIVER := "smoke_driver.gd"
const TIME_LIMIT_S := 240.0


class ErrorCatcher extends Logger:
	var script_errors := 0
	var other_errors := 0
	var lines: PackedStringArray = []
	var _mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		_mutex.lock()
		if error_type == ERROR_TYPE_SCRIPT:
			script_errors += 1
		else:
			other_errors += 1
		lines.append("%s %s (%s:%d %s)" % [code, rationale, file, line, function])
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
	driver.name = "SmokeDriver"
	root.add_child(driver)
	driver.connect("finished", _finish)
	driver.call("run")


func _process(_delta: float) -> bool:
	if _done:
		return false
	if _catcher.script_errors > 0:
		_finish(PackedStringArray(["script error"]))
	elif float(Time.get_ticks_msec() - _started_ms) / 1000.0 > TIME_LIMIT_S:
		_finish(PackedStringArray(["time limit %.0f s" % TIME_LIMIT_S]))
	return false


func _finish(failures: PackedStringArray) -> void:
	if _done:
		return
	_done = true
	if not _catcher.lines.is_empty():
		print("errors: %d script, %d other" % [_catcher.script_errors, _catcher.other_errors])
		for line: String in _catcher.lines:
			print("  ", line)
	if _catcher.script_errors > 0 and not failures.has("script error"):
		failures.append("script error")
	if failures.is_empty():
		print("smoke: all passed")
		quit(0)
		return
	print("smoke: %d failed" % failures.size())
	for f: String in failures:
		print("  FAIL ", f)
	quit(1)
