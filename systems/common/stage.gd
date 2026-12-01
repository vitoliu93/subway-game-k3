class_name Stage
extends RefCounted
## 场景公共布置：环境光、平行光、正交斜视相机。

const BACKGROUND := Color(0.93, 0.93, 0.9)
const CAMERA_DISTANCE := 40.0


static func add_environment(root: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BACKGROUND
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.55
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	root.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 40.0, 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)


static func add_camera(root: Node3D, target: Vector3, size: float, pitch_deg: float, yaw_deg: float) -> Camera3D:
	var pivot := Node3D.new()
	pivot.name = "CameraPivot"
	pivot.position = target
	pivot.rotation_degrees = Vector3(pitch_deg, yaw_deg, 0.0)
	root.add_child(pivot)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = size
	camera.far = CAMERA_DISTANCE * 3.0
	camera.position = Vector3(0.0, 0.0, CAMERA_DISTANCE)
	pivot.add_child(camera)
	camera.make_current()
	return camera
