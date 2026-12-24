class_name Scenery
## Builds the look of the circuit on top of the Track centre line.

const ADS := ["VELOCITA", "NORDWIND", "AL-RAFIDAIN AIR", "KINETIC", "BABYLON OIL-FREE", "ORBITA", "HELIX TYRES", "SUMER TECH"]

static func pbr(name: String, tint := Color.WHITE, rough := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	var base := "res://assets/textures/%s_" % name
	if ResourceLoader.exists(base + "diff.jpg"):
		m.albedo_texture = load(base + "diff.jpg")
		m.normal_enabled = true
		m.normal_texture = load(base + "nor_gl.jpg")
		m.roughness_texture = load(base + "rough.jpg")
	m.roughness = rough
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func flat(color: Color, rough := 0.7, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m

static func box(parent: Node3D, at: Vector3, size: Vector3, material: Material, yaw := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation.y = yaw
	parent.add_child(node)
	return node

static func road(circuit: Dictionary) -> Material:
	var base := "res://assets/textures/asphalt_02_"
	if not ResourceLoader.exists(base + "diff.jpg"):
		return flat(Color(0.12, 0.12, 0.13), 0.9)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/road.gdshader")
	m.set_shader_parameter("albedo_map", load(base + "diff.jpg"))
	m.set_shader_parameter("normal_map", load(base + "nor_gl.jpg"))
	m.set_shader_parameter("rough_map", load(base + "rough.jpg"))
	m.set_shader_parameter("wetness", circuit.wet)
	m.set_shader_parameter("half_width", circuit.get("half_width", Track.HALF_WIDTH))
	return m

static func build(track: Track, circuit: Dictionary) -> void:
	if circuit.get("city", false):
		await City.build(track, circuit)
		_start(track, flat(Color(0.92, 0.92, 0.9), 0.55), circuit.banner)
		return
	var n := track.count
	var asphalt := road(circuit)
	var grass := pbr(circuit.ground, circuit.ground_tint)
	var gravel := pbr("gravel_floor", Color(1.0, 0.88, 0.7))
	var concrete := pbr("concrete_wall_008", Color(0.86, 0.86, 0.86))
	var white := flat(Color(0.92, 0.92, 0.9), 0.55)
	var paint := flat(Color.WHITE, 0.5)
	paint.vertex_color_use_as_albedo = true

	# ground
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1800, 1800)
	ground.mesh = plane
	var far_grass := grass.duplicate() as StandardMaterial3D
	far_grass.uv1_scale = Vector3(150, 150, 1)
	ground.material_override = far_grass
	var middle := Vector3.ZERO
	for p in track.pos:
		middle += p / float(n)
	ground.position = Vector3(middle.x, -0.06, middle.z)
	track.add_child(ground)

	var hw := Track.HALF_WIDTH
	var line := func(k: int) -> Color:
		return Color(track.racing_line((k + n) % n) * 0.5 + 0.5, 0.0, 0.0)
	track.ribbon(0, n, -hw, hw, 0.0, asphalt, 9.0, line)
	track.ribbon(0, n, -hw + 0.15, -hw + 0.4, 0.008, white)
	track.ribbon(0, n, hw - 0.4, hw - 0.15, 0.008, white)
	# paved verge, then grass to the barrier
	for s: float in [-1.0, 1.0]:
		track.ribbon(0, n, s * hw, s * (hw + 2.6), -0.01, concrete, 6.0)
		track.ribbon(0, n, s * (hw + 2.6), s * (Track.WALL + 0.6), -0.02, grass, 11.0)

	# kerbs on both sides of every corner, gravel outside the tight ones
	var stripe := func(k: int) -> Color:
		return Color(0.75, 0.03, 0.03) if int(floor(k / 1.0)) % 2 == 0 else Color(0.93, 0.93, 0.9)
	var i := 0
	while i < n:
		if absf(track.curv[i]) > 1.0 / 150.0:
			var j := i
			while j < n and absf(track.curv[j]) > 1.0 / 190.0 and signf(track.curv[j]) == signf(track.curv[i]):
				j += 1
			for s: float in [-1.0, 1.0]:
				track.ribbon(i - 2, j + 2, s * hw, s * (hw + Track.KERB), 0.012, paint, 4.0, stripe, 0.075)
			if absf(track.curv[(i + j) / 2]) > 1.0 / 90.0:
				var out := -signf(track.curv[(i + j) / 2])
				track.ribbon(i - 4, j + 6, out * (hw + 2.6), out * (Track.WALL - 0.8), 0.002, gravel, 5.0)
				_tyres(track, i, j, out * (Track.WALL - 0.55))
			i = j + 1
		else:
			i += 1

	# barriers
	var rail := flat(Color(0.62, 0.65, 0.68), 0.35, 0.85)
	var fence := flat(Color(0.3, 0.32, 0.35, 0.28), 0.5, 0.6)
	fence.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for s: float in [-1.0, 1.0]:
		track.wall(0, n, s * Track.WALL, 0.0, 0.55, concrete)
		track.wall(0, n, s * (Track.WALL + 0.02), 0.68, 0.98, rail)
		track.wall(0, n, s * (Track.WALL + 0.3), 0.98, 3.2, fence)
	_posts(track, rail)
	_start(track, white, circuit.banner)
	_stands(track, concrete)
	_pits(track, concrete)
	_boards(track, circuit.night)
	await track.get_tree().process_frame
	if circuit.trees:
		_trees(track)
	if circuit.rocks:
		_rocks(track)
	if circuit.get("harbour", false):
		_harbour(track)
	if circuit.night:
		_floodlights(track)
		_probes(track)

static func _multi(parent: Node3D, mesh: Mesh, xforms: Array[Transform3D], colors: Array[Color] = []) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
		if not colors.is_empty():
			mm.set_instance_color(k, colors[k])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	parent.add_child(node)
	return node

static func _tyres(track: Track, from_i: int, to_i: int, offset: float) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.2
	torus.outer_radius = 0.45
	torus.rings = 10
	torus.ring_segments = 6
	var mat := flat(Color.WHITE, 0.85)
	mat.vertex_color_use_as_albedo = true
	torus.material = mat
	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var s := from_i * track.step
	var k := 0
	while s < to_i * track.step:
		var p := track.point_at(s, offset)
		for level in 3:
			xforms.append(Transform3D(Basis(), p + Vector3(0, 0.13 + level * 0.25, 0)))
			colors.append(Color(0.8, 0.05, 0.04) if (k / 4) % 2 == 0 else Color(0.03, 0.03, 0.035))
		s += 0.95
		k += 1
	_multi(track, torus, xforms, colors)

static func _posts(track: Track, material: Material) -> void:
	var post := BoxMesh.new()
	post.size = Vector3(0.09, 3.2, 0.09)
	post.material = material
	var xforms: Array[Transform3D] = []
	for i in range(0, track.count, 2):
		for s: float in [-1.0, 1.0]:
			xforms.append(Transform3D(Basis(), track.pos[i] + track.side[i] * s * (Track.WALL + 0.32) + Vector3(0, 1.6, 0)))
	_multi(track, post, xforms)

static func _start(track: Track, white: Material, title: String) -> void:
	var black := flat(Color(0.03, 0.03, 0.035), 0.5)
	for col in 28:
		for row in 2:
			var at := track.point_at(row * 0.5, -Track.HALF_WIDTH + 0.25 + col * 0.5)
			box(track, at + Vector3(0, 0.012, 0), Vector3(0.5, 0.01, 0.5), white if (col + row) % 2 == 0 else black)
	for slot in 8:
		var lat := -3.0 if slot % 2 == 0 else 3.0
		var at := track.point_at(-8.0 - slot * 8.0 + 2.9, lat)
		box(track, at + Vector3(0, 0.012, 0), Vector3(2.6, 0.01, 0.2), white)
	var steel := flat(Color(0.08, 0.09, 0.11), 0.4, 0.8)
	for s: float in [-1.0, 1.0]:
		box(track, track.point_at(6.0, s * 10.0) + Vector3(0, 3.5, 0), Vector3(0.5, 7.0, 0.5), steel)
	box(track, track.point_at(6.0) + Vector3(0, 7.0, 0), Vector3(20.5, 1.1, 0.7), steel)
	var banner := Label3D.new()
	banner.text = "FORMULA RACING  •  " + title
	banner.font_size = 96
	banner.pixel_size = 0.007
	banner.position = track.point_at(6.0) + Vector3(0, 7.0, -0.37)
	banner.rotation.y = PI
	track.add_child(banner)

## A seated onlooker: shoulders in the colour of their shirt, and a head.
static func _spectator() -> ArrayMesh:
	var body := CapsuleMesh.new()
	body.radius = 0.19
	body.height = 0.68
	body.radial_segments = 7
	body.rings = 2
	var head := SphereMesh.new()
	head.radius = 0.115
	head.height = 0.25
	head.radial_segments = 7
	head.rings = 4
	var mesh := ArrayMesh.new()
	for part: Array in [[body, Vector3(0, 0.34, 0)], [head, Vector3(0, 0.79, 0)]]:
		var st := SurfaceTool.new()
		st.append_from(part[0], 0, Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.75)), part[1]))
		st.commit(mesh)
	var cloth := flat(Color.WHITE, 0.9)
	cloth.vertex_color_use_as_albedo = true
	mesh.surface_set_material(0, cloth)
	mesh.surface_set_material(1, flat(Color(0.45, 0.28, 0.19), 0.7))
	return mesh

