class_name City
## A real part of Baghdad, built from its map: every street, the river, the
## bridges and the outline of each building where it stands.

const CHUNK := 160.0
const BED := -6.0 # water level under the streets
const TINTS: Array[Color] = [Color(0.66, 0.5, 0.28), Color(0.72, 0.58, 0.36), Color(0.7, 0.64, 0.52),
	Color(0.78, 0.74, 0.66), Color(0.58, 0.42, 0.28), Color(0.62, 0.6, 0.56), Color(0.74, 0.62, 0.48),
	Color(0.8, 0.78, 0.74), Color(0.55, 0.36, 0.24), Color(0.66, 0.68, 0.66)]

static var _loaded: Dictionary = {}

static func data(circuit: Dictionary) -> Dictionary:
	var path: String = circuit.data
	if not _loaded.has(path):
		_loaded[path] = JSON.parse_string(FileAccess.get_file_as_string(path))
	return _loaded[path]

static func pairs(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size() - 1, 2):
		out.append(Vector2(flat[i], flat[i + 1]))
	return out

# MARK: mesh helpers

## Collects triangles per square of the map so that the camera can cull them.
class Batch:
	var tools: Dictionary = {}

	func at(p: Vector3) -> SurfaceTool:
		var cell := Vector2i(floori(p.x / City.CHUNK), floori(p.z / City.CHUNK))
		if not tools.has(cell):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[cell] = st
		return tools[cell]

	func commit(parent: Node3D, material: Material, reach := 0.0, shadows := false, tangents := false) -> void:
		for cell: Vector2i in tools.keys():
			var st: SurfaceTool = tools[cell]
			tools.erase(cell)
			if tangents:
				st.generate_tangents()
			var node := MeshInstance3D.new()
			node.mesh = st.commit()
			node.material_override = material
			if reach > 0.0:
				node.visibility_range_end = reach
			if not shadows:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(node)

static func _vertex(st: SurfaceTool, p: Vector3, normal: Vector3, uv: Vector2) -> void:
	st.set_normal(normal)
	st.set_uv(uv)
	st.add_vertex(p)

## A flat triangle facing the sky, with its texture laid on the world.
static func _up(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, scale: float) -> void:
	if (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x) < 0.0:
		var t := b
		b = c
		c = t
	for p: Vector3 in [a, b, c]:
		_vertex(st, p, Vector3.UP, Vector2(p.x, p.z) / scale)

## A vertical rectangle from a to b that is seen from the side `normal` points to.
static func _wall(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, normal: Vector3, u: float) -> void:
	var u1 := u + a.distance_to(b)
	var quad := [[Vector3(a.x, y0, a.y), Vector2(u, y0)], [Vector3(b.x, y0, b.y), Vector2(u1, y0)],
		[Vector3(b.x, y1, b.y), Vector2(u1, y1)], [Vector3(a.x, y1, a.y), Vector2(u, y1)]]
	var along := Vector3(b.x - a.x, 0.0, b.y - a.y)
	var order := [0, 3, 2, 0, 2, 1] if along.dot((-normal).cross(Vector3.UP)) > 0.0 else [0, 1, 2, 0, 2, 3]
	for q: int in order:
		_vertex(st, quad[q][0], normal, quad[q][1])

# MARK: building the city

static func build(track: Track, circuit: Dictionary, progress := Callable()) -> void:
	var tree := track.get_tree()
	_planted.clear()
	# the loading bar keeps moving, so that a long build never looks like a hang
	var step := func(part: float):
		if progress.is_valid():
			progress.call(part)
	var d := data(circuit)
	var water: Array[PackedVector2Array] = []
	for flat: Array in d.water:
		water.append(pairs(flat))
	await _ground(track, water)
	step.call(0.1)
	await tree.process_frame
	_streets(track, d.roads)
	step.call(0.2)
	await tree.process_frame
	_greens(track, d.green)
	_medians(track, d.medians)
	_crossings(track, d.crossings)
	_signals(track, d.signals)
	step.call(0.28)
	await tree.process_frame
	_course(track, circuit, water, d.roads)
	step.call(0.4)
	await tree.process_frame
	await _houses(track, circuit, d, water)
	step.call(0.7)
	_furniture(track, water, d)
	await tree.process_frame
	_signs(track, d.signs)
	step.call(0.75)
	for mark: Array in d.landmarks:
		var at := Vector3(mark[1], 0.0, mark[2])
		match mark[0]:
			"shrine":
				_shrine(track, at)
			"hanifa":
				_mosque(track, at)
			"clock":
				_clock(track, at)
	_plant(track)
	await tree.process_frame
	await merge(track, step)
	# the parsed map is several times the size of its file: not kept
	_loaded.erase(circuit.data)

## Thousands of small pieces would each be a draw call. Pieces that look alike and
## stand close together become one mesh, one group at a time: holding every group
## open at once took more memory than a phone has.
static func merge(root: Node3D, step := Callable()) -> void:
	var groups: Dictionary = {}
	var left: Dictionary = {} # node -> surfaces still to be copied
	for node: Node in root.get_children():
		var m := node as MeshInstance3D
		if m == null or m.mesh == null or m.get_child_count() > 0:
			continue
		var box := m.transform * m.mesh.get_aabb()
		if box.size.x > 300.0 or box.size.z > 300.0:
			continue
		var reach := m.visibility_range_end
		var cell := clampf(reach * 0.5, 80.0, 180.0) if reach > 0.0 else 180.0
		var middle := box.get_center()
		var place := Vector2i(floori(middle.x / cell), floori(middle.z / cell))
		var mergeable := true
		for k in m.mesh.get_surface_count():
			if m.mesh is ArrayMesh and (m.mesh as ArrayMesh).surface_get_primitive_type(k) != Mesh.PRIMITIVE_TRIANGLES:
				mergeable = false
		if not mergeable:
			continue
		for k in m.mesh.get_surface_count():
			var material := m.get_active_material(k)
			var format := 0
			if m.mesh is ArrayMesh:
				format = (m.mesh as ArrayMesh).surface_get_format(k)
			else:
				var arrays := m.mesh.surface_get_arrays(k)
				for a in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
					if arrays[a] != null:
						format |= 1 << a
			format &= Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR \
				| Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2 | Mesh.ARRAY_FORMAT_INDEX
			var key := [_looks(material), format, m.cast_shadow, int(reach), place]
			if not groups.has(key):
				groups[key] = [material, reach, m.cast_shadow, cell, []]
			groups[key][4].append([m, k])
			left[m] = left.get(m, 0) + 1
	var done := 0
	var total := groups.size()
	var last := Time.get_ticks_msec()
	for key: Array in groups.keys():
		var group: Array = groups[key]
		groups.erase(key)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for part: Array in group[4]:
			var m: MeshInstance3D = part[0]
			st.append_from(m.mesh, part[1], m.transform)
			left[m] -= 1
			if left[m] == 0:
				left.erase(m)
				root.remove_child(m)
				m.free()
		var node := MeshInstance3D.new()
		node.mesh = st.commit()
		node.material_override = group[0]
		# the range is measured from the middle of the merged patch, not from each piece
		if group[1] > 0.0:
			node.visibility_range_end = group[1] + group[3] * 0.7
		node.cast_shadow = group[2]
		root.add_child(node)
		done += 1
		if Time.get_ticks_msec() - last > 50 and root.is_inside_tree():
			if step.is_valid():
				step.call(0.75 + 0.25 * done / total)
			await root.get_tree().process_frame
			last = Time.get_ticks_msec()

