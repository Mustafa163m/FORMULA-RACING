extends SceneTree
## Photographs the car on a transparent background for the app icon.

func _initialize() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1600, 1600)
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var car: Node3D = (load("res://assets/car.glb") as PackedScene).instantiate()
	view.add_child(car)
	var paints := {"paint_primary": Color(0.75, 0.02, 0.03), "paint_secondary": Color(0.95, 0.95, 0.95), "paint_accent": Color(0.05, 0.05, 0.06)}
	for mesh_node: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		for i in mesh_node.mesh.get_surface_count():
			var source := mesh_node.mesh.surface_get_material(i) as BaseMaterial3D
			for key: String in paints:
				if source and source.resource_name.begins_with(key):
					var copy := source.duplicate() as BaseMaterial3D
					copy.albedo_color = paints[key]
					mesh_node.set_surface_override_material(i, copy)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.fov = 30.0
	camera.look_at_from_position(Vector3(5.6, 3.0, 7.4), Vector3(0, 0.25, 0.15))
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.55, 0.65, 0.85)
	environment.environment.ambient_light_energy = 0.8
	environment.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	view.add_child(environment)
	for spec: Array in [[Vector3(-45, 30, 0), Color(1, 0.96, 0.9), 2.0], [Vector3(-20, -140, 0), Color(0.3, 0.75, 1.0), 2.2]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_color = spec[1]
		light.light_energy = spec[2]
		view.add_child(light)
	for i in 8:
		await process_frame
	view.get_texture().get_image().save_png("res://assets/icon_car.png")
	quit()
