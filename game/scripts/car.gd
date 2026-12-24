class_name Car
extends Node3D
## One formula car: tyre, engine and aero model on a flat circuit, plus its visuals.

const GEAR_TOP: Array[float] = [25.0, 36.0, 47.0, 57.0, 67.0, 77.0, 87.0, 101.0] # m/s
const G := 9.81

var track: Track
var driver := "PLAYER"
var team_color := Color.WHITE
var is_player := false
var skill := 0.92

# inputs, set by the player or the AI every physics frame
var throttle := 0.0
var brake := 0.0
var steer := 0.0 # positive turns right

var velocity := Vector3.ZERO
var yaw := 0.0
var wheel_angle := 0.0
var speed := 0.0 # forward speed, m/s
var slide := 0.0 # sideways speed, m/s
var gear := 1
var rpm := 4000.0
var impact := 0.0
var off_track := false

var index := -1
var s := 0.0
var lateral := 0.0
var lap := 0
var finished := false
var finish_time := 0.0
var lap_start := 0.0
var last_lap := 0.0
var best_lap := 0.0
var lane := 0.0

# circuit surface and the workshop's upgrades
var surface := 1.0
var power := 1.0
var aero := 1.0
var tyres := 1.0
var brakes := 1.0

var _wheels: Array[Node3D] = []
var _spins: Array[Node3D] = []
var _steering_wheel: Node3D
var _body: Node3D
var _base_yaw: Array[float] = []
var _steering_base := Basis()
var _roll := 0.0
var _pitch := 0.0
var _last_speed := 0.0

## Tyres arrive from the model as flat grey plastic; anything dull on a wheel is rubber.
static func is_rubber(mesh_node: Node, material: BaseMaterial3D) -> bool:
	var on_wheel := false
	var node := mesh_node
	while node:
		if String(node.name).begins_with("wheel_"):
			on_wheel = true
		node = node.get_parent()
	var c := material.albedo_color
	return on_wheel and material.metallic < 0.5 and maxf(c.r, maxf(c.g, c.b)) < 0.55

static func make_rubber(material: BaseMaterial3D) -> void:
	material.albedo_color = Color(0.018, 0.018, 0.02)
	material.roughness = 0.82
	material.metallic = 0.0
	material.metallic_specular = 0.25

func setup_visual(model: PackedScene, accent: Color) -> void:
	if _body:
		_body.free()
		_wheels.clear()
		_spins.clear()
		_base_yaw.clear()
	_body = model.instantiate()
	add_child(_body)
	var paints := {"paint_primary": team_color, "paint_secondary": accent, "paint_accent": accent.lightened(0.25)}
	var cache := {}
	for mesh_node: MeshInstance3D in _body.find_children("*", "MeshInstance3D", true, false):
		for i in mesh_node.mesh.get_surface_count():
			var source := mesh_node.mesh.surface_get_material(i) as BaseMaterial3D
			if source == null:
				continue
			for key: String in paints:
				if source.resource_name.begins_with(key):
					if not cache.has(source.resource_name):
						var copy := source.duplicate() as BaseMaterial3D
						copy.albedo_color = paints[key]
						# lacquered carbon: a sharp clear coat over the colour
						copy.clearcoat_enabled = true
						copy.clearcoat = 1.0
						copy.clearcoat_roughness = 0.04
						copy.metallic = 0.35
						copy.roughness = 0.32
						cache[source.resource_name] = copy
					mesh_node.set_surface_override_material(i, cache[source.resource_name])
			if mesh_node.get_surface_override_material(i) == null and is_rubber(mesh_node, source):
				if not cache.has(source.resource_name):
					var tyre := source.duplicate() as BaseMaterial3D
					make_rubber(tyre)
					cache[source.resource_name] = tyre
				mesh_node.set_surface_override_material(i, cache[source.resource_name])
	for name: String in ["wheel_FL", "wheel_FR", "wheel_RL", "wheel_RR"]:
		var hub := _body.find_child(name, true, false) as Node3D
		if hub:
			_wheels.append(hub)
			_base_yaw.append(hub.rotation.y)
			_spins.append(hub.get_child(0) as Node3D)
	_steering_wheel = _body.find_child("steering_wheel", true, false) as Node3D
	if _steering_wheel:
		_steering_base = _steering_wheel.basis

func place(distance: float, offset: float) -> void:
	position = track.point_at(distance, offset)
	var i := track.index_at(distance)
	yaw = atan2(track.tan[i].x, track.tan[i].z)
	rotation.y = yaw
	index = i
	s = fposmod(distance, track.length)
	lateral = offset
	lane = offset
	velocity = Vector3.ZERO

func forward() -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))

