class_name FlightLog
extends RefCounted
## A black box. It writes what the game was doing — every step of loading, then
## where the car was and how hard the phone was working — so that if the app
## dies the last line says where. With the files the engine and the native
## recorder write beside it, it is in the Files app:
## On My iPhone > Formula 1 > reports

const FOLDER := "user://reports"
const PATH := FOLDER + "/flight.txt"
const BEFORE := FOLDER + "/flight_before.txt"

var _file: FileAccess
var _opened := false
var _wait := 0.0
var _age := 0.0 # seconds since the lights of this race
var _hit_wait := 0.0
var _ground := "road"
var _ground_wait := 0.0

## Asks the native helper to show the share sheet with every report.
static func share() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var ask := FileAccess.open(FOLDER + "/share", FileAccess.WRITE)
	if ask:
		ask.store_line("1")

func _open() -> void:
	_opened = true
	DirAccess.make_dir_recursive_absolute(FOLDER)
	if FileAccess.file_exists(PATH):
		DirAccess.rename_absolute(PATH, BEFORE)
	_file = FileAccess.open(PATH, FileAccess.WRITE)
	note("%s, driver %s, %s, engine %s, screen %s" % [ProjectSettings.get_setting("application/config/version", "?"),
		RenderingServer.get_current_rendering_driver_name(), OS.get_model_name(), Engine.get_version_info().string,
		DisplayServer.window_get_size()])

func note(text: String) -> void:
	if not _opened:
		_open()
	if _file == null:
		return
	_file.store_line("%s %s | video %d MB, program %d MB" % [Time.get_time_string_from_system(), text,
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576), int(OS.get_static_memory_usage() / 1048576)])
	_file.flush()

func new_race() -> void:
	_wait = 0.0
	_age = 0.0
	_ground = "road"
	_ground_wait = 0.0

func race(circuit: String, car: Car, delta: float) -> void:
	_age += delta
	_wait -= delta
	_hit_wait -= delta
	_ground_wait -= delta
	# the moment the car leaves the tarmac is written at once: a freeze has started there
	var ground := "road"
	if absf(car.lateral) > car.track.half_width + 0.6:
		ground = "pavement"
	elif car.on_kerb:
		ground = "kerb"
	if ground != _ground and _ground_wait <= 0.0:
		_ground = ground
		_ground_wait = 0.3
		note("onto the %s at %d m, %d km/h" % [ground, int(car.s), int(absf(car.speed) * 3.6)])
	var hit := car.impact > 0.3 and _hit_wait <= 0.0
	if _wait > 0.0 and not hit:
		return
	# four lines a second while the race is young: that is where it has died
	_wait = 0.25 if _age < 12.0 else 1.0
	if hit:
		_hit_wait = 1.0
	note("%s%s at %d m, %d km/h, %d fps, %d draws, %.2fM triangles" % ["HIT " if hit else "", circuit, int(car.s), int(absf(car.speed) * 3.6),
		int(Engine.get_frames_per_second()), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])
