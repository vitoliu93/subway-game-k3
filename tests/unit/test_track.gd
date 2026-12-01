extends GutTest

const SPACING := 4.15
const WHEEL_RADIUS := 0.28
const STOP_TOLERANCE := 0.05
const LOOP_POINTS: Array[Vector3] = [Vector3(-10, 0, -6), Vector3(10, 0, -6), Vector3(10, 0, 6), Vector3(-10, 0, 6)]


func _world() -> Node3D:
	var world := Node3D.new()
	add_child_autofree(world)
	return world


func _line(world: Node3D) -> TrackPath:
	return TrackPath.create(world, "Line", PackedVector3Array([Vector3(30, 0, 0), Vector3(-30, 0, 0)]))


func _loop(world: Node3D) -> TrackPath:
	return TrackPath.create(world, "Loop", PackedVector3Array(LOOP_POINTS), true)


func _train(world: Node3D, track: TrackPath) -> TrainFollower:
	var vehicle: Dictionary = ContentDB.vehicles["sh_01A05"]
	var train := TrainBuilder.build(world, vehicle, ContentDB.lines[str(vehicle["line_id"])])
	return TrainFollower.attach(track, train, SPACING, WHEEL_RADIUS)


func _run(follower: TrainFollower, seconds: float, dt := 1.0 / 60.0) -> void:
	var t := 0.0
	while t < seconds:
		follower.step(dt)
		t += dt


func test_straight_track_length_and_sampling() -> void:
	var track := _line(_world())
	assert_almost_eq(track.length(), 60.0, 0.05)
	assert_almost_eq(track.position_at(10.0), Vector3(20, 0, 0), Vector3.ONE * 0.05)
	assert_almost_eq(track.forward_at(10.0), Vector3(-1, 0, 0), Vector3.ONE * 0.01)
	assert_almost_eq(track.position_at(-5.0), Vector3(30, 0, 0), Vector3.ONE * 0.05)
	assert_almost_eq(track.position_at(100.0), Vector3(-30, 0, 0), Vector3.ONE * 0.05)


func test_loop_is_closed_and_wraps() -> void:
	var track := _loop(_world())
	var total := track.length()
	assert_gt(total, 50.0)
	assert_lt(total, 70.0)
	assert_almost_eq(track.position_at(0.0), LOOP_POINTS[0], Vector3.ONE * 0.05)
	assert_almost_eq(track.position_at(total + 3.0), track.position_at(3.0), Vector3.ONE * 0.01)
	assert_almost_eq(track.position_at(-3.0), track.position_at(total - 3.0), Vector3.ONE * 0.01)


func test_rails_and_sleepers_are_light() -> void:
	var track := _loop(_world())
	assert_lt(Geo.triangle_count(track.get_node("Rails")), 2000)
	var sleepers := (track.get_node("Sleepers") as MultiMeshInstance3D).multimesh
	assert_almost_eq(float(sleepers.instance_count), track.length() / TrackPath.SLEEPER_STEP, 1.0)
	var line := _line(_world())
	assert_eq(Geo.triangle_count(line.get_node("Rails")), 2 * 3 * 2)


func test_car_i_sits_at_s_minus_i_spacing() -> void:
	var world := _world()
	var track := _line(world)
	var follower := _train(world, track)
	follower.s = 30.0
	for i: int in follower.car_count():
		assert_almost_eq(follower.car_progress(i), 30.0 - i * SPACING, 0.0001)
		var car := world.get_node("Train/Car%d" % (i + 1)) as Node3D
		assert_almost_eq(car.global_position, track.position_at(30.0 - i * SPACING), Vector3.ONE * 0.05)
	var head := world.get_node("Train/Car1/Head") as Node3D
	var car1 := world.get_node("Train/Car1") as Node3D
	assert_gt((head.global_position - car1.global_position).dot(track.forward_at(30.0)), 1.0, "head points forward")


func test_loop_wraps_progress() -> void:
	var world := _world()
	var track := _loop(world)
	var follower := _train(world, track)
	var total := track.length()
	follower.s = total + 2.0
	assert_almost_eq(follower.s, 2.0, 0.0001)
	assert_almost_eq(follower.car_progress(1), total + 2.0 - SPACING, 0.0001)
	follower.s = -1.0
	assert_almost_eq(follower.s, total - 1.0, 0.0001)


func test_straight_clamps_whole_train_on_track() -> void:
	var world := _world()
	var track := _line(world)
	var follower := _train(world, track)
	follower.s = -50.0
	assert_almost_eq(follower.s, 2.0 * SPACING, 0.0001)
	assert_almost_eq(follower.car_progress(2), 0.0, 0.0001)
	follower.s = 500.0
	assert_almost_eq(follower.s, track.length(), 0.0001)
	follower.speed = 10.0
	_run(follower, 0.5)
	assert_eq(follower.speed, 0.0, "hitting the end stops the train")


func test_speed_integrates_and_wheels_turn() -> void:
	var world := _world()
	var track := _line(world)
	var follower := _train(world, track)
	follower.s = 10.0
	follower.speed = 4.0
	var wheel := world.get_node("Train/Car2/Wheels/W0") as Node3D
	var before := wheel.rotation.z
	_run(follower, 1.0, 0.01)
	assert_almost_eq(follower.s, 14.0, 0.05)
	assert_ne(wheel.rotation.z, before)


func test_accelerate_reaches_target_speed() -> void:
	var world := _world()
	var follower := _train(world, _line(world))
	follower.accelerate_to(6.0, 3.0)
	_run(follower, 1.0, 0.01)
	assert_almost_eq(follower.speed, 3.0, 0.05)
	_run(follower, 2.0, 0.01)
	assert_almost_eq(follower.speed, 6.0, 0.001)


func test_stop_at_lands_on_target_smoothly() -> void:
	var world := _world()
	var follower := _train(world, _line(world))
	follower.s = 12.0
	follower.speed = 8.0
	watch_signals(follower)
	follower.stop_at(30.0)
	var last := follower.s
	var max_jump := 0.0
	for i: int in 600:
		follower.step(1.0 / 60.0)
		max_jump = maxf(max_jump, follower.s - last)
		assert_true(follower.s >= last - 0.0001, "never rolls back")
		last = follower.s
	assert_almost_eq(follower.s, 30.0, STOP_TOLERANCE)
	assert_eq(follower.speed, 0.0)
	assert_lt(max_jump, 8.0 / 60.0 + 0.01, "no speed jump at brake start")
	assert_signal_emit_count(follower, "arrived", 1)


func test_stop_at_across_loop_seam() -> void:
	var world := _world()
	var track := _loop(world)
	var follower := _train(world, track)
	var total := track.length()
	follower.s = total - 5.0
	follower.speed = 6.0
	follower.stop_at(4.0)
	_run(follower, 10.0)
	assert_almost_eq(follower.s, 4.0, STOP_TOLERANCE)
	assert_almost_eq((world.get_node("Train/Car1") as Node3D).global_position, track.position_at(4.0), Vector3.ONE * 0.05)
