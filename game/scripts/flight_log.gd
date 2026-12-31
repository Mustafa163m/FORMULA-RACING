class_name FlightLog
extends RefCounted
## A black box. Once a second it writes where the car was and how hard the phone
## was working, so that if the picture ever stops the last line says where.
## It is in the Files app: On My iPhone > Formula 1 > flight.txt

const PATH := "user://flight.txt"
const BEFORE := "user://flight_before.txt"

var _file: FileAccess
var _wait := 0.0
var _lines := 0

func _open() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.rename_absolute(PATH, BEFORE)
	_file = FileAccess.open(PATH, FileAccess.WRITE)
	note("driver %s, %s, %s" % [RenderingServer.get_current_rendering_driver_name(), OS.get_model_name(), Engine.get_version_info().string])

func note(text: String) -> void:
	if _file == null:
		if _lines > 0:
			return
		_lines = 1
		_open()
		if _file == null:
			return
	_file.store_line("%s %s" % [Time.get_time_string_from_system(), text])
	_file.flush()

func race(circuit: String, car: Car, delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 1.0
	note("%s at %d m, %d km/h, %d fps, video %d MB, %d draws, %.2fM triangles" % [circuit, int(car.s), int(absf(car.speed) * 3.6),
		int(Engine.get_frames_per_second()), int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])
