class_name Garage
extends Node3D
## The team's pit garage: white and team colours under hexagon lamps, open at
## the back onto the pit lane and the grandstand, with the whole crew at work.

const CAR_AT := Vector3(0, 0.1, 0)
const RED := Color(0.86, 0.06, 0.05)

var car: Car
var boss: Node3D
var engineer: Node3D
var mechanics: Array[Node3D] = []
var _walker: Node3D
var _walk_way := 1.0
var _sparks: CPUParticles3D
var _burst: CPUParticles3D
var _burst_look: StandardMaterial3D
var _scan: Node3D
var _led: StandardMaterial3D
var _clock := 0.0

var _team: Color
var _accent: Color
var _made := {} # one material per colour, however many pieces use it

func build(model: PackedScene, colours: Array, team_name := "", titles := 0) -> void:
	_team = colours[1]
	_accent = colours[2]
	_room(team_name)
	_ceiling()
	_pit_lane(team_name)
	_car_bay()

	car = Car.new()
	add_child(car)
	car.setup_visual(model, _accent)
	paint(model, colours)
	car.position = CAR_AT

	_engineering_island(team_name)
	_workshop_side(model)
	_trophies(titles)
	_crew()
	_lights()

# MARK: materials and pieces

func _mat(color: Color, rough := 0.6, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var key := "%s %.2f %.2f %.2f" % [color.to_html(), rough, metal, glow]
	if not _made.has(key):
		_made[key] = Scenery.flat(color, rough, metal, glow)
	return _made[key]

func _box(at: Vector3, size: Vector3, material: Material, yaw := 0.0) -> MeshInstance3D:
	return Scenery.box(self, at, size, material, yaw)

func _rod(a: Vector3, b: Vector3, radius: float, material: Material, sides := 8) -> void:
	City._cylinder(self, a, b, radius, material, sides)

func _words(text: String, at: Vector3, px: float, color := Color.WHITE, yaw := 0.0) -> void:
	var label := Label3D.new()
	var face := "res://assets/fonts/cairo.ttf"
	if ResourceLoader.exists(face):
		label.font = load(face)
	label.text = text
	label.font_size = 160
	label.pixel_size = px
	label.outline_size = 0
	label.modulate = color
	label.position = at
	label.rotation.y = yaw
	add_child(label)

# MARK: the building

func _room(team_name: String) -> void:
	var epoxy := _mat(Color(0.3, 0.32, 0.36), 0.14, 0.15)
	_box(Vector3(0, -0.1, 1.0), Vector3(20, 0.2, 18), epoxy)
	var white := _mat(Color(0.74, 0.76, 0.8), 0.5)
	var team := _mat(_team, 0.3, 0.25)
	var trim := _mat(_accent, 0.35, 0.1, 1.3)
	var black := _mat(Color(0.02, 0.022, 0.03), 0.45, 0.4)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * 10.0, 3.0, 1.0), Vector3(0.3, 6.0, 18), white)
		# team colour to the waist, a lit line, then panels
		_box(Vector3(side * 9.82, 0.65, 1.0), Vector3(0.08, 1.3, 18), team)
		_box(Vector3(side * 9.78, 1.34, 1.0), Vector3(0.06, 0.08, 18), trim)
		for k in 6:
			var z := -6.6 + k * 2.6
			_box(Vector3(side * 9.8, 3.2, z), Vector3(0.1, 3.6, 0.09), black)
			_box(Vector3(side * 9.73, 4.9, z + 1.3), Vector3(0.06, 0.1, 1.9), _mat(Color(0.93, 0.96, 1.0), 0.4, 0.0, 2.2))
		# the piers beside the wide door
		_box(Vector3(side * 8.4, 3.0, -8.0), Vector3(3.2, 6.0, 0.4), white)
		_box(Vector3(side * 6.9, 2.3, -7.75), Vector3(0.16, 4.6, 0.12), _mat(RED, 0.35, 0.1, 1.6))
		for k in 3:
			_box(Vector3(side * 8.5, 0.35 + k * 0.28, -7.78), Vector3(2.6, 0.12, 0.05), team)
	# the header over the door carries the team's name
	_box(Vector3(0, 5.3, -8.0), Vector3(13.6, 1.4, 0.4), team)
	_box(Vector3(0, 4.62, -7.76), Vector3(13.6, 0.09, 0.08), trim)
	_words("FORMULA 1", Vector3(-3.3, 5.3, -7.76), 0.0062)
	_words(team_name, Vector3(3.2, 5.3, -7.76), 0.005, Color.WHITE)
	# the rolled-up shutter
	_rod(Vector3(-6.8, 4.45, -8.0), Vector3(6.8, 4.45, -8.0), 0.2, _mat(Color(0.45, 0.47, 0.52), 0.35, 0.9), 14)