## Two materials with the same answer here draw identically.
static func _looks(material: Material) -> Variant:
	var m := material as StandardMaterial3D
	if m == null:
		return material.get_instance_id() if material else 0
	return [m.albedo_color, m.roughness, m.metallic, m.cull_mode, m.shading_mode, m.transparency,
		m.vertex_color_use_as_albedo, m.backlight_enabled, m.uv1_scale, m.uv1_triplanar,
		m.emission_enabled, m.emission, m.emission_energy_multiplier,
		m.albedo_texture.get_rid() if m.albedo_texture else RID()]

static func _ground(track: Track, water: Array[PackedVector2Array]) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in track.pos:
		lo = lo.min(Vector2(p.x, p.z))
		hi = hi.max(Vector2(p.x, p.z))
	lo -= Vector2(700, 700)
	hi += Vector2(700, 700)
	var boxes: Array[Rect2] = []
	for ring in water:
		var r := Rect2(ring[0], Vector2.ZERO)
		for p in ring:
			r = r.expand(p)
		boxes.append(r)
	var earth := Scenery.pbr("gravel_floor", Color(0.56, 0.52, 0.46))
	var batch := Batch.new()
	var tile := 80.0
	var y := lo.y
	var row := 0
	while y < hi.y:
		var x := lo.x
		while x < hi.x:
			var square := PackedVector2Array([Vector2(x, y), Vector2(x + tile, y), Vector2(x + tile, y + tile), Vector2(x, y + tile)])
			var pieces: Array[PackedVector2Array] = [square]
			for k in water.size():
				if not boxes[k].intersects(Rect2(x, y, tile, tile)):
					continue
				var left: Array[PackedVector2Array] = []
				for piece in pieces:
					for part in Geometry2D.clip_polygons(piece, water[k]):
						if not Geometry2D.is_polygon_clockwise(part):
							left.append(part)
				pieces = left
			for piece in pieces:
				var indices := Geometry2D.triangulate_polygon(piece)
				for t in range(0, indices.size() - 2, 3):
					var v: Array[Vector3] = []
					for k in 3:
						var q := piece[indices[t + k]]
						v.append(Vector3(q.x, -0.07, q.y))
					_up(batch.at(v[0]), v[0], v[1], v[2], 9.0)
			x += tile
		y += tile
		row += 1
		if row % 12 == 0:
			await track.get_tree().process_frame
	batch.commit(track, earth, 0.0, false, true)

	# the river and its banks
	var river := ShaderMaterial.new()
	river.shader = load("res://shaders/water.gdshader")
	var bank := Scenery.pbr("concrete_wall_008", Color(0.55, 0.5, 0.42))
	var surface := Batch.new()
	var sides := Batch.new()
	for ring in water:
		var indices := Geometry2D.triangulate_polygon(ring)
		for t in range(0, indices.size() - 2, 3):
			var v: Array[Vector3] = []
			for k in 3:
				var q := ring[indices[t + k]]
				v.append(Vector3(q.x, BED, q.y))
			_up(surface.at(v[0]), v[0], v[1], v[2], 9.0)
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			var across := (b - a).orthogonal().normalized()
			if not Geometry2D.is_point_in_polygon((a + b) / 2.0 + across * 0.5, ring):
				across = -across
			_wall(sides.at(Vector3(a.x, 0, a.y)), a, b, BED, -0.07, Vector3(across.x, 0, across.y), 0.0)
	surface.commit(track, river)
	sides.commit(track, bank, 0.0, false, true)

static func _streets(track: Track, roads: Array) -> void:
	var asphalt := Scenery.pbr("asphalt_02", Color(0.55, 0.55, 0.56))
	var batch := Batch.new()
	var lift := 0
	for road: Array in roads:
		var half: float = road[0] / 2.0
		var line := pairs(road[2])
		# neighbouring streets sit a hair apart in height so they never shimmer
		lift = (lift + 1) % 7
		var y := -0.045 + lift * 0.003
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			var along := (b - a).normalized()
			var n := along.orthogonal() * half
			a -= along * minf(half * 0.5, 2.0)
			b += along * minf(half * 0.5, 2.0)
			var v0 := Vector3(a.x + n.x, y, a.y + n.y)
			var v1 := Vector3(b.x + n.x, y, b.y + n.y)
			var v2 := Vector3(b.x - n.x, y, b.y - n.y)
			var v3 := Vector3(a.x - n.x, y, a.y - n.y)
			var st := batch.at(v0)
			_up(st, v0, v1, v2, 7.0)
			_up(st, v0, v2, v3, 7.0)
	batch.commit(track, asphalt, 900.0, false, true)

	# broken white lines down the middle of the main streets
	var paint := Batch.new()
	for road: Array in roads:
		if road[3] == 0:
			continue
		var line := pairs(road[2])
		var carry := 0.0
		for i in line.size() - 1:
			var length := line[i].distance_to(line[i + 1])
			var along := (line[i + 1] - line[i]) / maxf(length, 0.01)
			var at := carry
			while at < length:
				_patch(paint, line[i] + along * (at + 1.5), along, 3.0, 0.14, -0.018)
				at += 9.0
			carry = at - length
	paint.commit(track, Scenery.flat(Color(0.82, 0.82, 0.78), 0.6), 260.0)

## A flat rectangle on the ground, `along` long and `wide` across.
static func _patch(batch: Batch, at: Vector2, along: Vector2, length: float, wide: float, y: float) -> void:
	var a := along * length / 2.0
	var n := along.orthogonal() * wide / 2.0
	var v: Array[Vector3] = []
	for p: Vector2 in [at - a + n, at + a + n, at + a - n, at - a - n]:
		v.append(Vector3(p.x, y, p.y))
	var st := batch.at(v[0])
	_up(st, v[0], v[1], v[2], 4.0)
	_up(st, v[0], v[2], v[3], 4.0)

## Lawns, parks and pitches where the map draws them, with trees and tufts.
static func _greens(track: Track, green: Array) -> void:
	var lawn := Batch.new()
	var pitch := Batch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var tufts: Dictionary = {}
	var palms: Dictionary = {}
	for entry: Array in green:
		var ring := pairs(entry[1])
		var indices := Geometry2D.triangulate_polygon(ring)
		var into := pitch if entry[0] == 1 else lawn
		for t in range(0, indices.size() - 2, 3):
			var a := ring[indices[t]]
			var b := ring[indices[t + 1]]
			var c := ring[indices[t + 2]]
			var v0 := Vector3(a.x, -0.02, a.y)
			_up(into.at(v0), v0, Vector3(b.x, -0.02, b.y), Vector3(c.x, -0.02, c.y), 7.0)
			if entry[0] == 1:
				continue
			# scatter in proportion to the size of the piece
			var size := absf((b - a).cross(c - a)) / 2.0
			for k in mini(int(size / 14.0 + rng.randf()), 160):
				var r := sqrt(rng.randf())
				var s := rng.randf()
				var p := a * (1.0 - r) + b * (r * (1.0 - s)) + c * (r * s)
				var at := Vector3(p.x, -0.02, p.y)
				var away := track.clearance(at)
				if away > 45.0 or away < track.wall_at + 0.8:
					continue
				_add(tufts, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.4)), at))
			for k in mini(int(size / 260.0 + rng.randf()), 40):
				var r := sqrt(rng.randf())
				var s := rng.randf()
				var p := a * (1.0 - r) + b * (r * (1.0 - s)) + c * (r * s)
				var at := Vector3(p.x, -0.02, p.y)
				if track.clearance(at) > track.wall_at + 2.0 and track.clearance(at) < INF:
					_add(palms, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.15)), at))
	lawn.commit(track, Scenery.pbr("aerial_grass_rock", Color(0.5, 0.78, 0.34)), 0.0, false, true)
	pitch.commit(track, Scenery.flat(Color(0.14, 0.36, 0.14), 0.85), 700.0)
	_scatter(track, tufts, _tuft(), 130.0)
	_keep_palms(palms)

