extends SceneTree
## CI check: every script must compile.

func _initialize() -> void:
	var failed := false
	for file in DirAccess.get_files_at("res://scripts"):
		if file.ends_with(".gd"):
			var script := load("res://scripts/" + file) as GDScript
			if script == null or not script.can_instantiate():
				printerr("LINT FAILED ", file)
				failed = true
	if not failed:
		print("LINT OK")
	quit(1 if failed else 0)
