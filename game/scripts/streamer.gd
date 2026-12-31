class_name Streamer
extends Node3D
## Only the pieces near enough to be seen exist. Every other one is a short list
## of numbers until the camera comes close, the way open-world games hold a map
## that is bigger than the memory of the machine. Nothing that could be drawn is
## ever missing: a piece is made before it reaches its drawing distance.

const SPARE := 40.0 # a piece is made this far before it can be seen
const SLACK := 30.0 # and kept this far past that, so it is not remade at once
const ROUND := 0.12 # seconds to look at every piece once
const JUMP := 30.0 # a camera that moved this far between frames was cut

var factor := 1.0 # the graphics preset's drawing distance
var _pieces: Array[Dictionary] = []
var _next := 0
var _eye := Vector3.INF

static func of(parent: Node) -> Streamer:
	var found := parent.get_node_or_null("Streamer") as Streamer
	if found == null:
		found = Streamer.new()
		found.name = "Streamer"
		parent.add_child(found)
	return found

## Takes the place of a MultiMeshInstance3D drawn between `from` and `to` metres.
func add(mesh: Mesh, xforms: Array[Transform3D], from: float, to: float, shadows := true, margin_from := 0.0, margin_to := 0.0) -> void:
	if xforms.is_empty():
		return
	var shape := mesh.get_aabb()
	var box := xforms[0] * shape
	var numbers := PackedFloat32Array()
	numbers.resize(xforms.size() * 12)
	var k := 0
	for x in xforms:
		box = box.merge(x * shape)
		for row in 3:
			numbers[k] = x.basis.x[row]
			numbers[k + 1] = x.basis.y[row]
			numbers[k + 2] = x.basis.z[row]
			numbers[k + 3] = x.origin[row]
			k += 4
	# distances are measured to the middle of the box, as the renderer does
	_pieces.append({"mesh": mesh, "numbers": numbers, "middle": box.get_center(), "from": from, "to": to,
		"shadows": shadows, "margin_from": margin_from, "margin_to": margin_to, "node": null})

## How many pieces there are and how many of them exist now.
func count() -> Vector2i:
	var made := 0
	for piece in _pieces:
		if piece.node != null:
			made += 1
	return Vector2i(_pieces.size(), made)

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _pieces.is_empty() or not is_visible_in_tree():
		return
	var eye := camera.global_position
	var cut := eye.distance_to(_eye) > JUMP
	_eye = eye
	# a few each frame; all of them when the camera has been moved somewhere else
	var looks := _pieces.size() if cut else mini(_pieces.size(), int(ceil(_pieces.size() * delta / ROUND)))
	for k in looks:
		_look(_pieces[_next], eye)
		_next = (_next + 1) % _pieces.size()

func _look(piece: Dictionary, eye: Vector3) -> void:
	var far := eye.distance_to(piece.middle)
	var near: float = piece.from * factor
	var reach: float = piece.to * factor
	if piece.node == null:
		if far < reach + SPARE and far > near - SPARE:
			_make(piece)
	elif far > reach + SPARE + SLACK or far < near - SPARE - SLACK:
		piece.node.free()
		piece.node = null

func _make(piece: Dictionary) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = piece.mesh
	mm.instance_count = piece.numbers.size() / 12
	mm.buffer = piece.numbers
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.visibility_range_begin = piece.from * factor
	node.visibility_range_end = piece.to * factor
	node.visibility_range_begin_margin = piece.margin_from
	node.visibility_range_end_margin = piece.margin_to
	# what the graphics setting scales from, when it is changed during a race
	node.set_meta("reach", piece.to)
	node.set_meta("from", piece.from)
	if not piece.shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	piece.node = node