static func _add(into: Dictionary, x: Transform3D) -> void:
	var cell := Vector2i(floori(x.origin.x / CHUNK), floori(x.origin.z / CHUNK))
	if not into.has(cell):
		into[cell] = []
	into[cell].append(x)

static func _scatter(track: Track, cells: Dictionary, mesh: Mesh, reach: float) -> void:
	for cell: Vector2i in cells:
		var list: Array[Transform3D] = []
		list.assign(cells[cell])
		var node := Scenery._multi(track, mesh, list)
		node.visibility_range_end = reach

## A clump of grass blades.
static func _tuft() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 11:
		var a := TAU * k / 11.0 + k * 0.37
		var root := Vector3(cos(a), 0, sin(a)) * (0.05 + (k % 4) * 0.07)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.022
		var tip := root * 2.1 + Vector3(0, 0.17 + (k % 3) * 0.07, 0)
		for p: Vector3 in [root - side, root + side, tip]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	var mesh := st.commit()
	mesh.surface_set_material(0, Scenery.flat(Color(0.2, 0.36, 0.08), 0.9))
	return mesh

## The raised central reservation, in the gap the map leaves between the two
## halves of a street: painted kerbs, soil or grass, palms and lamp posts.
static func _medians(track: Track, medians: Array) -> void:
	var grass := Batch.new()
	var paved := Batch.new()
	var yellow := Batch.new()
	var black := Batch.new()
	var palms: Dictionary = {}
	var lamps: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var number := 0
	for m: Array in medians:
		number += 1
		var at := Vector2(m[0], m[1])
		var along := Vector2(m[2], m[3])
		var width: float = m[4]
		var across := along.orthogonal()
		_patch(grass if width > 2.4 else paved, at, along, 5.3, maxf(width - 0.3, 0.3), 0.15)
		for s: float in [-1.0, 1.0]:
			var edge := at + across * s * width / 2.0
			for part in 2:
				var a := edge + along * (part * 2.65 - 2.65)
				var b := edge + along * (part * 2.65)
				var paint := yellow if part == 0 else black
				var normal := Vector3(across.x * s, 0, across.y * s)
				_wall(paint.at(Vector3(a.x, 0, a.y)), a, b, -0.06, 0.16, normal, 0.0)
		var p := Vector3(at.x, 0.14, at.y)
		if width > 2.4 and number % 3 == 0:
			_add(palms, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.65, 0.95)), p))
		if width > 1.0 and number % 7 == 0:
			# two arms, one over each carriageway
			var yaw := atan2(across.x, across.y)
			_add(lamps, Transform3D(Basis(Vector3.UP, yaw), p))
			_add(lamps, Transform3D(Basis(Vector3.UP, yaw + PI), p))
	grass.commit(track, Scenery.pbr("aerial_grass_rock", Color(0.48, 0.74, 0.32)), 600.0, false, true)
	paved.commit(track, Scenery.pbr("concrete_wall_008", Color(0.8, 0.74, 0.64)), 600.0, false, true)
	yellow.commit(track, Scenery.flat(Color(0.92, 0.72, 0.05), 0.6), 450.0)
	black.commit(track, Scenery.flat(Color(0.05, 0.05, 0.05), 0.6), 450.0)
	_keep_palms(palms)
	_scatter(track, lamps, _post(), 330.0)

## A lamp post with its arm reaching towards +Z.
static func _post() -> ArrayMesh:
	var st := SurfaceTool.new()
	var pole := BoxMesh.new()
	pole.size = Vector3(0.16, 8.4, 0.16)
	st.append_from(pole, 0, Transform3D(Basis(), Vector3(0, 4.2, 0)))
	var arm := BoxMesh.new()
	arm.size = Vector3(0.08, 0.08, 1.8)
	st.append_from(arm, 0, Transform3D(Basis(), Vector3(0, 8.35, 0.85)))
	var lamp := BoxMesh.new()
	lamp.size = Vector3(0.34, 0.14, 0.62)
	st.append_from(lamp, 0, Transform3D(Basis(), Vector3(0, 8.28, 1.8)))
	var mesh := st.commit()
	mesh.surface_set_material(0, Scenery.flat(Color(0.42, 0.44, 0.46), 0.4, 0.8))
	return mesh

static func _crossings(track: Track, crossings: Array) -> void:
	var batch := Batch.new()
	for c: Array in crossings:
		var at := Vector2(c[0], c[1])
		var along := Vector2(c[2], c[3])
		var half: float = c[4]
		var y := 0.012 if track.clearance(Vector3(at.x, 0, at.y)) < track.half_width + 2.0 else -0.012
		var x := -half + 0.4
		while x < half - 0.3:
			_patch(batch, at + along.orthogonal() * x, along, 3.0, 0.5, y)
			x += 1.0
	batch.commit(track, Scenery.flat(Color(0.86, 0.86, 0.82), 0.6), 300.0)

static func _signals(track: Track, signals: Array) -> void:
	var dark := Scenery.flat(Color(0.05, 0.05, 0.06), 0.5, 0.5)
	var lights := [Scenery.flat(Color(0.9, 0.05, 0.03), 0.4, 0.0, 2.0), Scenery.flat(Color(0.5, 0.35, 0.02), 0.4),
		Scenery.flat(Color(0.03, 0.35, 0.1), 0.4)]
	for entry: Array in signals:
		var along := Vector3(entry[2], 0, entry[3])
		var right := Vector3(-along.z, 0, along.x)
		var at := Vector3(entry[0], 0, entry[1]) + right * (float(entry[4]) + 0.7)
		if track.clearance(at) < track.wall_at + 0.2:
			# moved back behind the racing barrier
			var found := track.locate(at, -1)
			var s := signf(found.lateral) if found.lateral != 0.0 else 1.0
			at = track.pos[found.index] + track.side[found.index] * s * (track.wall_at + 0.6)
		var yaw := atan2(-along.x, -along.z)
		var nodes: Array[MeshInstance3D] = [Scenery.box(track, at + Vector3(0, 1.9, 0), Vector3(0.14, 3.8, 0.14), dark, yaw),
			Scenery.box(track, at + Vector3(0, 4.2, 0), Vector3(0.42, 1.15, 0.3), dark, yaw)]
		for k in 3:
			nodes.append(Scenery.box(track, at + Vector3(0, 4.57 - k * 0.36, 0) - along * 0.17, Vector3(0.24, 0.24, 0.05), lights[k], yaw))
		for node in nodes:
			node.visibility_range_end = 260.0

static func _in_water(p: Vector3, water: Array[PackedVector2Array]) -> bool:
	for ring in water:
		if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), ring):
			return true
	return false