func drive(dt: float) -> void:
	var fwd := forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var v := velocity.dot(fwd)
	off_track = absf(lateral) > track.half_width + track.kerb + 0.3
	var mu := 0.55 if off_track else 1.0
	var grip := mu * surface * tyres * minf(G * 1.75 + 0.0046 * aero * v * v, 48.0 * aero)

	# engine, brakes, drag
	var accel := 0.0
	var reversing := brake > 0.5 and v < 0.6 and throttle < 0.1
	if reversing:
		accel = -6.0 if v > -10.0 else 0.0
	else:
		if throttle > 0.0:
			accel += throttle * minf(mu * surface * (13.0 + 0.0016 * v * v), 760000.0 * power / (800.0 * maxf(v, 14.0)))
		if brake > 0.0 and v > 0.0:
			accel -= brake * mu * surface * brakes * minf(27.0 + 0.0042 * v * v, 49.0)
	accel -= signf(v) * (0.00092 * v * v + 0.35 + (7.0 if off_track and absf(v) > 18.0 else 0.0))
	var next := v + accel * dt
	if brake > 0.0 and not reversing and v > 0.0 and next < 0.0:
		next = 0.0
	if absf(next) < 0.1 and throttle <= 0.0 and not reversing:
		next = 0.0

	# steering: the tyres limit how fast the car can turn at this speed
	wheel_angle = move_toward(wheel_angle, steer, dt * 4.5)
	var used := clampf(absf(accel) / 49.0, 0.0, 1.0)
	var lateral_grip := grip * sqrt(1.0 - 0.55 * used * used)
	var max_rate := minf(2.3, lateral_grip * 1.04 / maxf(absf(next), 1.0))
	var rate := wheel_angle * max_rate * clampf(absf(next) / 6.0, 0.0, 1.0) * signf(next)
	var side_speed := velocity.dot(right)
	yaw -= rate * dt
	var new_fwd := forward()
	var new_right := Vector3(-new_fwd.z, 0.0, new_fwd.x)
	var world := fwd * next + right * side_speed
	var along := world.dot(new_fwd)
	slide = move_toward(world.dot(new_right), 0.0, lateral_grip * dt)
	velocity = new_fwd * along + new_right * slide
	position += velocity * dt
	speed = along

	var found := track.locate(position, index)
	index = found.index
	var old_s := s
	s = found.s
	lateral = found.lateral
	if old_s > track.length * 0.75 and s < track.length * 0.25:
		lap += 1
	elif old_s < track.length * 0.25 and s > track.length * 0.75:
		lap -= 1

	# barriers
	impact = move_toward(impact, 0.0, dt * 3.0)
	var limit := track.wall_at - 1.1
	if absf(lateral) > limit:
		var out := track.side[index] * signf(lateral)
		position -= out * (absf(lateral) - limit)
		var into := velocity.dot(out)
		if into > 0.0:
			velocity -= out * into * 1.3
			velocity *= clampf(1.0 - into * 0.012, 0.55, 0.98)
			impact = maxf(impact, clampf(into / 14.0, 0.0, 1.0))
			# turn the nose back along the barrier
			var tangent := track.tan[index]
			if tangent.dot(forward()) < 0.0:
				tangent = -tangent
			yaw = lerp_angle(yaw, atan2(tangent.x, tangent.z), clampf(dt * 5.0, 0.0, 1.0))
		lateral = limit * signf(lateral)
	_gearbox(dt)

func _gearbox(dt: float) -> void:
	var v := absf(speed)
	if gear < GEAR_TOP.size() and v > GEAR_TOP[gear - 1] * 0.985:
		gear += 1
	elif gear > 1 and v < GEAR_TOP[gear - 2] * 0.86:
		gear -= 1
	var target := clampf(12300.0 * v / GEAR_TOP[gear - 1], 4000.0, 12500.0)
	if v < 12.0:
		target = maxf(target, 4000.0 + throttle * 5000.0 * (1.0 - v / 12.0))
	rpm = lerpf(rpm, target, clampf(dt * 16.0, 0.0, 1.0))

func animate(dt: float) -> void:
	rotation.y = yaw
	if _body == null:
		return
	var accel := (speed - _last_speed) / maxf(dt, 0.001)
	_last_speed = speed
	_roll = lerpf(_roll, clampf(-wheel_angle * speed * 0.00035, -0.025, 0.025), clampf(dt * 8.0, 0.0, 1.0))
	_pitch = lerpf(_pitch, clampf(-accel * 0.0004, -0.012, 0.018), clampf(dt * 8.0, 0.0, 1.0))
	_body.rotation = Vector3(_pitch, 0.0, _roll)
	for k in _wheels.size():
		var mirrored := absf(_base_yaw[k]) > 1.0
		_spins[k].rotate_x((-1.0 if mirrored else 1.0) * speed * dt / 0.36)
		if k < 2:
			_wheels[k].rotation.y = _base_yaw[k] - wheel_angle * 0.32
	if _steering_wheel:
		_steering_wheel.basis = _steering_base * Basis(Vector3(0, 0, 1), wheel_angle * 1.6)
