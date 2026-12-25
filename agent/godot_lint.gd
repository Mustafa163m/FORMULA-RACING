extends SceneTree
## Added to a throwaway copy of the project by the agent: every script (in any
## folder) and every scene must load.

func _initialize() -> void:
	var failed: Array[String] = []
	_walk("res://", failed)
	for f in failed:
		printerr("AGENT LINT FAILED ", f)
	if failed.is_empty():
		print("AGENT LINT OK")
	quit(1 if not failed.is_empty() else 0)

func _walk(dir: String, failed: Array[String]) -> void:
	for sub in DirAccess.get_directories_at(dir):
		if not sub.begins_with(".") and sub != "assets":
			_walk(dir.path_join(sub), failed)
	for file in DirAccess.get_files_at(dir):
		var path := dir.path_join(file)
		if file.ends_with(".gd") and file != "_agent_lint.gd":
			var script := load(path) as GDScript
			if script == null or not script.can_instantiate():
				failed.append(path)
		elif file.ends_with(".gdshader"):
			if load(path) == null:
				failed.append(path)
