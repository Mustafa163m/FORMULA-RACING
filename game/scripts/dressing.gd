class_name Dressing
## Stands the things of a Baghdad street along the circuit: parked cars and
## taxis, poles with their tangle of wires, flags, stalls, generators, the
## people who came out to watch, and what is kept on the roofs.

const SQUARE := 20.0
const CARS := ["car_white", "car_white", "car_silver", "car_taxi", "car_taxi", "car_black", "car_red"]
const ADS := ["شاي العافية", "أسواق الرافدين", "طيران دجلة", "عصائر بابل", "إطارات النخلة", "مصرف الرشيد الأخضر",
	"موبايلات سومر", "ألبان الأهوار"]

static func remember(blocks: Dictionary, ring: PackedVector2Array) -> void:
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	for x in range(floori(box.position.x / SQUARE), floori(box.end.x / SQUARE) + 1):
		for z in range(floori(box.position.y / SQUARE), floori(box.end.y / SQUARE) + 1):
			var key := Vector2i(x, z)
			if not blocks.has(key):
				blocks[key] = []
			blocks[key].append(ring)

## Is there room here, clear of houses, the river and every stretch of the track?
static func _free(track: Track, blocks: Dictionary, water: Array[PackedVector2Array], at: Vector3, radius: float, out: float) -> bool:
	if track.clearance(at) < out - 0.6:
		return false
	var p := Vector2(at.x, at.z)
	for ring: PackedVector2Array in blocks.get(Vector2i(floori(p.x / SQUARE), floori(p.y / SQUARE)), []):
		if Geometry2D.is_point_in_polygon(p, ring):
			return false
		for i in ring.size():
			if Geometry2D.get_closest_point_to_segment(p, ring[i], ring[(i + 1) % ring.size()]).distance_to(p) < radius:
				return false
	return not City._in_water(at, water)

static func roof(kit: Kit, ring: PackedVector2Array, middle: Vector2, height: float, rng: RandomNumberGenerator) -> void:
	var level := height - 0.7
	var spots := 0
	for i in ring.size():
		var p := middle.lerp(ring[i], 0.5)
		if not Geometry2D.is_point_in_polygon(p, ring):
			continue
		var room := INF
		for k in ring.size():
			room = minf(room, Geometry2D.get_closest_point_to_segment(p, ring[k], ring[(k + 1) % ring.size()]).distance_to(p))
		if room < 0.8:
			continue
		var at := Vector3(p.x, level, p.y)
		var edge := (ring[(i + 1) % ring.size()] - ring[i]).angle()
		var roll := rng.randf()
		if spots == 0:
			kit.stand("tank", at, -edge)
		elif roll < 0.35:
			kit.stand("dish", at, rng.randf_range(-0.4, 0.4))
		elif roll < 0.55 and room > 1.7:
			kit.stand("laundry", at, -edge)
		elif roll < 0.72 and room > 1.5:
			kit.stand("stair_room", at, -edge)
		spots += 1
		if spots >= 3:
			return

static func street(track: Track, kit: Kit, life: StreetLife, blocks: Dictionary, water: Array[PackedVector2Array]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var wall := track.wall_at
	var n := track.count
	for s: float in [-1.0, 1.0]:
		var next := 4.0 # metres along the lap where the next thing may stand
		var pole := 6.0 + (s + 1.0) * 7.0
		var flag := 40.0 + (s + 1.0) * 30.0
		var person := 9.0
		var last_pole := Vector3.INF
		for i in n:
			var along := i * track.step
			var side := track.side[i] * s
			var facing := -side # from the pavement, looking onto the road
			if along >= pole:
				pole += 30.0 if s > 0.0 else 52.0
				var at := track.pos[i] + side * (wall + 0.6)
				if _free(track, blocks, water, at, 0.3, wall + 0.6):
					kit.put("pole", at, facing)
					var span := at - last_pole
					if last_pole != Vector3.INF and span.length() < 70.0:
						var x := span.normalized()
						var across := x.cross(Vector3.UP).normalized()
						kit.string_up(last_pole, x * (span.length() / 25.0), across.cross(x).normalized(), across)
					last_pole = at
				else:
					last_pole = Vector3.INF
			if along >= flag:
				flag += 95.0
				var at := track.pos[i] + side * (wall + 0.25)
				if _free(track, blocks, water, at, 0.2, wall + 0.25):
					kit.put("flag", at, facing)
					# the words on the white band, readable from the street
					life.add_sign(at + Vector3.UP.cross(facing) * 0.98 + Vector3(0, 4.46, 0) + facing * 0.1,
						facing, "الله أكبر", 0.0052, Color(0.02, 0.42, 0.16))
			if along >= person:
				person += rng.randf_range(5.0, 16.0)
				var at := track.pos[i] + side * (wall + rng.randf_range(0.45, 0.8))
				if _free(track, blocks, water, at, 0.3, wall + 0.45):
					life.add_person(at + Vector3(0, 0.1, 0))
					if rng.randf() < 0.45:
						life.add_person(at + track.tan[i] * 0.75 + Vector3(0, 0.1, 0))
			if along >= next:
				var roll := rng.randf()
				if roll < 0.5: # a row of parked cars
					var at := track.pos[i] + side * (wall + 1.75)
					var room := true
					for end: float in [-1.7, 0.0, 1.7]:
						room = room and _free(track, blocks, water, at + track.tan[i] * end, 1.0, wall + 1.75)
					if room:
						kit.put(CARS[rng.randi() % CARS.size()], at, facing)
						next = along + rng.randf_range(6.0, 11.0)
						continue
				var piece := ""
				var out := wall + 1.6
				var radius := 1.0
				if roll < 0.60:
					piece = "kiosk"
				elif roll < 0.68:
					piece = "fruit_stall"
					radius = 1.2
				elif roll < 0.76:
					piece = "cafe"
					out = wall + 2.0
					radius = 1.2
				elif roll < 0.84:
					piece = "bin"
					out = wall + 1.2
					radius = 0.7
				elif roll < 0.92:
					piece = "planter"
					out = wall + 1.0
					radius = 0.5
				elif roll < 0.95:
					piece = "generator"
					out = wall + 2.2
					radius = 1.7
				elif roll < 0.975:
					piece = "billboard"
					out = wall + 1.3
					radius = 1.0
				if piece != "":
					var at := track.pos[i] + side * out
					if _free(track, blocks, water, at, radius, out):
						kit.put(piece, at, facing)
						if piece == "billboard":
							life.add_sign(at + Vector3(0, 3.6, 0) + facing * 0.2, facing, ADS[rng.randi() % ADS.size()], 0.011, Color(0.62, 0.05, 0.08))
				next = along + rng.randf_range(5.0, 10.0)
			if i % 11 == 0 and rng.randf() < 0.6:
				kit.put("manhole", track.pos[i] + track.side[i] * s * rng.randf_range(0.8, track.half_width - 1.2), facing)
