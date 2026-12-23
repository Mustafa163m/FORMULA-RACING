extends SceneTree
## Photographs the car on a transparent background for the app icon.

func _on_wheel(node: Node) -> bool:
	while node:
		if String(node.name).begins_with("wheel_"):
			return true
		node = node.get_parent()
	return false

func _initialize() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(2048, 2048)
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var car: Node3D = (load("res://assets/car.glb") as PackedScene).instantiate()
	view.add_child(car)
	var paints := {"paint_primary": Color(0.62, 0.008, 0.015), "paint_secondary": Color(0.02, 0.02, 0.024), "paint_accent": Color(0.93, 0.66, 0.14)}
	var seen := {}
	for mesh_node: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		for i in mesh_node.mesh.get_surface_count():
			var source := mesh_node.mesh.surface_get_material(i) as BaseMaterial3D
			if source == null:
				continue
			if not seen.has(source.resource_name):
				seen[source.resource_name] = true
				print("MATERIAL ", source.resource_name, " ", source.albedo_color, " rough ", source.roughness, " metal ", source.metallic)
			var copy := source.duplicate() as BaseMaterial3D
			var painted := false
			for key: String in paints:
				if source.resource_name.begins_with(key):
					copy.albedo_color = paints[key]
					copy.metallic = 0.45
					copy.roughness = 0.25
					copy.clearcoat_enabled = true
					copy.clearcoat_roughness = 0.03
					painted = true
			if not painted and _on_wheel(mesh_node) and copy.metallic < 0.5 \
					and maxf(copy.albedo_color.r, maxf(copy.albedo_color.g, copy.albedo_color.b)) < 0.55:
				copy.albedo_color = Color(0.018, 0.018, 0.02)
				copy.roughness = 0.78
				copy.metallic = 0.0
			mesh_node.set_surface_override_material(i, copy)
	# nose towards the viewer, seen from just above the front wing
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.fov = 26.0
	camera.look_at_from_position(Vector3(4.3, 2.1, 9.2), Vector3(0, 0.2, 0.35))
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	var e := environment.environment
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.45, 0.52, 0.7)
	e.ambient_light_energy = 0.6
	if ResourceLoader.exists("res://assets/sky.hdr"):
		var sky := Sky.new()
		var panorama := PanoramaSkyMaterial.new()
		panorama.panorama = load("res://assets/sky.hdr")
		sky.sky_material = panorama
		e.sky = sky
		e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	view.add_child(environment)
	for spec: Array in [[Vector3(-48, 40, 0), Color(1, 0.94, 0.86), 1.9], [Vector3(-14, -135, 0), Color(0.25, 0.7, 1.0), 3.2],
			[Vector3(-10, 125, 0), Color(1.0, 0.25, 0.2), 2.0]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_color = spec[1]
		light.light_energy = spec[2]
		view.add_child(light)
	for i in 8:
		await process_frame
	view.get_texture().get_image().save_png("res://assets/icon_car.png")
	quit()
