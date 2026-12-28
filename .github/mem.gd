## Loads one circuit of a released build and reports the memory it takes.
extends SceneTree

func _init() -> void:
	run.call_deferred()

func rss() -> String:
	var out := []
	OS.execute("ps", ["-o", "rss=", "-p", str(OS.get_process_id())], out)
	return "rss=%dMB" % (int(str(out[0]).strip_edges()) / 1024)

func note(what: String) -> void:
	print("MEM %-28s %s static=%dMB peak=%dMB tex=%dMB buf=%dMB video=%dMB  t=%d" % [what, rss(),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576, Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576, Time.get_ticks_msec()])

func run() -> void:
	note("start")
	var main: Node = (load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene).instantiate()
	root.add_child(main)
	for i in 30:
		await process_frame
	note("menu")
	var circuits: GDScript = load("res://scripts/circuits.gd")
	var want := OS.get_cmdline_user_args()[0]
	for entry: Dictionary in circuits.LIST:
		if entry.id == want:
			main.circuit = entry
	var watch := func() -> void: note("  building")
	var timer := Timer.new()
	timer.wait_time = 2.0
	timer.timeout.connect(watch)
	root.add_child(timer)
	timer.start()
	await main._enter_circuit()
	for i in 4:
		await process_frame
	timer.stop()
	note("loaded " + want)
	var counts := {}
	var verts := {}
	for node: Node in main.find_children("*", "GeometryInstance3D", true, false):
		var key := node.get_class()
		counts[key] = counts.get(key, 0) + 1
		var mesh: Mesh = null
		var times := 1
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D:
			mesh = node.multimesh.mesh
			times = node.multimesh.instance_count
			verts["instances"] = verts.get("instances", 0) + times
		if mesh is ArrayMesh:
			for k in mesh.get_surface_count():
				verts[key] = verts.get(key, 0) + mesh.surface_get_array_len(k)
	print("COUNTS ", counts, " VERTS ", verts, " nodes ", Performance.get_monitor(Performance.OBJECT_NODE_COUNT), " objects ", Performance.get_monitor(Performance.OBJECT_COUNT))
	quit()
