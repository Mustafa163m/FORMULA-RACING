class_name Effects
extends Node3D
## What the cars throw up: sparks from the floor, tyre smoke, dust off the
## verge and spray in the wet, plus the rush at the edge of the screen.

var race: Race
var wet := 0.0
var _rigs: Array[Dictionary] = []
var _veil: ShaderMaterial
var _last_impact := 0.0
var _screen: ColorRect
var blur := true ## blur the edges of the picture at speed
var _warming := false

static var _puff: GradientTexture2D

static func _soft() -> GradientTexture2D:
	if _puff == null:
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 1))
		fade.set_color(1, Color(1, 1, 1, 0))
		_puff = GradientTexture2D.new()
		_puff.gradient = fade
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(0.5, 0.0)
		_puff.width = 64
		_puff.height = 64
	return _puff

static func _cloud(colour: Color, size: float, amount: int, life: float, rise: float, grow: float) -> CPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft()
	quad.material = m
	var p := CPUParticles3D.new()
	p.mesh = quad
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emitting = false
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = rise * 0.5
	p.initial_velocity_max = rise
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	var swell := Curve.new()
	swell.max_value = grow
	swell.add_point(Vector2(0, 0.6))
	swell.add_point(Vector2(1, grow))
	p.scale_amount_curve = swell
	var fade := Gradient.new()
	fade.set_color(0, colour)
	fade.set_color(1, Color(colour, 0.0))
	p.color_ramp = fade
	return p

static func _sparks() -> CPUParticles3D:
	var streak := BoxMesh.new()
	streak.size = Vector3(0.016, 0.016, 0.3)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.72, 0.28)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.55, 0.15)
	m.emission_energy_multiplier = 4.0
	streak.material = m
	var p := CPUParticles3D.new()
	p.mesh = streak
	p.amount = 70
	p.lifetime = 0.42
	p.local_coords = false
	p.emitting = false
	p.particle_flag_align_y = false
	p.direction = Vector3(0, 0.35, -1)
	p.spread = 24.0
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 17.0
	p.gravity = Vector3(0, -9.8, 0)
	return p

func setup(the_race: Race, wetness: float) -> void:
	race = the_race
	wet = wetness
	for car in race.cars:
		var rig := {"car": car, "node": Node3D.new()}
		add_child(rig.node)
		if car.is_player:
			rig.sparks = _sparks()
			rig.sparks.position = Vector3(0, 0.08, -1.6)
			rig.smoke = _cloud(Color(0.85, 0.85, 0.87, 0.34), 0.9, 48, 1.1, 1.6, 3.2)
			rig.smoke.position = Vector3(0, 0.25, -1.7)
			rig.smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			rig.smoke.emission_box_extents = Vector3(0.85, 0.05, 0.2)
			rig.dust = _cloud(Color(0.66, 0.54, 0.36, 0.5), 1.0, 48, 1.3, 2.2, 3.4)
			rig.dust.position = Vector3(0, 0.3, -1.8)
			rig.dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			rig.dust.emission_box_extents = Vector3(0.9, 0.1, 0.3)
			for part in ["sparks", "smoke", "dust"]:
				rig.node.add_child(rig[part])
		if wet > 0.0:
			rig.spray = _cloud(Color(0.82, 0.86, 0.92, 0.2 * wet), 1.1, 40, 0.8, 3.4, 4.0)
			rig.spray.position = Vector3(0, 0.35, -2.4)
			rig.node.add_child(rig.spray)
		_rigs.append(rig)
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil = ShaderMaterial.new()
	_veil.shader = load("res://shaders/speed.gdshader")
	veil.material = _veil
	layer.add_child(veil)
	_screen = veil

## Lets every kind of particle fly once, out of sight, so that the first crash
## of a race has nothing left to prepare.
func warm(on: bool) -> void:
	_warming = on
	_screen.visible = true
	_veil.set_shader_parameter("amount", 0.5 if on else 0.0)
	_veil.set_shader_parameter("blur", 0.5 if on else 0.0)
	for rig in _rigs:
		var car: Car = rig.car
		rig.node.position = car.position
		for part in ["sparks", "smoke", "dust", "spray"]:
			if rig.has(part):
				rig[part].emitting = on

func _process(_delta: float) -> void:
	if race == null or _warming:
		return
	for rig in _rigs:
		var car: Car = rig.car
		var node: Node3D = rig.node
		node.position = car.position
		node.rotation.y = car.yaw
		var v := absf(car.speed)
		if rig.has("spray"):
			rig.spray.emitting = v > 14.0
		if not car.is_player:
			continue
		var hit := car.impact > 0.25 and car.impact > _last_impact
		_last_impact = car.impact
		# titanium skid blocks touch down on the fastest stretches and over kerbs
		var scraping := (v > 68.0 and sin(race.time * 7.3) + sin(race.time * 17.9) > 1.15) or (car.on_kerb and v > 40.0)
		rig.sparks.emitting = scraping or hit or car.impact > 0.2
		rig.smoke.emitting = not car.off_track and v > 4.0 and (car.skid > 0.55 or car.wheelspin > 0.3)
		rig.dust.emitting = car.off_track and v > 6.0
		var rush := clampf((v - 45.0) / 45.0, 0.0, 1.0)
		_veil.set_shader_parameter("amount", rush)
		_veil.set_shader_parameter("blur", rush if blur else 0.0)