static func _stands(track: Track, concrete: Material) -> void:
	var roof := flat(Color(0.06, 0.1, 0.2), 0.3, 0.6)
	var steel := flat(Color(0.55, 0.57, 0.6), 0.4, 0.8)
	var person := _spectator()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var palette: Array[Color] = [Color(0.42, 0.08, 0.08), Color(0.07, 0.14, 0.36), Color(0.62, 0.62, 0.6),
		Color(0.5, 0.38, 0.08), Color(0.06, 0.24, 0.15), Color(0.05, 0.05, 0.06), Color(0.16, 0.17, 0.2), Color(0.3, 0.22, 0.14)]
	# [distance along the lap, side]
	for spot: Array in [[-60.0, -1.0], [-105.0, -1.0], [-150.0, -1.0], [30.0, -1.0], [75.0, -1.0],
			[300.0, -1.0], [345.0, -1.0], [820.0, -1.0], [1500.0, 1.0], [2250.0, -1.0]]:
		var s: float = spot[0]
		var dir: float = spot[1]
		var fits := s < track.length
		for end: float in [-20.0, 0.0, 20.0]:
			fits = fits and track.clearance(track.point_at(s + end, dir * (Track.WALL + 11.0))) > Track.WALL + 6.0
		if not fits:
			continue
		var i := track.index_at(s)
		var forward := track.tan[i]
		var away := track.side[i] * dir
		var yaw := atan2(forward.x, forward.z)
		var origin := track.point_at(s, dir * (Track.WALL + 4.0))
		for tier in 7:
			var at := origin + away * (tier * 1.1) + Vector3(0, 0.45 + tier * 0.6, 0)
			box(track, at - Vector3(0, at.y / 2.0 - 0.1, 0), Vector3(1.1, at.y + 0.2, 40.0), concrete, yaw)
			for seat in 56:
				if rng.randf() < 0.82:
					var p := at + forward * (seat * 0.7 - 19.3 + rng.randf_range(-0.12, 0.12)) + Vector3(0, 0.25 + rng.randf_range(-0.05, 0.1), 0)
					xforms.append(Transform3D(Basis(), p))
					colors.append(palette[rng.randi() % palette.size()])
		box(track, origin + away * 4.0 + Vector3(0, 7.4, 0), Vector3(10.5, 0.25, 41.0), roof, yaw)
		for end: float in [-19.5, 0.0, 19.5]:
			box(track, origin + away * 7.8 + forward * end + Vector3(0, 3.7, 0), Vector3(0.25, 7.4, 0.25), steel, yaw)
	_multi(track, person, xforms, colors)

