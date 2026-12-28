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
var _gas_down := 0.0 # how far each drawn pedal has travelled, 0 to 1
var _brake_down := 0.0
var _rpm_shown := 4000.0
var _wheel_turn := 0.0
var _heat := 0.0
var _ripples: Array = [] # [where, age] of fresh touches

var circuit_name := ""
var finishing := false # the flag has fallen: only the finish banner is shown
var _finish_place := 1
var _finish_age := 0.0
var _row_y := {} # where each driver's row is on its way to
var _place := 0
var _place_pulse := 0.0
var _lap := 0
var _lap_banner := ""
var _lap_age := 99.0
var _go_age := 99.0
var _trace := PackedFloat32Array() # time into this lap at every part of the road
var _best_trace := PackedFloat32Array()
var _best_seen := 0.0
var _age := 0.0 # since the race screen appeared, for the entrance

const SECTORS: Array[Color] = [Color(0.0, 0.8, 1.0), Color(1.0, 0.82, 0.2), Color(1.0, 0.3, 0.55)]

const RPM_MAX := 13000.0
const DIAL_FROM := PI * 0.75
const DIAL_SWEEP := PI * 1.5
const STEEL := Color(0.72, 0.75, 0.8)
const CARBON := Color(0.055, 0.06, 0.07)
const CYAN := Color(0.0, 0.8, 1.0)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_fit_safe_area)
	_fit_safe_area.call_deferred()

## Keeps the instruments and pedals clear of the notch and the home bar.
func _fit_safe_area() -> void:
	fit_safe_area(self)

static func fit_safe_area(control: Control) -> void:
	if not OS.has_feature("mobile"):
		return
	var win := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if win.x <= 0.0 or win.y <= 0.0 or not safe.has_area():
		return
	var units := control.get_viewport_rect().size / win
	control.offset_left = maxf(0.0, safe.position.x * units.x)
	control.offset_top = maxf(0.0, safe.position.y * units.y)
	control.offset_right = -maxf(0.0, (win.x - safe.end.x) * units.x)
	control.offset_bottom = -maxf(0.0, (win.y - safe.end.y) * units.y)

## A fresh race: nothing carried over from the one before.
func begin(name_of_circuit: String) -> void:
	circuit_name = name_of_circuit
	finishing = false
	_row_y.clear()
	_place = 0
	_lap = 0
	_lap_age = 99.0
	_go_age = 99.0
	_age = 0.0
	_trace = PackedFloat32Array()
	_best_trace = PackedFloat32Array()
	_best_seen = 0.0

func finish(place: int) -> void:
	finishing = true
	_finish_place = place
	_finish_age = 0.0
	message_time = 0.0
	reset_touch()

func reset_touch() -> void:
	_fingers.clear()
	_read()

func _areas() -> Dictionary:
	var s := size
	return {
		"gas": [Vector2(s.x - 112, s.y - 132), 92.0],
		"brake": [Vector2(s.x - 292, s.y - 100), 72.0],
		"pause": [Vector2(s.x - 58, 52), 34.0],
		"cam": [Vector2(s.x - 140, 52), 34.0],
	}

func _input(event: InputEvent) -> void:
	if not visible or finishing:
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
	_ripples.append([at, 0.0])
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

## The circuit fitted into a box, whatever its shape.
func build_map() -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in race.track.pos:
		var q := Vector2(p.x, p.z)
		lo = lo.min(q)
		hi = hi.max(q)
	_map_scale = minf(182.0 / maxf(hi.x - lo.x, 1.0), 136.0 / maxf(hi.y - lo.y, 1.0))
	_map_origin = (lo + hi) / 2.0
	_map.clear()
	for i in range(0, race.track.pos.size(), maxi(1, race.track.pos.size() / 360)):
		var p := race.track.pos[i]
		_map.append((Vector2(p.x, p.z) - _map_origin) * _map_scale)
	_map.append(_map[0])

func _process(delta: float) -> void:
	message_time = maxf(0.0, message_time - delta)
	if visible:
		_gas_down = move_toward(_gas_down, 1.0 if throttle else 0.0, delta * 12.0)
		_brake_down = move_toward(_brake_down, 1.0 if brake else 0.0, delta * 12.0)
		_wheel_turn = lerpf(_wheel_turn, steer, clampf(delta * 18.0, 0.0, 1.0))
		for ripple: Array in _ripples:
			ripple[1] += delta
		_ripples = _ripples.filter(func(r: Array) -> bool: return r[1] < 0.45)
		if race != null and race.player != null:
			_rpm_shown = lerpf(_rpm_shown, race.player.rpm, clampf(delta * 20.0, 0.0, 1.0))
			_follow_race(delta)
			var car := race.player
			# the brake discs glow when braking hard from speed, and cool again
			var heating := 1.0 if brake and absf(car.speed) > 25.0 else 0.0
			_heat = move_toward(_heat, heating, delta * (1.1 if heating > 0.0 else 0.35))
		queue_redraw()

func _text(at: Vector2, text: String, size_px: int, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := 400.0) -> void:
	var origin := at
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		origin.x -= width / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		origin.x -= width
	draw_string_outline(font, origin, text, align, width, size_px, 6, Color(0, 0, 0, 0.55))
	draw_string(font, origin, text, align, width, size_px, color)

