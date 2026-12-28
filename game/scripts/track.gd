class_name Track
extends Node3D
## The circuit: centre line, queries used by cars and AI, and all trackside geometry.

const HALF_WIDTH := 7.0
const KERB := 1.3
const WALL := 17.0
const STEP := 4.0
const CHUNK := 24 # samples per mesh, so the camera and the lights can cull
# what a car can be on; from GRASS up the tyres pick up dirt
const TARMAC := 0
const ON_KERB := 1
const PAVED := 2
const GRASS := 3
const GRAVEL := 4

var pos: PackedVector3Array = []
var tan: PackedVector3Array = []
var side: PackedVector3Array = [] # points to the driver's right
var curv: PackedFloat32Array = [] # signed, positive turns right
var length := 0.0
var count := 0
var step := STEP
var half_width := HALF_WIDTH
var kerb := KERB
var wall_at := WALL
var _kerbs: PackedByteArray = [] # 1 beside a corner that has kerbs
var _gravel: PackedInt32Array = [] # the side with a gravel trap, or 0
var _grid: Dictionary = {}

const CELL := 40.0

func build_line(points: Array) -> void:
	pos.clear()
	tan.clear()
	side.clear()
	curv.clear()
	var dense: Array[Vector3] = []
	var n := points.size()
	for i in n:
		var p0: Vector2 = points[(i - 1 + n) % n]
		var p1: Vector2 = points[i]
		var p2: Vector2 = points[(i + 1) % n]
		var p3: Vector2 = points[(i + 2) % n]
		for k in 40:
			var t := k / 40.0
			var p := _catmull(p0, p1, p2, p3, t)
			dense.append(Vector3(p.x, 0.0, p.y))
	var total := 0.0
	for i in dense.size():
		total += dense[i].distance_to(dense[(i + 1) % dense.size()])
	count = int(round(total / STEP))
	step = total / count
	length = total
	var walked := 0.0
	var next := 0.0
	for i in dense.size():
		var a := dense[i]
		var b := dense[(i + 1) % dense.size()]
		var d := a.distance_to(b)
		while next < walked + d and pos.size() < count:
			pos.append(a.lerp(b, (next - walked) / d))
			next += step
		walked += d
	count = pos.size()
	for i in count:
		var t := (pos[(i + 1) % count] - pos[(i - 1 + count) % count]).normalized()
		tan.append(t)
		side.append(Vector3(-t.z, 0.0, t.x))
	var raw: PackedFloat32Array = []
	for i in count:
		var a := tan[(i - 1 + count) % count]
		var b := tan[(i + 1) % count]
		var angle := atan2(a.z * b.x - a.x * b.z, a.x * b.x + a.z * b.z)
		# A positive angle turns towards +yaw, which is the driver's left.
		raw.append(-angle / (2.0 * step))
	for i in count:
		var sum := 0.0
		for k in range(-2, 3):
			sum += raw[(i + k + count) % count]
		curv.append(sum / 5.0)
	_kerbs.resize(count)
	_kerbs.fill(0)
	_gravel.resize(count)
	_gravel.fill(0)
	for corner: Vector2i in corners():
		for k in range(corner.x - 2, corner.y + 2):
			_kerbs[(k + count) % count] = 1
		var bend := curv[(corner.x + corner.y) / 2]
		if absf(bend) > 1.0 / 90.0:
			for k in range(corner.x - 4, corner.y + 6):
				_gravel[(k + count) % count] = -int(signf(bend))
	_grid.clear()
	for i in count:
		var cell := Vector2i(floori(pos[i].x / CELL), floori(pos[i].z / CELL))
		if not _grid.has(cell):
			_grid[cell] = PackedInt32Array()
		_grid[cell].append(i)

