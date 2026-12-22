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

static func build(track: Track) -> void:
	var n := track.count
	var asphalt := pbr("asphalt_02", Color(0.62, 0.63, 0.66), 0.92)
	var grass := pbr("aerial_grass_rock", Color(0.62, 0.82, 0.42))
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
	ground.position = Vector3(230, -0.06, 80)
	track.add_child(ground)

	var hw := Track.HALF_WIDTH
	track.ribbon(0, n, -hw, hw, 0.0, asphalt, 9.0)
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
	_start(track, white)
	_stands(track, concrete)
	_pits(track, concrete)
	_boards(track)
	_trees(track)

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

static func _start(track: Track, white: Material) -> void:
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
	banner.text = "FORMULA RACING  •  BABIL GRAND PRIX"
	banner.font_size = 96
	banner.pixel_size = 0.007
	banner.position = track.point_at(6.0) + Vector3(0, 7.0, -0.37)
	banner.rotation.y = PI
	track.add_child(banner)

static func _stands(track: Track, concrete: Material) -> void:
	var roof := flat(Color(0.06, 0.1, 0.2), 0.3, 0.6)
	var steel := flat(Color(0.55, 0.57, 0.6), 0.4, 0.8)
	var person := CapsuleMesh.new()
	person.radius = 0.23
	person.height = 0.95
	person.radial_segments = 6
	person.rings = 2
	var cloth := flat(Color.WHITE, 0.9)
	cloth.vertex_color_use_as_albedo = true
	person.material = cloth
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var palette: Array[Color] = [Color(0.8, 0.1, 0.1), Color(0.1, 0.3, 0.8), Color(0.95, 0.95, 0.95),
		Color(0.95, 0.7, 0.05), Color(0.05, 0.5, 0.25), Color(0.08, 0.08, 0.1)]
	# [distance along the lap, side]
	for spot: Array in [[-60.0, -1.0], [-105.0, -1.0], [-150.0, -1.0], [30.0, -1.0], [75.0, -1.0],
			[300.0, -1.0], [345.0, -1.0], [820.0, -1.0], [1500.0, 1.0], [2250.0, -1.0]]:
		var s: float = spot[0]
		var dir: float = spot[1]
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
					var p := at + forward * (seat * 0.7 - 19.3) + Vector3(0, 0.62, 0)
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

static func _boards(track: Track) -> void:
	var back := flat(Color(0.03, 0.05, 0.12), 0.4)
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
