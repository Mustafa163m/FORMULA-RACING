extends SceneTree
## Loads one circuit of a built game the way a player does, races for a while and
## reports the memory it needed. Run with: -s race.gd -- --circuit=<id>

func _init() -> void:
	run.call_deferred()

func report(tag: String) -> void:
	print("PROBE %s: program %d MB, video %d MB (textures %d, buffers %d), %d objects, %d draws, %.2fM triangles" % [tag,
		OS.get_static_memory_usage() / 1048576,
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576,
		int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576,
		int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)) / 1048576,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])

func run() -> void:
	var id := "adhamiya"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--circuit="):
			id = arg.trim_prefix("--circuit=")
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while not main.get("_booted"):
		await process_frame
	for k in 30:
		await process_frame
	report("hub")
	var circuits: GDScript = load("res://scripts/circuits.gd")
	for entry: Dictionary in circuits.LIST:
		if entry.id == id:
			main.circuit = entry
	var began := Time.get_ticks_msec()
	await main._start()
	for k in 5:
		await process_frame
	report("%s ready after %d s" % [id, (Time.get_ticks_msec() - began) / 1000])
	var from := Time.get_ticks_msec()
	var next := 0
	while Time.get_ticks_msec() - from < 40000:
		main.hud.throttle = true
		if Time.get_ticks_msec() - from > next:
			next += 8000
			report("racing at %d m" % int(main.race.player.s))
			var far: Node = main.track.get_node_or_null("Streamer")
			if far:
				var pieces: Vector2i = far.count()
				print("PROBE pieces of the city in memory: %d of %d" % [pieces.y, pieces.x])
		await process_frame
	print("PROBE done")
	quit()
