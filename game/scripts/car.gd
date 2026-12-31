class_name Car
extends Node3D
## One formula car: tyre, engine and aero model on a flat circuit, plus its visuals.

const GEAR_TOP: Array[float] = [25.0, 36.0, 47.0, 57.0, 67.0, 77.0, 87.0, 101.0] # m/s
const G := 9.81

var track: Track
var driver := "PLAYER"
var slot := 0 # which of the eight cars this is, whoever drives it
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
var counted := 1 # the last lap whose time has been taken
var finished := false
var finish_time := 0.0
var lap_start := 0.0
var last_lap := 0.0
var best_lap := 0.0
var lane := 0.0

# handling state
var wet := 0.0
var traction_assist := true
var yaw_rate := 0.0
var load_long := 0.0 # filtered acceleration along the car, m/s², positive speeding up
var load_lat := 0.0 # filtered cornering acceleration, m/s², positive turning right
var tyre_temp := 75.0
var wear := 0.0 # 0 new, 1 worn out
var dirt := 0.0 # grass and gravel stuck to the tyres
var tow := 0.0 # slipstream of the car ahead, 0 to 1
var wheelspin := 0.0
var skid := 0.0 # tyre noise, 0 to 1
var on_kerb := false
var _gas := 0.0
var _pedal := 0.0

# driver character and what the AI is doing right now
var aggression := 0.5
var consistency := 0.9
var ai_side := 0.0
var ai_hold := 0.0
var ai_late := 0.0
var ai_wobble := 0.0
var ai_error := 0.0
var ai_braking := false
var ai_defended := false

# circuit surface and the workshop's upgrades
var surface := 1.0
var power := 1.0
var aero := 1.0
var tyres := 1.0
var brakes := 1.0

var _wheels: Array[Node3D] = []
var _spins: Array[Node3D] = []
var _steering_wheel: Node3D
var _driver: Driver
var _body: Node3D
var _base_yaw: Array[float] = []
var _steering_base := Basis()
var _roll := 0.0
var _pitch := 0.0
var _heave := 0.0
var _spring := Vector3.ZERO # speed of roll, pitch and heave
var _hubs: Array[Vector3] = [] # where each wheel sits at rest
var _lamp: StandardMaterial3D # the red rain light above the diffuser
var _clock := 0.0

static var _nothing: ShaderMaterial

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

## The model's own stand-in driver (a ball on a block) is folded away to nothing:
## Driver replaces it.
static func _hide_placeholder(model: Node3D) -> void:
	if _nothing == null:
		var shader := Shader.new()
		shader.code = "shader_type spatial; render_mode unshaded; void vertex() { VERTEX = vec3(0.0); }"
		_nothing = ShaderMaterial.new()
		_nothing.shader = shader
	for mesh_node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh_node.mesh.get_surface_count():
			var source := mesh_node.mesh.surface_get_material(i)
			if source == null:
				continue
			var kind := source.resource_name
			var placeholder := kind.begins_with("helmet") or kind.begins_with("visor") or kind.begins_with("suit") or kind.begins_with("glove")
			# the stripe on top of the old helmet shares its name with body paint
			if not placeholder and kind == "paint_accent_body":
				var box: AABB = AABB()
				var points: PackedVector3Array = mesh_node.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
				box.position = points[0]
				for p in points:
					box = box.expand(p)
				placeholder = points.size() < 100 and box.size.x * mesh_node.scale.x < 0.3
			if placeholder:
				mesh_node.set_surface_override_material(i, _nothing)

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
		_hubs.clear()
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
						copy.metallic = 0.5
						copy.roughness = 0.2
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
			_hubs.append(hub.position)
			_spins.append(hub.get_child(0) as Node3D)
	_hide_placeholder(_body)
	_add_lamp()
	# Godot's importer renames "steering_wheel" (it reads "_wheel" as a hint),
	# so the wheel is found through its mesh.
	var shell := _body.find_child("steering_wheel_shell", true, false)
	_steering_wheel = shell.get_parent() as Node3D if shell else null
	_driver = null
	if _steering_wheel:
		_steering_base = _steering_wheel.basis
		_driver = Driver.new()
		_steering_wheel.get_parent().add_child(_driver)
		_driver.build(team_color, accent, slot, _steering_wheel)

