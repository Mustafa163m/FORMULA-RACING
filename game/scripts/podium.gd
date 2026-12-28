class_name Podium
extends Node3D
## The ceremony: three lit steps the drivers rise out of one by one, searchlights,
## waving flags, fireworks, champagne and confetti.

const GOLD := Color(1.0, 0.76, 0.22)
const SILVER := Color(0.82, 0.86, 0.93)
const BRONZE := Color(0.85, 0.48, 0.22)
## [x, height, place]; when each rises
const STEPS: Array = [[0.0, 0.95, "1"], [-1.75, 0.65, "2"], [1.75, 0.45, "3"]]
const RISES: Array[float] = [2.2, 1.3, 0.5]

var age := 0.0 # seconds since the ceremony began
var _going := false
var _people: Array = [null, null, null]
var _plates: Array = [null, null, null]
var _beams: Array[Node3D] = []
var _bursts: Array[CPUParticles3D] = []
var _spray: Array[CPUParticles3D] = []
var _cups: Array = [] # [node, resting height, which step]
var _next_burst := 2.6
var _made := {}

static func build(track: Track, order: Array[Car], title := "") -> Podium:
	var root := Podium.new()
	var at := track.point_at(34.0)
	var i := track.index_at(34.0)
	var forward := track.tan[i]
	root.position = at
	# the steps face back down the straight, towards the camera
	root.rotation.y = atan2(-forward.x, -forward.z)
	root.visible = false
	track.add_child(root)
	root._fill(order, title)
	return root

## The curtain is up.
func start() -> void:
	visible = true
	age = 0.0
	_going = true
	_next_burst = 2.6

func _process(delta: float) -> void:
	if not _going:
		return
	age += delta
	for k in 3:
		var h: float = STEPS[k][1]
		var t := clampf((age - RISES[k]) / 0.9, 0.0, 1.0)
		var up := 1.0 - pow(1.0 - t, 3.0)
		var person: Node3D = _people[k]
		if person:
			person.visible = age >= RISES[k]
			person.position.y = h - 1.9 * (1.0 - up)
		var plate: Label3D = _plates[k]
		if plate:
			var pop := clampf((age - RISES[k] - 0.7) / 0.35, 0.0, 1.0)
			plate.visible = pop > 0.0
			plate.scale = Vector3.ONE * (pop + sin(pop * PI) * 0.35)
	for cup: Array in _cups:
		var t := clampf((age - RISES[cup[2]] - 0.9) / 0.6, 0.0, 1.0)
		var node: Node3D = cup[0]
		node.visible = t > 0.0
		node.position.y = cup[1] + (1.0 - t) * 0.8 + (sin(age * 2.0) * 0.015 if t >= 1.0 else 0.0)
		node.rotation.y += delta * (1.0 + 6.0 * (1.0 - t))
	for k in _beams.size():
		_beams[k].rotation.z = sin(age * 0.8 + k * 1.7) * 0.45
		_beams[k].rotation.x = cos(age * 0.55 + k * 2.3) * 0.22
	if age >= _next_burst and not _bursts.is_empty():
		_next_burst = age + randf_range(0.35, 0.8)
		var burst := _bursts[randi() % _bursts.size()]
		burst.position = Vector3(randf_range(3.6, 6.6) * (-1.0 if randf() < 0.5 else 1.0), randf_range(3.4, 5.4), randf_range(-1.1, 0.3))
		var hue: Color = [GOLD, Color(0.0, 0.85, 1.0), Color(1.0, 0.2, 0.25), Color(0.3, 1.0, 0.45), Color(0.85, 0.4, 1.0), Color.WHITE][randi() % 6]
		(burst.material_override as StandardMaterial3D).albedo_color = hue
		(burst.material_override as StandardMaterial3D).emission = hue
		burst.restart()
	var spraying := age > 3.6 and age < 9.0
	for jet in _spray:
		jet.emitting = spraying