## White ceiling panels and a honeycomb of light tubes.
func _ceiling() -> void:
	_box(Vector3(0, 6.1, 1.0), Vector3(20, 0.2, 18), _mat(Color(0.1, 0.11, 0.14), 0.7))
	var tube := _mat(Color(0.95, 0.97, 1.0), 0.4, 0.0, 3.2)
	var radius := 1.15
	var long := radius * 1.0
	for row in 4:
		for col in 5:
			var centre := Vector3((col - 2) * radius * sqrt(3.0) + (row % 2) * radius * sqrt(3.0) / 2.0 - radius * 0.43, 5.92, -5.6 + row * radius * 1.5)
			for edge in 3:
				var angle := PI / 6.0 + edge * PI / 3.0
				var mid := centre + Vector3(cos(angle), 0, sin(angle)) * radius * sqrt(3.0) / 2.0
				_box(mid, Vector3(0.07, 0.05, long), tube, -angle)

## What is outside the door: the pit lane, the wall and a full grandstand.
func _pit_lane(team_name: String) -> void:
	_box(Vector3(0, -0.14, -16.0), Vector3(60, 0.2, 16), _mat(Color(0.09, 0.095, 0.1), 0.85))
	var white := _mat(Color(0.92, 0.92, 0.9), 0.6)
	_box(Vector3(0, -0.03, -9.0), Vector3(40, 0.02, 0.16), white)
	_box(Vector3(0, -0.03, -11.6), Vector3(40, 0.02, 0.12), _mat(Color(0.95, 0.74, 0.05), 0.6))
	for k in 30:
		_box(Vector3(-29.0 + k * 2.0, -0.02, -13.6), Vector3(1.0, 0.02, 0.1), white)
	# pit wall with its advertising and the team's perch
	_box(Vector3(0, 0.5, -15.4), Vector3(44, 1.1, 0.35), white)
	for k in 7:
		var x := -18.0 + k * 6.0
		_box(Vector3(x, 0.55, -15.2), Vector3(4.6, 0.7, 0.04), _mat([_team, RED, Color(0.02, 0.02, 0.03)][k % 3], 0.4, 0.1, 0.25))
		_words(["FORMULA 1", "بغداد", team_name][k % 3], Vector3(x, 0.55, -15.16), 0.0032)
	var steel := _mat(Color(0.5, 0.53, 0.58), 0.35, 0.85)
	for x: float in [-3.4, 3.4]:
		_rod(Vector3(x, 1.0, -15.4), Vector3(x, 3.2, -15.4), 0.07, steel)
	_box(Vector3(0, 3.25, -15.4), Vector3(7.4, 0.12, 0.9), _mat(_team, 0.3, 0.3))
	for k in 4:
		var x := -2.4 + k * 1.6
		_box(Vector3(x, 2.55, -15.3), Vector3(1.2, 0.75, 0.08), _mat(Color(0.015, 0.015, 0.02), 0.4, 0.4))
		_box(Vector3(x, 2.55, -15.24), Vector3(1.08, 0.64, 0.02), _mat(Color(0.05, 0.25, 0.45), 0.2, 0.0, 1.2))
	# grandstand: rows of people behind a fence, under a roof
	var concrete := _mat(Color(0.42, 0.42, 0.45), 0.8)
	var person := BoxMesh.new()
	person.size = Vector3(0.3, 0.52, 0.24)
	var cloth := Scenery.flat(Color.WHITE, 0.8, 0.0)
	cloth.vertex_color_use_as_albedo = true
	person.material = cloth
	var crowd := MultiMesh.new()
	crowd.transform_format = MultiMesh.TRANSFORM_3D
	crowd.use_colors = true
	crowd.mesh = person
	crowd.instance_count = 6 * 70
	var shirts: Array[Color] = [Color(0.8, 0.05, 0.05), Color(0.9, 0.9, 0.92), _team, _accent, Color(0.02, 0.45, 0.15), Color(0.9, 0.7, 0.05), Color(0.05, 0.05, 0.08)]
	var seed_box := RandomNumberGenerator.new()
	seed_box.seed = 7
	var n := 0
	for row in 6:
		var y := 0.5 + row * 0.55
		var z := -18.6 - row * 0.75
		_box(Vector3(0, y - 0.45, z - 0.1), Vector3(40, 0.35, 0.75), concrete)
		for seat in 70:
			var at := Vector3(-19.0 + seat * 0.55 + seed_box.randf_range(-0.1, 0.1), y + seed_box.randf_range(-0.04, 0.08), z)
			crowd.set_instance_transform(n, Transform3D(Basis(), at))
			crowd.set_instance_color(n, shirts[seed_box.randi() % shirts.size()])
			n += 1
	var stand := MultiMeshInstance3D.new()
	stand.multimesh = crowd
	add_child(stand)
	_box(Vector3(0, 5.3, -21.6), Vector3(42, 0.22, 5.4), _mat(RED, 0.4, 0.3))
	for k in 8:
		_rod(Vector3(-20.0 + k * 5.7, 0, -23.2), Vector3(-20.0 + k * 5.7, 5.3, -23.2), 0.1, steel)
	# the afternoon sky behind everything
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(0.16, 0.36, 0.72), Color(0.45, 0.66, 0.92), Color(0.95, 0.82, 0.62)])
	fade.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var ramp := GradientTexture2D.new()
	ramp.gradient = fade
	ramp.fill_from = Vector2(0, 0)
	ramp.fill_to = Vector2(0, 1)
	var sky := StandardMaterial3D.new()
	sky.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sky.albedo_texture = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(90, 26)
	var back := MeshInstance3D.new()
	back.mesh = quad
	back.material_override = sky
	back.position = Vector3(0, 10, -27)
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(back)

