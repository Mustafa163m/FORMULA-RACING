class_name Podium
## Three steps, the first three drivers, a cup and falling confetti.

static func build(track: Track, order: Array[Car]) -> Node3D:
	var root := Node3D.new()
	var at := track.point_at(34.0)
	var i := track.index_at(34.0)
	var forward := track.tan[i]
	root.position = at
	# the steps face back down the straight, towards the camera
	root.rotation.y = atan2(-forward.x, -forward.z)
	track.add_child(root)
	var white := Scenery.flat(Color(0.82, 0.84, 0.88), 0.2, 0.3)
	var dark := Scenery.flat(Color(0.02, 0.04, 0.1), 0.3, 0.5)
	# [x, height, number]
	var steps: Array = [[0.0, 0.9, "1"], [-1.7, 0.6, "2"], [1.7, 0.4, "3"]]
	var models: Array[String] = ["mechanic", "engineer", "mechanic2"]
	for k in 3:
		var x: float = steps[k][0]
		var h: float = steps[k][1]
		Scenery.box(root, Vector3(x, h / 2.0, 0), Vector3(1.6, h, 1.4), white)
		var number := Label3D.new()
		number.text = steps[k][2]
		number.font_size = 320
		number.pixel_size = 0.00125
		number.outline_size = 19
		number.modulate = Color(0.02, 0.05, 0.15)
		number.position = Vector3(x, h / 2.0, 0.72)
		root.add_child(number)
		var car := order[k]
		var role: String = "mechanic" if car.is_player else models[(Race.index_of(car.driver)) % 3]
		var person := People.create(role, "cheer" if k == 0 else ("talk" if k == 1 else "wait"), car.team_color.lightened(0.12))
		if person:
			person.position = Vector3(x, h, 0)
			root.add_child(person)
		var name := Label3D.new()
		name.text = car.driver
		name.font_size = 200
		name.pixel_size = 0.0012
		name.outline_size = 30
		name.position = Vector3(x, h + 2.25, 0)
		name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		root.add_child(name)
	Scenery.box(root, Vector3(0, 2.25, -1.3), Vector3(7.0, 4.5, 0.2), dark)
	var banner := Label3D.new()
	banner.text = "FORMULA 1"
	banner.font_size = 320
	banner.pixel_size = 0.00175
	banner.outline_size = 24
	banner.position = Vector3(0, 4.0, -1.18)
	root.add_child(banner)
	_cup(root, Vector3(0.55, 0.9, 0.45))
	var light := OmniLight3D.new()
	light.position = Vector3(0, 3.0, 2.6)
	light.light_energy = 2.0
	light.omni_range = 8.0
	root.add_child(light)
	_confetti(root)
	return root

static func _cup(root: Node3D, at: Vector3) -> void:
	var gold := Scenery.flat(Color(1.0, 0.74, 0.22), 0.16, 1.0)
	for part: Array in [[0.11, 0.13, 0.08, 0.04], [0.025, 0.025, 0.16, 0.16], [0.15, 0.045, 0.24, 0.36]]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = part[0]
		mesh.bottom_radius = part[1]
		mesh.height = part[2]
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = gold
		node.position = at + Vector3(0, part[3], 0)
		root.add_child(node)
	for side: float in [-1.0, 1.0]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.055
		ring.outer_radius = 0.075
		var handle := MeshInstance3D.new()
		handle.mesh = ring
		handle.material_override = gold
		handle.position = at + Vector3(side * 0.17, 0.38, 0)
		handle.rotation.x = PI / 2.0
		root.add_child(handle)

static func _confetti(root: Node3D) -> void:
	var paper := QuadMesh.new()
	paper.size = Vector2(0.06, 0.09)
	var material := Scenery.flat(Color.WHITE, 0.4, 0.2, 0.35)
	material.vertex_color_use_as_albedo = true
	paper.material = material
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 0.8, 0.1), Color(0.0, 0.8, 1.0), Color(1, 0.15, 0.2), Color(1, 1, 1)])
	ramp.offsets = PackedFloat32Array([0.0, 0.34, 0.67, 1.0])
	var fall := CPUParticles3D.new()
	fall.mesh = paper
	fall.amount = 450
	fall.lifetime = 5.0
	fall.preprocess = 2.0
	fall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fall.emission_box_extents = Vector3(4.0, 0.2, 1.8)
	fall.position = Vector3(0, 5.0, 0.3)
	fall.direction = Vector3(0, -1, 0)
	fall.gravity = Vector3(0, -0.9, 0)
	fall.initial_velocity_min = 0.3
	fall.initial_velocity_max = 1.0
	fall.angle_max = 180.0
	fall.particle_flag_rotate_y = true
	fall.angular_velocity_min = -240.0
	fall.angular_velocity_max = 240.0
	fall.color_initial_ramp = ramp
	root.add_child(fall)