## The rain light: it glows, flashes while the brakes are on and feeds the bloom.
func _add_lamp() -> void:
	_lamp = StandardMaterial3D.new()
	_lamp.albedo_color = Color(0.35, 0.0, 0.0)
	_lamp.emission_enabled = true
	_lamp.emission = Color(1.0, 0.03, 0.01)
	_lamp.emission_energy_multiplier = 0.8
	var rear := -2.0
	for hub in _hubs:
		rear = minf(rear, hub.z - 0.55)
	var lamp := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.1, 0.07, 0.035)
	lamp.mesh = box
	lamp.material_override = _lamp
	lamp.position = Vector3(0, 0.42, rear)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(lamp)

## The cockpit camera looks out of the driver's eyes.
func first_person(on: bool) -> void:
	if _driver:
		_driver.first_person(on)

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
	# or a car set down on the podium still smokes, sprays and blurs the picture
	speed = 0.0
	slide = 0.0
	impact = 0.0
	brake = 0.0
	yaw_rate = 0.0
	load_long = 0.0
	load_lat = 0.0
	tyre_temp = 75.0
	wear = 0.0
	dirt = 0.0
	tow = 0.0
	wheelspin = 0.0
	skid = 0.0
	on_kerb = false
	_gas = 0.0
	_pedal = 0.0
	ai_side = 0.0
	ai_hold = 0.0
	ai_late = 0.0
	ai_wobble = 0.0
	ai_braking = false
	ai_defended = false

func forward() -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))

## How much the tyres give right now: temperature window, wear and dirt.
func tyre_grip() -> float:
	var cold_or_hot := clampf((absf(tyre_temp - 95.0) - 15.0) / 100.0, 0.0, 1.0)
	return (1.0 - 0.1 * cold_or_hot) * (1.0 - 0.07 * wear) * (1.0 - 0.1 * dirt)

## Cornering grip on clean tarmac at this speed: rubber plus downforce, less in dirty air.
func grip_at(v: float) -> float:
	return surface * tyres * tyre_grip() * minf(G * 1.75 + 0.0046 * aero * v * v * (1.0 - 0.1 * tow), 48.0 * aero)

## The turn rate full lock asks for.
func turn_limit(v: float) -> float:
	return minf(2.3, grip_at(v) * 1.04 / maxf(v, 1.0))

## Side force against slip angle, as shares of their peaks: rises, peaks, then lets go gently.
func tyre_curve(x: float) -> float:
	if x < 1.0:
		return x * (2.0 - x)
	return maxf(0.82 - 0.12 * wet, 1.0 - 0.1 * (x - 1.0))

