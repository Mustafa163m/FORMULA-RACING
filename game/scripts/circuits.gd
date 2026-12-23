class_name Circuits
## The three rounds of the season: layout, sky, light and surface of each.

const LIST: Array[Dictionary] = [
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
]