func _mat(color: Color, rough := 0.5, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var key := "%s %.2f %.2f %.2f" % [color.to_html(), rough, metal, glow]
	if not _made.has(key):
		_made[key] = Scenery.flat(color, rough, metal, glow)
	return _made[key]

func _box(at: Vector3, size: Vector3, material: Material, yaw := 0.0) -> MeshInstance3D:
	return Scenery.box(self, at, size, material, yaw)

func _words(text: String, at: Vector3, px: float, color := Color.WHITE, size := 200, outline := 24) -> Label3D:
	var label := Label3D.new()
	var face := "res://assets/fonts/cairo.ttf"
	if ResourceLoader.exists(face):
		label.font = load(face)
	label.text = text
	label.font_size = size
	label.pixel_size = px
	label.outline_size = outline
	label.modulate = color
	label.position = at
	add_child(label)
	return label

## Adds the pieces a few at a time: three scanned people at once stall a phone.
func _fill(order: Array[Car], title: String) -> void:
	_stage()
	_backdrop(title)
	_effects()
	var models: Array[String] = ["mechanic", "engineer", "mechanic2"]
	var metals: Array[Color] = [GOLD, SILVER, BRONZE]
	for k in mini(3, order.size()):
		var x: float = STEPS[k][0]
		var h: float = STEPS[k][1]
		var car := order[k]
		var role: String = "mechanic" if car.is_player else models[car.slot % 3]
		var person := People.create(role, "cheer" if k == 0 else ("cheer2" if k == 1 else "clap"), car.team_color.lightened(0.12))
		if person:
			person.position = Vector3(x, h, 0)
			person.visible = false
			add_child(person)
			_people[k] = person
		_plates[k] = _words(car.driver, Vector3(x, h + 2.25, 0.1), 0.0013, metals[k].lightened(0.25))
		(_plates[k] as Label3D).billboard = BaseMaterial3D.BILLBOARD_ENABLED
		(_plates[k] as Label3D).visible = false
		await get_tree().process_frame
		if not is_instance_valid(self):
			return

func _stage() -> void:
	var body := _mat(Color(0.86, 0.88, 0.92), 0.16, 0.35)
	var dark := _mat(Color(0.015, 0.02, 0.045), 0.18, 0.7)
	var metals: Array[Color] = [GOLD, SILVER, BRONZE]
	_box(Vector3(0, 0.03, 0.4), Vector3(9.0, 0.06, 4.4), dark)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * 4.5, 0.07, 0.4), Vector3(0.07, 0.05, 4.4), _mat(Color(0.0, 0.82, 1.0), 0.3, 0.0, 3.0))
	_box(Vector3(0, 0.07, 2.6), Vector3(9.0, 0.05, 0.07), _mat(Color(0.95, 0.1, 0.08), 0.3, 0.0, 3.0))
	# the red carpet up to the steps
	_box(Vector3(0, 0.065, 1.7), Vector3(1.5, 0.01, 1.8), _mat(Color(0.62, 0.02, 0.04), 0.85))
	for k in 3:
		var x: float = STEPS[k][0]
		var h: float = STEPS[k][1]
		_box(Vector3(x, h / 2.0, 0), Vector3(1.65, h, 1.4), body)
		var trim := _mat(metals[k], 0.2, 0.8, 1.4)
		_box(Vector3(x, h - 0.025, 0.71), Vector3(1.67, 0.06, 0.02), trim)
		_box(Vector3(x, 0.1, 0.71), Vector3(1.67, 0.05, 0.02), trim)
		for side: float in [-1.0, 1.0]:
			_box(Vector3(x + side * 0.82, h / 2.0, 0.71), Vector3(0.04, h, 0.02), trim)
		var number := _words(STEPS[k][2], Vector3(x, h / 2.0, 0.73), 0.0012 if k < 2 else 0.0009, Color(0.02, 0.05, 0.15), 320, 30)
		number.outline_modulate = metals[k]
		_cup(Vector3(x + 0.55, h, 0.48), metals[k], 1.0 if k == 0 else 0.7, k)

func _cup(at: Vector3, metal: Color, size: float, step: int) -> void:
	var shine := _mat(metal, 0.14, 1.0, 0.25)
	var cup := Node3D.new()
	cup.position = at
	cup.scale = Vector3.ONE * size
	cup.visible = false
	add_child(cup)
	for part: Array in [[0.11, 0.13, 0.08, 0.04], [0.025, 0.025, 0.16, 0.16], [0.16, 0.045, 0.26, 0.37]]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = part[0]
		mesh.bottom_radius = part[1]
		mesh.height = part[2]
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = shine
		node.position = Vector3(0, part[3], 0)
		cup.add_child(node)
	for side: float in [-1.0, 1.0]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.055
		ring.outer_radius = 0.08
		var handle := MeshInstance3D.new()
		handle.mesh = ring
		handle.material_override = shine
		handle.position = Vector3(side * 0.18, 0.39, 0)
		handle.rotation.x = PI / 2.0
		cup.add_child(handle)
	_cups.append([cup, at.y, step])

