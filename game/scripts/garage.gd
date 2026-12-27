class_name Garage
extends Node3D
## The team's workshop: polished floor, the car under the lights and the crew.

const CAR_AT := Vector3(0, 0.1, 0)

var car: Car
var boss: Node3D
var engineer: Node3D
var mechanics: Array[Node3D] = []

func build(model: PackedScene, colours: Array, team_name := "") -> void:
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.045, 0.05, 0.062)
	floor_mat.roughness = 0.1
	floor_mat.metallic = 0.25
	if ResourceLoader.exists("res://assets/textures/concrete_wall_008_nor_gl.jpg"):
		floor_mat.normal_enabled = true
		floor_mat.normal_texture = load("res://assets/textures/concrete_wall_008_nor_gl.jpg")
		floor_mat.normal_scale = 0.12
		floor_mat.uv1_scale = Vector3(5, 5, 1)
	Scenery.box(self, Vector3(0, -0.1, 0), Vector3(20, 0.2, 18), floor_mat)
	var walls := Scenery.pbr("concrete_wall_008", Color(0.62, 0.65, 0.72))
	walls.uv1_triplanar = true
	walls.uv1_scale = Vector3(0.25, 0.25, 0.25)
	Scenery.box(self, Vector3(0, 3.0, -7.6), Vector3(20, 6.2, 0.4), walls)
	Scenery.box(self, Vector3(-10.0, 3.0, 0), Vector3(0.4, 6.2, 18), walls)
	Scenery.box(self, Vector3(10.0, 3.0, 0), Vector3(0.4, 6.2, 18), walls)
	var dark := Scenery.flat(Color(0.02, 0.022, 0.028), 0.6, 0.4)
	Scenery.box(self, Vector3(0, 6.2, 0), Vector3(20, 0.2, 18), dark)
	var strip := Scenery.flat(Color(0.92, 0.95, 1.0), 0.4, 0.0, 3.0)
	for x: float in [-6.0, -2.0, 2.0, 6.0]:
		Scenery.box(self, Vector3(x, 6.0, -0.5), Vector3(0.25, 0.08, 11.0), strip)
	var team: Color = colours[1]
	var accent: Color = colours[2]
	var band := Scenery.flat(accent, 0.3, 0.2, 1.4)
	Scenery.box(self, Vector3(0, 1.05, -7.36), Vector3(19.6, 0.09, 0.04), band)
	Scenery.box(self, Vector3(0, 4.9, -7.36), Vector3(19.6, 0.09, 0.04), band)
	Scenery.box(self, Vector3(0, 3.0, -7.37), Vector3(10.5, 2.5, 0.05), Scenery.flat(team, 0.25, 0.3))
	var title := Label3D.new()
	title.text = "FORMULA 1"
	title.font_size = 320
	title.pixel_size = 0.00325
	title.outline_size = 19
	title.outline_size = 0
	title.position = Vector3(0, 3.25, -7.3)
	add_child(title)
	var sub := Label3D.new()
	sub.text = team_name
	var face_font := "res://assets/fonts/cairo.ttf"
	if ResourceLoader.exists(face_font):
		sub.font = load(face_font)
	sub.font_size = 240
	sub.pixel_size = 0.0018
	sub.outline_size = 30
	sub.modulate = accent.lightened(0.3)
	sub.position = Vector3(0, 2.3, -7.3)
	add_child(sub)

	# turntable with a lit rim
	var disc := CylinderMesh.new()
	disc.top_radius = 3.5
	disc.bottom_radius = 3.6
	disc.height = 0.1
	disc.radial_segments = 72
	var plate := MeshInstance3D.new()
	plate.mesh = disc
	plate.material_override = Scenery.flat(Color(0.09, 0.095, 0.11), 0.18, 0.7)
	plate.position = Vector3(0, 0.05, 0)
	add_child(plate)
	var ring := TorusMesh.new()
	ring.inner_radius = 3.52
	ring.outer_radius = 3.58
	ring.rings = 96
	var rim := MeshInstance3D.new()
	rim.mesh = ring
	rim.material_override = Scenery.flat(accent, 0.3, 0.0, 3.5)
	rim.position = Vector3(0, 0.1, 0)
	add_child(rim)

	car = Car.new()
	add_child(car)
	car.setup_visual(model, accent)
	paint(model, colours)
	car.position = CAR_AT
	_tyre_racks(model)
	Scenery.prop(self, "metal_tool_chest", Vector3(-7.2, 0, -6.4), 0.2)
	Scenery.prop(self, "metal_tool_chest", Vector3(-5.6, 0, -6.6), -0.05)
	Scenery.prop(self, "metal_tool_chest", Vector3(7.0, 0, -6.5), -0.25)
	Scenery.prop(self, "barrel_03", Vector3(8.6, 0, -5.4))
	Scenery.prop(self, "barrel_03", Vector3(8.7, 0, -4.4), 1.7)
	Scenery.prop(self, "wooden_crate_02", Vector3(-8.6, 0, -4.6), 0.4)
	Scenery.prop(self, "propane_tank", Vector3(5.6, 0, -6.6), 0.9)

	boss = _person("boss", Vector3(-3.3, 0, 1.3), 0.9, "idle", team)
	engineer = _person("engineer", Vector3(4.6, 0, 0.9), -1.0, "talk", team)
	mechanics = []
	mechanics.append(_person("mechanic", Vector3(-4.4, 0, -3.3), 0.7, "wait", team))
	mechanics.append(_person("mechanic2", Vector3(4.5, 0, -3.1), -0.7, "idle", team))

	var key := SpotLight3D.new()
	key.position = Vector3(2.5, 5.8, 3.5)
	key.light_energy = 7.0
	key.spot_range = 16.0
	key.spot_angle = 46.0
	key.shadow_enabled = true
	add_child(key)
	key.look_at_from_position(key.position, Vector3(0, 0.4, 0), Vector3.UP)
	for spot: Array in [[Vector3(-6, 5.2, 3), Color(1.0, 0.93, 0.84), 2.4], [Vector3(6, 5.2, -3), Color(0.8, 0.88, 1.0), 2.2],
			[Vector3(-5, 4.6, -5), Color(0.85, 0.9, 1.0), 1.6], [Vector3(0, 3.0, 7), Color(1.0, 0.97, 0.94), 1.4]]:
		var lamp := OmniLight3D.new()
		lamp.position = spot[0]
		lamp.light_color = spot[1]
		lamp.light_energy = spot[2]
		lamp.omni_range = 13.0
		add_child(lamp)
	# washes that show the walls, and a soft light on whoever is talking
	for x: float in [-7.0, 0.0, 7.0]:
		var wash := OmniLight3D.new()
		wash.position = Vector3(x, 4.4, -5.6)
		wash.light_color = Color(0.82, 0.88, 1.0)
		wash.light_energy = 1.8
		wash.omni_range = 8.0
		add_child(wash)
	var face := OmniLight3D.new()
	face.position = Vector3(-2.0, 2.3, 2.6)
	face.light_color = Color(1.0, 0.92, 0.84)
	face.light_energy = 1.6
	face.omni_range = 4.5
	add_child(face)
	var probe := ReflectionProbe.new()
	probe.position = Vector3(0, 2.6, 0)
	probe.size = Vector3(20, 6.4, 18)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)

## Repaints the car in a livery without rebuilding the room.
func paint(model: PackedScene, colours: Array) -> void:
	car.team_color = colours[1]
	car.setup_visual(model, colours[2])

func _person(role: String, at: Vector3, yaw: float, move: String, team: Color) -> Node3D:
	var person := People.create(role, move, team)
	if person:
		person.position = at
		person.rotation.y = yaw
		add_child(person)
	return person

## Spare wheels taken from the car itself, stacked against the wall.
func _tyre_racks(model: PackedScene) -> void:
	var source: Node3D = model.instantiate()
	var wheel := source.find_child("wheel_RL", true, false) as Node3D
	if wheel:
		for stack in 4:
			for level in 3:
				var spare := wheel.duplicate() as Node3D
				spare.transform = Transform3D(Basis(Vector3(0, 0, 1), PI / 2.0), Vector3(-3.2 + stack * 0.9 - 0.0, 0.2 + level * 0.38, -6.7))
				if stack > 1:
					spare.position.x += 3.7
				add_child(spare)
	source.free()