static func _pits(track: Track, concrete: Material) -> void:
	var glass := flat(Color(0.05, 0.1, 0.16), 0.05, 0.9)
	var strip := flat(Color(0.9, 0.95, 1.0), 0.4, 0.0, 1.6)
	var dark := flat(Color(0.04, 0.045, 0.055), 0.5, 0.3)
	var colors: Array[Color] = [Color(0.05, 0.15, 0.55), Color(0.75, 0.04, 0.04), Color(0.0, 0.45, 0.35), Color(0.95, 0.45, 0.02)]
	for bay in 16:
		var s := -150.0 + bay * 13.0
		var i := track.index_at(s)
		var forward := track.tan[i]
		var away := track.side[i]
		var yaw := atan2(forward.x, forward.z)
		var c := track.point_at(s, Track.WALL + 9.0)
		box(track, c + Vector3(0, 2.0, 0), Vector3(9.0, 4.0, 12.6), concrete, yaw)
		box(track, c - away * 4.55 + Vector3(0, 1.5, 0), Vector3(0.12, 3.0, 9.0), dark, yaw)
		box(track, c - away * 4.62 + Vector3(0, 3.45, 0), Vector3(0.12, 0.55, 11.0), flat(colors[bay % 4], 0.3, 0.3), yaw)
		box(track, c + Vector3(0, 5.6, 0), Vector3(10.0, 3.1, 12.9), glass, yaw)
		box(track, c - away * 5.05 + Vector3(0, 4.15, 0), Vector3(0.1, 0.12, 12.9), strip, yaw)
		box(track, c + Vector3(0, 7.3, 0), Vector3(11.4, 0.28, 13.1), dark, yaw)

