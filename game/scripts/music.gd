class_name Music
extends Node
## The player's own songs. They live in the app's "Music" folder, which the
## iPhone's Files app shows, so anything dropped there is picked up.

const FOLDER := "user://Music"
const KINDS := ["mp3", "ogg", "wav"]
## The iPhone build carries a small native helper (tools/ios/music_bridge.mm):
## it shows the file picker and turns m4a and the like into WAV.
const BRIDGE := "user://music_bridge/"

signal changed
## The native helper finished: how many songs arrived, and how many could not.
signal arrived(added: int, failed: int)

var tracks: PackedStringArray = []
var index := 0
var playing := false
var volume := 0.8
var in_race := true
var shuffle := false
var _player := AudioStreamPlayer.new()
var _wait := 0.0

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
		note.store_string("حط أغانيك (mp3 أو m4a أو wav) بهذا المجلد، وبعدين اضغط «تحديث» باللعبة.\n")
	scan()
	convert_songs()

## Asks the helper to make songs of other formats playable.
func convert_songs() -> void:
	_ask("convert")

func _ask(request: String) -> void:
	if FileAccess.file_exists(BRIDGE + "ready"):
		var file := FileAccess.open(BRIDGE + request, FileAccess.WRITE)
		if file:
			file.store_string("1")

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.5
	if not FileAccess.file_exists(BRIDGE + "done"):
		return
	var words := FileAccess.get_file_as_string(BRIDGE + "done").split(" ")
	DirAccess.remove_absolute(BRIDGE + "done")
	var was_empty := tracks.is_empty()
	scan()
	var added := int(words[0]) if words.size() > 0 else 0
	if was_empty and added > 0 and not playing:
		play(0)
	arrived.emit(added, int(words[1]) if words.size() > 1 else 0)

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

## Is the native picker part of this build?
static func has_picker() -> bool:
	return FileAccess.file_exists(BRIDGE + "ready")

func pick() -> void:
	_ask("pick")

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