static func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	# Centripetal Catmull-Rom: no loops or cusps between uneven points.
	var t0 := 0.0
	var t1 := t0 + sqrt(p0.distance_to(p1))
	var t2 := t1 + sqrt(p1.distance_to(p2))
	var t3 := t2 + sqrt(p2.distance_to(p3))
	var u := lerpf(t1, t2, t)
	var a1 := p0 * ((t1 - u) / (t1 - t0)) + p1 * ((u - t0) / (t1 - t0))
	var a2 := p1 * ((t2 - u) / (t2 - t1)) + p2 * ((u - t1) / (t2 - t1))
	var a3 := p2 * ((t3 - u) / (t3 - t2)) + p3 * ((u - t2) / (t3 - t2))
	var b1 := a1 * ((t2 - u) / (t2 - t0)) + a2 * ((u - t0) / (t2 - t0))
	var b2 := a2 * ((t3 - u) / (t3 - t1)) + a3 * ((u - t1) / (t3 - t1))
	return b1 * ((t2 - u) / (t2 - t1)) + b2 * ((u - t1) / (t2 - t1))

func index_at(s: float) -> int:
	return int(floor(fposmod(s, length) / step)) % count

func point_at(s: float, lateral := 0.0) -> Vector3:
	var f := fposmod(s, length) / step
	var i := int(f) % count
	var j := (i + 1) % count
	var t := f - floorf(f)
	return pos[i].lerp(pos[j], t) + side[i].lerp(side[j], t) * lateral

## Nearest place on the centre line, searching around the previous index.
func locate(p: Vector3, hint: int) -> Dictionary:
	var best := hint
	var best_d := INF
	var span := 14 if hint >= 0 else count
	var start := hint - span if hint >= 0 else 0
	var end := hint + span if hint >= 0 else count - 1
	for k in range(start, end + 1):
		var i := (k + count) % count
		var d := Vector2(p.x - pos[i].x, p.z - pos[i].z).length_squared()
		if d < best_d:
			best_d = d
			best = i
	var rel := p - pos[best]
	var along := rel.dot(tan[best])
	return {"index": best, "s": fposmod(best * step + along, length), "lateral": rel.dot(side[best])}

## Distance from a point to the nearest part of the centre line (INF beyond 120 m).
func clearance(p: Vector3) -> float:
	var best := INF
	var cx := floori(p.x / CELL)
	var cz := floori(p.z / CELL)
	for x in range(cx - 3, cx + 4):
		for z in range(cz - 3, cz + 4):
			for i: int in _grid.get(Vector2i(x, z), []):
				best = minf(best, Vector2(p.x - pos[i].x, p.z - pos[i].z).length_squared())
	return sqrt(best)

## Is this point on the tarmac of a stretch far from sample `from` along the lap?
func crosses(p: Vector3, from: int) -> bool:
	var cx := floori(p.x / CELL)
	var cz := floori(p.z / CELL)
	for x in range(cx - 1, cx + 2):
		for z in range(cz - 1, cz + 2):
			for i: int in _grid.get(Vector2i(x, z), []):
				var apart := absi(i - from)
				if mini(apart, count - apart) > 12 and Vector2(p.x - pos[i].x, p.z - pos[i].z).length() < half_width + 1.0:
					return true
	return false

## Where the fast line runs across the track at a sample, as -1 (left) to 1.
func racing_line(i: int) -> float:
	var ahead := (i + 7 + count) % count
	return clampf(curv[ahead] * 260.0, -1.0, 1.0) * (half_width - 2.0) / half_width

## First and one-past-last sample of every corner.
func corners() -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var i := 0
	while i < count:
		if absf(curv[i]) > 1.0 / 150.0:
			var j := i
			while j < count and absf(curv[j]) > 1.0 / 190.0 and signf(curv[j]) == signf(curv[i]):
				j += 1
			found.append(Vector2i(i, j))
			i = j + 1
		else:
			i += 1
	return found

## What is under a car at this sample and distance from the centre line.
func surface_at(i: int, lateral: float) -> int:
	var out := absf(lateral)
	if out <= half_width or i < 0:
		return TARMAC
	# city streets: a kerbstone, then pavement up to the blocks
	if wall_at < WALL:
		return ON_KERB if out <= half_width + 0.6 else PAVED
	if out <= half_width + kerb and _kerbs[i] == 1:
		return ON_KERB
	if out <= half_width + 2.6:
		return PAVED
	return GRAVEL if _gravel[i] == int(signf(lateral)) else GRASS