static func _boards(track: Track, lit: bool) -> void:
	var back := flat(Color(0.03, 0.05, 0.12), 0.4, 0.0, 0.5 if lit else 0.0)
	var n := 0
	var s := 90.0
	while s < track.length:
		var i := track.index_at(s)
		var dir := -1.0 if n % 2 == 0 else 1.0
		# keep clear of the grandstands and pit building on the main straight
		if s > 420.0 and s < track.length - 200.0:
			var forward := track.tan[i]
			var yaw := atan2(forward.x, forward.z)
			var at := track.point_at(s, dir * (Track.WALL - 0.15)) + Vector3(0, 1.45, 0)
			box(track, at, Vector3(0.12, 1.1, 8.0), back, yaw)
			var text := Label3D.new()
			text.text = ADS[n % ADS.size()]
			text.font_size = 120
			text.pixel_size = 0.0065
			text.position = at - track.side[i] * dir * 0.09
			var face := -track.side[i] * dir
			text.rotation.y = atan2(face.x, face.z)
			track.add_child(text)
		n += 1
		s += 130.0

static func _trees(track: Track) -> void:
	var path := "res://assets/tree.glb"
	if not ResourceLoader.exists(path):
		return
	var scene: Node3D = (load(path) as PackedScene).instantiate()
	var parts: Array = []
	_collect(scene, Transform3D.IDENTITY, parts)
	scene.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var places: Array[Transform3D] = []
	var tries := 0
	# keep the forest within a triangle budget that a phone can draw
	var triangles := 0
	for part: Array in parts:
		var mesh := part[0] as ArrayMesh
		if mesh:
			for surface in mesh.get_surface_count():
				triangles += mesh.surface_get_array_index_len(surface) / 3
	var wanted := clampi(900000 / maxi(triangles, 1), 60, 650)
	print("tree triangles ", triangles, ", trees ", wanted)
	while places.size() < wanted and tries < 6000:
		tries += 1
		var i := rng.randi() % track.count
		var dir := -1.0 if rng.randf() < 0.5 else 1.0
		var p := track.pos[i] + track.side[i] * dir * rng.randf_range(Track.WALL + 16.0, Track.WALL + 85.0)
		var found := track.locate(p, -1)
		var near: Vector3 = track.pos[found.index]
		if p.distance_to(near) < Track.WALL + 14.0:
			continue
		var size := rng.randf_range(0.75, 1.35)
		places.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), p))
	for part: Array in parts:
		var xforms: Array[Transform3D] = []
		for place in places:
			xforms.append(place * (part[1] as Transform3D))
		_multi(track, part[0] as Mesh, xforms)