## The car stands on a lit service deck with its jacks in place.
func _car_bay() -> void:
	var deck := _mat(Color(0.035, 0.04, 0.05), 0.22, 0.6)
	var edge := _mat(_accent, 0.3, 0.0, 3.2)
	_led = edge
	var red := _mat(RED, 0.3, 0.2, 1.2)
	_box(Vector3(0, 0.04, 0), Vector3(3.7, 0.08, 7.4), deck)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * 1.87, 0.07, 0), Vector3(0.06, 0.05, 7.4), edge)
		_box(Vector3(0, 0.07, side * 3.72), Vector3(3.8, 0.05, 0.06), red)
		# chevrons on the floor pointing at the car
		for k in 4:
			var x := side * (2.5 + k * 0.45)
			for half: float in [-1.0, 1.0]:
				_box(Vector3(x, 0.004, half * 0.42), Vector3(0.16, 0.005, 1.0), _mat(_team if k % 2 == 0 else RED, 0.3, 0.1), side * half * 0.62)
	var steel := _mat(Color(0.72, 0.74, 0.8), 0.22, 0.95)
	var grip := _mat(Color(0.95, 0.72, 0.05), 0.5)
	for end: float in [-1.0, 1.0]:
		var z := end * 3.25
		_box(Vector3(0, 0.17, z), Vector3(0.9, 0.09, 0.22), grip)
		_rod(Vector3(0, 0.17, z), Vector3(0, 0.55, z + end * 1.0), 0.035, steel)
		_rod(Vector3(-0.25, 0.55, z + end * 1.0), Vector3(0.25, 0.55, z + end * 1.0), 0.03, grip)
		for x: float in [-0.45, 0.45]:
			_rod(Vector3(x - 0.05, 0.14, z), Vector3(x + 0.05, 0.14, z), 0.09, _mat(Color(0.02, 0.02, 0.02), 0.8))

