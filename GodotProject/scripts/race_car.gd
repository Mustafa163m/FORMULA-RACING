extends RigidBody3D
class_name RaceCar

signal speed_changed(kph: float)

@export var engine_force: float = 18500.0
@export var brake_force: float = 12500.0
@export var steering_strength: float = 5.2
@export var downforce_strength: float = 1.8
@export var max_speed_kph: float = 255.0

var throttle_input: float = 0.0
var steer_input: float = 0.0
var braking: bool = false
var speed_kph: float = 0.0

func _ready() -> void:
	mass = 920.0
	gravity_scale = 1.0
	linear_damp = 0.10
	angular_damp = 2.4
	continuous_cd = true
	can_sleep = false
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.75, 0.65, 4.1)
	collision.shape = shape
	collision.position.y = 0.48
	add_child(collision)
	_build_visual()

func _physics_process(_delta: float) -> void:
	var local_velocity := global_basis.inverse() * linear_velocity
	speed_kph = linear_velocity.length() * 3.6
	var forward_speed := maxf(0.0, -local_velocity.z)
	var reverse_speed := maxf(0.0, local_velocity.z)
	if throttle_input > 0.0 and speed_kph < max_speed_kph:
		apply_central_force(-global_basis.z * engine_force * throttle_input)
	if braking:
		if forward_speed > 1.0:
			apply_central_force(global_basis.z * brake_force)
		else:
			apply_central_force(global_basis.z * engine_force * 0.35)
	if absf(steer_input) > 0.01 and linear_velocity.length() > 1.5:
		var speed_factor := clampf(linear_velocity.length() / 22.0, 0.12, 1.0)
		apply_torque(Vector3.UP * -steer_input * steering_strength * mass * speed_factor)
	if linear_velocity.length() > 5.0:
		apply_central_force(-global_basis.y * linear_velocity.length_squared() * downforce_strength)
	# Reduce lateral sliding gradually while preserving forward momentum.
	var lateral := global_basis.x.dot(linear_velocity)
	apply_central_force(-global_basis.x * lateral * mass * 1.35)
	speed_changed.emit(speed_kph)

func _build_visual() -> void:
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.78, 0.035, 0.045)
	body_mat.metallic = 0.48
	body_mat.roughness = 0.28
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.025, 0.03, 0.04)
	dark_mat.metallic = 0.25
	var carbon_mat := StandardMaterial3D.new()
	carbon_mat.albedo_color = Color(0.09, 0.10, 0.12)
	carbon_mat.metallic = 0.55
	_add_box("MainBody", Vector3(0, 0.52, 0), Vector3(1.45, 0.42, 3.15), body_mat)
	_add_box("Nose", Vector3(0, 0.47, -2.05), Vector3(0.48, 0.22, 1.35), body_mat)
	_add_box("FrontWing", Vector3(0, 0.25, -2.62), Vector3(2.15, 0.12, 0.48), carbon_mat)
	_add_box("RearWing", Vector3(0, 1.05, 1.62), Vector3(1.8, 0.12, 0.48), carbon_mat)
	_add_box("RearWingSupport", Vector3(0, 0.83, 1.58), Vector3(0.12, 0.48, 0.12), carbon_mat)
	_add_box("Cockpit", Vector3(0, 0.88, -0.1), Vector3(0.68, 0.42, 0.92), dark_mat)
	for x in [-0.98, 0.98]:
		for z in [-1.62, 1.38]:
			var wheel := MeshInstance3D.new()
			wheel.name = "Tyre"
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.48 if z > 0 else 0.43
			mesh.bottom_radius = mesh.top_radius
			mesh.height = 0.34
			wheel.mesh = mesh
			wheel.material_override = dark_mat
			wheel.position = Vector3(x, 0.42, z)
			wheel.rotation.z = PI / 2.0
			add_child(wheel)

func _add_box(node_name: String, pos: Vector3, size: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	part.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = material
	part.position = pos
	add_child(part)