static func _collect(node: Node, xf: Transform3D, out: Array) -> void:
	if node is Node3D:
		xf = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		out.append([(node as MeshInstance3D).mesh, xf])
	for child in node.get_children():
		_collect(child, xf, out)

## Scanned boulders scattered over the desert.
static func _rocks(track: Track) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for id: String in ["boulder_01", "rock_face_01"]:
		var parts := prop_parts(id)
		if parts.is_empty():
			continue
		var places: Array[Transform3D] = []
		var tries := 0
		while places.size() < 45 and tries < 1500:
			tries += 1
			var i := rng.randi() % track.count
			var dir := -1.0 if rng.randf() < 0.5 else 1.0
			var p := track.pos[i] + track.side[i] * dir * rng.randf_range(Track.WALL + 8.0, Track.WALL + 90.0)
			if track.clearance(p) < Track.WALL + 7.0:
				continue
			var size := rng.randf_range(1.0, 3.2)
			places.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), p + Vector3(0, -0.2, 0)))
		for part: Array in parts:
			var xforms: Array[Transform3D] = []
			for place in places:
				xforms.append(place * (part[1] as Transform3D))
			_multi(track, part[0] as Mesh, xforms)

## The meshes of a downloaded prop with their place inside it.
static func prop_parts(id: String) -> Array:
	var path := "res://assets/props/%s/%s.gltf" % [id, id]
	var parts: Array = []
	if not ResourceLoader.exists(path):
		return parts
	var scene: Node3D = (load(path) as PackedScene).instantiate()
	_collect(scene, Transform3D.IDENTITY, parts)
	scene.free()
	return parts

static func prop(parent: Node3D, id: String, at: Vector3, yaw := 0.0, size := 1.0) -> void:
	var path := "res://assets/props/%s/%s.gltf" % [id, id]
	if not ResourceLoader.exists(path):
		return
	var node: Node3D = (load(path) as PackedScene).instantiate()
	node.position = at
	node.rotation.y = yaw
	node.scale = Vector3.ONE * size
	parent.add_child(node)

static func _floodlights(track: Track) -> void:
	var steel := flat(Color(0.2, 0.22, 0.25), 0.4, 0.8)
	var lamp := flat(Color(0.95, 0.97, 1.0), 0.4, 0.0, 6.0)
	var colors: Array[Color] = [Color(1.0, 0.95, 0.86), Color(0.8, 0.88, 1.0), Color(1.0, 0.88, 0.7)]
	var s := 0.0
	var k := 0
	while s < track.length - 20.0:
		var i := track.index_at(s)
		var dir := -1.0 if k % 2 == 0 else 1.0
		var foot := track.point_at(s, dir * (Track.WALL + 1.2))
		box(track, foot + Vector3(0, 6.0, 0), Vector3(0.3, 12.0, 0.3), steel)
		var head := foot + Vector3(0, 12.0, 0) - track.side[i] * dir * 1.2
		var yaw := atan2(track.tan[i].x, track.tan[i].z)
		box(track, head, Vector3(2.0, 0.35, 0.9), lamp, yaw)
		var light := SpotLight3D.new()
		light.position = head + Vector3(0, -0.3, 0)
		light.light_color = colors[k % colors.size()]
		light.light_energy = 9.0
		light.light_specular = 1.6
		light.spot_range = 42.0
		light.spot_angle = 68.0
		light.spot_attenuation = 0.8
		light.distance_fade_enabled = true
		light.distance_fade_begin = 180.0
		light.distance_fade_length = 40.0
		track.add_child(light)
		light.look_at_from_position(light.position, track.point_at(s, dir * -1.0), Vector3.UP)
		s += 30.0
		k += 1

