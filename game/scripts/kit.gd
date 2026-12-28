class_name Kit
## The street fronts modelled in Blender (tools/blender/kit.py), placed on the
## walls that face the circuit: windows with their iron grilles, brick arches,
## shanasheel, balconies, shops with names, doors, coolers and roof tanks.

const PATH := "res://assets/kit.glb"
const CELL := 140.0
const REACH := 215.0 # building.gdshader paints windows beyond 150 m
## Small things vanish sooner: nobody can make them out further away.
const SHORT := {"manhole": 90.0, "cooler": 150.0, "ac": 150.0, "bin": 140.0, "planter": 140.0, "cafe": 150.0,
	"fruit_stall": 130.0, "kiosk": 170.0, "dish": 150.0, "laundry": 140.0, "flag": 180.0, "wires": 180.0}
const NEAR := 27.0 # how far from the centre line a wall still gets real pieces
const SHOPS := ["shop_open", "shop_shutter", "shop_glass"]
const NAMES := ["أسواق دجلة", "مطعم أبو علي", "صيدلية الرافدين", "حلويات الزيونة", "موبايلات بغداد", "مخبز الحبايب",
	"كهربائيات الفرات", "أزياء الربيع", "مكتبة المتنبي", "عصائر الكرادة", "حلاق النجوم", "أسواق النخيل",
	"مرطبات الفقمة", "بهارات الشورجة", "ساعات المنصور", "كباب الأعظمية", "ألعاب الأطفال", "مفروشات السلام"]

var _meshes: Dictionary = {}
var _cells: Dictionary = {} # [piece, cell] -> transforms
var _signs: Array = []
var _rng := RandomNumberGenerator.new()

## Null when the pieces were not built (a local run without assets).
static func open(night: bool) -> Kit:
	if not ResourceLoader.exists(PATH):
		return null
	var kit := Kit.new()
	kit._rng.seed = 11
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/kit.gdshader")
	material.set_shader_parameter("night", 1.0 if night else 0.0)
	var scene: Node = (load(PATH) as PackedScene).instantiate()
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		kit._meshes[String(node.name)] = _one_surface(node.mesh, material)
	scene.free()
	return kit