func drive(dt: float) -> void:
	var fwd := forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var v := velocity.dot(fwd)
	var pace := absf(v)

	# what is under the wheels
	var ground := track.surface_at(index, lateral)
	off_track = absf(lateral) > track.half_width + track.kerb + 0.3
	on_kerb = ground == Track.ON_KERB
	var mu := 1.0
	var rough := 0.0
	match ground:
		Track.ON_KERB:
			mu = lerpf(0.93, 0.76, wet)
			rough = 0.3
		Track.PAVED:
			mu = lerpf(0.86, 0.72, wet)
			rough = 3.0 if off_track and pace > 18.0 else 0.5
		Track.GRASS:
			mu = lerpf(0.55, 0.42, wet)
			rough = 7.0 if pace > 18.0 else 1.0
		Track.GRAVEL:
			mu = 0.6
			rough = 10.0 if pace > 12.0 else 1.5
	if ground >= Track.GRASS:
		dirt = move_toward(dirt, 1.0, dt * pace * 0.05)
	else:
		dirt = move_toward(dirt, 0.0, dt * pace * 0.006)

	var grip := mu * grip_at(v)
	var lat_use := clampf(absf(load_lat) / maxf(grip, 1.0), 0.0, 1.0)
	# braking loads the nose and lightens the tail, power does the opposite
	var front := clampf(0.46 - load_long * 0.004, 0.36, 0.62)

	# pedals travel rather than snap
	_gas = move_toward(_gas, throttle, dt * (5.0 if throttle > _gas else 10.0))
	_pedal = move_toward(_pedal, brake, dt * (8.0 if brake > _pedal else 12.0))

	# engine, brakes, drag
	var push := 0.0
	var stop := 0.0
	var braking := 0.0 # share of full braking in use
	wheelspin = move_toward(wheelspin, 0.0, dt * 4.0)
	var reversing := brake > 0.5 and v < 0.6 and throttle < 0.1
	if reversing:
		push = -6.0 if v > -10.0 else 0.0
		_pedal = 0.0
		_gas = 0.0
	else:
		if _gas > 0.0:
			var rubber := mu * surface * tyres * tyre_grip()
			var bite := rubber * (13.0 + 0.0016 * v * v)
			var demand := _gas * minf(bite, 760000.0 * power / (800.0 * maxf(v, 14.0)))
			# a tyre that is cornering has less left to drive with
			var limit := bite * sqrt(1.0 - 0.6 * lat_use * lat_use) * (1.0 - 0.12 * lat_use)
			push = demand
			if demand > limit:
				push = limit
				if not traction_assist:
					wheelspin = maxf(wheelspin, clampf((demand - limit) / maxf(limit, 1.0) * 1.6, 0.0, 1.0))
					push = limit * (1.0 - 0.15 * wheelspin)
		if _pedal > 0.0 and v > 0.0:
			braking = _pedal * sqrt(1.0 - 0.3 * lat_use * lat_use)
			stop = braking * mu * surface * brakes * (0.5 + 0.5 * tyre_grip()) * minf(27.0 + 0.0042 * v * v, 49.0)
	var drag := 0.00092 * v * v * (1.0 - 0.3 * tow) + 0.35 + rough
	# asking for more lock than the front tyres have only scrubs speed off
	drag += maxf(absf(wheel_angle) - 0.8, 0.0) * lat_use * 6.0
	var accel := push - stop - signf(v) * drag
	var next := v + accel * dt
	if brake > 0.0 and not reversing and v > 0.0 and next < 0.0:
		next = 0.0
	if absf(next) < 0.1 and throttle <= 0.0 and not reversing:
		next = 0.0

	# steering: full lock is the limit of the tyres, so speed never makes it twitchy
	var turning_in := absf(steer) > absf(wheel_angle) and steer * wheel_angle >= 0.0
	wheel_angle = move_toward(wheel_angle, steer, dt * (4.5 - clampf(pace / 90.0, 0.0, 1.0) if turning_in else 6.0))
	# friction circle: braking and power eat into cornering
	var used := clampf((stop + push * 0.6) / 49.0, 0.0, 1.0)
	var lateral_grip := grip * sqrt(1.0 - 0.55 * used * used)
	var nose := clampf(1.0 + (front - 0.46) * 0.6, 0.93, 1.08)
	var max_rate := minf(2.3, lateral_grip * 1.04 * nose / maxf(absf(next), 1.0))
	var wanted_rate := wheel_angle * max_rate * clampf(absf(next) / 6.0, 0.0, 1.0) * signf(next) * (1.0 + 0.4 * wheelspin)
	# the car has weight: it takes a moment to rotate
	yaw_rate = lerpf(yaw_rate, wanted_rate, 1.0 - exp(-dt * 16.0))
	var side_speed := velocity.dot(right)
	yaw -= yaw_rate * dt
	var new_fwd := forward()
	var new_right := Vector3(-new_fwd.z, 0.0, new_fwd.x)
	var world := fwd * next + right * side_speed
	var total := world.length()
	var along := world.dot(new_fwd)
	var across := world.dot(new_right)
	# the tyres swing the velocity round towards the nose, as hard as their slip angle lets them
	var direction := -1.0 if along < 0.0 else 1.0
	var slip := atan2(across, absf(along))
	var peak := lerpf(0.1, 0.085, wet)
	var x := absf(slip) / peak
	var tail := clampf(1.0 - (front - 0.46) * 0.7, 0.88, 1.05) * (1.0 - 0.4 * wheelspin)
	var force := lateral_grip * 1.2 * tail * tyre_curve(x)
	if total < 8.0:
		force = maxf(force, grip)
	slip = move_toward(slip, 0.0, force * dt / maxf(total, 4.0))
	# well past the limit, the car helps to catch itself
	if x > 1.6 and total > 8.0:
		var help := signf(slip) * (absf(slip) - peak * 1.6) * minf(dt * 3.0, 1.0)
		yaw -= help * direction
		new_fwd = forward()
		new_right = Vector3(-new_fwd.z, 0.0, new_fwd.x)
		slip -= help
	total = maxf(total - total * sin(slip) * sin(slip) * 1.5 * dt, 0.0)
	along = total * cos(slip) * direction
	slide = total * sin(slip)
	velocity = new_fwd * along + new_right * slide

	load_long = lerpf(load_long, accel, 1.0 - exp(-dt * 8.0))
	load_lat = lerpf(load_lat, yaw_rate * along, 1.0 - exp(-dt * 8.0))

	# tyre temperature and wear
	var over := clampf(x - 1.0, 0.0, 1.5)
	var rolling := clampf(pace / 30.0, 0.0, 1.0)
	var heat := (4.0 * lat_use * lat_use + 3.0 * braking + 10.0 * wheelspin + 8.0 * over) * rolling
	tyre_temp += (heat - (tyre_temp - 70.0) * (0.03 + pace * 0.0006) * (1.0 + wet)) * dt
	wear = minf(wear + (0.0006 + 0.0012 * lat_use + 0.0008 * braking + 0.006 * over + 0.004 * wheelspin) * rolling * dt, 1.0)
	skid = clampf(over * 1.2 + wheelspin + braking * clampf((pace - 30.0) / 40.0, 0.0, 1.0) * 0.35
			+ maxf(absf(wheel_angle) - 0.7, 0.0) * lat_use, 0.0, 1.0)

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