## Left side: the engineers' desk, screens and the big timing wall.
func _engineering_island(team_name: String) -> void:
	var black := _mat(Color(0.015, 0.017, 0.022), 0.4, 0.5)
	var glass := _mat(Color(0.02, 0.09, 0.2), 0.12, 0.2, 1.1)
	var green := _mat(Color(0.1, 0.95, 0.45), 0.4, 0.0, 1.9)
	var bar := _mat(_accent, 0.4, 0.0, 2.2)
	var white := _mat(Color(0.8, 0.82, 0.86), 0.3, 0.2)
	_box(Vector3(-7.6, 0.92, -3.0), Vector3(1.0, 0.08, 4.4), white)
	_box(Vector3(-7.6, 0.45, -3.0), Vector3(0.8, 0.86, 4.2), _mat(_team, 0.3, 0.3))
	_box(Vector3(-7.18, 0.72, -3.0), Vector3(0.03, 0.06, 4.0), bar)
	for k in 4:
		var z := -4.6 + k * 1.07
		_rod(Vector3(-7.75, 0.96, z), Vector3(-7.75, 1.2, z), 0.03, black)
		_box(Vector3(-7.75, 1.48, z), Vector3(0.06, 0.55, 0.92), black)
		_box(Vector3(-7.715, 1.48, z), Vector3(0.012, 0.48, 0.85), glass)
		for n in 6:
			var tall := 0.08 + 0.22 * absf(sin(n * 2.1 + k))
			_box(Vector3(-7.7, 1.27 + tall / 2.0, z - 0.3 + n * 0.12), Vector3(0.008, tall, 0.06), green if (n + k) % 3 == 0 else bar)
	# the timing wall
	_box(Vector3(-9.74, 3.0, -2.6), Vector3(0.12, 2.5, 5.2), black)
	_box(Vector3(-9.66, 3.0, -2.6), Vector3(0.03, 2.32, 5.0), glass)
	var yaw := PI / 2.0
	_words("LIVE TIMING", Vector3(-9.6, 3.92, -2.6), 0.0026, _accent.lightened(0.4), yaw)
	_words(team_name, Vector3(-9.6, 3.48, -2.6), 0.0022, Color.WHITE, yaw)
	for k in 5:
		var y := 3.02 - k * 0.27
		_box(Vector3(-9.63, y, -0.85 - 0.02 * k), Vector3(0.02, 0.19, 0.25), _mat(RED, 0.4, 0.0, 1.4))
		var wide := 3.3 - k * 0.42
		_box(Vector3(-9.63, y, -1.15 - wide / 2.0), Vector3(0.015, 0.15, wide), bar if k != 0 else green)
	# stools
	for z: float in [-4.1, -2.0]:
		_rod(Vector3(-6.7, 0.0, z), Vector3(-6.7, 0.6, z), 0.04, white)
		_rod(Vector3(-6.7, 0.6, z), Vector3(-6.7, 0.68, z), 0.24, _mat(RED, 0.6), 16)