## The racing surface on the street itself: lines, pavements, barriers, bridges.
static func _course(track: Track, circuit: Dictionary, water: Array[PackedVector2Array], roads: Array) -> void:
	var n := track.count
	var hw := track.half_width
	var wall := track.wall_at
	var asphalt := Scenery.road(circuit)
	var paving := ShaderMaterial.new()
	paving.shader = load("res://shaders/paving.gdshader")
	var concrete := Scenery.pbr("concrete_wall_008", Color(0.9, 0.88, 0.84))
	var white := Scenery.flat(Color(0.9, 0.9, 0.87), 0.55)
	var paint := Scenery.flat(Color.WHITE, 0.6)
	paint.vertex_color_use_as_albedo = true
	var braking := PackedFloat32Array()
	braking.resize(n)
	for corner: Vector2i in track.corners():
		var reach := int(70.0 / track.step)
		for k in reach:
			var at := (corner.x - k + n) % n
			braking[at] = maxf(braking[at], 1.0 - float(k) / reach)
	var line := func(k: int) -> Color:
		return Color(track.racing_line((k + n) % n) * 0.5 + 0.5, braking[(k + n) % n], 0.0)
	track.ribbon(0, n, -hw, hw, 0.0, asphalt, 9.0, line)
	track.ribbon(0, n, -hw + 0.15, -hw + 0.32, 0.006, white)
	track.ribbon(0, n, hw - 0.32, hw - 0.15, 0.006, white)
	# the painted kerbstones every Baghdad street has
	var kerb := func(k: int) -> Color:
		return Color(0.92, 0.72, 0.05) if k % 2 == 0 else Color(0.06, 0.06, 0.06)
	# where each street of the map is, to find the mouths of the side streets
	var grid: Dictionary = {}
	for road: Array in roads:
		var points := pairs(road[2])
		for i in points.size() - 1:
			var steps := int(points[i].distance_to(points[i + 1]) / 20.0) + 1
			for k in steps + 1:
				var p := points[i].lerp(points[i + 1], float(k) / steps)
				var cell := Vector2i(floori(p.x / 30.0), floori(p.y / 30.0))
				if not grid.has(cell):
					grid[cell] = []
				grid[cell].append([points[i], points[i + 1], road[0] / 2.0])
	var mouth := func(i: int, s: float) -> bool:
		var p3 := track.pos[i] + track.side[i] * s * (wall + 0.3)
		var p := Vector2(p3.x, p3.z)
		var forward := Vector2(track.tan[i].x, track.tan[i].z)
		var cx := floori(p.x / 30.0)
		var cz := floori(p.y / 30.0)
		for x in range(cx - 1, cx + 2):
			for z in range(cz - 1, cz + 2):
				for seg: Array in grid.get(Vector2i(x, z), []):
					var a: Vector2 = seg[0]
					var b: Vector2 = seg[1]
					if absf((b - a).normalized().dot(forward)) < 0.7 and Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < seg[2] + 0.6:
						return true
		return false
	var rail := Scenery.flat(Color(0.68, 0.7, 0.72), 0.3, 0.9)
	var blocks := Scenery.pbr("concrete_wall_008", Color(0.95, 0.93, 0.88))
	var uprights: Array[Transform3D] = []
	for s: float in [-1.0, 1.0]:
		track.ribbon(0, n, s * hw, s * (hw + 0.45), 0.02, paint, 4.0, kerb, 0.12)
		var from := 0
		var open: bool = mouth.call(0, s)
		for k in range(1, n + 1):
			var here: bool = mouth.call(k % n, s)
			if here == open and k < n:
				continue
			if open:
				# a row of concrete blocks closes the side street
				track.wall(from, k, s * wall, 0.0, 0.95, blocks, 2.0)
				track.wall(from, k, s * (wall + 0.35), 0.0, 0.95, blocks, 2.0)
				track.ribbon(from, k, s * wall, s * (wall + 0.35), 0.95, blocks, 2.0)
			else:
				# pavement with a see-through iron railing
				track.ribbon(from, k, s * (hw + 0.45), s * (wall + 0.4), 0.12, paving, 3.0)
				var dry := from
				for m in range(from, k + 1):
					if m == k or _in_water(track.pos[m % n] + track.side[m % n] * s * (wall + 3.0), water):
						if m - dry > 1:
							track.ribbon(dry, m, s * (wall + 0.4), s * (wall + 3.6), -0.02, paving, 3.0)
						dry = m + 1
				track.wall(from, k, s * wall, 0.55, 0.62, rail)
				track.wall(from, k, s * wall, 0.98, 1.05, rail)
				for i in range(from, k):
					if not track.crosses(track.pos[i] + track.side[i] * s * wall, i):
						uprights.append(Transform3D(Basis(), track.pos[i] + track.side[i] * s * wall + Vector3(0, 0.58, 0)))
			from = k
			open = here
	var upright := BoxMesh.new()
	upright.size = Vector3(0.09, 0.95, 0.09)
	upright.material = rail
	var cells: Dictionary = {}
	for x in uprights:
		_add(cells, x)
	_scatter(track, cells, upright, 260.0)
	# dashed lane line
	for i in range(0, n, 3):
		track.ribbon(i, i + 1, -0.08, 0.08, 0.007, white)

	# bridges: a deck with an edge, piers in the river and, on the Imams' bridge, pylons
	var runs: Array = []
	var i := 0
	while i < n:
		if _in_water(track.pos[i], water):
			var j := i
			while j < n and _in_water(track.pos[j], water):
				j += 1
			if j - i > 2:
				runs.append([maxi(i - 3, 0), mini(j + 3, n - 1)])
			i = j
		i += 1
	var deck := Scenery.pbr("concrete_wall_008", Color(0.62, 0.6, 0.56))
	for run: Array in runs:
		for s: float in [-1.0, 1.0]:
			track.wall(run[0], run[1], s * (wall + 0.45), -1.7, 0.12, deck, 4.0)
		track.ribbon(run[0], run[1], -(wall + 0.45), wall + 0.45, -1.7, deck, 6.0)
		for k in range(run[0] + 5, run[1] - 3, 9):
			var yaw := atan2(track.tan[k].x, track.tan[k].z)
			Scenery.box(track, track.pos[k] + Vector3(0, (BED - 1.7) / 2.0, 0), Vector3(wall * 1.6, -BED - 1.7, 2.4), deck, yaw)
		if (run[1] - run[0]) * track.step > 150.0:
			_pylons(track, run[0], run[1])

static func _cylinder(parent: Node3D, a: Vector3, b: Vector3, radius: float, material: Material, segments := 6) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = segments
	mesh.rings = 0
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	node.transform = Transform3D(Basis(side, up, side.cross(up)), (a + b) / 2.0)
	parent.add_child(node)