## Once-rendered probes give the wet road real reflections of its surroundings.
static func _probes(track: Track) -> void:
	for k in 8:
		var s := track.length * k / 8.0
		var probe := ReflectionProbe.new()
		probe.position = track.point_at(s) + Vector3(0, 4.0, 0)
		probe.size = Vector3(130, 30, 130)
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.box_projection = false
		probe.max_distance = 180.0
		track.add_child(probe)

## A corrugated shipping container, ribs and all, coloured per instance.
static func _container() -> ArrayMesh:
	var st := SurfaceTool.new()
	var shell := BoxMesh.new()
	shell.size = Vector3(2.44, 2.59, 12.19)
	st.append_from(shell, 0, Transform3D.IDENTITY)
	var rib := BoxMesh.new()
	rib.size = Vector3(0.07, 2.4, 0.22)
	for side: float in [-1.0, 1.0]:
		for k in 24:
			st.append_from(rib, 0, Transform3D(Basis.IDENTITY, Vector3(side * 1.245, 0, -5.75 + k * 0.5)))
	var mesh := st.commit()
	var paint := flat(Color.WHITE, 0.55, 0.35)
	paint.vertex_color_use_as_albedo = true
	mesh.surface_set_material(0, paint)
	return mesh

## Container yards and cranes along the quays.
static func _harbour(track: Track) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var colours: Array[Color] = [Color(0.45, 0.07, 0.05), Color(0.05, 0.17, 0.36), Color(0.06, 0.28, 0.2),
		Color(0.62, 0.34, 0.04), Color(0.55, 0.56, 0.58), Color(0.3, 0.05, 0.03)]
	var xforms: Array[Transform3D] = []
	var paints: Array[Color] = []
	var s := 60.0
	while s < track.length:
		var i := track.index_at(s)
		var dir := 1.0 if rng.randf() < 0.5 else -1.0
		var out := Track.WALL + rng.randf_range(14.0, 34.0)
		var centre := track.pos[i] + track.side[i] * dir * out
		if track.clearance(centre) > Track.WALL + 11.0:
			var yaw := atan2(track.tan[i].x, track.tan[i].z)
			var basis := Basis(Vector3.UP, yaw)
			for column in 3:
				for level in rng.randi_range(1, 3):
					var at := centre + basis * Vector3((column - 1) * 2.55, 1.3 + level * 2.6, 0)
					xforms.append(Transform3D(basis, at))
					paints.append(colours[rng.randi() % colours.size()])
		s += 26.0
	_multi(track, _container(), xforms, paints)
	var steel := flat(Color(0.75, 0.42, 0.05), 0.45, 0.6)
	for k in 5:
		var i := track.index_at(track.length * (k + 0.4) / 5.0)
		var foot := track.pos[i] + track.side[i] * (Track.WALL + 75.0)
		if track.clearance(foot) < Track.WALL + 40.0:
			continue
		for x: float in [-9.0, 9.0]:
			box(track, foot + Vector3(x, 17.0, 0), Vector3(1.4, 34.0, 1.4), steel)
		box(track, foot + Vector3(0, 34.0, 0), Vector3(22.0, 1.8, 2.0), steel)
		box(track, foot + Vector3(0, 36.5, 14.0), Vector3(1.6, 1.4, 46.0), steel)
