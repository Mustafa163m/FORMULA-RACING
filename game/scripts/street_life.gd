class_name StreetLife
extends Node3D
## The things too costly to keep everywhere: spectators and written signs. A
## small set of each is moved to the places nearest the camera.

const CELL := 60.0
const PEOPLE := 14
const SIGNS := 44
const CAST := ["civ1", "civ2", "civ3", "civ4", "civ5", "civ6", "mechanic2"]
const DOING := ["idle", "wait", "look", "cheer", "cheer2", "clap", "wave", "talk", "chat", "phone"]

var _people_at: Dictionary = {} # cell -> [position]
var _signs_at: Dictionary = {} # cell -> [position, normal, text, size, colour]
var _people: Array[Dictionary] = []
var _labels: Array[Dictionary] = []
var _wait := 0.0
var _font: Font

static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))

func add_person(at: Vector3) -> void:
	_file(_people_at, at, [at])

func add_sign(at: Vector3, normal: Vector3, text: String, size := 0.0045, colour := Color(0.08, 0.1, 0.2)) -> void:
	_file(_signs_at, at, [at, normal, text, size, colour])

static func _file(into: Dictionary, at: Vector3, entry: Array) -> void:
	var cell := _cell(at)
	if not into.has(cell):
		into[cell] = []
	into[cell].append(entry)

func setup(font: Font) -> void:
	_font = font
	for k in PEOPLE:
		var person := People.create(CAST[k % CAST.size()], DOING[k % DOING.size()])
		if person == null:
			continue
		person.visible = false
		add_child(person)
		_people.append({"node": person, "spot": null, "until": randf_range(2.0, 8.0)})
	for k in SIGNS:
		var label := Label3D.new()
		label.font = _font
		label.font_size = 160
		label.outline_size = 0
		label.shaded = true
		label.double_sided = false
		label.visible = false
		add_child(label)
		_labels.append({"node": label, "spot": null})

## The places nearest the camera, those ahead of it first.
static func _nearest(from: Dictionary, eye: Vector3, ahead: Vector3, reach: float, count: int) -> Array:
	var found: Array = []
	var here := _cell(eye)
	var cells := int(ceil(reach / CELL))
	for x in range(here.x - cells, here.x + cells + 1):
		for z in range(here.y - cells, here.y + cells + 1):
			for entry: Array in from.get(Vector2i(x, z), []):
				var to: Vector3 = entry[0] - eye
				var far := to.length()
				if far > reach:
					continue
				if to.dot(ahead) < 0.0 and far > 14.0:
					far *= 4.0
				found.append([far, entry])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array = []
	for k in mini(count, found.size()):
		out.append(found[k][1])
	return out

## Leaves every item that is already well placed, and moves the others.
static func _place(pool: Array[Dictionary], wanted: Array, put: Callable) -> void:
	var taken := {}
	for item in pool:
		if item.spot != null and wanted.has(item.spot):
			taken[item.spot] = true
		else:
			item.spot = null
			item.node.visible = false
	var next := 0
	for spot: Array in wanted:
		if taken.has(spot):
			continue
		while next < pool.size() and pool[next].spot != null:
			next += 1
		if next >= pool.size():
			return
		pool[next].spot = spot
		pool[next].node.visible = true
		put.call(pool[next].node, spot)

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.2
		var ahead := -camera.global_basis.z
		_place(_people, _nearest(_people_at, eye, ahead, 110.0, _people.size()),
			func(node: Node3D, spot: Array) -> void: node.position = spot[0])
		_place(_labels, _nearest(_signs_at, eye, ahead, 90.0, _labels.size()), func(node: Label3D, spot: Array) -> void:
			var normal: Vector3 = spot[1]
			node.text = spot[2]
			node.pixel_size = spot[3] * 0.4 # sizes are given for 64-point letters
			node.modulate = spot[4]
			node.transform = Transform3D(Basis(Vector3.UP.cross(normal), Vector3.UP, normal), spot[0]))
	for item in _people:
		if item.spot == null:
			continue
		var person: Node3D = item.node
		# heads and shoulders follow whatever is going past
		var to := eye - person.position
		person.rotation.y = lerp_angle(person.rotation.y, atan2(to.x, to.z), minf(1.0, delta * 2.2))
		item.until -= delta
		if item.until <= 0.0:
			item.until = randf_range(3.0, 9.0)
			People.play(person, DOING[randi() % DOING.size()])
