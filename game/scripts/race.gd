class_name Race
extends RefCounted
## Rules: grid, lights, laps, positions, contact between cars.

signal radio(id: String)
signal light(count: int)

const TEAMS := [
	["أنت", Color(0.02, 0.09, 0.42), Color(0.0, 0.62, 0.85)],
	["K. NADIR", Color(0.55, 0.01, 0.01), Color(0.95, 0.95, 0.95)],
	["M. VEGA", Color(0.9, 0.36, 0.0), Color(0.02, 0.02, 0.03)],
	["S. HAIDAR", Color(0.0, 0.3, 0.2), Color(0.85, 0.72, 0.1)],
	["L. BRANDT", Color(0.03, 0.03, 0.035), Color(0.85, 0.02, 0.02)],
	["R. ORTEGA", Color(0.8, 0.8, 0.82), Color(0.0, 0.15, 0.5)],
	["T. KURODA", Color(0.22, 0.02, 0.4), Color(0.95, 0.6, 0.0)],
	["A. SALIM", Color(0.95, 0.75, 0.0), Color(0.02, 0.05, 0.12)],
]

## The teams of the seven rival cars, in the order of TEAMS. A season's points
## belong to the car; who sits in it is drawn again before every race.
const RIVAL_TEAMS := ["", "فريق الصقور", "فريق النسر", "فريق الأسد", "فريق الفهد", "فريق العاصفة", "فريق البرق", "فريق النمر"]
const NAMES := ["K. NADIR", "S. HAIDAR", "A. SALIM", "H. JASSIM", "M. KARIM", "Y. HASSAN", "Z. RASHID", "A. SATTAR", "F. NOORI",
	"O. MAHDI", "R. HAKIM", "B. ALWAN", "M. VEGA", "L. BRANDT", "R. ORTEGA", "T. KURODA", "E. MORETTI", "J. LINDQVIST",
	"N. OKAFOR", "P. DUBOIS", "D. KOVACS", "C. SILVA", "I. PETROV", "H. TANAKA", "B. WALSH", "V. SANTOS", "W. FISCHER",
	"A. NAVARRO", "G. NIELSEN", "K. ADEYEMI", "S. YILDIZ", "M. HADDAD", "Q. ZHANG", "F. ROSSI", "U. BERG", "J. MENDES"]

## How each rival drives: [aggression, consistency].
const CHARACTERS := [[0.5, 0.9], [0.85, 0.92], [0.7, 0.86], [0.35, 0.96], [0.95, 0.65], [0.5, 0.84], [0.75, 0.74], [0.3, 0.72]]

var track: Track
var cars: Array[Car] = []
var player: Car
var laps := 3
var difficulty := 1
var brake_assist := true
var traction_assist := true
var time := 0.0 # seconds since lights out
var countdown := 0.0
var started := false
var lights := 0
var order: Array[Car] = []
var fastest := INF
var _hold := 1.0
var _player_place := 8
var _finished := 0
var _was_off := false
var _warned := 0.0

## The team name for a key of the season table ("" for the player's own car).
static func team_of(key: String) -> String:
	for k in TEAMS.size():
		if TEAMS[k][0] == key:
			return RIVAL_TEAMS[k]
	return key

func setup(parent: Node3D, circuit: Track, model: PackedScene, colours: Array = [], grip := 1.0, wet := 0.0) -> void:
	track = circuit
	for k in TEAMS.size():
		var car := Car.new()
		car.track = track
		car.slot = k
		car.driver = TEAMS[k][0]
		car.team_color = TEAMS[k][1]
		car.is_player = k == 0
		car.surface = grip
		car.wet = wet
		car.aggression = CHARACTERS[k][0]
		car.consistency = CHARACTERS[k][1]
		var accent: Color = TEAMS[k][2]
		if car.is_player and not colours.is_empty():
			car.team_color = colours[1]
			accent = colours[2]
		parent.add_child(car)
		car.setup_visual(model, accent)
		cars.append(car)
	player = cars[0]
	reset()

func reset() -> void:
	var skills: Array = [[0.80, 0.77, 0.75, 0.74, 0.72, 0.70, 0.68], [0.90, 0.88, 0.86, 0.85, 0.83, 0.81, 0.79], [1.0, 0.98, 0.96, 0.95, 0.93, 0.91, 0.90]][difficulty]
	time = 0.0
	countdown = 0.0
	started = false
	lights = 0
	fastest = INF
	_finished = 0
	_player_place = 8
	_hold = randf_range(0.6, 1.8)
	var drawn: Array = NAMES.duplicate()
	drawn.shuffle()
	for k in cars.size():
		var car := cars[k]
		if not car.is_player:
			car.driver = drawn[k]
		# the player starts sixth and has somewhere to go
		var slot := 5 if car.is_player else (k - 1 if k <= 5 else k)
		car.skill = 0.92 if car.is_player else float(skills[k - 1])
		car.place(-8.0 - slot * 8.0, -3.0 if slot % 2 == 0 else 3.0)
		car.lap = 0
		car.counted = 1
		car.finished = false
		car.finish_time = 0.0
		car.lap_start = 0.0
		car.last_lap = 0.0
		car.best_lap = 0.0
		car.gear = 1
		car.throttle = 0.0
		car.brake = 0.0
		car.steer = 0.0
		car.wheel_angle = 0.0
		car.speed = 0.0
		car.rpm = 4000.0
		car.animate(0.016)
	_sort()