## Springs and dampers: the body leans into corners, dives under the brakes,
## squats as the wings load it up and shivers over kerbs and grass.
func _suspend(dt: float) -> void:
	var pace := absf(speed)
	var road := 0.0
	if on_kerb and pace > 5.0:
		road = sin(s * 4.0) * 0.022
	elif off_track and pace > 5.0:
		road = (sin(s * 2.3) + sin(s * 5.1)) * 0.012
	var goal := Vector3(clampf(-load_lat * 0.0007, -0.032, 0.032), clampf(-load_long * 0.00045, -0.014, 0.02),
		road - minf(pace * pace * 0.0000032, 0.022))
	var now := Vector3(_roll, _pitch, _heave)
	_spring += ((goal - now) * 190.0 - _spring * 19.0) * dt
	now += _spring * dt
	_roll = now.x
	_pitch = now.y
	_heave = clampf(now.z, -0.035, 0.035)

func animate(dt: float) -> void:
	rotation.y = yaw
	if _body == null:
		return
	_suspend(minf(dt, 0.05))
	_body.rotation = Vector3(_pitch, 0.0, _roll)
	_body.position.y = _heave
	# the wheels stay on the road while the body moves on its springs
	var lean := Basis.from_euler(_body.rotation)
	for k in _wheels.size():
		_wheels[k].position.y = _hubs[k].y - ((lean * _hubs[k]).y - _hubs[k].y) - _heave
	_clock += dt
	_lamp.emission_energy_multiplier = (6.0 if fmod(_clock, 0.16) < 0.08 else 2.5) if brake > 0.1 else 0.8
	for k in _wheels.size():
		var mirrored := absf(_base_yaw[k]) > 1.0
		_spins[k].rotate_x((-1.0 if mirrored else 1.0) * speed * dt / 0.36)
		if k < 2:
			_wheels[k].rotation.y = _base_yaw[k] - wheel_angle * 0.32
	if _steering_wheel:
		_steering_wheel.basis = _steering_base * Basis(Vector3(0, 0, 1), wheel_angle * 1.5)
		_driver.pose()
