class_name Career
extends RefCounted
## The season, the money, the workshop and what is saved between sessions.

const PATH := "user://career.cfg"
const POINTS: Array[int] = [25, 18, 15, 12, 10, 8, 6, 4]
const PRIZES: Array[int] = [900, 700, 550, 450, 350, 300, 250, 200]
const PARTS := {"engine": "المحرك", "aero": "الديناميكية الهوائية", "tyres": "الإطارات", "brakes": "الفرامل"}
const MAX_LEVEL := 4
const LIVERIES := [
	["أزرق الرافدين", Color(0.02, 0.09, 0.42), Color(0.0, 0.62, 0.85)],
	["أحمر بابل", Color(0.45, 0.02, 0.02), Color(0.95, 0.72, 0.15)],
	["أسود وذهبي", Color(0.015, 0.015, 0.018), Color(0.85, 0.62, 0.12)],
	["أبيض اللؤلؤ", Color(0.82, 0.83, 0.86), Color(0.0, 0.35, 0.75)],
	["أخضر دجلة", Color(0.0, 0.22, 0.14), Color(0.9, 0.9, 0.85)],
]

const TEAMS := ["فريق الرافدين", "فريق بابل", "فريق بغداد", "فريق اللؤلؤة", "فريق دجلة"]

var team_name := "فريق الرافدين"
var money := 600
var round_index := 0
var points := {}
var levels := {"engine": 0, "aero": 0, "tyres": 0, "brakes": 0}
var livery := 0
var titles := 0

func load_file() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	money = cfg.get_value("career", "money", money)
	round_index = cfg.get_value("career", "round", 0)
	points = cfg.get_value("career", "points", {})
	levels = cfg.get_value("career", "levels", levels)
	livery = cfg.get_value("career", "livery", 0)
	team_name = cfg.get_value("career", "team", team_name)
	titles = cfg.get_value("career", "titles", 0)

func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("career", "money", money)
	cfg.set_value("career", "round", round_index)
	cfg.set_value("career", "points", points)
	cfg.set_value("career", "levels", levels)
	cfg.set_value("career", "livery", livery)
	cfg.set_value("career", "team", team_name)
	cfg.set_value("career", "titles", titles)
	cfg.save(PATH)

func colours() -> Array:
	return LIVERIES[livery % LIVERIES.size()]

func price(part: String) -> int:
	return 400 + int(levels[part]) * 350

func upgrade(part: String) -> bool:
	if levels[part] >= MAX_LEVEL or money < price(part):
		return false
	money -= price(part)
	levels[part] += 1
	save()
	return true

func apply(car: Car) -> void:
	car.power = 1.0 + 0.04 * levels.engine
	car.aero = 1.0 + 0.05 * levels.aero
	car.tyres = 1.0 + 0.025 * levels.tyres
	car.brakes = 1.0 + 0.04 * levels.brakes

func season_over() -> bool:
	return round_index >= Circuits.LIST.size()

## Books a finished career round: points for everyone, prize money for you.
func record(order: Array[Car], player: Car) -> void:
	for k in order.size():
		var key: String = Race.TEAMS[order[k].slot][0]
		points[key] = int(points.get(key, 0)) + POINTS[k]
	money += PRIZES[order.find(player)]
	round_index += 1
	if season_over() and standings()[0][0] == Race.TEAMS[0][0]:
		titles += 1
	save()

func standings() -> Array:
	var table: Array = []
	for team: Array in Race.TEAMS:
		table.append([team[0], int(points.get(team[0], 0))])
	table.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return table

func new_season() -> void:
	round_index = 0
	points = {}
	save()
