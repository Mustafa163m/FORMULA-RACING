class_name Sound
extends Node
## Engine layers, tyres, wind, contact and the radio.

const RPMS: Array[float] = [4500.0, 6500.0, 9000.0, 11500.0]
static var _script: Dictionary = {}

var enabled := true
var _engine: Array[AudioStreamPlayer] = []
var _rivals: Array[AudioStreamPlayer3D] = []
var _tyres: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _gravel: AudioStreamPlayer
var _fx: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _turn := 0
var _voice: AudioStreamPlayer
var _ambience: Dictionary = {}
var _queue: Array[String] = []
var _cooldown := 0.0

## The volume of one family of sounds (0 to 1).
static func set_level(bus: String, gain: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(gain, 0.0001)))
	AudioServer.set_bus_mute(index, gain <= 0.0)

func _ready() -> void:
	set_level("Effects", 1.0)
	set_level("Voice", 1.0)
	for rpm in RPMS:
		_engine.append(_loop("engine_%d" % int(rpm)))
	_tyres = _loop("tyres")
	_wind = _loop("wind")
	_gravel = _loop("gravel")
	_fx = AudioStreamPlayer.new()
	_fx.bus = "Effects"
	add_child(_fx)
	_voice = AudioStreamPlayer.new()
	_voice.volume_db = 3.0
	_voice.bus = "Voice"
	add_child(_voice)
	_voice.finished.connect(_next_line)

func _stream(name: String, loop: bool) -> AudioStream:
	var path := "res://assets/audio/%s.wav" % name
	if not ResourceLoader.exists(path):
		return null
	var stream := load(path) as AudioStreamWAV
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
	return stream

