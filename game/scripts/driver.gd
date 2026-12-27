class_name Driver
extends Node3D
## The person in the car, built in code: helmet and visor, neck brace, shoulders,
## two jointed arms and gloved hands that stay on the turning wheel.

const HEAD := Vector3(0, 0.778, 0.335)
const SHOULDER := Vector3(0.162, 0.632, 0.315) # mirrored for the other side
const ARM := 0.2 # upper arm and forearm
const SMALL_PARTS_REACH := 60.0

static var _meshes: Dictionary = {}

var _head: Node3D
var _arms: Array = [] # [upper, forearm, elbow] for each side
var _wheel: Node3D
var _hands: Array[MeshInstance3D] = []

## `wheel` is the car's steering wheel; this node must be its sibling.
func build(team: Color, accent: Color, style: int, wheel: Node3D) -> void:
	name = "driver"
	_wheel = wheel
	_build_meshes()
	var suit := _paint(team, 0.72, 0.0)
	var trim := _paint(accent, 0.6, 0.0)
	var carbon := _paint(Color(0.018, 0.019, 0.022), 0.38, 0.3)
	var belt := _paint(Color(0.55, 0.03, 0.02), 0.7, 0.0)
	var glove := _paint(accent.darkened(0.15), 0.65, 0.0)

	_head = Node3D.new()
	_head.position = HEAD
	add_child(_head)
	var shell := ShaderMaterial.new()
	shell.shader = load("res://shaders/helmet.gdshader")
	var second := Color(0.85, 0.87, 0.9) if team.get_luminance() < 0.45 else Color(0.03, 0.035, 0.06)
	shell.set_shader_parameter("base", team.lightened(0.08))
	shell.set_shader_parameter("second", second)
	shell.set_shader_parameter("accent", accent)
	shell.set_shader_parameter("style", style % 4)
	_part(_head, "shell", shell, true)
	var tints: Array[Color] = [Color(0.95, 0.62, 0.2), Color(0.3, 0.55, 0.95), Color(0.8, 0.84, 0.9), Color(0.75, 0.25, 0.6)]
	var visor := _paint(tints[style % 4], 0.06, 0.95)
	visor.clearcoat_enabled = true
	visor.clearcoat = 1.0
	visor.clearcoat_roughness = 0.02
	_part(_head, "visor", visor)
	_part(_head, "seal", carbon)
	_part(_head, "banner", _paint(second, 0.3, 0.2))
	_part(_head, "fittings", carbon).visibility_range_end = SMALL_PARTS_REACH
	_part(_head, "neck", _paint(Color(0.05, 0.05, 0.06), 0.85, 0.0))

	_part(self, "torso", suit, true)
	_part(self, "shoulder_trim", trim).visibility_range_end = SMALL_PARTS_REACH
	_part(self, "belts", belt).visibility_range_end = SMALL_PARTS_REACH
	_part(self, "hans", carbon).visibility_range_end = SMALL_PARTS_REACH

	for side: float in [1.0, -1.0]:
		var limb := [_part(self, "upper_arm", suit), _part(self, "forearm", suit), _part(self, "elbow", suit)]
		var cuff := _part(limb[1], "cuff", trim)
		cuff.visibility_range_end = SMALL_PARTS_REACH
		_arms.append(limb)
		var key := "l" if side > 0.0 else "r"
		var hand := _part(wheel, "glove_" + key, glove)
		hand.visibility_range_end = SMALL_PARTS_REACH
		_part(hand, "fingers_" + key, carbon).visibility_range_end = SMALL_PARTS_REACH
		_hands.append(hand)
	pose()

## In the cockpit camera the driver is inside their own helmet: show only the body.
func first_person(on: bool) -> void:
	_head.visible = not on

## Bends both arms so the wrists follow the wheel.
func pose() -> void:
	for k in _arms.size():
		var side := 1.0 if k == 0 else -1.0
		var shoulder := Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		var wrist := _wheel.transform * Vector3(0.158 * side, -0.006, -0.048)
		var line := wrist - shoulder
		var reach := clampf(line.length(), 0.05, ARM * 2.0 - 0.002)
		var along := line.normalized()
		# elbows go out and down, as far as the cockpit walls let them
		var pole := Vector3(side * 0.7, -0.75, 0.0)
		pole = (pole - along * pole.dot(along)).normalized()
		var elbow := shoulder + along * reach * 0.5 + pole * sqrt(maxf(ARM * ARM - reach * reach * 0.25, 0.0))
		_between(_arms[k][0], shoulder, elbow)
		_between(_arms[k][1], elbow, wrist)
		(_arms[k][2] as Node3D).position = elbow