## Right side: tool cabinets, warm tyres, wheel guns, a spare wing and helmet.
func _workshop_side(model: PackedScene) -> void:
	var red := _mat(RED, 0.25, 0.5)
	var dark := _mat(Color(0.03, 0.033, 0.04), 0.4, 0.6)
	var chrome := _mat(Color(0.82, 0.85, 0.9), 0.15, 1.0)
	var team := _mat(_team, 0.3, 0.3)
	for k in 3:
		var z := -5.6 + k * 1.35
		_box(Vector3(8.9, 0.62, z), Vector3(0.75, 1.14, 1.2), red)
		_box(Vector3(8.9, 1.22, z), Vector3(0.82, 0.07, 1.26), dark)
		for d in 4:
			var y := 0.24 + d * 0.27
			_box(Vector3(8.515, y, z), Vector3(0.012, 0.22, 1.08), dark)
			_box(Vector3(8.49, y + 0.07, z), Vector3(0.03, 0.035, 0.8), chrome)
	# wheel guns hanging above them, with coiled air lines
	for k in 4:
		var at := Vector3(9.55, 2.35, -5.6 + k * 1.0)
		_box(Vector3(9.8, 2.55, at.z), Vector3(0.1, 0.1, 0.5), dark)
		_rod(at, at + Vector3(-0.36, 0, 0), 0.13, _mat([RED, _team, Color(0.95, 0.7, 0.05), _accent][k], 0.3, 0.5), 12)
		_rod(at + Vector3(-0.36, 0, 0), at + Vector3(-0.5, 0, 0), 0.055, chrome)
		_box(at + Vector3(-0.1, -0.22, 0), Vector3(0.1, 0.3, 0.09), dark)
		_rod(at + Vector3(-0.1, -0.36, 0), Vector3(9.7, 1.4, at.z + 0.2), 0.018, dark, 6)
	# tyres wrapped in their warmers, two high on a trolley
	var source: Node3D = model.instantiate()
	var wheel := source.find_child("wheel_RL", true, false) as Node3D
	for column in 3:
		var z := -0.6 + column * 1.05
		_box(Vector3(8.6, 0.08, z), Vector3(0.7, 0.08, 0.95), chrome)
		for level in 2:
			var at := Vector3(8.6, 0.5 + level * 0.76, z)
			if wheel:
				var spare := wheel.duplicate() as Node3D
				spare.transform = Transform3D(Basis(), at)
				add_child(spare)
			_rod(at + Vector3(-0.2, 0, 0), at + Vector3(0.2, 0, 0), 0.385, team if (column + level) % 2 == 0 else dark, 24)
			_rod(at + Vector3(-0.215, 0, 0), at + Vector3(-0.2, 0, 0), 0.2, _mat([RED, Color(0.95, 0.75, 0.05), Color(0.9, 0.9, 0.92)][column], 0.4, 0.0, 0.8), 24)
	source.free()
	_spare_wing(Vector3(7.3, 0, 3.0))
	# the driver's helmet on its stand
	_rod(Vector3(6.9, 0, -5.6), Vector3(6.9, 1.05, -5.6), 0.05, chrome)
	var shell := SphereMesh.new()
	shell.radius = 0.2
	shell.height = 0.36
	var helmet := MeshInstance3D.new()
	helmet.mesh = shell
	helmet.material_override = _mat(_accent, 0.12, 0.5)
	helmet.position = Vector3(6.9, 1.24, -5.6)
	add_child(helmet)
	_box(Vector3(6.9, 1.26, -5.42), Vector3(0.28, 0.09, 0.05), _mat(Color(0.02, 0.02, 0.03), 0.05, 0.9))

func _spare_wing(at: Vector3) -> void:
	var carbon := _mat(Color(0.02, 0.022, 0.028), 0.3, 0.5)
	var team := _mat(_team, 0.2, 0.4)
	var steel := _mat(Color(0.7, 0.73, 0.8), 0.25, 0.9)
	for z: float in [-0.6, 0.6]:
		_rod(at + Vector3(-0.25, 0, z), at + Vector3(0, 0.75, z), 0.025, steel)
		_rod(at + Vector3(0.25, 0, z), at + Vector3(0, 0.75, z), 0.025, steel)
	_box(at + Vector3(0, 0.8, 0), Vector3(0.45, 0.04, 1.9), carbon)
	_box(at + Vector3(0.14, 0.9, 0), Vector3(0.26, 0.03, 1.86), team)
	_box(at + Vector3(0.28, 1.0, 0), Vector3(0.18, 0.03, 1.82), _mat(_accent, 0.2, 0.4))
	for z: float in [-0.97, 0.97]:
		_box(at + Vector3(0.1, 0.92, z), Vector3(0.6, 0.34, 0.03), carbon)

## A lit cabinet of cups; one more for every title won.
func _trophies(titles: int) -> void:
	var gold := _mat(Color(0.98, 0.75, 0.22), 0.16, 1.0)
	var shelf := _mat(Color(0.9, 0.93, 1.0), 0.3, 0.0, 1.4)
	var back := _mat(Color(0.03, 0.035, 0.05), 0.6, 0.3)
	_box(Vector3(-8.4, 2.6, -7.76), Vector3(2.7, 2.0, 0.06), back)
	for row in 2:
		var y := 1.85 + row * 0.9
		_box(Vector3(-8.4, y, -7.62), Vector3(2.6, 0.04, 0.34), shelf)
		for k in 4:
			if row == 1 and k >= 1 + titles:
				continue
			var at := Vector3(-9.3 + k * 0.6, y + 0.03, -7.6)
			var tall := 0.3 + 0.1 * ((k + row) % 2)
			_rod(at, at + Vector3(0, 0.06, 0), 0.09, back, 12)
			_rod(at + Vector3(0, 0.06, 0), at + Vector3(0, tall, 0), 0.022, gold)
			var cup := CylinderMesh.new()
			cup.top_radius = 0.11
			cup.bottom_radius = 0.04
			cup.height = 0.2
			var node := MeshInstance3D.new()
			node.mesh = cup
			node.material_override = gold
			node.position = at + Vector3(0, tall + 0.09, 0)
			add_child(node)