func _loop(name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = _stream(name, true)
	player.volume_db = -80.0
	player.bus = "Effects"
	add_child(player)
	return player

func attach_rivals(cars: Array[Car]) -> void:
	# the old ones were freed along with their cars
	_rivals.clear()
	for car in cars:
		if car.is_player:
			continue
		var p := AudioStreamPlayer3D.new()
		p.stream = _stream("engine_9000", true)
		p.unit_size = 9.0
		p.max_distance = 140.0
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
		p.set_meta("car", car)
		p.bus = "Effects"
		car.add_child(p)
		_rivals.append(p)

func _level(player: AudioStreamPlayer, gain: float, pitch: float) -> void:
	if player.stream == null:
		return
	if not player.playing:
		player.play()
	player.volume_db = linear_to_db(maxf(gain if enabled else 0.0, 0.0001))
	player.pitch_scale = clampf(pitch, 0.3, 2.5)

func update(car: Car, racing: bool, dt: float) -> void:
	var rpm := car.rpm
	var load_gain := 0.55 + 0.45 * car.throttle
	for k in RPMS.size():
		var low := RPMS[k - 1] if k > 0 else 0.0
		var high := RPMS[k + 1] if k < RPMS.size() - 1 else 20000.0
		var w := 0.0
		if rpm <= RPMS[k]:
			w = 1.0 if k == 0 else clampf((rpm - low) / (RPMS[k] - low), 0.0, 1.0)
		else:
			w = 1.0 if k == RPMS.size() - 1 else clampf((high - rpm) / (high - RPMS[k]), 0.0, 1.0)
		_level(_engine[k], sqrt(w) * load_gain * (0.8 if racing else 0.4), rpm / RPMS[k])
	var v := absf(car.speed)
	var skid := car.skid
	_level(_tyres, skid * 0.55 if racing and not car.off_track else 0.0, 0.9 + v * 0.002)
	_level(_wind, clampf(v / 100.0, 0.0, 1.0) * 0.5 if racing else 0.0, 0.8 + v * 0.004)
	_level(_gravel, clampf(v / 30.0, 0.0, 1.0) * 0.8 if racing and car.off_track else 0.0, 1.0)
	_cooldown = maxf(0.0, _cooldown - dt)
	if racing and car.impact > 0.35 and _cooldown <= 0.0:
		_cooldown = 0.4
		one_shot("crash", linear_to_db(car.impact))
	for p in _rivals:
		if p.stream == null:
			continue
		var other: Car = p.get_meta("car")
		if not p.playing:
			p.play()
		p.pitch_scale = clampf(other.rpm / 9000.0, 0.4, 1.5)
		p.volume_db = -4.0 if enabled and racing else -80.0

func one_shot(name: String, db := 0.0) -> void:
	var stream := _stream(name, false)
	if stream and enabled:
		_fx.stream = stream
		_fx.volume_db = db
		_fx.play()

static func script_data() -> Dictionary:
	if _script.is_empty():
		var file := FileAccess.open("res://data/voices.json", FileAccess.READ)
		if file:
			_script = JSON.parse_string(file.get_as_text())
	return _script

## The subtitle of a line, with who is speaking.
static func subtitle(id: String) -> String:
	var line: Array = script_data().get("lines", {}).get(id, [])
	if line.is_empty():
		return ""
	var who: String = script_data().speakers[line[0]].name
	return who.split(" — ")[0] + ":  " + line[1]

static func speaker(id: String) -> String:
	var line: Array = script_data().get("lines", {}).get(id, [])
	return "" if line.is_empty() else String(script_data().speakers[line[0]].name)

static func text(id: String) -> String:
	var line: Array = script_data().get("lines", {}).get(id, [])
	return "" if line.is_empty() else String(line[1])

## Speaks a line. A line asked for while another plays waits its turn.
func say(id: String, interrupt := false) -> void:
	if not enabled:
		return
	# several takes of the same moment, so that nobody repeats like a machine
	var takes: Array[String] = []
	for suffix: String in ["", "_2", "_3"]:
		if ResourceLoader.exists("res://assets/voice/%s%s.mp3" % [id, suffix]):
			takes.append("res://assets/voice/%s%s.mp3" % [id, suffix])
	if takes.is_empty():
		return
	var path: String = takes.pick_random()
	if interrupt:
		_queue.clear()
		_voice.stop()
	if _voice.playing:
		if _queue.size() < 2:
			_queue.append(id)
		return
	_voice.stream = load(path)
	_voice.play()

func _next_line() -> void:
	if not _queue.is_empty():
		say(_queue.pop_front())

func hush() -> void:
	_queue.clear()
	_voice.stop()

## Fades a looping background in or out; 0 silences it.
func ambience(id: String, gain: float) -> void:
	var player: AudioStreamPlayer = _ambience.get(id)
	if player == null:
		var path := "res://assets/sfx/%s.mp3" % id
		if not ResourceLoader.exists(path):
			return
		var stream := load(path) as AudioStreamMP3
		stream.loop = true
		player = AudioStreamPlayer.new()
		player.stream = stream
		player.bus = "Effects"
		add_child(player)
		_ambience[id] = player
	if gain <= 0.0 or not enabled:
		player.stop()
		return
	player.volume_db = linear_to_db(gain)
	if not player.playing:
		player.play()

## A generated effect; up to five ring at once without cutting each other off.
func clip(id: String, db := 0.0) -> bool:
	var path := "res://assets/sfx/%s.mp3" % id
	if not enabled or not ResourceLoader.exists(path):
		return false
	while _pool.size() < 5:
		var player := AudioStreamPlayer.new()
		player.bus = "Effects"
		add_child(player)
		_pool.append(player)
	_turn = (_turn + 1) % _pool.size()
	_pool[_turn].stream = load(path)
	_pool[_turn].volume_db = db
	_pool[_turn].play()
	return true

## A press on a button.
func tap() -> void:
	if not clip("ui_tap", -9.0):
		one_shot("beep", -16.0)

## One of the five start lamps, or all of them going out.
func lamp(lit: bool) -> void:
	if not clip("light" if lit else "lights_out", -3.0):
		one_shot("beep" if lit else "go", -4.0)

func silence_world() -> void:
	for id: String in _ambience:
		_ambience[id].stop()

func stop_all() -> void:
	for p in _engine + [_tyres, _wind, _gravel]:
		p.stop()
	for p in _rivals:
		p.stop()
