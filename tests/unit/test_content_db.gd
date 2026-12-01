extends GutTest

const ContentDBScript := preload("res://autoload/ContentDB.gd")
const FIXTURE_DIR := "res://tests/fixtures/content"
const LINE_COUNT := 19


func _new_db() -> Node:
	return autofree(ContentDBScript.new())


func test_fixture_loads_every_table() -> void:
	var db := _new_db()
	assert_true(db.load_dir(FIXTURE_DIR), str(db.errors))
	assert_eq(db.lines["sh_L1"]["color"], "#E3002B")
	assert_eq(db.vehicles["sh_01A05"]["line_id"], "sh_L1")
	assert_eq((db.hotspots["pantograph"]["layers"] as Array).size(), 3)
	assert_eq(db.hotspots_in_scene("train_explode").size(), 1)
	assert_eq(db.miss_sfx("train_explode"), PackedStringArray(["sfx/miss_pop.ogg"]))
	assert_eq(db.voice("go_train_explode"), "voice/go_train_explode.ogg")
	assert_eq(db.hub_voice("train_explode"), "voice/go_train_explode.ogg")
	assert_eq(db.voice("nope"), "")


func test_shipped_content_is_clean() -> void:
	var db := _new_db()
	assert_true(db.load_dir(ContentDBScript.CONTENT_DIR), str(db.errors))
	assert_eq(db.lines.size(), LINE_COUNT)
	for line: Dictionary in db.lines.values():
		assert_true(Color.html_is_valid(str(line["color"])), str(line["id"]))


func test_missing_dir_reports_errors() -> void:
	var db := _new_db()
	assert_false(db.load_dir("res://tests/fixtures/does_not_exist"))
	assert_eq(db.errors.size(), 5)


func test_autoload_loaded_content() -> void:
	assert_eq(ContentDB.lines.size(), LINE_COUNT)


func test_voice_lines_point_to_existing_audio() -> void:
	assert_false(ContentDB.voice_lines.is_empty())
	for id: String in ContentDB.voice_lines:
		var path := ContentDB.voice(id)
		assert_true(ResourceLoader.exists("res://assets".path_join(path)), path)


func test_every_hub_entry_has_voice() -> void:
	var entries := ContentDB.hub_entries("v1")
	assert_gt(entries.size(), 0)
	for scene: Dictionary in entries:
		assert_ne(ContentDB.hub_voice(str(scene["id"])), "", str(scene["id"]))


func test_content_range_v2_takes_v1_and_v2() -> void:
	assert_eq(ContentDB.vehicles_up_to("v2").size(), ContentDB.vehicles_in_release("v1").size() + ContentDB.vehicles_in_release("v2").size())
	for scene: Dictionary in ContentDB.hub_entries("v2"):
		assert_ne(str(scene["release"]), "v3", str(scene["id"]))
	assert_gt(ContentDB.hub_entries("").size(), ContentDB.hub_entries("v2").size(), "V3 entry only in full range")