# MARK: people

func _crew() -> void:
	boss = _person("boss", Vector3(-3.6, 0, 1.6), 0.8, "idle")
	engineer = _person("engineer", Vector3(-6.4, 0, -3.1), 1.45, "talk")
	mechanics = []
	mechanics.append(_person("mechanic", Vector3(-2.7, 0, -2.6), 0.95, "look"))
	mechanics.append(_person("mechanic2", Vector3(6.9, 0, 0.2), -1.5, "wait"))
	mechanics.append(_person("mechanic", Vector3(2.9, 0, -3.6), -0.9, "chat"))
	mechanics.append(_person("mechanic2", Vector3(3.8, 0, -4.1), 0.9, "talk"))
	mechanics.append(_person("engineer", Vector3(5.6, 0, -2.2), -0.95, "phone"))
	# out on the pit wall somebody cheers the cars by
	mechanics.append(_person("mechanic", Vector3(-4.6, 0, -14.6), 0.0, "cheer2"))
	# two on their knees at the wheels, and one carrying on behind the car
	for spot: Array in [["mechanic2", Vector3(-1.62, 0.028, 1.75), PI / 2.0, "fix"], ["mechanic", Vector3(1.62, 0.092, -1.55), -PI / 2.0, "crouch"]]:
		var person := _person(spot[0], spot[1], spot[2], spot[3])
		if person:
			mechanics.append(person)
	_walker = _person("mechanic", Vector3(-4.0, 0, -5.3), PI / 2.0, "walk")
	_effects()
	welcome()

## Weld sparks at the front wheel, and the show that greets a new part or paint.
func _effects() -> void:
	var grain := QuadMesh.new()
	grain.size = Vector2(0.022, 0.022)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	glow.albedo_color = Color(1.0, 0.75, 0.3)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.6, 0.15)
	glow.emission_energy_multiplier = 4.0
	grain.material = glow
	_sparks = CPUParticles3D.new()
	_sparks.mesh = grain
	_sparks.amount = 40
	_sparks.lifetime = 0.45
	_sparks.position = Vector3(-1.05, 0.42, 1.75)
	_sparks.direction = Vector3(-1, 0.6, 0)
	_sparks.spread = 45.0
	_sparks.initial_velocity_min = 0.8
	_sparks.initial_velocity_max = 2.2
	_sparks.gravity = Vector3(0, -6.0, 0)
	_sparks.emitting = false
	add_child(_sparks)
	var star := QuadMesh.new()
	star.size = Vector2(0.05, 0.05)
	_burst_look = StandardMaterial3D.new()
	_burst_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_burst_look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_burst_look.emission_enabled = true
	_burst_look.emission_energy_multiplier = 3.0
	star.material = _burst_look
	_burst = CPUParticles3D.new()
	_burst.mesh = star
	_burst.amount = 220
	_burst.lifetime = 1.6
	_burst.one_shot = true
	_burst.explosiveness = 0.85
	_burst.emitting = false
	_burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_burst.emission_box_extents = Vector3(1.3, 0.05, 3.0)
	_burst.position = Vector3(0, 0.2, 0)
	_burst.direction = Vector3.UP
	_burst.spread = 25.0
	_burst.initial_velocity_min = 1.0
	_burst.initial_velocity_max = 3.2
	_burst.gravity = Vector3(0, -1.8, 0)
	add_child(_burst)
	# a hoop of light that runs along the car
	_scan = Node3D.new()
	var light := _mat(Color(0.3, 0.9, 1.0), 0.2, 0.0, 5.0)
	for part: Array in [[Vector3(-1.45, 0.75, 0), Vector3(0.05, 1.45, 0.07)], [Vector3(1.45, 0.75, 0), Vector3(0.05, 1.45, 0.07)], [Vector3(0, 1.48, 0), Vector3(2.95, 0.05, 0.07)]]:
		Scenery.box(_scan, part[0], part[1], light)
	_scan.visible = false
	add_child(_scan)

