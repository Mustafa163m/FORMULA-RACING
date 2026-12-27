class_name People
## Scanned, rigged humans with motion-captured movement (Microsoft Rocketbox).

const CAST := {
	"boss": {"model": "Business_Male_01", "sex": "m"},
	"engineer": {"model": "Female_Adult_01", "sex": "f", "hue": [0.9, 0.02], "saturation": 0.22},
	"mechanic": {"model": "Male_Adult_08", "sex": "m", "hue": [0.5, 0.72], "saturation": 0.12},
	"mechanic2": {"model": "Delivery_Male_01", "sex": "m"},
	# the people watching from the pavement
	"civ1": {"model": "Male_Adult_02", "sex": "m"},
	"civ2": {"model": "Male_Adult_05", "sex": "m"},
	"civ3": {"model": "Male_Adult_10", "sex": "m"},
	"civ4": {"model": "Male_Adult_12", "sex": "m"},
	"civ5": {"model": "Female_Adult_05", "sex": "f"},
	"civ6": {"model": "Female_Adult_11", "sex": "f"},
}
const MOVES := {"idle": "idle_neutral_01", "wait": "idle_neutral_02", "talk": "gestic_talk_neutral_01", "cheer": "cheer_01",
	"look": "idle_neutral_03", "chat": "gestic_talk_relaxed_01", "cheer2": "cheer_03", "clap": "claphands_01",
	"wave": "wave_01", "phone": "cell_phone_textmessage"}

static var described := false
static var _libraries: Dictionary = {}

## A standing person, already moving. Returns null if the model is missing.
static func create(role: String, move := "idle", team := Color(0.02, 0.09, 0.42)) -> Node3D:
	var info: Dictionary = CAST[role]
	var path := "res://assets/people/%s/%s.fbx" % [info.model, info.model]
	if not ResourceLoader.exists(path):
		return null
	var node: Node3D = (load(path) as PackedScene).instantiate()
	_dress(node, info, team)
	var skeletons := node.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return node
	var skeleton := skeletons[0] as Skeleton3D
	for old in node.find_children("*", "AnimationPlayer", true, false):
		old.free()
	var player := AnimationPlayer.new()
	player.name = "Moves"
	node.add_child(player)
	# copying the captured moves onto a body takes a moment: do it once per body
	var library: AnimationLibrary = _libraries.get(info.model)
	if library == null:
		library = AnimationLibrary.new()
		for key: String in MOVES:
			var clip := _retarget("%s_%s" % [info.sex, MOVES[key]], node, skeleton)
			if clip:
				library.add_animation(key, clip)
		_libraries[info.model] = library
	player.add_animation_library("", library)
	if not described:
		described = true
		print("PEOPLE bones %d, clips %s, tracks in idle %d" % [skeleton.get_bone_count(), library.get_animation_list(),
			library.get_animation("idle").get_track_count() if library.has_animation("idle") else 0])
	play(node, move)
	return node

static func play(person: Node3D, move: String) -> void:
	if person == null:
		return
	var player := person.get_node_or_null("Moves") as AnimationPlayer
	if player and player.has_animation(move):
		player.play(move, 0.35)
		# nobody in a crowd breathes in step
		player.seek(randf() * player.current_animation_length, true)

## Copies a captured clip onto this body: the joint rotations, plus the hips'
## travel relative to where this body's own hips rest.
static func _retarget(file: String, node: Node3D, skeleton: Skeleton3D) -> Animation:
	var path := "res://assets/people/anim/%s.fbx" % file
	if not ResourceLoader.exists(path):
		return null
	var scene: Node = (load(path) as PackedScene).instantiate()
	var players := scene.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		scene.free()
		return null
	var source_player := players[0] as AnimationPlayer
	var names := source_player.get_animation_list()
	var source := source_player.get_animation(names[names.size() - 1])
	var clip := Animation.new()
	clip.length = source.length
	clip.loop_mode = Animation.LOOP_LINEAR
	var base := str(node.get_path_to(skeleton))
	for t in source.get_track_count():
		var kind := source.track_get_type(t)
		var from := source.track_get_path(t)
		var bone := String(from.get_subname(0)) if from.get_subname_count() > 0 else String(from.get_name(from.get_name_count() - 1))
		var index := skeleton.find_bone(bone)
		if index < 0 or source.track_get_key_count(t) == 0:
			continue
		if kind == Animation.TYPE_ROTATION_3D:
			var track := clip.add_track(Animation.TYPE_ROTATION_3D)
			clip.track_set_path(track, NodePath(base + ":" + bone))
			for k in source.track_get_key_count(t):
				clip.rotation_track_insert_key(track, source.track_get_key_time(t, k), source.track_get_key_value(t, k))
		elif kind == Animation.TYPE_POSITION_3D and bone.ends_with("Pelvis"):
			var track := clip.add_track(Animation.TYPE_POSITION_3D)
			clip.track_set_path(track, NodePath(base + ":" + bone))
			var rest := skeleton.get_bone_rest(index).origin
			var first: Vector3 = source.track_get_key_value(t, 0)
			var scale := rest.length() / maxf(first.length(), 0.001)
			for k in source.track_get_key_count(t):
				var value: Vector3 = source.track_get_key_value(t, k)
				clip.position_track_insert_key(track, source.track_get_key_time(t, k), rest + (value - first) * scale)
	scene.free()
	return clip

static func _texture(model: String, file: String) -> Texture2D:
	for ext: String in [".jpg", ".png"]:
		var path := "res://assets/people/%s/%s%s" % [model, file, ext]
		if ResourceLoader.exists(path):
			return load(path)
	return null

static func _dress(node: Node3D, info: Dictionary, team: Color) -> void:
	for mesh_node: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for i in mesh_node.mesh.get_surface_count():
			var source := mesh_node.mesh.surface_get_material(i)
			if source == null:
				continue
			var name := source.resource_name
			var colour := _texture(info.model, name + "_color")
			if colour == null:
				continue
			var bumps := _texture(info.model, name + "_normal")
			if name.ends_with("_body") and info.has("hue"):
				var cloth := ShaderMaterial.new()
				cloth.shader = load("res://shaders/clothes.gdshader")
				cloth.set_shader_parameter("albedo_map", colour)
				cloth.set_shader_parameter("normal_map", bumps)
				cloth.set_shader_parameter("team", team)
				cloth.set_shader_parameter("hue_from", info.hue[0])
				cloth.set_shader_parameter("hue_to", info.hue[1])
				cloth.set_shader_parameter("min_saturation", info.saturation)
				mesh_node.set_surface_override_material(i, cloth)
				continue
			var m := StandardMaterial3D.new()
			m.albedo_texture = colour
			m.roughness = 0.6 if name.ends_with("_head") else 0.8
			m.metallic_specular = 0.35
			if bumps:
				m.normal_enabled = true
				m.normal_texture = bumps
			if name.ends_with("_opacity"):
				# hair cards and lashes
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				m.alpha_scissor_threshold = 0.4
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
			mesh_node.set_surface_override_material(i, m)
