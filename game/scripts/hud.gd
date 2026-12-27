class_name Hud
extends Control
## Race instruments, minimap, start lights and touch controls, all drawn here.

signal pause_pressed
signal camera_pressed

var steer_range := 110.0

var race: Race
var font: Font
var message := ""
var message_time := 0.0
var lights := 0
var steer := 0.0
var throttle := false
var brake := false
var _fingers := {}
var _map: PackedVector2Array = []
var _map_origin := Vector2.ZERO
var _map_scale := 1.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func reset_touch() -> void:
	_fingers.clear()
	_read()

func _areas() -> Dictionary:
	var s := size
	return {
		"gas": [Vector2(s.x - 135, s.y - 150), 92.0],
		"brake": [Vector2(s.x - 335, s.y - 105), 72.0],
		"pause": [Vector2(s.x - 58, 52), 34.0],
		"cam": [Vector2(s.x - 140, 52), 34.0],
	}

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_down(touch.index, _local(touch.position))
		else:
			_fingers.erase(touch.index)
			_read()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _fingers.has(drag.index):
			_fingers[drag.index].at = _local(drag.position)
			_read()

func _local(p: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * p

func _down(finger: int, at: Vector2) -> void:
	var areas := _areas()
	for key: String in ["pause", "cam"]:
		if at.distance_to(areas[key][0]) < areas[key][1] * 1.4:
			if key == "pause":
				pause_pressed.emit()
			else:
				camera_pressed.emit()
			return
	_fingers[finger] = {"origin": at, "at": at, "steering": at.x < size.x * 0.45}
	_read()

func _read() -> void:
	steer = 0.0
	throttle = false
	brake = false
	var areas := _areas()
	for f: Dictionary in _fingers.values():
		if f.steering:
			steer = clampf((f.at.x - f.origin.x) / steer_range, -1.0, 1.0)
		else:
			# the pedals split the right side, so a thumb can slide between them
			if f.at.x > (areas.gas[0].x + areas.brake[0].x) * 0.5:
				throttle = true
			else:
				brake = true

func show_message(text: String, seconds := 3.0) -> void:
	message = text
	message_time = seconds

func build_map() -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in race.track.pos:
		var q := Vector2(p.x, p.z)
		lo = lo.min(q)
		hi = hi.max(q)
	_map_scale = 190.0 / maxf(hi.x - lo.x, hi.y - lo.y)
	_map_origin = lo
	_map.clear()
	for p in race.track.pos:
		_map.append((Vector2(p.x, p.z) - lo) * _map_scale)
	_map.append(_map[0])

func _process(delta: float) -> void:
	message_time = maxf(0.0, message_time - delta)
	if visible:
		queue_redraw()

func _text(at: Vector2, text: String, size_px: int, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := 400.0) -> void:
	var origin := at
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		origin.x -= width / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		origin.x -= width
	draw_string_outline(font, origin, text, align, width, size_px, 6, Color(0, 0, 0, 0.55))
	draw_string(font, origin, text, align, width, size_px, color)

static func clock(t: float) -> String:
	return "%d:%06.3f" % [int(t / 60.0), fmod(t, 60.0)]

func _panel(rect: Rect2, alpha := 0.55) -> void:
	draw_rect(rect, Color(0.02, 0.03, 0.06, alpha))
	draw_rect(Rect2(rect.position, Vector2(4, rect.size.y)), Color(0.0, 0.75, 0.95, 0.9))

func _draw() -> void:
	if race == null:
		return
	var car := race.player
	var s := size
	# standings
	_panel(Rect2(18, 18, 218, 44 + race.order.size() * 27))
	_text(Vector2(32, 48), "لفة %d / %d" % [clampi(car.lap, 1, race.laps), race.laps], 22)
	for k in race.order.size():
		var other := race.order[k]
		var y := 62 + k * 27
		if other == car:
			draw_rect(Rect2(22, y, 214, 26), Color(0.0, 0.6, 0.9, 0.35))
		_text(Vector2(32, y + 20), "%d" % (k + 1), 17)
		draw_rect(Rect2(58, y + 4, 5, 18), other.team_color.lightened(0.25))
		_text(Vector2(72, y + 20), other.driver, 17)
	# timing
	_panel(Rect2(s.x / 2 - 150, 16, 300, 74))
	_text(Vector2(s.x / 2, 52), clock(race.time - car.lap_start if car.lap > 1 else race.time), 34, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var best := "الأفضل  " + (clock(car.best_lap) if car.best_lap > 0.0 else "—")
	_text(Vector2(s.x / 2, 80), best, 16, Color(0.7, 0.85, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	# speed, gear and revs
	var centre := Vector2(s.x / 2, s.y - 64)
	_panel(Rect2(centre.x - 190, centre.y - 58, 380, 108), 0.6)
	for k in 18:
		var on := car.rpm > 4200.0 + k * 460.0
		var color := Color(0.1, 0.9, 0.3) if k < 10 else (Color(1.0, 0.15, 0.1) if k < 15 else Color(0.35, 0.35, 1.0))
		draw_rect(Rect2(centre.x - 171 + k * 19.2, centre.y - 48, 15, 11), color if on else Color(1, 1, 1, 0.12))
	_text(Vector2(centre.x - 80, centre.y + 30), "%d" % int(absf(car.speed) * 3.6), 54, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 140.0)
	_text(Vector2(centre.x - 72, centre.y + 28), "كم/س", 15, Color(0.75, 0.8, 0.9))
	var gear_text := "R" if car.speed < -0.5 else ("N" if car.speed < 0.5 and not race.started else str(car.gear))
	_text(Vector2(centre.x + 105, centre.y + 32), gear_text, 58, Color(1.0, 0.85, 0.2), HORIZONTAL_ALIGNMENT_CENTER, 90.0)
	_text(Vector2(centre.x, centre.y + 30), "P%d" % (race.order.find(car) + 1), 30, Color(0.4, 0.85, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 100.0)
	# tyres: colour is temperature, fill is the rubber left
	var tyre_color := Color(0.35, 0.7, 1.0) if car.tyre_temp < 70.0 else (Color(0.2, 0.9, 0.35) if car.tyre_temp < 115.0 else Color(1.0, 0.3, 0.15))
	_panel(Rect2(centre.x + 196, centre.y - 14, 92, 64), 0.6)
	_text(Vector2(centre.x + 244, centre.y + 4), "الإطارات", 14, Color(0.75, 0.8, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 90.0)
	draw_rect(Rect2(centre.x + 210, centre.y + 14, 68, 12), Color(1, 1, 1, 0.12))
	draw_rect(Rect2(centre.x + 210, centre.y + 14, 68 * (1.0 - car.wear), 12), tyre_color)
	_text(Vector2(centre.x + 244, centre.y + 44), "%d°" % int(car.tyre_temp), 14, tyre_color, HORIZONTAL_ALIGNMENT_CENTER, 90.0)
	# map
	var corner := Vector2(s.x - 225, 100)
	var shifted := PackedVector2Array()
	for p in _map:
		shifted.append(p + corner)
	if shifted.size() > 1:
		draw_polyline(shifted, Color(0, 0, 0, 0.5), 9.0, true)
		draw_polyline(shifted, Color(1, 1, 1, 0.75), 4.0, true)
	for other in race.cars:
		var p := (Vector2(other.position.x, other.position.z) - _map_origin) * _map_scale + corner
		draw_circle(p, 7.0 if other == car else 5.0, Color(0.0, 0.85, 1.0) if other == car else other.team_color.lightened(0.3))
	# start lights
	if not race.started:
		var x0 := s.x / 2 - 160
		_panel(Rect2(x0 - 30, 112, 380, 78), 0.85)
		for k in 5:
			draw_circle(Vector2(x0 + k * 80, 151), 27.0, Color(1.0, 0.05, 0.02) if k < race.lights else Color(0.16, 0.03, 0.03))
	if message_time > 0.0:
		var alpha := clampf(message_time * 2.0, 0.0, 1.0)
		draw_rect(Rect2(s.x / 2 - 320, s.y - 186, 640, 44), Color(0.0, 0.05, 0.1, 0.7 * alpha))
		_text(Vector2(s.x / 2, s.y - 156), message, 21, Color(1, 1, 1, alpha), HORIZONTAL_ALIGNMENT_CENTER, 640.0)
	_controls()

func _controls() -> void:
	var areas := _areas()
	for key: String in ["gas", "brake"]:
		var at: Vector2 = areas[key][0]
		var r: float = areas[key][1]
		var down := throttle if key == "gas" else brake
		var tint := Color(0.1, 0.85, 0.35) if key == "gas" else Color(0.95, 0.2, 0.15)
		draw_circle(at, r, Color(tint, 0.55 if down else 0.2))
		draw_arc(at, r, 0, TAU, 48, Color(1, 1, 1, 0.6), 3.0, true)
		_text(at + Vector2(0, 9), "بنزين" if key == "gas" else "بريك", 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r * 2)
	var base := Vector2(175, size.y - 120)
	for f: Dictionary in _fingers.values():
		if f.steering:
			base = f.origin
	draw_rect(Rect2(base.x - steer_range - 20, base.y - 26, steer_range * 2 + 40, 52), Color(0, 0, 0, 0.3))
	draw_circle(base + Vector2(steer * steer_range, 0), 42.0, Color(1, 1, 1, 0.45))
	for side: float in [-1.0, 1.0]:
		var tip := base + Vector2(side * (steer_range + 8), 0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-side * 16, -12), tip + Vector2(-side * 16, 12)]), Color.WHITE)
	for key: String in ["pause", "cam"]:
		var at: Vector2 = areas[key][0]
		draw_circle(at, areas[key][1], Color(0, 0, 0, 0.5))
		if key == "pause":
			draw_rect(Rect2(at.x - 11, at.y - 13, 8, 26), Color.WHITE)
			draw_rect(Rect2(at.x + 3, at.y - 13, 8, 26), Color.WHITE)
		else:
			draw_rect(Rect2(at.x - 16, at.y - 9, 22, 18), Color.WHITE)
			draw_colored_polygon(PackedVector2Array([at + Vector2(6, 0), at + Vector2(17, -10), at + Vector2(17, 10)]), Color.WHITE)