## Cable-stayed pylons, one on each side of the main span.
static func _pylons(track: Track, from_i: int, to_i: int) -> void:
	var white := Scenery.flat(Color(0.82, 0.8, 0.75), 0.6)
	var cable := Scenery.flat(Color(0.5, 0.52, 0.55), 0.35, 0.9)
	var span := to_i - from_i
	for part: float in [0.27, 0.73]:
		var i := from_i + int(span * part)
		var across := track.side[i] * (track.wall_at + 1.2)
		var foot := track.pos[i]
		var top := foot + Vector3(0, 46.0, 0)
		for s: float in [-1.0, 1.0]:
			_cylinder(track, foot + across * s + Vector3(0, BED, 0), top + across * s * 0.4, 1.1, white, 10)
		_cylinder(track, top - across * 0.4, top + across * 0.4, 0.8, white, 8)
		for k in range(1, 8):
			var reach := int(k * span * 0.031)
			for dir: int in [-1, 1]:
				var j: int = clampi(i + dir * reach, from_i, to_i)
				for s: float in [-1.0, 1.0]:
					_cylinder(track, top - Vector3(0, 9.0 - k, 0) + across * s * 0.4, track.pos[j] + track.side[j] * s * (track.wall_at + 0.3), 0.09, cable, 4)

static func _houses(track: Track, circuit: Dictionary, d: Dictionary, water: Array[PackedVector2Array]) -> void:
	var front := ShaderMaterial.new()
	front.shader = load("res://shaders/building.gdshader")
	if ResourceLoader.exists("res://assets/textures/concrete_wall_008_diff.jpg"):
		front.set_shader_parameter("grain", load("res://assets/textures/concrete_wall_008_diff.jpg"))
	front.set_shader_parameter("night", 1.0 if circuit.night else 0.0)
	var roofing := Scenery.pbr("concrete_wall_008", Color(0.72, 0.68, 0.6))
	var walls := Batch.new()
	var roofs := Batch.new()
	var tanks: Dictionary = {}
	var dishes: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var keep_clear: Array = []
	for mark: Array in d.landmarks:
		keep_clear.append([Vector2(mark[1], mark[2]), 95.0 if mark[0] == "shrine" else (48.0 if mark[0] == "hanifa" else 9.0)])
	var number := 0
	var kit := Kit.open(circuit.night)
	var life := StreetLife.new()
	var blocks: Dictionary = {} # which buildings touch each square of the map
	for entry: Array in d.buildings:
		number += 1
		var height: float = entry[0]
		var ring := pairs(entry[1])
		var middle := Vector2.ZERO
		for p in ring:
			middle += p / ring.size()
		var hidden := false
		for space: Array in keep_clear:
			hidden = hidden or middle.distance_to(space[0]) < space[1]
		if hidden:
			continue
		Dressing.remember(blocks, ring)
		var centre := Vector3(middle.x, 0, middle.y)
		var st := walls.at(centre)
		var tint := TINTS[rng.randi() % TINTS.size()]
		var seed := float(rng.randi() % 997)
		var winding := 1.0 if Geometry2D.is_polygon_clockwise(ring) else -1.0
		var u := rng.randf() * 3.0
		var dressed := false
		var style := rng.randi() % 4
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			var e := (b - a).normalized()
			var normal := Vector3(-e.y, 0, e.x) * winding
			# walls with modelled pieces are marked for the shader by seed + 1000
			var real := kit != null and kit.wants(track, a, b, normal, height)
			if real:
				kit.dress(track, a, b, normal, height, style)
				dressed = true
			st.set_color(tint)
			st.set_uv2(Vector2(seed + (1000.0 if real else 0.0), height))
			_wall(st, a, b, -0.07, height, normal, u)
			u += a.distance_to(b)
		var top := roofs.at(centre)
		var indices := Geometry2D.triangulate_polygon(ring)
		for t in range(0, indices.size() - 2, 3):
			var v: Array[Vector3] = []
			for k in 3:
				var q := ring[indices[t + k]]
				v.append(Vector3(q.x, height - 0.7, q.y))
			_up(top, v[0], v[1], v[2], 5.0)
		# water tanks and dishes: the Baghdad skyline
		var cell := Vector2i(floori(middle.x / CHUNK), floori(middle.y / CHUNK))
		var inside := middle.lerp(ring[0], 0.45)
		if dressed:
			Dressing.roof(kit, ring, middle, height, rng)
		if rng.randf() < 0.65 and Geometry2D.is_point_in_polygon(inside, ring):
			if not dressed:
				if not tanks.has(cell):
					tanks[cell] = []
				tanks[cell].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(inside.x, height + 0.15, inside.y)))
		inside = middle.lerp(ring[ring.size() / 2], 0.6)
		if rng.randf() < 0.5 and not dressed and Geometry2D.is_point_in_polygon(inside, ring):
			if not dishes.has(cell):
				dishes[cell] = []
			dishes[cell].append(Transform3D(Basis.from_euler(Vector3(-0.9, rng.randf_range(-0.3, 0.3), 0)), Vector3(inside.x, height - 0.1, inside.y)))
		if number % 2500 == 0:
			await track.get_tree().process_frame
	if kit:
		Dressing.street(track, kit, life, blocks, water)
		kit.commit(track, life)
	track.add_child(life)
	life.setup(load("res://assets/fonts/cairo.ttf") if ResourceLoader.exists("res://assets/fonts/cairo.ttf") else ThemeDB.fallback_font)
	walls.commit(track, front, 750.0, true)
	roofs.commit(track, roofing, 750.0, false, true)

	var tank := CylinderMesh.new()
	tank.top_radius = 0.55
	tank.bottom_radius = 0.55
	tank.height = 1.25
	tank.radial_segments = 9
	tank.rings = 0
	tank.material = Scenery.flat(Color(0.86, 0.87, 0.88), 0.45, 0.35)
	var dish := CylinderMesh.new()
	dish.top_radius = 0.42
	dish.bottom_radius = 0.1
	dish.height = 0.12
	dish.radial_segments = 10
	dish.rings = 0
	dish.material = Scenery.flat(Color(0.75, 0.76, 0.74), 0.5, 0.5)
	for group: Array in [[tanks, tank], [dishes, dish]]:
		for cell: Vector2i in group[0]:
			var list: Array[Transform3D] = []
			list.assign(group[0][cell])
			var node := Scenery._multi(track, group[1], list)
			node.visibility_range_end = 320.0
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# MARK: palms

## Every palm of the district. A palm close by is modelled leaf by leaf, one
## further off with fewer pieces, one in the distance with a handful: the same
## tree to the eye at a fraction of the triangles. This is what keeps the phone
## from choking on a city of thousands of them.
static var _planted: Array[Transform3D] = []

const PALM_CELL := 48.0
## [detail, from, to] in metres at the middle quality preset's scale.
const PALM_LEVELS := [[0, 0.0, 52.0], [1, 52.0, 140.0], [2, 140.0, 440.0]]

static func _keep_palms(cells: Dictionary) -> void:
	for cell: Vector2i in cells:
		_planted.append_array(cells[cell])

static func _plant(track: Track) -> void:
	var cells: Dictionary = {}
	for x in _planted:
		var key := Vector2i(floori(x.origin.x / PALM_CELL), floori(x.origin.z / PALM_CELL))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(x)
	_planted.clear()
	var shapes := [_palm(), _palm_lite(1), _palm_lite(2)]
	for cell: Vector2i in cells:
		var list: Array[Transform3D] = []
		list.assign(cells[cell])
		for level: Array in PALM_LEVELS:
			var node := Scenery._multi(track, shapes[level[0]], list)
			node.visibility_range_begin = level[1]
			node.visibility_range_end = level[2]
			# a little overlap of the switching distances, so no tree flickers
			node.visibility_range_begin_margin = 3.0 if level[1] > 0.0 else 0.0
			node.visibility_range_end_margin = 3.0
			if level[0] == 2:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## The same palm for further away: one surface, one draw call. It keeps the
