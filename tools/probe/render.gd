extends SceneTree

func _initialize() -> void:
	var doc := GLTFDocument.new()
	for name in ["car", "circuit"]:
		var state := GLTFState.new()
		var err := doc.append_from_file(ProjectSettings.globalize_path("res://" + name + ".glb"), state)
		print(name, " load error ", err)
		if err != OK:
			continue
		var model: Node3D = doc.generate_scene(state)
		root.add_child(model)
		var box := _bounds(model, Transform3D.IDENTITY)
		print(name, " bounds ", box)
		var cam := Camera3D.new()
		root.add_child(cam)
		cam.current = true
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-45, 35, 0)
		root.add_child(sun)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0.35, 0.38, 0.42)
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color.WHITE
		env.environment.ambient_light_energy = 0.5
		root.add_child(env)
		var center := box.get_center()
		var size := box.size.length()
		var views := {"front": Vector3(0.6, 0.35, 0.75), "back": Vector3(-0.6, 0.35, -0.75), "top": Vector3(0.01, 1.0, 0.01), "side": Vector3(1.0, 0.1, 0.0)}
		for view in views:
			cam.position = center + views[view].normalized() * size * 0.95
			cam.look_at(center)
			for i in 6:
				await process_frame
			root.get_texture().get_image().save_png("res://../ci-out/%s-%s.png" % [name, view])
		for n in [model, cam, sun, env]:
			n.queue_free()
		await process_frame
	quit()

func _bounds(node: Node, xf: Transform3D) -> AABB:
	var result := AABB()
	var first := true
	var stack := [[node, xf]]
	while stack.size() > 0:
		var item: Array = stack.pop_back()
		var n: Node = item[0]
		var t: Transform3D = item[1]
		if n is Node3D:
			t = t * n.transform
		if n is MeshInstance3D and n.mesh:
			var b: AABB = t * n.mesh.get_aabb()
			result = b if first else result.merge(b)
			first = false
		for c in n.get_children():
			stack.append([c, t])
	return result