func _backdrop(title: String) -> void:
	var navy := _mat(Color(0.012, 0.018, 0.05), 0.45, 0.4)
	var tile := _mat(Color(0.03, 0.05, 0.12), 0.3, 0.5)
	_box(Vector3(0, 2.6, -1.45), Vector3(9.4, 5.2, 0.2), navy)
	for col in 9:
		for row in 5:
			if (col + row) % 2 == 0:
				var at := Vector3(-4.16 + col * 1.04, 0.56 + row * 1.0, -1.34)
				_box(at, Vector3(1.0, 0.96, 0.02), tile)
				_words(["FORMULA 1", "بغداد", "الرافدين"][(col + row * 2) % 3], at + Vector3(0, 0, 0.02), 0.0011, Color(1, 1, 1, 0.3), 160, 0)
	_box(Vector3(0, 4.35, -1.3), Vector3(6.4, 0.95, 0.04), _mat(Color(0.8, 0.04, 0.05), 0.3, 0.2, 0.5))
	_words("FORMULA 1", Vector3(0, 4.45, -1.26), 0.0021, Color.WHITE, 320)
	_words(title, Vector3(0, 3.68, -1.26), 0.0014, GOLD)
	for k in 47:
		for row in 2:
			_box(Vector3(-4.6 + k * 0.2, 5.3 + row * 0.2, -1.4), Vector3(0.2, 0.2, 0.06), _mat(Color.WHITE if (k + row) % 2 == 0 else Color(0.01, 0.01, 0.01), 0.6))
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * 4.72, 2.75, -1.35), Vector3(0.09, 5.5, 0.09), _mat(Color(0.0, 0.82, 1.0), 0.3, 0.0, 3.0))
	# flags that ripple in the wind
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_disabled;
uniform vec3 top_colour : source_color;
uniform vec3 bottom_colour : source_color;
void vertex() {
	float along = UV.x;
	VERTEX.z += sin(along * 8.0 - TIME * 5.0 + NODE_POSITION_WORLD.x) * 0.16 * along;
	VERTEX.y += sin(along * 5.0 - TIME * 4.0) * 0.05 * along;
}
void fragment() {
	float shade = 0.82 + 0.18 * sin(UV.x * 8.0 - TIME * 5.0);
	ALBEDO = (UV.y < 0.5 ? top_colour : bottom_colour) * shade;
	ROUGHNESS = 0.8;
}
"""
	var pole := _mat(Color(0.75, 0.78, 0.84), 0.2, 0.95)
	var colours: Array = [[Color(0.8, 0.02, 0.03), Color(0.9, 0.9, 0.92)], [Color(0.0, 0.55, 0.85), Color(0.02, 0.06, 0.25)], [Color(0.95, 0.72, 0.1), Color(0.04, 0.04, 0.05)]]
	for k in 6:
		var side := -1.0 if k < 3 else 1.0
		var x := side * (5.4 + (k % 3) * 1.1)
		var z := -1.2 + (k % 3) * 0.5
		City._cylinder(self, Vector3(x, 0, z), Vector3(x, 4.4 - (k % 3) * 0.35, z), 0.035, pole, 8)
		var cloth := PlaneMesh.new()
		cloth.size = Vector2(1.3, 0.85)
		cloth.subdivide_width = 14
		cloth.orientation = PlaneMesh.FACE_Z
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("top_colour", colours[k % 3][0])
		material.set_shader_parameter("bottom_colour", colours[k % 3][1])
		var flag := MeshInstance3D.new()
		flag.mesh = cloth
		flag.material_override = material
		flag.position = Vector3(x + 0.65, 3.9 - (k % 3) * 0.35, z)
		add_child(flag)

func _effects() -> void:
	# searchlights: soft cones that swing across the sky
	var beam_look := StandardMaterial3D.new()
	beam_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_look.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_look.albedo_color = Color(0.45, 0.7, 1.0, 0.07)
	for x: float in [-6.5, -3.4, 3.4, 6.5]:
		var pivot := Node3D.new()
		pivot.position = Vector3(x, 0.2, -2.4)
		add_child(pivot)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.9
		cone.bottom_radius = 0.08
		cone.height = 12.0
		cone.cap_top = false
		cone.cap_bottom = false
		var beam := MeshInstance3D.new()
		beam.mesh = cone
		beam.material_override = beam_look
		beam.position.y = 6.0
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(beam)
		_beams.append(pivot)
	# fireworks behind the wall
	var spark := QuadMesh.new()
	spark.size = Vector2(0.09, 0.09)
	for k in 6:
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		look.emission_enabled = true
		look.emission_energy_multiplier = 3.0
		var burst := CPUParticles3D.new()
		burst.mesh = spark
		burst.material_override = look
		burst.emitting = false
		burst.one_shot = true
		burst.explosiveness = 0.97
		burst.amount = 90
		burst.lifetime = 1.5
		burst.direction = Vector3.UP
		burst.spread = 180.0
		burst.initial_velocity_min = 2.0
		burst.initial_velocity_max = 3.8
		burst.gravity = Vector3(0, -2.2, 0)
		burst.damping_min = 0.8
		burst.damping_max = 1.4
		var fade := Curve.new()
		fade.add_point(Vector2(0, 1))
		fade.add_point(Vector2(0.6, 0.8))
		fade.add_point(Vector2(1, 0))
		burst.scale_amount_curve = fade
		add_child(burst)
		_bursts.append(burst)
	# champagne from either side of the winner
	var drop := SphereMesh.new()
	drop.radius = 0.012
	drop.height = 0.024
	drop.radial_segments = 6
	drop.rings = 3
	drop.material = _mat(Color(1.0, 0.93, 0.68), 0.1, 0.2, 1.1)
	for side: float in [-1.0, 1.0]:
		var jet := CPUParticles3D.new()
		jet.mesh = drop
		jet.emitting = false
		jet.amount = 150
		jet.lifetime = 0.9
		jet.position = Vector3(side * 0.85, 1.75, 0.35)
		jet.direction = Vector3(-side * 0.55, 1.0, 0.25)
		jet.spread = 9.0
		jet.initial_velocity_min = 2.8
		jet.initial_velocity_max = 4.2
		jet.gravity = Vector3(0, -7.0, 0)
		add_child(jet)
		_spray.append(jet)
		City._cylinder(self, Vector3(side * 0.98, 1.5, 0.35), Vector3(side * 0.85, 1.75, 0.35), 0.05, _mat(Color(0.02, 0.2, 0.06), 0.15, 0.4), 10)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 3.0, 2.8)
	light.light_energy = 2.2
	light.omni_range = 9.0
	add_child(light)
	for side: float in [-1.0, 1.0]:
		var warm := OmniLight3D.new()
		warm.position = Vector3(side * 3.2, 2.2, 1.4)
		warm.light_color = Color(0.3, 0.7, 1.0) if side < 0 else Color(1.0, 0.35, 0.3)
		warm.light_energy = 1.6
		warm.omni_range = 5.0
		add_child(warm)
	_confetti()

func _confetti() -> void:
	var paper := QuadMesh.new()
	paper.size = Vector2(0.06, 0.09)
	var material := Scenery.flat(Color.WHITE, 0.4, 0.2, 0.35)
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	paper.material = material
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([GOLD, Color(0.0, 0.8, 1.0), Color(1, 0.15, 0.2), Color(1, 1, 1)])
	ramp.offsets = PackedFloat32Array([0.0, 0.34, 0.67, 1.0])
	var fall := CPUParticles3D.new()
	fall.mesh = paper
	fall.amount = 500
	fall.lifetime = 5.0
	fall.preprocess = 2.0
	fall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fall.emission_box_extents = Vector3(4.5, 0.2, 1.8)
	fall.position = Vector3(0, 5.4, 0.4)
	fall.direction = Vector3(0, -1, 0)
	fall.gravity = Vector3(0, -0.9, 0)
	fall.initial_velocity_min = 0.3
	fall.initial_velocity_max = 1.0
	fall.angle_max = 180.0
	fall.particle_flag_rotate_y = true
	fall.angular_velocity_min = -240.0
	fall.angular_velocity_max = 240.0
	fall.color_initial_ramp = ramp
	add_child(fall)
