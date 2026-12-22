extends Node3D

const CAR_SCRIPT = preload("res://scripts/race_car.gd")
var car: RaceCar
var speed_label: Label
var lap_label: Label
var touch_state := {"left": false, "right": false, "throttle": false, "brake": false}
var lap_time := 0.0
var best_lap := 0.0
var checkpoint_count := 0
var last_checkpoint := -1
var track_center := Vector3.ZERO
var camera: Camera3D

func _ready() -> void:
	_build_world()
	_build_track()
	_spawn_car()
	_build_hud()

func _physics_process(delta: float) -> void:
	if car == null:
		return
	car.throttle_input = 1.0 if touch_state.throttle else 0.0
	car.steer_input = (1.0 if touch_state.right else 0.0) - (1.0 if touch_state.left else 0.0)
	car.braking = touch_state.brake
	lap_time += delta
	if speed_label:
		speed_label.text = "%03d KM/H" % int(car.speed_kph)
	if lap_label:
		lap_label.text = "LAP  01   |   %s" % _format_time(lap_time)
	_update_camera(delta)

func _build_world() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.86)
	env.ambient_light_energy = 0.65
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -28, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(360, 260)
	ground.mesh = plane
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.12, 0.28, 0.16)
	grass.roughness = 1.0
	ground.material_override = grass
	ground.position.y = -0.12
	add_child(ground)
	var ground_body := StaticBody3D.new()
	ground_body.name = "GroundCollision"
	var ground_collision := CollisionShape3D.new()
	var ground_shape := WorldBoundaryShape3D.new()
	ground_shape.plane = Plane(Vector3.UP, -0.12)
	ground_collision.shape = ground_shape
	ground_body.add_child(ground_collision)
	add_child(ground_body)

func _build_track() -> void:
	# Oval road generated from a centerline, using a mobile-friendly untextured mesh.
	var road_mesh := ArrayMesh.new()
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var segments := 160
	var half_width := 9.0
	for i in range(segments + 1):
		var angle := TAU * float(i % segments) / float(segments)
		var center := Vector3(cos(angle) * 72.0, 0.02, sin(angle) * 48.0)
		var tangent := Vector3(-sin(angle) * 72.0, 0.0, cos(angle) * 48.0).normalized()
		var side := Vector3(-tangent.z, 0.0, tangent.x)
		vertices.append(center - side * half_width)
		vertices.append(center + side * half_width)
		if i < segments:
			var base := i * 2
			indices.append_array(PackedInt32Array([base, base + 2, base + 1, base + 1, base + 2, base + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	road_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var road := MeshInstance3D.new()
	road.mesh = road_mesh
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color(0.075, 0.082, 0.09)
	asphalt.roughness = 0.92
	road.material_override = asphalt
	add_child(road)
	_add_track_edge(half_width + 0.35, Color(0.86, 0.12, 0.10))
	_add_track_edge(half_width + 0.85, Color(0.92, 0.92, 0.88))
	_add_start_line()
	_add_trackside_markers()

func _add_track_edge(offset: float, color: Color) -> void:
	var mesh := ArrayMesh.new()
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var segments := 160
	for i in range(segments + 1):
		var a := TAU * float(i % segments) / float(segments)
		var c := Vector3(cos(a) * 72.0, 0.045, sin(a) * 48.0)
		var tangent := Vector3(-sin(a) * 72.0, 0, cos(a) * 48.0).normalized()
		var side := Vector3(-tangent.z, 0, tangent.x)
		vertices.append(c + side * (offset - 0.25))
		vertices.append(c + side * (offset + 0.25))
		if i < segments:
			var b := i * 2
			indices.append_array(PackedInt32Array([b, b + 2, b + 1, b + 1, b + 2, b + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var edge := MeshInstance3D.new()
	edge.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	edge.material_override = mat
	add_child(edge)

func _add_start_line() -> void:
	var line := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(18.0, 0.06, 1.2)
	line.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.94, 0.94, 0.92)
	line.material_override = mat
	line.position = Vector3(72, 0.08, 0)
	add_child(line)

func _add_trackside_markers() -> void:
	for i in range(32):
		var a := TAU * float(i) / 32.0
		var marker := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.2, 2.4, 1.2)
		marker.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.16, 0.18, 0.21) if i % 2 == 0 else Color(0.82, 0.82, 0.78)
		marker.material_override = mat
		marker.position = Vector3(cos(a) * 91.0, 1.1, sin(a) * 67.0)
		add_child(marker)

func _spawn_car() -> void:
	car = CAR_SCRIPT.new()
	car.name = "PlayerFormulaCar"
	car.position = Vector3(72, 1.2, -5)
	car.rotation.y = PI
	add_child(car)
	camera = Camera3D.new()
	camera.current = true
	camera.fov = 74.0
	add_child(camera)
	camera.global_position = Vector3(72, 7.5, 8)
	camera.look_at(car.global_position, Vector3.UP)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	speed_label = Label.new()
	speed_label.text = "000 KM/H"
	speed_label.add_theme_font_size_override("font_size", 34)
	speed_label.position = Vector2(28, 24)
	root.add_child(speed_label)
	lap_label = Label.new()
	lap_label.text = "LAP  01   |   00:00.000"
	lap_label.add_theme_font_size_override("font_size", 22)
	lap_label.position = Vector2(28, 68)
	root.add_child(lap_label)
	_make_hold_button(root, "LEFT", Vector2(28, -112), Vector2(104, 76), "left")
	_make_hold_button(root, "RIGHT", Vector2(144, -112), Vector2(104, 76), "right")
	_make_hold_button(root, "BRAKE", Vector2(-264, -112), Vector2(104, 76), "brake")
	_make_hold_button(root, "ACCEL", Vector2(-144, -112), Vector2(116, 76), "throttle")

func _make_hold_button(parent: Control, caption: String, offset: Vector2, size: Vector2, key: String) -> void:
	var button := Button.new()
	button.text = caption
	button.size = size
	var screen_size := get_viewport().get_visible_rect().size
	var button_x := offset.x if key == "left" or key == "right" else screen_size.x + offset.x
	button.position = Vector2(button_x, screen_size.y + offset.y)
	button.add_theme_font_size_override("font_size", 19)
	button.modulate = Color(1, 1, 1, 0.88)
	parent.add_child(button)
	button.button_down.connect(func(): touch_state[key] = true)
	button.button_up.connect(func(): touch_state[key] = false)

func _update_camera(delta: float) -> void:
	var behind := car.global_position + car.global_basis * Vector3(0, 5.5, 12.5)
	camera.global_position = camera.global_position.lerp(behind, clampf(delta * 4.0, 0.0, 1.0))
	camera.look_at(car.global_position + Vector3(0, 1.0, 0), Vector3.UP)

func _format_time(seconds: float) -> String:
	var minutes := int(seconds / 60.0)
	var secs := fmod(seconds, 60.0)
	return "%02d:%06.3f" % [minutes, secs]