## One draw call per piece: glass becomes alpha 0 in the vertex colour.
static func _one_surface(source: Mesh, material: Material) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var glass := source.surface_get_material(s) != null and source.surface_get_material(s).resource_name.begins_with("glass")
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var base := verts.size()
		verts.append_array(points)
		normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		for i in points.size():
			var c := Color(0.7, 0.7, 0.7)
			if arrays[Mesh.ARRAY_COLOR] != null:
				c = arrays[Mesh.ARRAY_COLOR][i]
			c.a = 0.0 if glass else 1.0
			colors.append(c)
		if arrays[Mesh.ARRAY_INDEX] != null:
			for i: int in arrays[Mesh.ARRAY_INDEX]:
				indices.append(base + i)
		else:
			for i in points.size():
				indices.append(base + i)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colors
	out[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	mesh.surface_set_material(0, material)
	return mesh

## Does this wall look onto the circuit from close enough to be worth building?
func wants(track: Track, a: Vector2, b: Vector2, normal: Vector3, height: float) -> bool:
	if height < 3.2 or a.distance_to(b) < 2.6:
		return false
	var middle := (a + b) / 2.0
	var p := Vector3(middle.x, 0, middle.y)
	var near := track.clearance(p)
	return near < NEAR and track.clearance(p + normal * 3.0) < near - 0.5

func put(piece: String, at: Vector3, normal: Vector3, wide := 1.0) -> void:
	var across := Vector3.UP.cross(normal)
	var key := [piece, Vector2i(floori(at.x / CELL), floori(at.z / CELL))]
	if not _cells.has(key):
		_cells[key] = []
	_cells[key].append(Transform3D(Basis(across * wide, Vector3.UP, normal), at))

## Dresses one wall of one house. `style` keeps a house looking like one house.
func dress(track: Track, a: Vector2, b: Vector2, normal: Vector3, height: float, style: int) -> void:
	var length := a.distance_to(b)
	var bays := maxi(1, roundi(length / 3.1))
	var width := length / bays
	var floors := clampi(int((height + 0.15) / 3.3), 1, 4)
	var shops := track.clearance(Vector3((a.x + b.x) / 2.0, 0, (a.y + b.y) / 2.0)) < 24.0 and style != 3
	var fit := clampf(width / 3.1, 0.75, 1.12)
	for k in bays:
		var on := a.lerp(b, (k + 0.5) / bays)
		var at := Vector3(on.x, 0.0, on.y)
		if width >= 2.4:
			if shops:
				var shop: String = SHOPS[_rng.randi() % SHOPS.size()]
				put(shop, at, normal, width / 3.1)
				if k % 2 == 0 or bays == 1:
					_signs.append([at + Vector3(0, 2.84, 0) + normal * 0.19, normal, NAMES[_rng.randi() % NAMES.size()]])
			elif k % 3 == 1 or bays == 1:
				put("door", at, normal, fit)
			else:
				put("window_wood", at, normal, fit * 0.9)
		for level in range(1, floors):
			var up := at + Vector3(0, level * 3.3, 0)
			var roll := _rng.randf()
			var piece := "window"
			match style:
				0: # a modern house
					piece = "balcony" if roll < 0.3 else "window"
				1: # old brick
					piece = "shanasheel" if roll < 0.18 else ("window_arch" if roll < 0.8 else "window_wood")
				2: # plastered, with shutters
					piece = "window_wood" if roll < 0.6 else "window"
				_:
					piece = "window" if roll < 0.7 else "window_arch"
			if width < 2.4:
				continue
			put(piece, up, normal, width / 3.1 if piece in ["balcony", "shanasheel"] else fit)
			var extra := _rng.randf()
			if piece == "window" and extra < 0.3:
				put("cooler", up + Vector3(0, 0.08, 0), normal)
			elif piece != "shanasheel" and extra > 0.82:
				put("ac", up + Vector3(width * 0.36, 2.35, 0), normal, 0.8)
	for level in range(1, floors):
		for k in bays:
			var on := a.lerp(b, (k + 0.5) / bays)
			put("band", Vector3(on.x, level * 3.3, on.y), normal, width / 3.1)
	for k in bays:
		var on := a.lerp(b, (k + 0.5) / bays)
		put("cornice", Vector3(on.x, height, on.y), normal, width / 3.1)
	if style == 1:
		for on: Vector2 in [a.move_toward(b, 0.24), b.move_toward(a, 0.24)]:
			for level in floors:
				put("pilaster", Vector3(on.x, level * 3.3, on.y), normal)

## The wires from one pole towards the next: `along` carries the length.
func string_up(from: Vector3, along: Vector3, up: Vector3, across: Vector3) -> void:
	var key := ["wires", Vector2i(floori(from.x / CELL), floori(from.z / CELL))]
	if not _cells.has(key):
		_cells[key] = []
	_cells[key].append(Transform3D(Basis(along, up, across), from))

## A piece standing on a roof or the pavement, turned by `yaw`.
func stand(piece: String, at: Vector3, yaw: float) -> void:
	put(piece, at, Vector3(sin(yaw), 0.0, cos(yaw)))

## Draws everything collected so far; shop names go to the pool of signs.
func commit(track: Track, life: StreetLife) -> void:
	for key: Array in _cells:
		if not _meshes.has(key[0]):
			continue
		var list: Array[Transform3D] = []
		list.assign(_cells[key])
		var node := Scenery._multi(track, _meshes[key[0]], list)
		# measured from the middle of the square, so a bigger square reaches further
		node.visibility_range_end = SHORT.get(key[0], REACH) + (CELL - 80.0) * 0.7
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for entry: Array in _signs:
		life.add_sign(entry[0], entry[1], entry[2])
	_cells.clear()
	_signs.clear()