## A new part went on, or a new coat of paint.
func celebrate(colour: Color) -> void:
	if _burst == null or not is_inside_tree():
		return
	_burst_look.albedo_color = colour.lightened(0.25)
	_burst_look.emission = colour
	_burst.restart()
	_scan.visible = true
	_scan.position.z = 3.4
	var sweep := create_tween()
	sweep.tween_property(_scan, "position:z", -3.4, 1.1).set_trans(Tween.TRANS_SINE)
	sweep.tween_callback(func(): _scan.visible = false)

func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	if _led:
		_led.emission_energy_multiplier = 2.6 + sin(_clock * 2.2) * 1.2
	if _sparks:
		_sparks.emitting = fmod(_clock, 4.5) < 1.1
	if _walker:
		var x: float = _walker.position.x + delta * float(People.walk_speed["m"]) * _walk_way
		if x > 1.6 or x < -4.6:
			_walk_way = -_walk_way
			x = clampf(x, -4.6, 1.6)
		_walker.position.x = x
		_walker.rotation.y = lerp_angle(_walker.rotation.y, PI / 2.0 * _walk_way, minf(delta * 6.0, 1.0))

## The boss waves as the player walks in.
func welcome() -> void:
	if boss == null:
		return
	People.play(boss, "wave")
	if is_inside_tree():
		var after := create_tween()
		after.tween_interval(3.2)
		after.tween_callback(func(): People.play(boss, "idle"))

func _person(role: String, at: Vector3, yaw: float, move: String) -> Node3D:
	var person := People.create(role, move, _team)
	if person:
		person.position = at
		person.rotation.y = yaw
		add_child(person)
	return person

func _lights() -> void:
	var key := SpotLight3D.new()
	key.position = Vector3(2.5, 5.7, 3.5)
	key.light_energy = 6.0
	key.spot_range = 16.0
	key.spot_angle = 46.0
	key.shadow_enabled = true
	add_child(key)
	key.look_at_from_position(key.position, Vector3(0, 0.4, 0), Vector3.UP)
	for spot: Array in [[Vector3(-6, 4.8, 2.5), Color(1.0, 0.94, 0.86), 2.2, 12.0], [Vector3(6, 4.8, -3), Color(0.82, 0.9, 1.0), 2.0, 12.0],
			[Vector3(-6, 4.4, -5), Color(0.9, 0.94, 1.0), 1.5, 11.0], [Vector3(0, 3.2, 6.5), Color(1.0, 0.97, 0.94), 1.4, 12.0],
			# daylight coming in at the door and out on the lane
			[Vector3(0, 3.6, -8.8), Color(1.0, 0.9, 0.72), 3.5, 12.0], [Vector3(-9, 6.0, -15), Color(1.0, 0.92, 0.78), 4.0, 16.0],
			[Vector3(9, 6.0, -15), Color(1.0, 0.92, 0.78), 4.0, 16.0]]:
		var lamp := OmniLight3D.new()
		lamp.position = spot[0]
		lamp.light_color = spot[1]
		lamp.light_energy = spot[2]
		lamp.omni_range = spot[3]
		add_child(lamp)
	var face := OmniLight3D.new()
	face.position = Vector3(-2.4, 2.3, 3.0)
	face.light_color = Color(1.0, 0.92, 0.84)
	face.light_energy = 1.3
	face.omni_range = 4.5
	add_child(face)
	var probe := ReflectionProbe.new()
	probe.position = Vector3(0, 2.6, 0.5)
	probe.size = Vector3(20, 6.4, 17)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)

## Repaints the car in a livery without rebuilding the room.
func paint(model: PackedScene, colours: Array) -> void:
	car.team_color = colours[1]
	car.setup_visual(model, colours[2])
