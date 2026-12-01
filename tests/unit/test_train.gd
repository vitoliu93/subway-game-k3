extends GutTest

const ContentDBScript := preload("res://autoload/ContentDB.gd")
const FIXTURE_DIR := "res://tests/fixtures/content"
const MAX_TRIANGLES := 3000
const MIN_TRIANGLES := 500
const V1_COUNT := 10


func _build(vehicle: Dictionary, single := false) -> Node3D:
	var root := Node3D.new()
	add_child_autofree(root)
	var line: Dictionary = ContentDB.lines[str(vehicle["line_id"])]
	if single:
		TrainBuilder.build_single_car(root, vehicle, line)
	else:
		TrainBuilder.build(root, vehicle, line)
	return root


func _door_count(car: Node) -> int:
	var count := 0
	for child: Node in car.get_children():
		if child.name.begins_with("Door"):
			count += 1
	return count


func test_v1_has_ten_vehicles() -> void:
	var v1 := ContentDB.vehicles.values().filter(func(v: Dictionary) -> bool: return v["release"] == "v1")
	assert_eq(v1.size(), V1_COUNT)


func test_every_vehicle_builds_with_its_doors() -> void:
	for vehicle: Dictionary in ContentDB.vehicles.values():
		var id := str(vehicle["id"])
		var train := _build(vehicle).get_node("Train")
		assert_eq(train.get_child_count(), int(vehicle["game_cars"]), id)
		for car: Node in train.get_children():
			assert_eq(_door_count(car), int(vehicle["doors_per_side"]), "%s %s" % [id, car.name])
		for path: String in ["Car1/Head", "Car1/Head/Headlight", "Car1/Wheels", "Car1/Door1", "Car1/Cab", "Car1/Windows", "Car1/Stripe", "Car1/AirCon", "Car1/Coupler", "Car1/Bogies"]:
			assert_true(train.get_node_or_null(path) is Node3D, "%s %s" % [id, path])
		assert_eq(train.has_node("Car1/Pantograph"), vehicle["car_type"] != "APM", id)
		assert_eq(train.has_node("Car1/Head/Driver"), not bool(vehicle["driverless"]), id)


func test_every_vehicle_stays_under_triangle_budget() -> void:
	for vehicle: Dictionary in ContentDB.vehicles.values():
		var count := Geo.triangle_count(_build(vehicle).get_node("Train"))
		assert_between(count, MIN_TRIANGLES, MAX_TRIANGLES - 1, str(vehicle["id"]))


func test_single_car_has_only_head_car() -> void:
	var vehicle: Dictionary = ContentDB.vehicles["sh_14A01"]
	var train := _build(vehicle, true).get_node("Train")
	assert_eq(train.get_child_count(), 1)
	assert_true(train.has_node("Car1/Head"))


func test_layout_spreads_doors_without_overlap() -> void:
	for vehicle: Dictionary in ContentDB.vehicles.values():
		var info := TrainBuilder.layout(vehicle)
		var offsets := info.door_offsets
		assert_eq(offsets.size(), int(vehicle["doors_per_side"]))
		assert_almost_eq(offsets[0], -offsets[offsets.size() - 1], 0.001, str(vehicle["id"]))
		var open_half := info.door_panel * 0.5 + info.door_slide + info.door_panel * 0.5
		assert_lt(open_half, info.car_length * 0.5 - absf(offsets[offsets.size() - 1]), str(vehicle["id"]))
		for i: int in offsets.size() - 1:
			assert_gt(offsets[i + 1] - offsets[i], open_half * 2.0, "%s door %d" % [vehicle["id"], i])


func test_animations_target_existing_nodes() -> void:
	for vehicle: Dictionary in ContentDB.vehicles.values():
		var root := _build(vehicle)
		TrainBuilder.add_animations(root, root.get_node("Train") as Node3D, vehicle)
		for player: Node in root.find_children("Anim_*", "AnimationPlayer", false, false):
			var anim := (player as AnimationPlayer).get_animation(player.name.trim_prefix("Anim_"))
			for track: int in anim.get_track_count():
				var path := anim.track_get_path(track)
				var node_path := NodePath(String(path).get_slice(":", 0))
				assert_not_null(root.get_node_or_null(node_path), "%s %s" % [vehicle["id"], path])


func test_hotspots_for_merges_scene_and_set() -> void:
	var db: Node = autofree(ContentDBScript.new())
	assert_true(db.load_dir(FIXTURE_DIR), str(db.errors))
	var ids := func(rows: Array[Dictionary]) -> Array: return rows.map(func(r: Dictionary) -> String: return str(r["id"]))
	assert_eq(ids.call(db.hotspots_for("train_explode", "")), ["pantograph"])
	assert_eq(ids.call(db.hotspots_for("train_explode", "metro_a_type")), ["pantograph", "coupler"])
	assert_eq(ids.call(db.hotspots_for("train_explode", "metro_c_type")), ["pantograph"])
	assert_eq(ids.call(db.hotspots_for("platform", "metro_a_type")), ["coupler"])
	assert_eq(db.hotspots_in_scene("train_explode").size(), 1)


## 拆解列车的每扇车门都绑成「车门」；站台远景只绑 Door1，不受影响。
func test_hotspot_also_only_where_scene_asks() -> void:
	var door_row := func(scene_id: String) -> Dictionary:
		for row: Dictionary in ContentDB.hotspots_for(scene_id, ContentDB.scene_hotspot_set(scene_id)):
			if row["id"] == "door":
				return row
		return {}
	assert_eq(str(door_row.call("train_explode").get("also", "")), "Train/Car*/Door*")
	assert_false((door_row.call("platform") as Dictionary).has("also"))
	assert_false((ContentDB.hotspots["door"] as Dictionary).has("also"), "shared row is not changed")


func test_scene_hotspot_set_follows_vehicle() -> void:
	assert_eq(ContentDB.scene_hotspot_set("platform"), "metro")
	assert_eq(ContentDB.scene_hotspot_set("hub"), "")