func step(dt: float, autopilot := false) -> void:
	if not started:
		countdown += dt
		var wanted := clampi(int(countdown - 0.5), 0, 5)
		if wanted > lights:
			lights = wanted
			light.emit(lights)
		if countdown > 5.5 + _hold:
			started = true
			lights = 0
			light.emit(0)
			radio.emit("start")
		for car in cars:
			car._gearbox(dt)
			car.animate(dt)
		return
	time += dt
	_slipstream()
	for car in cars:
		car.traction_assist = traction_assist or autopilot or not car.is_player
		if not car.is_player or autopilot or car.finished:
			AIDriver.control(car, cars, dt)
			if car.finished:
				car.throttle = minf(car.throttle, 0.35)
		elif brake_assist:
			var limit := AIDriver.target_speed(car, 0.93)
			if car.speed > limit + 3.0:
				car.brake = maxf(car.brake, clampf((car.speed - limit) / 9.0, 0.0, 1.0))
				car.throttle = 0.0
		var before := car.lap
		car.drive(dt)
		# once a lap: backing over the line and crossing it again is not another one
		if car.lap > before and car.lap >= 2 and car.lap > car.counted and not car.finished:
			car.counted = car.lap
			_lap_done(car)
	_contacts()
	for car in cars:
		car.animate(dt)
	_sort()
	var place := order.find(player) + 1
	if time > 8.0 and place != _player_place and not player.finished:
		radio.emit("gained" if place < _player_place else "lost")
	_player_place = place
	_warned = maxf(0.0, _warned - dt)
	if not player.finished and _warned <= 0.0:
		if player.impact > 0.55:
			radio.emit("crash")
			_warned = 14.0
		elif player.off_track and not _was_off:
			radio.emit("offtrack")
			_warned = 14.0
	_was_off = player.off_track

## Sitting close behind another car cuts the drag.
func _slipstream() -> void:
	for car in cars:
		car.tow = 0.0
		if car.speed < 30.0:
			continue
		for other in cars:
			var gap := fposmod(other.s - car.s, track.length)
			if gap > 3.0 and gap < 40.0 and absf(other.lateral - car.lateral) < 2.2 and other.speed > 30.0:
				car.tow = maxf(car.tow, 1.0 - gap / 40.0)

func _lap_done(car: Car) -> void:
	car.last_lap = time - car.lap_start
	car.lap_start = time
	if car.best_lap == 0.0 or car.last_lap < car.best_lap:
		car.best_lap = car.last_lap
	if car.last_lap < fastest:
		fastest = car.last_lap
		if car.is_player and car.lap > 2:
			radio.emit("fastest")
	if car.lap > laps:
		car.finished = true
		_finished += 1
		car.finish_time = time
		if car.is_player:
			radio.emit("win" if _finished == 1 else "finish")
	elif car.is_player and car.lap == laps:
		radio.emit("lastlap")

func _sort() -> void:
	order = cars.duplicate()
	order.sort_custom(func(a: Car, b: Car) -> bool:
		if a.finished != b.finished:
			return a.finished
		if a.finished:
			return a.finish_time < b.finish_time
		return a.lap * track.length + a.s > b.lap * track.length + b.s)

func _contacts() -> void:
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			var a := cars[i]
			var b := cars[j]
			if a.position.distance_squared_to(b.position) > 36.0:
				continue
			for ka: float in [-1.55, 1.55]:
				for kb: float in [-1.55, 1.55]:
					var d := (b.position + b.forward() * kb) - (a.position + a.forward() * ka)
					var dist := d.length()
					if dist > 1.9 or dist < 0.001:
						continue
					var n := d / dist
					var push := n * (1.9 - dist) * 0.5
					a.position -= push
					b.position += push
					var closing := (a.velocity - b.velocity).dot(n)
					if closing > 0.0:
						a.velocity -= n * closing * 0.6
						b.velocity += n * closing * 0.6
						var hit := clampf(closing / 12.0, 0.0, 1.0)
						a.impact = maxf(a.impact, hit)
						b.impact = maxf(b.impact, hit)