## crown, the lean of every frond and the colours of the full tree.
static func _palm_lite(detail: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.25, 0.17, 0.1).srgb_to_linear()
	var green := Color(0.12, 0.23, 0.07).srgb_to_linear()
	var sides := 6 if detail == 1 else 4
	var levels := 6 if detail == 1 else 1
	for level in levels:
		var y0 := 6.9 * level / levels
		var y1 := 6.9 * (level + 1) / levels
		var r0 := 0.24 - 0.08 * level / levels
		var shade := 0.85 + 0.3 * float(level % 2)
		for k in sides:
			var n0 := Vector3(cos(TAU * k / sides), 0, sin(TAU * k / sides))
			var n1 := Vector3(cos(TAU * (k + 1) / sides), 0, sin(TAU * (k + 1) / sides))
			var quad := [[n0 * r0 * 0.9 + Vector3(0, y0, 0), n0], [n1 * r0 * 0.9 + Vector3(0, y0, 0), n1],
				[n1 * r0 * 1.1 + Vector3(0, y1, 0), n1], [n0 * r0 * 1.1 + Vector3(0, y1, 0), n0]]
			for q: int in [0, 1, 2, 0, 2, 3]:
				st.set_color((bark * shade).linear_to_srgb())
				st.set_normal(quad[q][1])
				st.add_vertex(quad[q][0])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var crown := Vector3(0, 6.9, 0)
	var fronds := 26 if detail == 1 else 16
	var segments := 5 if detail == 1 else 3
	for f in fronds:
		var a := TAU * f * 0.618 + rng.randf() * 0.2
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x)
		var age := float(f) / fronds
		var rise := lerpf(1.15, -0.25, age)
		var reach := rng.randf_range(2.9, 3.7)
		var spine: Array[Vector3] = [crown]
		var at := crown
		for k in segments:
			var pitch := rise - ((k + 0.5) / segments) * 1.75
			at += (out * cos(pitch) + Vector3.UP * sin(pitch)) * (reach / segments)
			spine.append(at)
		var shade := lerpf(1.25, 0.7, age) * rng.randf_range(0.9, 1.1)
		var colour := green * shade if f < fronds - 3 else green * Color(2.6, 1.5, 0.7)
		colour.a = 1.0
		for k in segments:
			var along := (spine[k + 1] - spine[k]).normalized()
			var up := side.cross(along).normalized()
			var w0 := 0.42 * sin(PI * (k + 0.6) / (segments + 1.0)) + 0.06
			var w1 := 0.42 * sin(PI * (k + 1.6) / (segments + 1.0)) + 0.02 if k < segments - 1 else 0.02
			for s: float in [-1.0, 1.0]:
				var fold := up * 0.14 - Vector3(0, 0.12, 0)
				var e0 := spine[k] + side * s * w0 + fold * w0 * 2.0
				var e1 := spine[k + 1] + side * s * w1 + fold * w1 * 2.0
				# saw teeth along the edge stand for the leaflets
				var tooth := (e0 + e1) / 2.0 - side * s * w0 * 0.75
				var shape := [spine[k], e0, tooth, spine[k], tooth, spine[k + 1], spine[k + 1], tooth, e1]
				for p: Vector3 in shape:
					st.set_color(colour.linear_to_srgb())
					st.set_normal(up)
					st.add_vertex(p)
	# the bunches of dates under the crown
	var ripe := Color(0.55, 0.27, 0.04)
	for bunch in 6 if detail == 1 else 0:
		var a := TAU * bunch / 6.0 + 0.4
		var p := Vector3(cos(a), 0, sin(a)) * 0.52 + Vector3(0, 6.6, 0)
		for q: Vector3 in [Vector3(-0.14, 0, 0), Vector3(0.14, 0, 0), Vector3(0, -0.5, 0)]:
			st.set_color(ripe)
			st.set_normal(Vector3(cos(a), 0, sin(a)))
			st.add_vertex(p + q.rotated(Vector3.UP, -a + PI / 2.0))
	var mesh := st.commit()
	var skin := Scenery.flat(Color.WHITE, 0.8)
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	skin.backlight_enabled = true
	skin.backlight = Color(0.15, 0.22, 0.04)
	mesh.surface_set_material(0, skin)
	return mesh

## A date palm: a ringed trunk and a crown of drooping fronds.
static func _palm() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var trunk := SurfaceTool.new()
	trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 9
	# rings of old leaf bases, each flaring towards its top
	for level in 22:
		var y0 := level * 0.31
		var y1 := y0 + 0.33
		var r0 := 0.25 - level * 0.004
		var shade := 0.8 + 0.35 * float(level % 2)
		for k in sides:
			var a0 := TAU * (k + 0.5 * (level % 2)) / sides
			var a1 := TAU * (k + 1 + 0.5 * (level % 2)) / sides
			var n0 := Vector3(cos(a0), 0, sin(a0))
			var n1 := Vector3(cos(a1), 0, sin(a1))
			var quad := [[n0 * r0 * 0.86 + Vector3(0, y0, 0), n0], [n1 * r0 * 0.86 + Vector3(0, y0, 0), n1],
				[n1 * r0 * 1.14 + Vector3(0, y1, 0), n1], [n0 * r0 * 1.14 + Vector3(0, y1, 0), n0]]
			for q: int in [0, 1, 2, 0, 2, 3]:
				trunk.set_color(Color(shade, shade, shade))
				trunk.set_normal(quad[q][1])
				trunk.add_vertex(quad[q][0])
	trunk.commit(mesh)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown := Vector3(0, 6.9, 0)
	var fronds := 26
	for f in fronds:
		var a := TAU * f * 0.618 + rng.randf() * 0.2
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x)
		# young fronds stand up, old ones hang
		var age := float(f) / fronds
		var rise := lerpf(1.15, -0.25, age)
		var reach := rng.randf_range(2.9, 3.7)
		var spine: Array[Vector3] = []
		var at := crown
		var segments := 12
		for k in segments + 1:
			spine.append(at)
			var pitch := rise - (k / float(segments)) * 1.75
			at += (out * cos(pitch) + Vector3.UP * sin(pitch)) * (reach / segments)
		var shade := lerpf(1.25, 0.7, age) * rng.randf_range(0.9, 1.1)
		var color := Color(shade, shade, shade * 0.9) if f < fronds - 3 else Color(2.6, 1.5, 0.7)
		for k in range(1, segments):
			var along := (spine[k + 1] - spine[k]).normalized()
			var up := side.cross(along).normalized()
			var long := 0.85 * sin(PI * (k + 1.0) / (segments + 2.0)) + 0.12
			for s: float in [-1.0, 1.0]:
				# two narrow leaflets per step, folded in a shallow V
				for step: float in [0.0, 0.5]:
					var root := spine[k].lerp(spine[k + 1], step)
					var tip := root + (side * s * 0.8 + along * 0.55 + up * 0.22).normalized() * long - Vector3(0, long * 0.22, 0)
					var normal := up
					for p: Vector3 in [root, tip, root + along * 0.1]:
						leaves.set_color(color)
						leaves.set_normal(normal)
						leaves.add_vertex(p)
			# the midrib
			for p: Vector3 in [spine[k] - side * 0.03, spine[k + 1], spine[k] + side * 0.03]:
				leaves.set_color(Color(1.6, 1.4, 0.8))
				leaves.set_normal(Vector3.UP)
				leaves.add_vertex(p)
	leaves.commit(mesh)
	var fruit := SurfaceTool.new()
	fruit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var date := SphereMesh.new()
	date.radius = 0.09
	date.height = 0.24
	date.radial_segments = 5
	date.rings = 2
	for bunch in 6:
		var a := TAU * bunch / 6.0 + 0.4
		for k in 14:
			var p := Vector3(cos(a), 0, sin(a)) * (0.42 + rng.randf() * 0.25) + Vector3(rng.randf_range(-0.14, 0.14), 6.55 - k * 0.035, rng.randf_range(-0.14, 0.14))
			fruit.append_from(date, 0, Transform3D(Basis.IDENTITY, p))
	fruit.commit(mesh)
	var bark := Scenery.flat(Color(0.25, 0.17, 0.1), 0.95)
	bark.vertex_color_use_as_albedo = true
	mesh.surface_set_material(0, bark)
	var green := Scenery.flat(Color(0.12, 0.23, 0.07), 0.7)
	green.vertex_color_use_as_albedo = true
	green.cull_mode = BaseMaterial3D.CULL_DISABLED
	green.backlight_enabled = true
	green.backlight = Color(0.22, 0.32, 0.06)
	mesh.surface_set_material(1, green)
	mesh.surface_set_material(2, Scenery.flat(Color(0.55, 0.27, 0.04), 0.55))
	return mesh

