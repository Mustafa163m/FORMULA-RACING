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
	# Anisotropic repeating samplers break every such shader on iPhone (Metal
	# has 16 sampler slots, Godot asks for the 17th and 18th).
	for folder in ["res://scripts", "res://shaders"]:
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".gd") or file.ends_with(".gdshader"):
				if "anisotrop" in FileAccess.get_file_as_string(folder + "/" + file).to_lower().replace("no anisotropic filter", ""):
					printerr("LINT FAILED ", file, ": anisotropic filtering cannot be drawn on iPhone")
					failed = true
	if not failed:
		print("LINT OK")
	quit(1 if failed else 0)