## Stretches a part modelled from z = 0 to z = 1 from one point to another.
static func _between(node: Node3D, from: Vector3, to: Vector3) -> void:
	var z := to - from
	var x := Vector3.UP.cross(z).normalized()
	node.transform = Transform3D(Basis(x, z.normalized().cross(x), z), from)

func _part(parent: Node3D, mesh: String, material: Material, shadow := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _meshes[mesh]
	node.material_override = material
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

static func _paint(colour: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = roughness
	m.metallic = metallic
	return m

# MARK: geometry, built once and shared by every driver

static func _build_meshes() -> void:
	if not _meshes.is_empty():
		return
	_meshes["shell"] = _commit([_patch(-PI, PI, -PI / 2.0, PI / 2.0, 1.0, 36, 24, true)])
	_meshes["seal"] = _commit([_patch(-1.5, 1.5, -0.2, 0.53, 1.014, 24, 8)])
	_meshes["visor"] = _commit([_patch(-1.36, 1.36, -0.11, 0.42, 1.032, 24, 8)])
	_meshes["banner"] = _commit([_patch(-1.2, 1.2, 0.43, 0.56, 1.024, 20, 2)])

	var fittings: Array = []
	for side: float in [-1.0, 1.0]:
		# visor pivots
		var pivot := _shell_point(side * 1.45, 0.14, 1.0)
		fittings.append(_tube([pivot - Vector3(side * 0.004, 0, 0), pivot + Vector3(side * 0.007, 0, 0), pivot + Vector3(side * 0.008, 0, 0)],
				[Vector2(0.021, 0.021), Vector2(0.018, 0.018), Vector2.ZERO], 12))
		# air intakes on the crown
		fittings.append(_tube([_shell_point(side * 0.45, 0.88, 0.99), _shell_point(side * 0.3, 1.08, 1.035), _shell_point(side * 2.6, 1.2, 0.99)],
				[Vector2(0.006, 0.003), Vector2(0.012, 0.007), Vector2(0.004, 0.002)], 8))
	# chin vent and the lip at the back
	fittings.append(_tube(_arc(-0.45, 0.45, -0.48, 1.01, 7), _taper(7, Vector2(0.004, 0.004), Vector2(0.012, 0.011)), 8))
	fittings.append(_tube(_arc(PI - 1.0, PI + 1.0, 0.3, 1.02, 9), _taper(9, Vector2(0.003, 0.003), Vector2(0.015, 0.006)), 8))
	_meshes["fittings"] = _commit(fittings)

	_meshes["neck"] = _commit([_tube([Vector3(0, -0.14, -0.022), Vector3(0, -0.08, -0.008), Vector3(0, -0.05, 0.0)],
			[Vector2(0.066, 0.062), Vector2(0.056, 0.056), Vector2(0.05, 0.05)], 14)])

	_meshes["torso"] = _commit([_tube(
			[Vector3(0, 0.44, 0.47), Vector3(0, 0.5, 0.42), Vector3(0, 0.575, 0.345), Vector3(0, 0.625, 0.308), Vector3(0, 0.657, 0.302), Vector3(0, 0.678, 0.31), Vector3(0, 0.684, 0.312)],
			[Vector2.ZERO, Vector2(0.135, 0.082), Vector2(0.162, 0.098), Vector2(0.2, 0.088), Vector2(0.162, 0.073), Vector2(0.074, 0.056), Vector2.ZERO], 20)])

	var shoulder_trim: Array = []
	var belts: Array = []
	var hans: Array = []
	for side: float in [-1.0, 1.0]:
		shoulder_trim.append(_tube([Vector3(side * 0.085, 0.683, 0.3), Vector3(side * 0.135, 0.674, 0.3), Vector3(side * 0.19, 0.645, 0.31)],
				[Vector2(0.012, 0.012), Vector2(0.018, 0.016), Vector2(0.012, 0.012)], 8))
		belts.append(_tube([Vector3(side * 0.068, 0.684, 0.3), Vector3(side * 0.07, 0.673, 0.362), Vector3(side * 0.064, 0.625, 0.4), Vector3(side * 0.045, 0.555, 0.447), Vector3(side * 0.03, 0.5, 0.49)],
				[Vector2(0.022, 0.006), Vector2(0.023, 0.007), Vector2(0.023, 0.007), Vector2(0.022, 0.007), Vector2(0.02, 0.006)], 8))
		# the neck brace's two legs over the collar bones, and its tethers to the helmet
		hans.append(_tube([Vector3(side * 0.05, 0.71, 0.235), Vector3(side * 0.088, 0.692, 0.3), Vector3(side * 0.082, 0.668, 0.388), Vector3(side * 0.07, 0.63, 0.418)],
				[Vector2(0.018, 0.012), Vector2(0.022, 0.012), Vector2(0.02, 0.011), Vector2(0.012, 0.008)], 8))
		hans.append(_tube([Vector3(side * 0.05, 0.71, 0.235), HEAD + Vector3(side * 0.085, -0.035, -0.07)],
				[Vector2(0.006, 0.006), Vector2(0.006, 0.006)], 6))
	hans.append(_tube([Vector3(-0.055, 0.708, 0.235), Vector3(-0.025, 0.722, 0.208), Vector3(0.025, 0.722, 0.208), Vector3(0.055, 0.708, 0.235)],
			[Vector2(0.014, 0.022), Vector2(0.018, 0.028), Vector2(0.018, 0.028), Vector2(0.014, 0.022)], 8))
	_meshes["shoulder_trim"] = _commit(shoulder_trim)
	_meshes["belts"] = _commit(belts)
	_meshes["hans"] = _commit(hans)

	# arm pieces run along +Z from 0 to 1
	_meshes["upper_arm"] = _commit([_tube([Vector3(0, 0, -0.06), Vector3(0, 0, 0.08), Vector3(0, 0, 0.45), Vector3(0, 0, 1.0)],
			[Vector2(0.03, 0.03), Vector2(0.054, 0.054), Vector2(0.047, 0.047), Vector2(0.036, 0.036)], 12)])
	_meshes["forearm"] = _commit([_tube([Vector3(0, 0, 0.0), Vector3(0, 0, 0.25), Vector3(0, 0, 0.7), Vector3(0, 0, 1.0)],
			[Vector2(0.036, 0.036), Vector2(0.042, 0.042), Vector2(0.029, 0.029), Vector2(0.024, 0.024)], 12)])
	_meshes["cuff"] = _commit([_tube([Vector3(0, 0, 0.76), Vector3(0, 0, 0.8), Vector3(0, 0, 0.9), Vector3(0, 0, 0.94)],
			[Vector2(0.027, 0.027), Vector2(0.031, 0.031), Vector2(0.029, 0.029), Vector2(0.024, 0.024)], 12)])
	var elbow := SphereMesh.new()
	elbow.radius = 0.038
	elbow.height = 0.076
	elbow.radial_segments = 10
	elbow.rings = 5
	_meshes["elbow"] = elbow

	# hands, in the steering wheel's own space: the grips are at x = ±0.14
	for side: float in [1.0, -1.0]:
		var key := "l" if side > 0.0 else "r"
		var at := func(x: float, y: float, z: float) -> Vector3: return Vector3(x * side, y, z)
		_meshes["glove_" + key] = _commit([
			# gauntlet and the back of the hand
			_tube([at.call(0.159, -0.008, -0.058), at.call(0.161, -0.004, -0.04), at.call(0.163, 0.0, -0.022), at.call(0.163, 0.004, -0.004), at.call(0.159, 0.006, 0.012)],
					[Vector2(0.027, 0.027), Vector2(0.024, 0.026), Vector2(0.021, 0.037), Vector2(0.019, 0.04), Vector2(0.011, 0.034)], 12),
			_tube([at.call(0.153, 0.02, -0.022), at.call(0.133, 0.043, -0.012), at.call(0.114, 0.045, 0.004), at.call(0.106, 0.043, 0.012)],
					[Vector2(0.015, 0.015), Vector2(0.012, 0.012), Vector2(0.01, 0.01), Vector2(0.004, 0.004)], 8)])
		var fingers: Array = []
		for y: float in [-0.028, -0.009, 0.01, 0.029]:
			fingers.append(_tube([at.call(0.162, y, 0.002), at.call(0.156, y, 0.028), at.call(0.14, y, 0.04), at.call(0.121, y, 0.033), at.call(0.116, y, 0.022)],
					[Vector2(0.0096, 0.0096), Vector2(0.0096, 0.0096), Vector2(0.0092, 0.0092), Vector2(0.0085, 0.0085), Vector2(0.003, 0.003)], 8))
		_meshes["fingers_" + key] = _commit(fingers)

## The helmet's surface: a rounded shell with a chin bar and a flat neck opening.
static func _shell_point(around: float, up: float, grow: float) -> Vector3:
	var d := Vector3(sin(around) * cos(up), sin(up), cos(around) * cos(up))
	var p := d * Vector3(0.116, 0.126, 0.134)
	var chin := clampf(-d.y * 1.7, 0.0, 1.0) * maxf(d.z, 0.0)
	p.z += 0.022 * chin
	p.x *= 1.0 - 0.1 * maxf(-d.y, 0.0)
	if d.y > 0.0 and d.z < 0.0:
		p.z *= 1.0 + 0.07 * sin(d.y * PI)
	if p.y < -0.09:
		p.y = -0.09 + (p.y + 0.09) * 0.14
	return p * grow

static func _arc(from: float, to: float, up: float, grow: float, count: int) -> Array:
	var points: Array = []
	for k in count:
		points.append(_shell_point(lerpf(from, to, k / float(count - 1)), up, grow))
	return points

static func _taper(count: int, ends: Vector2, middle: Vector2) -> Array:
	var radii: Array = []
	for k in count:
		radii.append(ends.lerp(middle, sqrt(sin(PI * k / float(count - 1)))))
	return radii

## A piece of the helmet surface, as rows of points.
static func _patch(from: float, to: float, low: float, high: float, grow: float, columns: int, rows: int, closed := false) -> Array:
	var grid: Array = []
	for i in rows + 1:
		var row := PackedVector3Array()
		var up := lerpf(low, high, i / float(rows))
		for j in columns + (0 if closed else 1):
			var around := lerpf(from, to, j / float(columns))
			# patches that do not close pull their top and bottom in towards the ends
			var middle := (low + high) * 0.5
			var squeeze := 1.0 if closed else 1.0 - 0.45 * pow(absf(j * 2.0 / columns - 1.0), 4.0)
			row.append(_shell_point(around, middle + (up - middle) * squeeze, grow))
		grid.append(row)
	return [grid, closed]

## A tube through `path` with an oval cross-section of (width, depth) at each point.
static func _tube(path: Array, radii: Array, sides: int) -> Array:
	var grid: Array = []
	for i in path.size():
		var at: Vector3 = path[i]
		var t: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var reference := Vector3.RIGHT if absf(t.x) < 0.9 else Vector3.UP
		var u := (reference - t * t.dot(reference)).normalized()
		var v := t.cross(u)
		var r: Vector2 = radii[i]
		var row := PackedVector3Array()
		for j in sides:
			var a := TAU * j / sides
			row.append(at + u * cos(a) * r.x + v * sin(a) * r.y)
		grid.append(row)
	# close both ends
	for end: int in [0, path.size() - 1]:
		var cap := PackedVector3Array()
		cap.resize(sides)
		cap.fill(path[end])
		if end == 0:
			grid.push_front(cap)
		else:
			grid.append(cap)
	return [grid, true]

## Joins several [grid, closed] pieces into one smooth mesh.
static func _commit(pieces: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for piece: Array in pieces:
		var grid: Array = piece[0]
		var width: int = (grid[0] as PackedVector3Array).size()
		var base := vertices.size()
		for row: PackedVector3Array in grid:
			vertices.append_array(row)
		for i in grid.size() - 1:
			for j in width - (0 if piece[1] else 1):
				var a := base + i * width + j
				var b := base + i * width + (j + 1) % width
				indices.append_array([a, a + width, b, b, a + width, b + width])
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for k in range(0, indices.size(), 3):
		var a := vertices[indices[k]]
		var n := (vertices[indices[k + 2]] - a).cross(vertices[indices[k + 1]] - a)
		for c in 3:
			normals[indices[k + c]] += n
	for k in normals.size():
		normals[k] = normals[k].normalized() if normals[k].length_squared() > 1e-18 else Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