## Palms, lamp posts and the generator wires strung between them.
static func _furniture(track: Track, water: Array[PackedVector2Array], d: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var palms: Dictionary = {}
	var posts: Dictionary = {}
	var add := func(into: Dictionary, x: Transform3D) -> void:
		var cell := Vector2i(floori(x.origin.x / CHUNK), floori(x.origin.z / CHUNK))
		if not into.has(cell):
			into[cell] = []
		into[cell].append(x)
	var wires: Dictionary = {}
	var last: Array = [[], []]
	for i in range(0, track.count, 3):
		for s: float in [-1.0, 1.0]:
			if rng.randf() > 0.3:
				continue
			var p := track.pos[i] + track.side[i] * s * (track.wall_at + 0.65)
			if track.crosses(p, i) or _in_water(p, water):
				continue
			var size := rng.randf_range(0.8, 1.2)
			add.call(palms, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), p))
		if i % 6 != 0:
			continue
		var which := (i / 6) % 2
		var s := -1.0 if which == 0 else 1.0
		var p := track.pos[i] + track.side[i] * s * (track.wall_at + 0.3)
		if track.crosses(p, i) or _in_water(p, water):
			last[which] = []
			continue
		var yaw := atan2(track.side[i].x * -s, track.side[i].z * -s)
		add.call(posts, Transform3D(Basis(Vector3.UP, yaw), p))
		var tops: Array[Vector3] = []
		for k in 3:
			tops.append(p + Vector3(0, 6.1 + k * 0.3, 0) + track.side[i] * (k - 1.0) * 0.14)
		var before: Array = last[which]
		if not before.is_empty() and before[0].distance_to(tops[0]) < 130.0:
			for k in 3:
				_strand(wires, before[k], tops[k], 0.25 + rng.randf() * 0.45)
		var across: Array = last[1 - which]
		if not across.is_empty() and rng.randf() < 0.12:
			_strand(wires, across[0], tops[0], 0.6)
		last[which] = tops
	for p: int in range(0, d.trees.size() - 1, 2):
		var at := Vector3(d.trees[p], 0, d.trees[p + 1])
		if track.clearance(at) > track.wall_at + 1.0:
			add.call(palms, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), at))

	for p: int in range(0, d.lamps.size() - 1, 2):
		var at := Vector3(d.lamps[p], 0, d.lamps[p + 1])
		var found := track.locate(at, -1)
		var toward: Vector3 = track.pos[found.index] - at
		if track.clearance(at) > track.wall_at:
			add.call(posts, Transform3D(Basis(Vector3.UP, atan2(toward.x, toward.z)), at))
	_keep_palms(palms)
	_scatter(track, posts, _post(), 330.0)
	var black := Scenery.flat(Color(0.02, 0.02, 0.02), 0.9)
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for cell: Vector2i in wires:
		var st: SurfaceTool = wires[cell]
		var lines := MeshInstance3D.new()
		lines.mesh = st.commit()
		lines.material_override = black
		# a wire is one pixel wide whatever the distance, so far ones must go
		lines.visibility_range_end = 190.0
		track.add_child(lines)

## One sagging cable between two posts, sorted into its patch of the city.
static func _strand(into: Dictionary, a: Vector3, b: Vector3, sag: float) -> void:
	var cell := Vector2i(floori(a.x / CHUNK), floori(a.z / CHUNK))
	if not into.has(cell):
		var fresh := SurfaceTool.new()
		fresh.begin(Mesh.PRIMITIVE_LINES)
		into[cell] = fresh
	var st: SurfaceTool = into[cell]
	var last := a
	for k in range(1, 7):
		var t := k / 6.0
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		st.add_vertex(last)
		st.add_vertex(p)
		last = p