## Notices what has changed since the last frame, so that it can be animated.
func _follow_race(delta: float) -> void:
	var car := race.player
	_age += delta
	_finish_age += delta
	_lap_age += delta
	_go_age = _go_age + delta if race.started else 0.0
	_place_pulse = maxf(0.0, _place_pulse - delta * 2.2)
	for k in race.order.size():
		var other := race.order[k]
		var wanted := k * 27.0
		_row_y[other] = lerpf(_row_y.get(other, wanted), wanted, clampf(delta * 9.0, 0.0, 1.0))
	var place := race.order.find(car) + 1
	if race.started and _place != 0 and place != _place:
		_place_pulse = 1.0
	_place = place
	if car.lap != _lap:
		if car.best_lap > 0.0 and car.best_lap != _best_seen:
			_best_seen = car.best_lap
			_best_trace = _trace.duplicate()
		if car.lap > 1 and car.lap <= race.laps:
			_lap_banner = "اللفة الأخيرة" if car.lap == race.laps else "اللفة %d" % car.lap
			_lap_age = 0.0
		_lap = car.lap
		_trace = PackedFloat32Array()
	if _trace.size() != race.track.count:
		_trace.resize(race.track.count)
		_trace.fill(0.0)
	if race.started and car.lap >= 1 and car.index >= 0 and _trace[car.index] == 0.0:
		_trace[car.index] = _lap_time()

func _lap_time() -> float:
	var car := race.player
	return race.time - car.lap_start if car.lap > 1 else race.time

static func clock(t: float) -> String:
	return "%d:%06.3f" % [int(t / 60.0), fmod(t, 60.0)]

func _draw() -> void:
	if race == null:
		return
	var car := race.player
	var s := size
	if finishing:
		_finish_banner()
		return
	# everything arrives from its own edge as the race screen opens
	var arrive := 1.0 - pow(1.0 - clampf(_age / 0.7, 0.0, 1.0), 3.0)
	draw_set_transform(Vector2(-260.0 * (1.0 - arrive), 0))
	_tower(car)
	draw_set_transform(Vector2(0, -130.0 * (1.0 - arrive)))
	_timer(car)
	draw_set_transform(Vector2(260.0 * (1.0 - arrive), 0))
	_minimap(car)
	draw_set_transform(Vector2(0, 260.0 * (1.0 - arrive)))
	_dial(car)
	_side_plates(car)
	_controls()
	draw_set_transform(Vector2.ZERO)
	_lights_and_banners()
	if message_time > 0.0:
		var alpha := clampf(message_time * 2.0, 0.0, 1.0)
		# under the lap clock, so it never lies across the car or the dial
		var top := 118.0 if race.started else 208.0
		var box := _rounded(Rect2(s.x / 2 - 320, top, 640, 44), 12.0)
		draw_colored_polygon(box, Color(0.0, 0.05, 0.1, 0.72 * alpha))
		draw_rect(Rect2(s.x / 2 - 320, top + 10, 4, 24), Color(CYAN, alpha))
		_text(Vector2(s.x / 2, top + 30), message, 21, Color(1, 1, 1, alpha), HORIZONTAL_ALIGNMENT_CENTER, 640.0)

## A short name for the tower: the surname of "K. NADIR" is NAD.
static func _code(driver: String) -> String:
	var parts := driver.split(" ", false)
	return parts[parts.size() - 1].replace("AL-", "").substr(0, 3) if parts.size() > 1 else driver

## The timing tower: order, gaps to the car ahead of everyone, and the laps.
func _tower(car: Car) -> void:
	var rows := race.order.size()
	var box := Rect2(16, 16, 220, 56 + rows * 27)
	_plate(box)
	_text(Vector2(30, 40), "F1", 22, Color(0.95, 0.15, 0.12))
	_text(Vector2(box.end.x - 14, 38), "لفة %d/%d" % [clampi(car.lap, 1, race.laps), race.laps], 18, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 130.0)
	var done := clampf((float(maxi(car.lap - 1, 0)) + car.s / race.track.length * float(car.lap >= 1)) / race.laps, 0.0, 1.0)
	draw_rect(Rect2(28, 50, box.size.x - 24, 5), Color(1, 1, 1, 0.1))
	draw_rect(Rect2(28, 50, (box.size.x - 24) * done, 5), CYAN)
	var leader := race.order[0]
	var lead := leader.lap * race.track.length + leader.s
	for k in rows:
		var other := race.order[k]
		var y: float = 62.0 + _row_y.get(other, k * 27.0)
		var mine := other == car
		var row := Rect2(22, y, box.size.x - 12, 25)
		draw_colored_polygon(_rounded(row, 6.0), Color(0.0, 0.5, 0.85, 0.55) if mine else Color(1, 1, 1, 0.05))
		var number := Rect2(25, y + 3, 22, 19)
		draw_colored_polygon(_rounded(number, 4.0), Color.WHITE if k < 3 else Color(0.8, 0.83, 0.9, 0.9))
		draw_string(font, Vector2(25, y + 18), "%d" % (k + 1), HORIZONTAL_ALIGNMENT_CENTER, 22, 14, Color(0.02, 0.03, 0.08))
		draw_rect(Rect2(53, y + 4, 4, 17), other.team_color.lightened(0.3))
		_text(Vector2(64, y + 19), "أنت" if mine else _code(other.driver), 16)
		var gap := ""
		if race.started:
			if other.finished:
				gap = "⚑" if k > 0 else clock(other.finish_time)
			elif k == 0:
				gap = "المتصدر"
			else:
				gap = "+%.1f" % ((lead - other.lap * race.track.length - other.s) / maxf(other.speed, 40.0))
		_text(Vector2(row.end.x - 8, y + 18), gap, 13, Color.WHITE if mine else Color(0.75, 0.8, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, 92.0)
		if race.fastest < INF and is_equal_approx(other.best_lap, race.fastest):
			draw_circle(Vector2(122, y + 12.5), 5.0, Color(0.7, 0.3, 1.0))

## Digits of equal width, so a running clock does not shiver.
func _digits(centre: Vector2, text: String, px: int, color: Color) -> void:
	var cell := px * 0.6
	var narrow := px * 0.3
	var total := 0.0
	for c in text:
		total += narrow if c == ":" or c == "." else cell
	var x := centre.x - total / 2.0
	for c in text:
		var wide := narrow if c == ":" or c == "." else cell
		_text(Vector2(x + wide / 2.0, centre.y), c, px, color, HORIZONTAL_ALIGNMENT_CENTER, wide + 12.0)
		x += wide

## The lap clock: running time, three sectors, the gap to your best and both laps.
func _timer(car: Car) -> void:
	var mid := size.x / 2
	var box := Rect2(mid - 180, 8, 360, 98)
	_plate(box)
	var now := _lap_time()
	_digits(Vector2(mid - 26, 52), clock(now), 36, Color.WHITE)
	if not _best_trace.is_empty() and car.index >= 0 and car.index < _best_trace.size() and _best_trace[car.index] > 0.0:
		var delta := now - _best_trace[car.index]
		var color := Color(0.1, 0.75, 0.35) if delta <= 0.0 else Color(0.85, 0.16, 0.12)
		draw_colored_polygon(_rounded(Rect2(mid + 82, 26, 86, 30), 8.0), color)
		_text(Vector2(mid + 125, 48), "%+.2f" % delta, 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 86.0)
	var at := car.s / race.track.length * 3.0 if car.lap >= 1 else 0.0
	for k in 3:
		var bar := Rect2(mid - 166 + k * 111.5, 62, 107, 6)
		draw_rect(bar, Color(1, 1, 1, 0.1))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(at - k, 0.0, 1.0), 6)), SECTORS[k])
	_text(Vector2(mid - 164, 94), "الأخيرة  " + (clock(car.last_lap) if car.last_lap > 0.0 else "—"), 14, Color(0.8, 0.84, 0.92), HORIZONTAL_ALIGNMENT_LEFT, 170.0)
	_text(Vector2(mid + 164, 94), "الأفضل  " + (clock(car.best_lap) if car.best_lap > 0.0 else "—"), 14, Color(0.75, 0.55, 1.0), HORIZONTAL_ALIGNMENT_RIGHT, 170.0)

