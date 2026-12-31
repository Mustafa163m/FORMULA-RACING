extends SceneTree
## Where the memory of one circuit goes: watches it grow while the circuit
## loads, then takes things away one kind at a time and reads it again.

var main: Node
var began := 0

func _init() -> void:
	run.call_deferred()

func video() -> int:
	return int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576

func report(tag: String) -> void:
	print("MEM %5.1fs %-34s video %4d (textures %4d, buffers %3d) program %4d" % [(Time.get_ticks_msec() - began) / 1000.0, tag, video(),
		int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576,
		int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)) / 1048576, OS.get_static_memory_usage() / 1048576])

func settle() -> void:
	for k in 8:
		await process_frame

func watch() -> void:
	var last := video()
	while true:
		await process_frame
		var now := video()
		if absi(now - last) >= 40:
			var bar: Variant = main.get("_bar")
			report("grew at load %d%%" % int((bar.value if bar else 1.0) * 100.0))
			last = now

func of_class(node: Node, kind: String, into: Array) -> Array:
	if node.is_class(kind):
		into.append(node)
	for child in node.get_children():
		of_class(child, kind, into)
	return into

func run() -> void:
	began = Time.get_ticks_msec()
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while not main.get("_booted"):
		await process_frame
	await settle()
	report("hub")
	var circuits: GDScript = load("res://scripts/circuits.gd")
	for entry: Dictionary in circuits.LIST:
		if entry.id == "adhamiya":
			main.circuit = entry
	watch()
	await main._start()
	await settle()
	report("ready")
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 12000:
		main.hud.throttle = true
		await process_frame
	report("raced 12 s")

	var world: Node = main.get("_race_root")
	var many: Array = of_class(world, "MultiMeshInstance3D", [])
	var meshes: Array = of_class(world, "MeshInstance3D", [])
	var instances := 0
	for node in many:
		instances += node.multimesh.instance_count
	print("COUNT %d multimesh nodes with %d instances, %d mesh nodes, %d skeletons, %d players" % [many.size(), instances,
		meshes.size(), of_class(world, "Skeleton3D", []).size(), of_class(world, "AnimationPlayer", []).size()])
	var sizes := {}
	for k in RenderingServer.texture_debug_usage() if RenderingServer.has_method("texture_debug_usage") else []:
		sizes[k.get("path", "?")] = k.get("bytes", 0)
	var names := sizes.keys()
	names.sort_custom(func(a, b): return sizes[a] > sizes[b])
	for name in names.slice(0, 30):
		print("TEX %4d MB %s" % [sizes[name] / 1048576, name])

	root.msaa_3d = Viewport.MSAA_DISABLED
	await settle()
	report("without MSAA")
	main.sun.shadow_enabled = false
	await settle()
	report("without shadows")
	main._effects.queue_free()
	await settle()
	report("without screen effects")
	for node in many:
		node.queue_free()
	await settle()
	report("without multimeshes")
	for node in meshes:
		if is_instance_valid(node):
			node.queue_free()
	await settle()
	report("without meshes")
	for node in of_class(world, "Skeleton3D", []):
		node.get_parent().queue_free()
	await settle()
	report("without people")
	main.environment.sky = null
	main.environment.background_mode = Environment.BG_COLOR
	main._skies.clear()
	await settle()
	report("without sky")
	main._free_circuit()
	await settle()
	report("circuit freed")
	print("PROBE done")
	quit()