## Name boards of the real shops and places recorded on the map.
static func _signs(track: Track, signs: Array) -> void:
	var font: Font = load("res://assets/fonts/cairo.ttf") if ResourceLoader.exists("res://assets/fonts/cairo.ttf") else ThemeDB.fallback_font
	var boards: Array[Color] = [Color(0.04, 0.12, 0.36), Color(0.38, 0.04, 0.03), Color(0.03, 0.22, 0.12), Color(0.05, 0.05, 0.06)]
	var k := 0
	for entry: Array in signs:
		var found := track.locate(Vector3(entry[1], 0, entry[2]), -1)
		var i: int = found.index
		var s := signf(found.lateral)
		if s == 0.0:
			s = 1.0
		var at := track.pos[i] + track.side[i] * s * (track.wall_at + 0.55) + Vector3(0, 3.1, 0)
		if track.crosses(at, i):
			continue
		var face := -track.side[i] * s
		var yaw := atan2(face.x, face.z)
		var text := Label3D.new()
		text.text = entry[0]
		text.font = font
		text.font_size = 160
		text.pixel_size = 0.003
		text.outline_size = 30
		text.position = at + face * 0.07
		text.rotation.y = yaw
		text.visibility_range_end = 150.0
		var width := minf(font.get_string_size(entry[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * 0.0075 + 0.4, 9.0)
		var board := Scenery.box(track, at, Vector3(width, 0.75, 0.08), Scenery.flat(boards[k % boards.size()], 0.5), yaw)
		board.visibility_range_end = 150.0
		for x: float in [-0.4, 0.4]:
			var leg := Scenery.box(track, at + Vector3(cos(yaw), 0, -sin(yaw)) * width * x - Vector3(0, 1.7, 0), Vector3(0.07, 2.7, 0.07), Scenery.flat(Color(0.2, 0.2, 0.22), 0.4, 0.8), yaw)
			leg.visibility_range_end = 100.0
		track.add_child(text)
		k += 1

# MARK: landmarks

## A dome or a tapering cap turned from a profile of [radius, height] pairs.
static func _turned(parent: Node3D, at: Vector3, profile: Array, material: Material, segments := 32) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		for k in segments:
			var t0 := TAU * k / segments
			var t1 := TAU * (k + 1) / segments
			var v := [Vector3(cos(t0) * a.x, a.y, sin(t0) * a.x), Vector3(cos(t1) * a.x, a.y, sin(t1) * a.x),
				Vector3(cos(t1) * b.x, b.y, sin(t1) * b.x), Vector3(cos(t0) * b.x, b.y, sin(t0) * b.x)]
			for q: int in [0, 1, 2, 0, 2, 3]:
				st.set_smooth_group(0)
				st.add_vertex(v[q])
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = material
	node.position = at
	parent.add_child(node)

static func _dome(parent: Node3D, at: Vector3, radius: float, material: Material, drum: Material) -> void:
	_turned(parent, at, [Vector2(radius * 0.9, 0), Vector2(radius * 0.9, radius * 0.7)], drum)
	var shape: Array = []
	for p: Array in [[0.9, 0.7], [1.04, 0.95], [1.08, 1.25], [1.0, 1.6], [0.82, 1.92], [0.55, 2.18], [0.26, 2.4], [0.08, 2.58], [0.02, 2.75]]:
		shape.append(Vector2(p[0], p[1]) * radius)
	_turned(parent, at, shape, material)
	_cylinder(parent, at + Vector3(0, radius * 2.7, 0), at + Vector3(0, radius * 3.3, 0), radius * 0.025, material)

static func _minaret(parent: Node3D, at: Vector3, height: float, shaft: Material, cap: Material) -> void:
	var r := height * 0.045
	_turned(parent, at, [Vector2(r * 1.15, 0), Vector2(r, height * 0.68)], shaft, 20)
	_turned(parent, at, [Vector2(r, height * 0.66), Vector2(r * 1.7, height * 0.7), Vector2(r * 1.7, height * 0.74), Vector2(r * 0.8, height * 0.74)], cap, 20)
	_turned(parent, at, [Vector2(r * 0.75, height * 0.74), Vector2(r * 0.75, height * 0.86)], shaft, 20)
	_turned(parent, at, [Vector2(r * 0.75, height * 0.86), Vector2(r, height * 0.89), Vector2(r * 0.6, height * 0.95), Vector2(0.05, height)], cap, 20)

## The shrine at Kadhimiya: tiled court, two golden domes, four golden minarets.
static func _shrine(track: Track, at: Vector3) -> void:
	var gold := Scenery.flat(Color(1.0, 0.72, 0.24), 0.22, 1.0)
	gold.emission_enabled = true
	gold.emission = Color(0.25, 0.15, 0.02)
	var tile := Scenery.flat(Color(0.05, 0.3, 0.42), 0.25, 0.3)
	var stone := Scenery.pbr("concrete_wall_008", Color(0.9, 0.82, 0.66))
	# the court wall with its row of arched bays
	for side: Array in [[Vector3(0, 0, -72), 0.0, 150.0], [Vector3(0, 0, 72), 0.0, 150.0], [Vector3(-75, 0, 0), PI / 2.0, 144.0], [Vector3(75, 0, 0), PI / 2.0, 144.0]]:
		var centre: Vector3 = at + side[0]
		var yaw: float = side[1]
		var long: float = side[2]
		var along := Vector3(cos(yaw), 0, -sin(yaw))
		Scenery.box(track, centre + Vector3(0, 6.0, 0), Vector3(long, 12.0, 4.0), stone, yaw)
		Scenery.box(track, centre + Vector3(0, 12.3, 0), Vector3(long + 1.0, 0.9, 4.4), tile, yaw)
		var x := -long / 2.0 + 6.0
		while x < long / 2.0 - 4.0:
			for face: float in [-2.05, 2.05]:
				var out := Vector3(sin(yaw), 0, cos(yaw)) * face
				Scenery.box(track, centre + along * x + out + Vector3(0, 4.2, 0), Vector3(4.2, 6.8, 0.15), tile, yaw)
				Scenery.box(track, centre + along * x + out * 1.02 + Vector3(0, 3.6, 0), Vector3(2.6, 5.6, 0.15), Scenery.flat(Color(0.05, 0.04, 0.03), 0.8), yaw)
			x += 8.0
	Scenery.box(track, at + Vector3(0, 9.0, 0), Vector3(48, 18, 62), stone)
	Scenery.box(track, at + Vector3(0, 18.6, 0), Vector3(50, 1.2, 64), tile)
	for z: float in [-13.0, 13.0]:
		_dome(track, at + Vector3(0, 19.0, z), 8.5, gold, tile)
	for x: float in [-27.0, 27.0]:
		for z: float in [-34.0, 34.0]:
			_minaret(track, at + Vector3(x, 0, z), 52.0, gold, gold)

## Abu Hanifa's mosque: pale stone hall under a single dome, with its minaret.
static func _mosque(track: Track, at: Vector3) -> void:
	var stone := Scenery.pbr("concrete_wall_008", Color(0.94, 0.9, 0.8))
	var dome := Scenery.flat(Color(0.6, 0.72, 0.7), 0.3, 0.4)
	var blue := Scenery.flat(Color(0.05, 0.24, 0.45), 0.3, 0.2)
	Scenery.box(track, at + Vector3(0, 5.0, 0), Vector3(42, 10, 34), stone, 0.55)
	Scenery.box(track, at + Vector3(0, 10.3, 0), Vector3(43, 0.8, 35), blue, 0.55)
	_dome(track, at + Vector3(0, 10.5, 0), 9.0, dome, stone)
	var along := Vector3(cos(0.55), 0, -sin(0.55))
	for k in range(-4, 5):
		Scenery.box(track, at + along * k * 4.4 + Vector3(sin(0.55), 0, cos(0.55)) * 17.1 + Vector3(0, 3.6, 0), Vector3(2.4, 6.0, 0.2), blue, 0.55)
	_minaret(track, at + along * 26.0, 34.0, stone, dome)

## Adhamiya's clock tower.
static func _clock(track: Track, at: Vector3) -> void:
	var stone := Scenery.pbr("concrete_wall_008", Color(0.92, 0.84, 0.66))
	var blue := Scenery.flat(Color(0.05, 0.24, 0.45), 0.3, 0.2)
	var face := Scenery.flat(Color(0.96, 0.96, 0.9), 0.4, 0.0, 0.5)
	var hand := Scenery.flat(Color(0.03, 0.03, 0.03), 0.6)
	Scenery.box(track, at + Vector3(0, 12.0, 0), Vector3(5.0, 24.0, 5.0), stone)
	Scenery.box(track, at + Vector3(0, 24.4, 0), Vector3(6.0, 0.8, 6.0), blue)
	Scenery.box(track, at + Vector3(0, 26.8, 0), Vector3(4.4, 4.0, 4.4), stone)
	for k in 4:
		var yaw := PI / 2.0 * k
		var out := Vector3(sin(yaw), 0, cos(yaw))
		_cylinder(track, at + Vector3(0, 26.8, 0) + out * 2.2, at + Vector3(0, 26.8, 0) + out * 2.3, 1.6, face, 24)
		Scenery.box(track, at + Vector3(0, 27.35, 0) + out * 2.33, Vector3(0.12, 1.1, 0.04), hand, yaw)
		Scenery.box(track, at + Vector3(0, 26.8, 0) + out * 2.33 + Vector3(cos(yaw), 0, -sin(yaw)) * 0.35, Vector3(0.75, 0.14, 0.04), hand, yaw)
	_dome(track, at + Vector3(0, 28.8, 0), 2.0, blue, stone)
