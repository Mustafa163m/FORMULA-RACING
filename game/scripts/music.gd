class_name Music
extends Node
## The player's own songs. They live in the app's "Music" folder, which the
## iPhone's Files app shows, so anything dropped there is picked up.

const FOLDER := "user://Music"
const KINDS := ["mp3", "ogg", "wav"]

signal changed

var tracks: PackedStringArray = []
var index := 0
var playing := false
var volume := 0.8
var in_race := false
var shuffle := false
var _player := AudioStreamPlayer.new()

func _ready() -> void:
	# songs step back while somebody is talking
	Sound.set_level("Voice", 1.0)
	Sound.set_level("Music", 1.0)
	var duck := AudioEffectCompressor.new()
	duck.sidechain = &"Voice"
	duck.threshold = -34.0
	duck.ratio = 6.0
	duck.release_ms = 450.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Music"), duck)
	_player.bus = "Music"
	add_child(_player)
	_player.finished.connect(next)
	DirAccess.make_dir_recursive_absolute(FOLDER)
	# the Files app hides an app's folder while it is empty
	var note := FileAccess.open(FOLDER + "/ضع أغانيك هنا.txt", FileAccess.WRITE)
	if note:
		note.store_string("حط أغانيك (mp3 أو ogg أو wav) بهذا المجلد، وبعدين اضغط «تحديث» باللعبة.\n")
	scan()

func scan() -> void:
	var current := title() if tracks.size() > 0 else ""
	tracks.clear()
	# songs dropped next to the folder instead of inside it still count
	for folder: String in [FOLDER, "user://"]:
		for file in DirAccess.get_files_at(folder):
			if file.get_extension().to_lower() in KINDS:
				tracks.append(folder.path_join(file))
	index = 0
	for k in tracks.size():
		if tracks[k].get_file().get_basename() == current:
			index = k
	changed.emit()

## Can the game show the system's own file picker on this device?
static func has_picker() -> bool:
	return DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)

func pick() -> void:
	DisplayServer.file_dialog_show("أضف أغاني", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES,
		PackedStringArray(["*.mp3,*.ogg,*.wav;Audio;audio/*"]), _picked)

func _picked(ok: bool, paths: PackedStringArray, _filter: int) -> void:
	if not ok:
		return
	var number := tracks.size()
	for path in paths:
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.is_empty():
			continue
		var name := path.get_file()
		if not name.get_extension().to_lower() in KINDS:
			number += 1
			name = "song %d.mp3" % number
		var copy := FileAccess.open(FOLDER.path_join(name), FileAccess.WRITE)
		if copy:
			copy.store_buffer(bytes)
	scan()

func title() -> String:
	return "" if tracks.is_empty() else tracks[index % tracks.size()].get_file().get_basename()

func _load(path: String) -> AudioStream:
	match path.get_extension().to_lower():
		"mp3":
			return AudioStreamMP3.load_from_file(path)
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
		"wav":
			return AudioStreamWAV.load_from_file(path)
	return null

func play(at := -1) -> void:
	if tracks.is_empty():
		return
	if at >= 0:
		index = at % tracks.size()
	var stream := _load(tracks[index])
	if stream == null:
		return
	_player.stream = stream
	set_volume(volume)
	_player.play()
	playing = true
	changed.emit()

func stop() -> void:
	playing = false
	_player.stop()
	changed.emit()

func next() -> void:
	if tracks.is_empty() or not playing:
		return
	var step := 1
	if shuffle and tracks.size() > 1:
		step = 1 + randi() % (tracks.size() - 1)
	play((index + step) % tracks.size())

func previous() -> void:
	if tracks.is_empty():
		return
	play((index - 1 + tracks.size()) % tracks.size())

func set_volume(value: float) -> void:
	volume = value
	_player.volume_db = linear_to_db(maxf(volume, 0.0001))

## Songs pause for the race unless the player wants them there too.
func racing(on: bool) -> void:
	_player.stream_paused = on and not in_race