# MARK: geometry

## A flat strip between two lateral offsets, over a range of samples.
func ribbon(from_i: int, to_i: int, inner: float, outer: float, y: float, material: Material,
		uv_scale := 8.0, colors: Callable = Callable(), y_outer := INF) -> void:
	var yo := y if y_outer == INF else y_outer
	var beside := inner * outer > 0.0 and minf(absf(inner), absf(outer)) >= half_width - 0.01
	for first in range(from_i, to_i, CHUNK):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in range(first, mini(first + CHUNK, to_i)):
			var i := (k + count) % count
			var j := (k + 1 + count) % count
			var color_a := Color.WHITE
			var color_b := Color.WHITE
			if colors.is_valid():
				color_a = colors.call(k)
				color_b = color_a
			var v0 := k * step / uv_scale
			var v1 := (k + 1) * step / uv_scale
			var inner_i := _held(i, inner) if beside else inner
			var outer_i := _held(i, outer) if beside else outer
			var inner_j := _held(j, inner) if beside else inner
			var outer_j := _held(j, outer) if beside else outer
			var a := pos[i] + side[i] * inner_i + Vector3(0, y, 0)
			var b := pos[i] + side[i] * outer_i + Vector3(0, yo, 0)
			var c := pos[j] + side[j] * outer_j + Vector3(0, yo, 0)
			var d := pos[j] + side[j] * inner_j + Vector3(0, y, 0)
			# nothing beside the road may lie across another stretch of it
			if beside and (crosses(a, i) or crosses(b, i) or crosses(c, j) or crosses(d, j) or crosses((a + c) / 2.0, i)):
				continue
			var quad := [[a, Vector2(inner / uv_scale, v0), color_a], [b, Vector2(outer / uv_scale, v0), color_a],
				[c, Vector2(outer / uv_scale, v1), color_b], [d, Vector2(inner / uv_scale, v1), color_b]]
			if outer < inner:
				quad = [quad[1], quad[0], quad[3], quad[2]]
			# clockwise seen from above: that is the side Godot lights
			for q: int in [0, 2, 1, 0, 3, 2]:
				st.set_color(quad[q][2])
				st.set_uv(quad[q][1])
				st.set_normal(Vector3.UP)
				st.add_vertex(quad[q][0])
		st.generate_tangents()
		var mesh := st.commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)

## A lateral offset, held short of the centre of the bend on its inner side.
func _held(i: int, lateral: float) -> float:
	if curv[i] * lateral <= 0.0:
		return lateral
	return signf(lateral) * minf(absf(lateral), maxf(half_width + 0.5, 0.95 / absf(curv[i])))

## A vertical wall that follows the track at a lateral offset.
func wall(from_i: int, to_i: int, offset: float, y0: float, y1: float, material: Material, uv_scale := 4.0) -> void:
	for first in range(from_i, to_i, CHUNK):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in range(first, mini(first + CHUNK, to_i)):
			var i := (k + count) % count
			var j := (k + 1 + count) % count
			var a := pos[i] + side[i] * offset
			var b := pos[j] + side[j] * offset
			# no barrier across another stretch of the lap
			if crosses(a, i):
				continue
			var normal := -side[i] * signf(offset)
			var u0 := k * step / uv_scale
			var u1 := (k + 1) * step / uv_scale
			var quad := [[a + Vector3(0, y0, 0), Vector2(u0, 1)], [b + Vector3(0, y0, 0), Vector2(u1, 1)],
				[b + Vector3(0, y1, 0), Vector2(u1, 0)], [a + Vector3(0, y1, 0), Vector2(u0, 0)]]
			# the face the drivers see must be the front one
			var order: Array = [0, 1, 2, 0, 2, 3] if offset > 0.0 else [0, 2, 1, 0, 3, 2]
			for q: int in order:
				st.set_uv(quad[q][1])
				st.set_normal(normal)
				st.add_vertex(quad[q][0])
		var mesh := st.commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		add_child(node)