## The circuit from above: sectors in colour, the line, and where everyone is.
func _minimap(car: Car) -> void:
	if _map.size() < 4:
		return
	var box := Rect2(size.x - 234, 94, 218, 192)
	_plate(box)
	_text(Vector2(box.get_center().x, 114), circuit_name, 13, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 210.0)
	var mid := Vector2(box.get_center().x, 196)
	var road := PackedVector2Array()
	for p in _map:
		road.append(p + mid)
	draw_polyline(road, Color(0.0, 0.0, 0.0, 0.75), 11.0, true)
	var third := (road.size() - 1) / 3
	for k in 3:
		var stop := road.size() if k == 2 else (k + 1) * third + 1
		draw_polyline(road.slice(k * third, stop), SECTORS[k], 4.0, true)
	# the chequered line
	var across := (road[1] - road[0]).normalized().orthogonal()
	for k in range(-3, 3):
		draw_rect(Rect2(road[0] + across * (k * 3.0) - Vector2(1.5, 1.5), Vector2(3, 3)), Color.WHITE if k % 2 == 0 else Color.BLACK)
	for other in race.cars:
		if other == car:
			continue
		var p := (Vector2(other.position.x, other.position.z) - _map_origin) * _map_scale + mid
		draw_circle(p, 5.5, Color(0, 0, 0, 0.8))
		draw_circle(p, 4.0, other.team_color.lightened(0.35))
	var here := (Vector2(car.position.x, car.position.z) - _map_origin) * _map_scale + mid
	var nose := Vector2(car.forward().x, car.forward().z).normalized()
	var wing := nose.orthogonal()
	draw_circle(here, 11.0 + sin(_age * 5.0) * 2.0, Color(CYAN, 0.28))
	var arrow := PackedVector2Array([here + nose * 10.0, here - nose * 6.0 + wing * 7.0, here - nose * 2.0, here - nose * 6.0 - wing * 7.0])
	draw_colored_polygon(arrow, Color.WHITE)
	_outline(arrow, Color(0.0, 0.45, 0.7), 1.5)
	_text(Vector2(box.end.x - 10, box.end.y - 8), "%.1f كم" % (race.track.length / 1000.0), 12, Color(0.75, 0.8, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, 90.0)

## Start lights on their gantry, "go", and the lap that has just begun.
func _lights_and_banners() -> void:
	var mid := size.x / 2
	if not race.started:
		var x0 := mid - 160
		var gantry := _rounded(Rect2(x0 - 34, 116, 388, 78), 16.0)
		_shaded(gantry, Color(0.14, 0.15, 0.18, 0.97), Color(0.02, 0.02, 0.03, 0.97))
		_outline(gantry, Color(0.6, 0.65, 0.75, 0.6), 2.0)
		for k in 5:
			var at := Vector2(x0 + k * 80, 155)
			draw_circle(at, 28.0, Color(0.01, 0.01, 0.01))
			if k < race.lights:
				draw_circle(at, 34.0, Color(1.0, 0.1, 0.05, 0.22))
				draw_circle(at, 24.0, Color(1.0, 0.07, 0.03))
				draw_circle(at - Vector2(7, 8), 6.0, Color(1.0, 0.7, 0.65, 0.8))
			else:
				draw_circle(at, 24.0, Color(0.16, 0.03, 0.03))
	elif _go_age < 1.3:
		var pop := 1.0 + 0.9 * pow(1.0 - clampf(_go_age / 0.25, 0.0, 1.0), 2.0)
		var alpha := clampf((1.3 - _go_age) * 2.5, 0.0, 1.0)
		var shift := Vector2(mid, 190)
		draw_set_transform(shift, 0.0, Vector2(pop, pop))
		_text(Vector2(0, 26), "انطلق!", 76, Color(0.2, 1.0, 0.45, alpha), HORIZONTAL_ALIGNMENT_CENTER, 400.0)
		draw_set_transform(Vector2.ZERO)
	if _lap_age < 2.6:
		var slide := pow(1.0 - clampf(_lap_age / 0.35, 0.0, 1.0), 3.0) - pow(clampf((_lap_age - 2.2) / 0.4, 0.0, 1.0), 3.0)
		var x := mid - slide * size.x * 0.7
		var band := PackedVector2Array([Vector2(x - 170, 168), Vector2(x + 190, 168), Vector2(x + 170, 218), Vector2(x - 190, 218)])
		_shaded(band, Color(0.0, 0.55, 0.85, 0.95), Color(0.02, 0.08, 0.2, 0.95))
		_outline(band, Color.WHITE, 2.0)
		_text(Vector2(x, 204), _lap_banner, 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 320.0)
	if _place_pulse > 0.0 and race.started:
		var color := Color(1.0, 0.85, 0.2, _place_pulse)
		draw_set_transform(Vector2(mid, 250), 0.0, Vector2.ONE * (1.0 + _place_pulse * 0.6))
		_text(Vector2(0, 12), "P%d" % _place, 34, color, HORIZONTAL_ALIGNMENT_CENTER, 200.0)
		draw_set_transform(Vector2.ZERO)

## The chequered flag sweeps across and the result lands behind it.
func _finish_banner() -> void:
	var s := size
	var t := _finish_age
	var ease_in := 1.0 - pow(1.0 - clampf(t / 0.55, 0.0, 1.0), 3.0)
	# black bars like a film closes in
	var bar := 62.0 * ease_in
	draw_rect(Rect2(0, 0, s.x, bar), Color(0, 0, 0, 0.92))
	draw_rect(Rect2(0, s.y - bar, s.x, bar), Color(0, 0, 0, 0.92))
	# two rows of squares, rippling
	var square := 20.0
	for row in 2:
		for k in int(s.x / square) + 2:
			var x := k * square - fmod(t * 60.0, square * 2.0)
			var y := s.y * 0.19 + row * square + sin(t * 7.0 - x * 0.02) * 5.0
			if x > s.x * ease_in * 1.05:
				break
			draw_rect(Rect2(x, y, square, square), Color.WHITE if (k + row) % 2 == 0 else Color(0.03, 0.03, 0.03))
	var land := clampf((t - 0.35) / 0.45, 0.0, 1.0)
	if land <= 0.0:
		return
	# overshoot, then settle
	var grow := 1.0 + 2.2 * pow(1.0 - land, 3.0) - sin(land * PI) * 0.08
	var band := Rect2(0, s.y * 0.62, s.x, 112)
	draw_rect(band, Color(0.01, 0.03, 0.08, 0.78 * land))
	draw_rect(Rect2(0, band.position.y, s.x * land, 4), CYAN)
	draw_rect(Rect2(s.x * (1.0 - land), band.end.y - 4, s.x * land, 4), CYAN)
	draw_set_transform(Vector2(s.x / 2, band.position.y + 56), 0.0, Vector2(grow, grow))
	_text(Vector2(0, -4), "خط النهاية", 50, Color(1, 1, 1, land), HORIZONTAL_ALIGNMENT_CENTER, 700.0)
	_text(Vector2(0, 40), "فزت!" if _finish_place == 1 else "المركز %d" % _finish_place, 34, Color(1.0, 0.82, 0.2, land), HORIZONTAL_ALIGNMENT_CENTER, 700.0)
	draw_set_transform(Vector2.ZERO)

# MARK: shapes

## A rectangle with rounded corners, as a polygon.
static func _rounded(rect: Rect2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5 - 0.5)
	var corners := [rect.position + Vector2(rect.size.x - r, r), rect.end - Vector2(r, r),
		rect.position + Vector2(r, rect.size.y - r), rect.position + Vector2(r, r)]
	for c in 4:
		for k in 7:
			points.append(corners[c] + Vector2.from_angle((c - 1 + k / 6.0) * PI * 0.5) * r)
	return points

## A polygon shaded from `top` at its highest point to `bottom` at its lowest.
func _shaded(points: PackedVector2Array, top: Color, bottom: Color) -> void:
	var lo := INF
	var hi := -INF
	for p in points:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var colors := PackedColorArray()
	for p in points:
		colors.append(top.lerp(bottom, (p.y - lo) / maxf(hi - lo, 0.01)))
	draw_polygon(points, colors)

func _outline(points: PackedVector2Array, color: Color, width: float) -> void:
	var closed := points.duplicate()
	closed.append(points[0])
	draw_polyline(closed, color, width, true)

func _bolt(at: Vector2, r := 4.5) -> void:
	draw_circle(at, r + 1.5, Color(0, 0, 0, 0.6))
	draw_circle(at, r, Color(0.55, 0.57, 0.62))
	draw_circle(at - Vector2(1, 1), r * 0.55, Color(0.82, 0.84, 0.88))
	draw_line(at + Vector2(-r, r) * 0.45, at + Vector2(r, -r) * 0.45, Color(0.2, 0.2, 0.23), 1.4, true)

# MARK: speedometer

static func _dial_angle(rpm: float) -> float:
	return DIAL_FROM + DIAL_SWEEP * clampf(rpm / RPM_MAX, 0.0, 1.0)

func _dial(car: Car) -> void:
	var c := Vector2(size.x / 2, size.y - 86)
	var r := 82.0
	# bezel: shadow, then rings of turned metal
	draw_circle(c + Vector2(0, 3), r + 9, Color(0, 0, 0, 0.45))
	draw_circle(c, r + 6, Color(0.16, 0.17, 0.2))
	draw_arc(c, r + 4.5, PI, TAU, 48, Color(0.85, 0.87, 0.92, 0.9), 2.0, true)
	draw_arc(c, r + 4.5, 0, PI, 48, Color(0.35, 0.37, 0.42, 0.9), 2.0, true)
	draw_circle(c, r + 1, Color(0.0, 0.0, 0.0, 0.9))
	draw_circle(c, r - 1, Color(CARBON, 0.94))
	# carbon weave
	var k := -r
	while k < r:
		var half := sqrt(maxf(r * r - k * k, 0.0)) * 0.96
		draw_line(c + Vector2(-half, k), c + Vector2(half, k), Color(1, 1, 1, 0.028), 1.0)
		draw_line(c + Vector2(k, -half), c + Vector2(k, half), Color(0, 0, 0, 0.22), 1.0)
		k += 5.0
	# rev band: the track of the needle, the red zone and what is lit now
	draw_arc(c, r - 9, DIAL_FROM, DIAL_FROM + DIAL_SWEEP, 64, Color(1, 1, 1, 0.08), 9.0, true)
	draw_arc(c, r - 9, _dial_angle(11500.0), _dial_angle(RPM_MAX), 16, Color(0.9, 0.06, 0.06, 0.55), 9.0, true)
	var hot := _rpm_shown > 11500.0
	var live := Color(1.0, 0.18, 0.1) if hot else CYAN
	var reach := _dial_angle(_rpm_shown)
	draw_arc(c, r - 9, DIAL_FROM, reach, 64, Color(live, 0.25), 13.0, true)
	draw_arc(c, r - 9, DIAL_FROM, reach, 64, live, 5.0, true)
	for t in 27:
		var rpm := t * 500.0
		var dir := Vector2.from_angle(_dial_angle(rpm))
		var major := t % 2 == 0
		var ink := Color(1.0, 0.3, 0.25) if rpm >= 11500.0 else Color(0.92, 0.94, 1.0, 0.95 if major else 0.5)
		draw_line(c + dir * (r - 4), c + dir * (r - (15 if major else 10)), ink, 2.2 if major else 1.0, true)
		if major:
			_text(c + dir * (r - 24) + Vector2(0, 4), "%d" % (t / 2), 10, ink, HORIZONTAL_ALIGNMENT_CENTER, 24.0)
	# gear window
	var gear_text := "R" if car.speed < -0.5 else ("N" if car.speed < 0.5 and not race.started else str(car.gear))
	var window := _rounded(Rect2(c.x - 21, c.y - 43, 42, 40), 7.0)
	_shaded(window, Color(0.12, 0.13, 0.17), Color(0.02, 0.02, 0.04))
	_outline(window, Color(1.0, 0.82, 0.2, 0.75), 1.5)
	_text(Vector2(c.x, c.y - 42), "أوتوماتيك", 10, Color(0.45, 1.0, 0.65), HORIZONTAL_ALIGNMENT_CENTER, 70.0)
	_text(Vector2(c.x, c.y - 10), gear_text, 36, Color(1.0, 0.85, 0.2), HORIZONTAL_ALIGNMENT_CENTER, 60.0)
	# speed
	_text(Vector2(c.x, c.y + 36), "%d" % int(absf(car.speed) * 3.6), 38, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 120.0)
	_text(Vector2(c.x, c.y + 52), "كم/س", 12, Color(0.6, 0.75, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 80.0)
	_text(Vector2(c.x, c.y + 70), "×1000 دورة", 9, Color(0.55, 0.6, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 90.0)
	# needle: it rides the outer ring so it never crosses the figures
	var dir := Vector2.from_angle(reach)
	var across := dir.orthogonal()
	var needle := PackedVector2Array([c + dir * 45 + across * 3.6, c + dir * (r - 4), c + dir * 45 - across * 3.6])
	draw_line(c + dir * 45, c + dir * (r - 4), Color(1.0, 0.25, 0.05, 0.3), 8.0, true)
	draw_colored_polygon(needle, Color(1.0, 0.36, 0.08))
	draw_line(c + dir * 48, c + dir * (r - 8), Color(1.0, 0.85, 0.7), 1.2, true)
	# shift lights in their own arc over the dial; all blink blue at the limit
	var flash := car.rpm > 12000.0 and Time.get_ticks_msec() % 160 < 80
	for n in 15:
		var at := c + Vector2.from_angle(PI * 1.5 + (n - 7) * 0.118) * (r + 17)
		var on := car.rpm > 6000.0 + n * 420.0
		var color := Color(0.15, 1.0, 0.35) if n < 5 else (Color(1.0, 0.18, 0.1) if n < 10 else Color(0.3, 0.45, 1.0))
		if flash:
			color = Color(0.35, 0.55, 1.0)
		draw_circle(at, 5.6, Color(0, 0, 0, 0.75))
		if on:
			draw_circle(at, 8.0, Color(color, 0.22))
		draw_circle(at, 4.2, color if on else Color(color.darkened(0.82), 0.9))
		if on:
			draw_circle(at - Vector2(1.2, 1.2), 1.4, Color(1, 1, 1, 0.8))

func _plate(rect: Rect2) -> void:
	var shape := _rounded(rect, 12.0)
	_shaded(shape, Color(0.1, 0.12, 0.16, 0.82), Color(0.02, 0.025, 0.04, 0.82))
	_outline(shape, Color(0.6, 0.68, 0.8, 0.45), 1.5)
	draw_line(rect.position + Vector2(14, 2), rect.position + Vector2(rect.size.x - 14, 2), Color(CYAN, 0.9), 2.0)

## Position and cornering force on one side of the dial, the four tyres on the other.
func _side_plates(car: Car) -> void:
	var y := size.y - 108
	var left := Rect2(size.x / 2 - 224, y, 112, 100)
	_plate(left)
	_text(Vector2(left.get_center().x - 26, y + 40), "P%d" % (race.order.find(car) + 1), 30, CYAN, HORIZONTAL_ALIGNMENT_CENTER, 60.0)
	_text(Vector2(left.get_center().x - 26, y + 58), "من %d" % race.order.size(), 12, Color(0.7, 0.75, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 60.0)
	var g := Vector2(left.position.x + 80, y + 36)
	draw_circle(g, 24.0, Color(0, 0, 0, 0.55))
	for ring: float in [24.0, 12.0]:
		draw_arc(g, ring, 0, TAU, 32, Color(1, 1, 1, 0.22), 1.0, true)
	draw_line(g - Vector2(24, 0), g + Vector2(24, 0), Color(1, 1, 1, 0.16), 1.0)
	draw_line(g - Vector2(0, 24), g + Vector2(0, 24), Color(1, 1, 1, 0.16), 1.0)
	var force := Vector2(car.load_lat, car.load_long) / 40.0
	draw_circle(g + force.limit_length(1.0) * 21.0, 4.5, Color(1.0, 0.85, 0.2))
	_text(Vector2(g.x, y + 74), "%.1f G" % (Vector2(car.load_lat, car.load_long).length() / 9.81), 12, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 60.0)
	_text(Vector2(left.get_center().x, y + 92), "DRAFT" if car.tow > 0.25 else "", 11, Color(0.3, 1.0, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 100.0)

	var right := Rect2(size.x / 2 + 112, y, 112, 100)
	_plate(right)
	var heat := Color(0.35, 0.7, 1.0) if car.tyre_temp < 70.0 else (Color(0.2, 0.9, 0.35) if car.tyre_temp < 115.0 else Color(1.0, 0.3, 0.15))
	var mid := Vector2(right.get_center().x, y + 48)
	# the car from above, with its wheels in the colour of their heat
	draw_colored_polygon(PackedVector2Array([mid + Vector2(-4, -36), mid + Vector2(4, -36), mid + Vector2(8, -6),
		mid + Vector2(12, 24), mid + Vector2(-12, 24), mid + Vector2(-8, -6)]), Color(0.45, 0.5, 0.6, 0.8))
	draw_rect(Rect2(mid.x - 19, mid.y - 38, 38, 4), Color(0.6, 0.65, 0.75))
	draw_rect(Rect2(mid.x - 17, mid.y + 27, 34, 5), Color(0.6, 0.65, 0.75))
	for corner: Vector2 in [Vector2(-23, -30), Vector2(12, -30), Vector2(-24, 6), Vector2(12, 6)]:
		var tall := 20.0 if corner.y < 0 else 23.0
		var tyre := Rect2(mid + corner, Vector2(12 if corner.x < -23.5 else 11, tall))
		draw_colored_polygon(_rounded(tyre, 3.0), Color(0, 0, 0, 0.85))
		var left_rubber := (tall - 4) * (1.0 - car.wear)
		draw_rect(Rect2(tyre.position.x + 2, tyre.end.y - 2 - left_rubber, tyre.size.x - 4, left_rubber), heat)
	_text(Vector2(right.position.x + 20, y + 93), "%d°" % int(car.tyre_temp), 13, heat, HORIZONTAL_ALIGNMENT_CENTER, 40.0)
	_text(Vector2(right.end.x - 22, y + 93), "%d%%" % int(round((1.0 - car.wear) * 100.0)), 13, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 44.0)

# MARK: touch controls

## A pedal on its arm: a turned-metal plate that sinks and lights when trodden.
func _pedal(rect: Rect2, down: float, accent: Color, label: String, rubber: bool) -> void:
	var foot := Vector2(rect.get_center().x, rect.end.y)
	# the arm and the floor mount stay still
	_shaded(_rounded(Rect2(foot.x - 16, foot.y - 24, 32, 36), 6.0), Color(0.32, 0.34, 0.38), Color(0.08, 0.08, 0.1))
	_shaded(_rounded(Rect2(foot.x - 40, foot.y + 2, 80, 16), 6.0), Color(0.25, 0.27, 0.31), Color(0.06, 0.06, 0.08))
	_bolt(foot + Vector2(-29, 10))
	_bolt(foot + Vector2(29, 10))
	# pressing tips the top of the plate away from the foot
	var tip := down * rect.size.y * 0.11
	var face := Rect2(rect.position + Vector2(down * 3.0, tip), rect.size - Vector2(down * 6.0, tip))
	var shadow := face
	shadow.position += Vector2(0, 8.0 - down * 5.0)
	draw_colored_polygon(_rounded(shadow, 20.0), Color(0, 0, 0, 0.45))
	if down > 0.0:
		_outline(_rounded(face.grow(5.0), 24.0), Color(accent, 0.45 * down), 7.0)
	var shape := _rounded(face, 20.0)
	_shaded(shape, STEEL.lightened(0.18).lerp(accent, down * 0.25), STEEL.darkened(0.55))
	_outline(shape, Color(0.93, 0.95, 1.0, 0.85), 2.0)
	_outline(_rounded(face.grow(-7.0), 14.0), Color(0.12, 0.13, 0.16, 0.85), 2.0)
	# brushed grain
	var y := face.position.y + 12.0
	var n := 0
	while y < face.end.y - 10.0:
		draw_line(Vector2(face.position.x + 10, y), Vector2(face.end.x - 10, y),
			Color(1, 1, 1, 0.13) if n % 2 == 0 else Color(0, 0, 0, 0.12), 1.0)
		y += 4.0
		n += 1
	var inner := face.grow_individual(-18.0, -20.0, -18.0, -34.0)
	if rubber:
		# ribbed rubber for the brake
		for k in 5:
			var bar := Rect2(inner.position.x, inner.position.y + k * inner.size.y / 5.0 + 2, inner.size.x, inner.size.y / 5.0 - 6)
			_shaded(_rounded(bar, 5.0), Color(0.2, 0.2, 0.22), Color(0.04, 0.04, 0.05))
			draw_line(bar.position + Vector2(5, 2), Vector2(bar.end.x - 5, bar.position.y + 2), Color(1, 1, 1, 0.2), 1.2)
			for dot in int(bar.size.x / 14.0):
				draw_circle(Vector2(bar.position.x + 9 + dot * 14.0, bar.get_center().y + 1), 1.8, Color(0.42, 0.42, 0.45))
	else:
		# drilled holes for the accelerator
		for row in 5:
			for col in 3:
				var at := inner.position + Vector2((col + 0.5) * inner.size.x / 3.0, (row + 0.5) * inner.size.y / 5.0)
				var squash := 1.0 - down * 0.1
				draw_circle(at, 9.0 * squash, Color(0.82, 0.84, 0.9))
				draw_circle(at + Vector2(0, 1), 7.6 * squash, Color(0.03, 0.03, 0.045))
				draw_arc(at + Vector2(0, 1), 6.2 * squash, 0.2, PI - 0.2, 12, Color(1, 1, 1, 0.22), 1.2, true)
	for corner: Vector2 in [Vector2(14, 14), Vector2(face.size.x - 14, 14), Vector2(14, face.size.y - 14), Vector2(face.size.x - 14, face.size.y - 14)]:
		_bolt(face.position + corner)
	# colour band with the name
	var band := Rect2(face.position.x + 24, face.end.y - 30, face.size.x - 48, 23)
	_shaded(_rounded(band, 8.0), accent.lerp(Color.WHITE, down * 0.25), accent.darkened(0.45))
	_text(Vector2(band.get_center().x, band.end.y - 5), label, 17, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, band.size.x + 20)

## The steering wheel of the car, turning with the thumb.
func _wheel(at: Vector2) -> void:
	var turn := _wheel_turn * 1.75
	# how far the wheel is turned, on a fixed scale around it
	draw_circle(at, 122.0, Color(0, 0, 0, 0.16))
	draw_arc(at, 122.0, -PI * 0.93, -PI * 0.07, 48, Color(1, 1, 1, 0.16), 5.0, true)
	if absf(turn) > 0.02:
		draw_arc(at, 122.0, -PI / 2, -PI / 2 + turn * 0.76, 32, Color(CYAN, 0.95), 5.0, true)
	for t in range(-4, 5):
		var dir := Vector2.from_angle(-PI / 2 + t * 0.335)
		draw_line(at + dir * 126, at + dir * (135 if t == 0 else 131), Color(1, 1, 1, 0.8 if t == 0 else 0.35), 2.0, true)
	draw_set_transform(at, turn, Vector2.ONE)
	# grips: stitched suede on each side
	for side: float in [-1.0, 1.0]:
		var grip := PackedVector2Array()
		for p: Vector2 in [Vector2(70, -66), Vector2(92, -74), Vector2(110, -62), Vector2(116, -30), Vector2(108, -2), Vector2(114, 34),
				Vector2(104, 62), Vector2(82, 70), Vector2(70, 56), Vector2(80, 24), Vector2(76, -8), Vector2(82, -40), Vector2(66, -50)]:
			grip.append(Vector2(p.x * side, p.y))
		if side < 0:
			grip.reverse()
		_shaded(grip, Color(0.17, 0.17, 0.19), Color(0.03, 0.03, 0.04))
		_outline(grip, Color(0.55, 0.57, 0.62, 0.9), 2.0)
		for k in 13:
			var y := -58.0 + k * 9.5
			var x := side * (101.0 + 5.0 * sin(k * 0.55))
			draw_line(Vector2(x - 3, y), Vector2(x + 3, y + 4), Color(0.95, 0.75, 0.15, 0.85), 1.4, true)
	# carbon body
	var body := PackedVector2Array([Vector2(-72, -48), Vector2(-34, -54), Vector2(34, -54), Vector2(72, -48), Vector2(82, -20),
		Vector2(78, 26), Vector2(52, 52), Vector2(24, 46), Vector2(-24, 46), Vector2(-52, 52), Vector2(-78, 26), Vector2(-82, -20)])
	_shaded(body, Color(0.19, 0.2, 0.24), Color(0.045, 0.05, 0.065))
	for k in range(-6, 7):
		draw_line(Vector2(k * 11 - 8, -46), Vector2(k * 11 + 8, 42), Color(1, 1, 1, 0.035), 3.0)
	_outline(body, Color(0.7, 0.73, 0.8, 0.85), 2.0)
	# screen with gear and speed
	var screen := _rounded(Rect2(-37, -38, 74, 46), 6.0)
	draw_colored_polygon(screen, Color(0.01, 0.03, 0.05))
	_outline(screen, Color(CYAN, 0.7), 1.5)
	var car := race.player
	var lit := int(clampf((car.rpm - 6000.0) / 6000.0, 0.0, 1.0) * 10.0)
	for k in 10:
		var color := Color(0.15, 1.0, 0.35) if k < 4 else (Color(1.0, 0.18, 0.1) if k < 7 else Color(0.3, 0.45, 1.0))
		draw_rect(Rect2(-33 + k * 6.7, -34, 5, 4), color if k < lit else Color(1, 1, 1, 0.1))
	_text(Vector2(0, -6), str(car.gear), 24, Color(1.0, 0.85, 0.2), HORIZONTAL_ALIGNMENT_CENTER, 30.0)
	_text(Vector2(0, 5), "%d" % int(absf(car.speed) * 3.6), 10, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 50.0)
	# buttons and rotary knobs
	for button: Array in [[Vector2(-58, -30), Color(0.92, 0.1, 0.08), "N"], [Vector2(58, -30), Color(0.95, 0.75, 0.05), "DRS"],
			[Vector2(-60, -6), Color(0.1, 0.4, 0.95), "PIT"], [Vector2(60, -6), Color(0.1, 0.75, 0.3), "RAD"]]:
		var p: Vector2 = button[0]
		draw_circle(p, 10.5, Color(0, 0, 0, 0.8))
		draw_circle(p, 8.5, button[1])
		draw_circle(p - Vector2(2.5, 2.5), 2.6, Color(1, 1, 1, 0.45))
		_text(p + Vector2(0, 3), button[2], 7, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 24.0)
	for x: float in [-34.0, 0.0, 34.0]:
		var p := Vector2(x, 27.0 if x == 0.0 else 26.0)
		draw_circle(p, 11.0, Color(0.02, 0.02, 0.03))
		for tooth in 12:
			var dir := Vector2.from_angle(tooth * TAU / 12.0)
			draw_line(p + dir * 7, p + dir * 10.5, STEEL.darkened(0.2), 2.0, true)
		draw_circle(p, 7.0, Color(0.28, 0.3, 0.34))
		draw_line(p, p + Vector2.from_angle(-PI / 2 + x * 0.03) * 7.0, Color(1.0, 0.45, 0.1), 2.0, true)
	for corner: Vector2 in [Vector2(-68, 20), Vector2(68, 20), Vector2(-30, -48), Vector2(30, -48)]:
		_bolt(corner, 3.2)
	# the mark at twelve o'clock
	draw_rect(Rect2(-5, -55, 10, 9), Color(0.95, 0.15, 0.1))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _round_button(at: Vector2, r: float) -> void:
	draw_circle(at + Vector2(0, 2), r + 3, Color(0, 0, 0, 0.4))
	draw_circle(at, r, Color(0.07, 0.08, 0.11, 0.9))
	draw_arc(at, r - 1, PI, TAU, 32, Color(0.85, 0.88, 0.95, 0.85), 2.0, true)
	draw_arc(at, r - 1, 0, PI, 32, Color(0.4, 0.43, 0.5, 0.85), 2.0, true)
	draw_arc(at, r - 5, 0, TAU, 32, Color(CYAN, 0.45), 1.2, true)

func _controls() -> void:
	var areas := _areas()
	var gas: Vector2 = areas.gas[0]
	var stop: Vector2 = areas.brake[0]
	_pedal(Rect2(gas.x - 58, gas.y - 108, 116, 218), _gas_down, Color(0.08, 0.66, 0.3), "بنزين", false)
	_pedal(Rect2(stop.x - 68, stop.y - 62, 136, 142), _brake_down, Color(0.86, 0.14, 0.1), "بريك", true)
	# arrows run up beside the throttle while it is held
	if _gas_down > 0.05:
		for k in 4:
			var rise := fposmod(_age * 1.6 + k * 0.25, 1.0)
			var tip := Vector2(gas.x + 76, gas.y + 90 - rise * 180.0)
			draw_polyline(PackedVector2Array([tip + Vector2(-10, 8), tip, tip + Vector2(10, 8)]),
				Color(0.25, 1.0, 0.5, _gas_down * sin(rise * PI)), 4.0, true)
	# the brake disc behind the pedal
	if _heat > 0.02:
		var disc := stop + Vector2(0, -98)
		for ring in 3:
			draw_circle(disc, 30.0 - ring * 7.0, Color(1.0, 0.25 + ring * 0.22, 0.02 + ring * 0.05, _heat * (0.28 + ring * 0.2)))
		draw_arc(disc, 24.0, 0, TAU, 32, Color(1.0, 0.75, 0.3, _heat), 2.0, true)
		for k in 8:
			draw_circle(disc + Vector2.from_angle(k * TAU / 8.0 + _age * 9.0) * 17.0, 2.2, Color(0.08, 0.03, 0.02, _heat))
	_wheel(Vector2(178, size.y - 112))
	for ripple: Array in _ripples:
		var grow: float = ripple[1] / 0.45
		draw_arc(ripple[0], 16.0 + grow * 52.0, 0, TAU, 40, Color(1, 1, 1, (1.0 - grow) * 0.55), 3.0, true)
	# where the steering thumb started and where it is now
	for f: Dictionary in _fingers.values():
		if f.steering:
			var from: Vector2 = f.origin
			var now := from + Vector2(steer * steer_range, 0)
			draw_line(from - Vector2(steer_range, 0), from + Vector2(steer_range, 0), Color(1, 1, 1, 0.22), 4.0, true)
			draw_circle(from, 5.0, Color(1, 1, 1, 0.6))
			draw_circle(now, 26.0, Color(CYAN, 0.22))
			draw_arc(now, 26.0, 0, TAU, 32, Color(1, 1, 1, 0.85), 2.5, true)
	for key: String in ["pause", "cam"]:
		var at: Vector2 = areas[key][0]
		_round_button(at, areas[key][1])
		if key == "pause":
			draw_colored_polygon(_rounded(Rect2(at.x - 11, at.y - 13, 8, 26), 3.0), Color.WHITE)
			draw_colored_polygon(_rounded(Rect2(at.x + 3, at.y - 13, 8, 26), 3.0), Color.WHITE)
		else:
			draw_colored_polygon(_rounded(Rect2(at.x - 16, at.y - 9, 22, 18), 4.0), Color.WHITE)
			draw_colored_polygon(PackedVector2Array([at + Vector2(7, 0), at + Vector2(17, -10), at + Vector2(17, 10)]), Color.WHITE)
			draw_circle(at + Vector2(-5, 0), 4.5, Color(0.07, 0.08, 0.11))
