class_name Assets
## Loads the game's files in the background, a few at a time, and keeps them,
## so that changing screens never goes back to the disk.

static var _kept: Dictionary = {}

const KINDS := ["glb", "gltf", "fbx", "jpg", "png", "hdr", "wav", "mp3", "ttf"]

static func list(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	for name in ResourceLoader.list_directory(folder):
		if name.ends_with("/"):
			out.append_array(list(folder.path_join(name.trim_suffix("/"))))
		elif name.get_extension().to_lower() in KINDS:
			out.append(folder.path_join(name))
	return out

## Call with await. `progress` receives a value from 0 to 1.
static func load_all(tree: SceneTree, paths: PackedStringArray, progress := Callable()) -> void:
	var waiting: Array[String] = []
	var next := 0
	var done := 0
	var total := paths.size()
	while done < total:
		while waiting.size() < 4 and next < total:
			var path := paths[next]
			next += 1
			if _kept.has(path) or ResourceLoader.load_threaded_request(path) != OK:
				done += 1
			else:
				waiting.append(path)
		for path: String in waiting.duplicate():
			var state := ResourceLoader.load_threaded_get_status(path)
			if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			if state == ResourceLoader.THREAD_LOAD_LOADED:
				_kept[path] = ResourceLoader.load_threaded_get(path)
			waiting.erase(path)
			done += 1
		if progress.is_valid():
			progress.call(float(done) / maxi(total, 1))
		if done < total:
			await tree.process_frame

## Lets go of what was kept from a folder, so that its memory comes back.
static func release(folder: String) -> void:
	for path: String in _kept.keys():
		if path.begins_with(folder):
			_kept.erase(path)
