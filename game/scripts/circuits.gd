class_name Circuits
## The rounds of the season: layout, sky, light and surface of each.
## The first two are real districts of Baghdad, built from their maps.

const LIST: Array[Dictionary] = [
	{
		"id": "adhamiya", "name": "الأعظمية – الكاظمية", "subtitle": "من شارع الضباط إلى الكاظمية عبر جسر الأئمة", "banner": "ADHAMIYA - KADHIMIYA",
		"city": true, "data": "res://data/adhamiya.json", "half_width": 6.0, "wall": 9.0,
		"sky": "day", "sky_energy": 1.0, "ambient": 0.9,
		"sun_angle": Vector3(-38, -40, 0), "sun_color": Color(1.0, 0.93, 0.82), "sun": 1.4,
		"fog_color": Color(0.82, 0.77, 0.68), "fog": 0.0009,
		"ground": "gravel_floor", "ground_tint": Color(0.8, 0.7, 0.55),
		"trees": false, "rocks": false, "night": false, "wet": 0.0, "grip": 1.0,
	},
	{
		"id": "palestine", "name": "شارع فلسطين – زيونة", "subtitle": "شارع فلسطين وشارع الربيعي بزيونة وقناة الجيش", "banner": "PALESTINE ST - ZAYOUNA",
		"city": true, "data": "res://data/palestine.json", "half_width": 6.0, "wall": 9.0,
		"sky": "day", "sky_energy": 1.0, "ambient": 0.9,
		"sun_angle": Vector3(-44, 30, 0), "sun_color": Color(1.0, 0.95, 0.87), "sun": 1.4,
		"fog_color": Color(0.8, 0.79, 0.74), "fog": 0.0008,
		"ground": "gravel_floor", "ground_tint": Color(0.8, 0.7, 0.55),
		"trees": false, "rocks": false, "night": false, "wet": 0.0, "grip": 1.0,
	},
	{
		"id": "babil", "name": "حلبة بابل", "subtitle": "جائزة بابل الكبرى — نهار", "banner": "BABIL GRAND PRIX",
		"points": [Vector2(0, 0), Vector2(0, 170), Vector2(0, 340), Vector2(8, 430), Vector2(55, 482),
			Vector2(125, 484), Vector2(178, 440), Vector2(202, 375), Vector2(265, 342), Vector2(372, 358),
			Vector2(445, 325), Vector2(466, 245), Vector2(420, 188), Vector2(335, 172), Vector2(292, 118),
			Vector2(318, 48), Vector2(405, 8), Vector2(468, -72), Vector2(456, -175), Vector2(372, -232),
			Vector2(268, -212), Vector2(188, -232), Vector2(135, -305), Vector2(62, -332), Vector2(8, -285), Vector2(0, -170)],
		"sky": "day", "sky_energy": 1.0, "ambient": 0.85,
		"sun_angle": Vector3(-42, -35, 0), "sun_color": Color(1.0, 0.95, 0.86), "sun": 1.35,
		"fog_color": Color(0.66, 0.76, 0.88), "fog": 0.00055,
		"ground": "aerial_grass_rock", "ground_tint": Color(0.62, 0.82, 0.42),
		"trees": true, "rocks": false, "night": false, "wet": 0.0, "grip": 1.0,
	},
	{
		"id": "anbar", "name": "صحراء الأنبار", "subtitle": "جائزة الأنبار — وقت الغروب", "banner": "ANBAR DESERT GRAND PRIX",
		"points": [Vector2(0, 0), Vector2(0, 200), Vector2(0, 400), Vector2(40, 490), Vector2(130, 530), Vector2(250, 520),
			Vector2(330, 450), Vector2(340, 340), Vector2(420, 270), Vector2(540, 250), Vector2(610, 170), Vector2(590, 60),
			Vector2(495, 5), Vector2(380, 35), Vector2(280, -10), Vector2(270, -115), Vector2(345, -195), Vector2(335, -300),
			Vector2(225, -350), Vector2(90, -330), Vector2(20, -255), Vector2(0, -130)],
		"sky": "dusk", "sky_energy": 0.72, "ambient": 0.9,
		"sun_angle": Vector3(-13, -62, 0), "sun_color": Color(1.0, 0.66, 0.36), "sun": 1.35,
		"fog_color": Color(0.86, 0.62, 0.45), "fog": 0.0011,
		"ground": "gravel_floor", "ground_tint": Color(1.0, 0.76, 0.5),
		"trees": false, "rocks": true, "night": false, "wet": 0.0, "grip": 0.97,
	},
	{
		"id": "baghdad", "name": "ليل بغداد", "subtitle": "جائزة بغداد — سباق ليلي على أرض مبللة", "banner": "BAGHDAD NIGHT GRAND PRIX",
		"points": [Vector2(0, 0), Vector2(0, 130), Vector2(0, 240), Vector2(22, 288), Vector2(75, 302), Vector2(180, 302),
			Vector2(232, 318), Vector2(255, 368), Vector2(300, 392), Vector2(370, 392), Vector2(405, 355), Vector2(405, 260),
			Vector2(378, 218), Vector2(315, 205), Vector2(268, 182), Vector2(258, 105), Vector2(292, 62), Vector2(380, 48),
			Vector2(418, 10), Vector2(420, -85), Vector2(388, -128), Vector2(290, -138), Vector2(150, -140), Vector2(105, -170),
			Vector2(65, -205), Vector2(20, -188), Vector2(0, -110)],
		"sky": "night", "sky_energy": 0.32, "ambient": 0.8,
		"sun_angle": Vector3(-55, 40, 0), "sun_color": Color(0.55, 0.66, 0.95), "sun": 0.28,
		"fog_color": Color(0.05, 0.07, 0.13), "fog": 0.0016,
		"ground": "concrete_wall_008", "ground_tint": Color(0.3, 0.31, 0.34),
		"trees": false, "rocks": false, "night": true, "wet": 0.85, "grip": 0.88,
	},
	{
		"id": "basra", "name": "ميناء البصرة", "subtitle": "جائزة البصرة — عصرية على الميناء", "banner": "BASRA HARBOUR GRAND PRIX",
		"points": [Vector2(0, 0), Vector2(0, 180), Vector2(0, 360), Vector2(30, 425), Vector2(95, 450), Vector2(160, 430),
			Vector2(185, 370), Vector2(185, 250), Vector2(215, 200), Vector2(280, 190), Vector2(420, 190), Vector2(480, 160),
			Vector2(500, 100), Vector2(470, 45), Vector2(400, 30), Vector2(300, 30), Vector2(255, 0), Vector2(255, -60),
			Vector2(300, -95), Vector2(430, -100), Vector2(485, -135), Vector2(480, -205), Vector2(420, -240), Vector2(250, -245),
			Vector2(90, -240), Vector2(25, -200), Vector2(0, -120)],
		"sky": "harbour", "sky_energy": 0.9, "ambient": 0.9,
		"sun_angle": Vector3(-28, 55, 0), "sun_color": Color(1.0, 0.88, 0.72), "sun": 1.3,
		"fog_color": Color(0.74, 0.78, 0.84), "fog": 0.0009,
		"ground": "aerial_beach_01", "ground_tint": Color(0.86, 0.8, 0.7),
		"trees": false, "rocks": false, "harbour": true, "night": false, "wet": 0.0, "grip": 1.0,
	},
	{
		"id": "erbil", "name": "جبال أربيل", "subtitle": "جائزة أربيل — منعطفات الجبل", "banner": "ERBIL MOUNTAIN GRAND PRIX",
		"points": [Vector2(0, 0), Vector2(0, 160), Vector2(0, 300), Vector2(-35, 375), Vector2(-110, 400), Vector2(-175, 365),
			Vector2(-185, 290), Vector2(-140, 235), Vector2(-140, 175), Vector2(-200, 140), Vector2(-285, 160), Vector2(-350, 220),
			Vector2(-430, 215), Vector2(-465, 150), Vector2(-440, 75), Vector2(-355, 50), Vector2(-300, 0), Vector2(-320, -70),
			Vector2(-400, -100), Vector2(-420, -180), Vector2(-370, -245), Vector2(-270, -250), Vector2(-190, -190),
			Vector2(-120, -200), Vector2(-75, -255), Vector2(-10, -245), Vector2(0, -150)],
		"sky": "mountain", "sky_energy": 1.0, "ambient": 0.9,
		"sun_angle": Vector3(-36, 25, 0), "sun_color": Color(1.0, 0.95, 0.88), "sun": 1.3,
		"fog_color": Color(0.66, 0.74, 0.86), "fog": 0.0007,
		"ground": "rocky_terrain_02", "ground_tint": Color(0.72, 0.82, 0.55),
		"trees": true, "rocks": true, "night": false, "wet": 0.0, "grip": 1.0,
	},
]

## The centre line of a circuit; real districts keep theirs with their map.
static func points(entry: Dictionary) -> Array:
	if entry.has("points"):
		return entry.points
	return Array(City.pairs(City.data(entry).points))
