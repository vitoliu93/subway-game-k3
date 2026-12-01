extends GutTest

const OWN_LOG := "user://test_playlog_own.csv"

var _saved_path := ""
var _saved_changer: Callable
var _saved_current := ""


func before_each() -> void:
	_saved_path = PlayLog.path
	_saved_changer = Nav.changer
	_saved_current = Nav.current
	PlayLog.path = OWN_LOG
	PlayLog.clear(OWN_LOG)
	Nav.changer = func(_p: String) -> void: pass


func after_each() -> void:
	PlayLog.clear(OWN_LOG)
	PlayLog.clear(OWN_LOG + ".old")
	PlayLog.path = _saved_path
	Nav.changer = _saved_changer
	Nav.current = _saved_current


func test_tests_never_write_the_real_log() -> void:
	assert_ne(_saved_path, PlayLog.LOG_PATH)


func test_event_round_trips_and_cleans_separators() -> void:
	PlayLog.event("platform", "page", {"page": 2, "note": "a,b;c"})
	var lines := FileAccess.get_file_as_string(OWN_LOG).strip_edges().split("\n")
	assert_eq(lines[0], PlayLog.CSV_HEADER)
	assert_eq(lines[1].split(",").size(), 4)
	var rows := PlayLog.read(OWN_LOG)
	assert_eq(rows.size(), 1)
	assert_eq(rows[0]["scene"], "platform")
	assert_eq(rows[0]["detail"], {"page": "2", "note": "a b c"})
	assert_eq(PlayLog.last("page")["scene"], "platform")
	assert_true(PlayLog.last("enter").is_empty())


func test_old_header_is_moved_aside() -> void:
	var file := FileAccess.open(OWN_LOG, FileAccess.WRITE)
	file.store_line("time,what")
	file.store_line("1,x")
	file.close()
	PlayLog.event("hub", "enter")
	assert_true(FileAccess.file_exists(OWN_LOG + ".old"))
	assert_eq(PlayLog.read(OWN_LOG).size(), 1)


func test_nav_logs_enter_and_leave_with_seconds() -> void:
	var now := [10000]
	var saved_clock := Nav.clock
	Nav.clock = func() -> int: return now[0]
	Nav.current = ""
	Nav.boot("hub")
	Nav.boot("hub")
	now[0] += 4500
	assert_true(Nav.go("museum"))
	Nav.clock = saved_clock
	var events: Array = PlayLog.read(OWN_LOG).map(func(r: Dictionary) -> String: return "%s:%s" % [r["event"], r["scene"]])
	assert_eq(events, ["app_start:", "enter:hub", "leave:hub", "enter:museum"])
	assert_eq(PlayLog.last("leave")["detail"], {"secs": "4.5", "to": "museum"})
	assert_eq(PlayLog.last("enter")["detail"], {"from": "hub"})
	assert_true(PlayLog.read(OWN_LOG)[0]["detail"].has("latency_ms"))


func test_scene_of_walks_up_to_the_scene_file() -> void:
	var scene := (load("res://scenes/parent/parent.tscn") as PackedScene).instantiate()
	var child := Node.new()
	var grandchild := Node.new()
	scene.add_child(child)
	child.add_child(grandchild)
	assert_eq(PlayLog.scene_of(grandchild), "parent")
	var loose := Node.new()
	assert_eq(PlayLog.scene_of(loose), "")
	loose.free()
	scene.free()
