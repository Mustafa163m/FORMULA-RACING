extends Node3D
## Runs the team hub, the season, the race weekends and the camera.

enum State { HUB, BRIEFING, RACE, PAUSED, PODIUM, LOADING }

const LEVELS := ["سهل", "متوسط", "صعب"]
const GRAPHICS := ["عادية", "عالية", "فائقة"]
const LOUDNESS := [1.0, 0.7, 0.4, 0.0]

var state := State.HUB
var career := Career.new()
var circuit: Dictionary = Circuits.LIST[0]
var career_round := false
var track: Track
var race: Race
var garage: Garage
var world: Node3D
var podium: Node3D
var sound := Sound.new()
var hud := Hud.new()
var camera := Camera3D.new()
var layer := CanvasLayer.new()
var environment := Environment.new()
var sun: DirectionalLight3D
var rain: CPUParticles3D
var camera_shake := true
var _trauma := 0.0
var _lean := 0.0
var font: Font
var car_model: PackedScene
var menu: Control
var view := 0
var shot_view := "hub" # which camera the garage is using

var difficulty := 1
var laps := 3
var brake_assist := true
var traction_assist := true
var graphics := 2
var fps_cap := 60
var steering := 1
var music := Music.new()
var voice_level := 0
var effects_level := 0
var music_level := 0

var _clock := 0.0
var _cam_pos := Vector3.ZERO
var _shots := ""
var _results_delay := 0.0
var _garage_root: Node3D
var _garage_key := ""
var _race_root: Node3D
var _race_key := ""
var _skies: Dictionary = {}
var _loading: Control
var _bar: ProgressBar
var _loading_text: Label
var _booted := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--shots="):
			_shots = arg.trim_prefix("--shots=")
	font = load("res://assets/fonts/cairo.ttf") if ResourceLoader.exists("res://assets/fonts/cairo.ttf") else ThemeDB.fallback_font
	car_model = load("res://assets/car.glb")
	if "--sim" in args:
		set_physics_process(false)
		_simulate()
		return
	if _shots == "":
		_load_settings()
		career.load_file()
	_build_environment()
	add_child(camera)
	camera.current = true
	add_child(sound)
	add_child(music)
	add_child(layer)
	layer.add_child(hud)
	hud.font = font
	hud.visible = false
	hud.pause_pressed.connect(_pause)
	hud.camera_pressed.connect(func(): view = (view + 1) % 3)
	_apply_settings()
	_boot()

## Everything small is read once here, behind a picture and a progress bar.
func _boot() -> void:
	state = State.LOADING
	_show_loading("جاري تشغيل اللعبة…")
	await get_tree().process_frame
	var files := PackedStringArray()
	for folder: String in ["res://assets/people", "res://assets/audio", "res://assets/sfx", "res://assets/voice", "res://assets/textures", "res://assets/props"]:
		files.append_array(Assets.list(folder))
	files.append("res://assets/car.glb")
	await Assets.load_all(get_tree(), files, func(part: float): _progress(part * 0.85))
	_enter_garage()
	_progress(1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_loading()
	_show_hub()
	sound.say("welcome")
	if music.tracks.size() > 0 and _shots == "":
		music.play(0)
	_booted = true
	if _shots != "":
		_capture()

func _show_loading(message: String) -> void:
	_hide_loading()
	_close_menu()
	_loading = Control.new()
	_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_loading)
	var back := ColorRect.new()
	back.color = Color(0.015, 0.02, 0.045)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading.add_child(back)
	if ResourceLoader.exists("res://assets/splash.png"):
		var picture := TextureRect.new()
		picture.texture = load("res://assets/splash.png")
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_loading.add_child(picture)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.anchor_top = 0.72
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_loading.add_child(column)
	_loading_text = _label(message, 24)
	column.add_child(_loading_text)
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(520, 12)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_bar)

func _progress(part: float) -> void:
	if _bar:
		_bar.value = part

func _hide_loading() -> void:
	if _loading:
		_loading.queue_free()
		_loading = null
		_bar = null

# MARK: scenes

func _build_environment() -> void:
	environment.background_mode = Environment.BG_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 6.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.45
	environment.glow_bloom = 0.05
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.06
	environment.adjustment_saturation = 1.08
	var holder := WorldEnvironment.new()
	holder.environment = environment
	add_child(holder)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 110.0
	add_child(sun)

func _light_garage() -> void:
	environment.sky = null
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.008, 0.01, 0.016)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.42, 0.46, 0.55)
	environment.ambient_light_energy = 1.0
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	environment.fog_enabled = false
	sun.visible = false

func _sky_file() -> String:
	return "res://assets/%s.hdr" % ("sky" if circuit.sky == "day" else "sky_" + circuit.sky)

func _light_circuit() -> void:
	var key := "%s %.2f" % [circuit.sky, circuit.sky_energy]
	if not _skies.has(key):
		var made := Sky.new()
		made.radiance_size = Sky.RADIANCE_SIZE_256
		var file := _sky_file()
		if ResourceLoader.exists(file):
			var panorama := PanoramaSkyMaterial.new()
			panorama.panorama = load(file)
			panorama.energy_multiplier = circuit.sky_energy
			made.sky_material = panorama
		else:
			made.sky_material = ProceduralSkyMaterial.new()
		_skies[key] = made
	var sky: Sky = _skies[key]
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = circuit.ambient
	environment.ambient_light_sky_contribution = 0.65 if circuit.night else 1.0
	environment.ambient_light_color = Color(0.22, 0.27, 0.42)
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.fog_enabled = true
	environment.fog_light_color = circuit.fog_color
	environment.fog_density = circuit.fog
	environment.fog_sky_affect = 0.0
	sun.visible = true
	sun.rotation_degrees = circuit.sun_angle
	sun.light_color = circuit.sun_color
	sun.light_energy = circuit.sun

## Screens are kept alive and hidden, so going back to one costs nothing.
func _enter_garage() -> void:
	sound.stop_all()
	sound.silence_world()
	music.racing(false)
	_light_garage()
	if _race_root:
		_race_root.visible = false
	_drop_podium()
	rain = null
	hud.race = null
	var key := "%d %s" % [career.livery, career.team_name]
	if key != _garage_key:
		if _garage_root:
			_garage_root.free()
		_garage_root = Node3D.new()
		add_child(_garage_root)
		garage = Garage.new()
		_garage_root.add_child(garage)
		garage.build(car_model, career.colours(), career.team_name)
		_garage_key = key
	_garage_root.visible = true
	world = _garage_root
	shot_view = "hub"
	sound.ambience("garage", 0.35)

func _drop_podium() -> void:
	if podium:
		podium.queue_free()
		podium = null

func _laps_for(entry: Dictionary) -> int:
	# one lap of a real city district is already 17 km
	return maxi(1, laps / 3) if entry.get("city", false) else laps

## Builds the circuit the first time and only rewinds the race after that.
func _enter_circuit() -> void:
	sound.stop_all()
	sound.silence_world()
	music.racing(true)
	_drop_podium()
	if _garage_root:
		_garage_root.visible = false
	var key := "%s %d" % [circuit.id, career.livery]
	if key == _race_key:
		_light_circuit()
		_race_root.visible = true
		world = _race_root
		track = _race_root.get_meta("track")
		race = _race_root.get_meta("race")
		rain = _race_root.get_meta("rain")
		for car in race.cars:
			car.visible = true
	else:
		if _race_root:
			_race_root.free()
			_race_root = null
			_race_key = ""
		var files := PackedStringArray([_sky_file()])
		await Assets.load_all(get_tree(), files, func(part: float): _progress(part * 0.2))
		_light_circuit()
		_race_root = Node3D.new()
		add_child(_race_root)
		world = _race_root
		track = Track.new()
		_race_root.add_child(track)
		track.half_width = circuit.get("half_width", Track.HALF_WIDTH)
		track.wall_at = circuit.get("wall", Track.WALL)
		track.build_line(Circuits.points(circuit))
		_progress(0.3)
		await get_tree().process_frame
		await Scenery.build(track, circuit)
		_progress(0.85)
		var cars := Node3D.new()
		_race_root.add_child(cars)
		race = Race.new()
		race.setup(cars, track, car_model, career.colours(), circuit.grip, circuit.wet)
		race.radio.connect(_on_radio)
		race.light.connect(func(n: int): sound.one_shot("beep" if n > 0 else "go", -4.0))
		var effects := Effects.new()
		_race_root.add_child(effects)
		effects.setup(race, circuit.wet)
		sound.attach_rivals(race.cars)
		rain = null
		if circuit.wet > 0.0:
			rain = _make_rain()
			_race_root.add_child(rain)
		_race_root.set_meta("track", track)
		_race_root.set_meta("race", race)
		_race_root.set_meta("rain", rain)
		_race_key = key
	race.difficulty = difficulty
	race.laps = _laps_for(circuit)
	race.brake_assist = brake_assist
	race.traction_assist = traction_assist
	race.reset()
	career.apply(race.player)
	hud.race = race
	hud.build_map()
	_apply_graphics()
	_progress(1.0)

func _make_rain() -> CPUParticles3D:
	var drop := QuadMesh.new()
	drop.size = Vector2(0.008, 0.45)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.7, 0.78, 0.95, 0.22)
	material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	drop.material = material
	var fall := CPUParticles3D.new()
	fall.mesh = drop
	fall.amount = 900
	fall.lifetime = 0.55
	fall.preprocess = 0.6
	fall.local_coords = false
	fall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fall.emission_box_extents = Vector3(18, 1, 18)
	fall.direction = Vector3(0, -1, 0)
	fall.spread = 3.0
	fall.gravity = Vector3(0, -10, 0)
	fall.initial_velocity_min = 13.0
	fall.initial_velocity_max = 16.0
	return fall

# MARK: menu building blocks

func _button(text: String, action: Callable, primary := false, width := 340.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 54)
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 23)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.0, 0.52, 0.78, 0.94) if primary else Color(0.03, 0.05, 0.1, 0.86)
	box.set_corner_radius_all(8)
	box.border_width_left = 5
	box.border_color = Color(0.0, 0.85, 1.0)
	for key: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(key, box)
	b.pressed.connect(func():
		sound.one_shot("beep", -16.0)
		action.call())
	return b

func _label(text: String, size_px: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

## A fresh column of controls. side: 0 left of the screen, 1 centre, 2 bottom.
func _panel(side := 0) -> VBoxContainer:
	_close_menu()
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(menu)
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if side == 0:
		holder.anchor_right = 0.4
	elif side == 2:
		holder.anchor_top = 0.6
	menu.add_child(holder)
	# smoked glass behind the words so they read over any scene
	var glass := PanelContainer.new()
	var smoke := StyleBoxFlat.new()
	smoke.bg_color = Color(0.01, 0.015, 0.035, 0.66)
	smoke.set_corner_radius_all(14)
	smoke.set_content_margin_all(14)
	glass.add_theme_stylebox_override("panel", smoke)
	holder.add_child(glass)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	glass.add_child(column)
	return column

func _close_menu() -> void:
	if menu:
		menu.queue_free()
		menu = null

# MARK: hub screens

func _show_hub() -> void:
	state = State.HUB
	shot_view = "hub"
	hud.visible = false
	var column := _panel()
	column.add_child(_label("FORMULA 1", 56))
	column.add_child(_label(career.team_name, 22, Color(0.4, 0.85, 1.0)))
	column.add_child(_button("المسيرة", _show_career, true))
	column.add_child(_button("سباق سريع", _show_quick))
	column.add_child(_button("الكراج", _show_garage))
	column.add_child(_button("الأغاني", _show_music))
	column.add_child(_button("الفريق", _show_team))
	column.add_child(_button("الإعدادات", _show_settings))
	if career.titles > 0:
		column.add_child(_label("ألقاب الموسم: %d" % career.titles, 19, Color(1.0, 0.85, 0.25)))

func _show_career() -> void:
	shot_view = "hub"
	var column := _panel()
	column.add_child(_label("المسيرة", 36))
	column.add_child(_label("الرصيد: %d" % career.money, 21, Color(1.0, 0.85, 0.25)))
	var table := career.standings()
	for k in table.size():
		var mine: bool = table[k][0] == "أنت"
		column.add_child(_label("%d.  %s  —  %d نقطة" % [k + 1, career.team_name if mine else table[k][0], table[k][1]], 16,
			Color(0.4, 0.85, 1.0) if mine else Color(0.85, 0.87, 0.92)))
	if career.season_over():
		column.add_child(_button("موسم جديد", func():
			career.new_season()
			_show_career(), true))
	else:
		var next: Dictionary = Circuits.LIST[career.round_index]
		column.add_child(_button("الجولة %d: %s" % [career.round_index + 1, next.name], func(): _brief(next, true), true))
	column.add_child(_button("رجوع", _show_hub))

func _show_quick() -> void:
	var column := _panel()
	column.add_child(_label("سباق سريع", 36))
	var grid := GridContainer.new()
	grid.columns = 2
	for entry: Dictionary in Circuits.LIST:
		grid.add_child(_button("%s — %.1f كم" % [entry.name, _lap_length(entry) / 1000.0], func(): _brief(entry, false), entry.get("city", false), 330.0))
	column.add_child(grid)
	column.add_child(_button("رجوع", _show_hub))

func _lap_length(entry: Dictionary) -> int:
	var points := Circuits.points(entry)
	var total := 0.0
	for k in points.size():
		total += (points[k] as Vector2).distance_to(points[(k + 1) % points.size()])
	return int(round(total / 10.0)) * 10

func _show_garage() -> void:
	shot_view = "garage"
	var column := _panel()
	column.add_child(_label("الكراج", 36))
	column.add_child(_label("الرصيد: %d" % career.money, 21, Color(1.0, 0.85, 0.25)))
	for part: String in Career.PARTS:
		var level: int = career.levels[part]
		var full := level >= Career.MAX_LEVEL
		var text := "%s   %d/%d   %s" % [Career.PARTS[part], level, Career.MAX_LEVEL,
			"مكتمل" if full else str(career.price(part))]
		var b := _button(text, func():
			if career.upgrade(part):
				sound.say("upgraded", true)
				_show_garage())
		b.disabled = full or career.money < career.price(part)
		column.add_child(b)
	column.add_child(_button("اللون: " + career.colours()[0], func():
		career.livery = (career.livery + 1) % Career.LIVERIES.size()
		career.save()
		_enter_garage()
		_show_garage()))
	column.add_child(_button("رجوع", _show_hub))

func _setting(column: VBoxContainer, text: String, change: Callable) -> void:
	column.add_child(_button(text, func():
		change.call()
		_save_settings()
		_apply_settings()
		_show_settings(), false, 330.0))

func _show_settings() -> void:
	var column := _panel(1)
	column.add_child(_label("الإعدادات", 34))
	var grid := GridContainer.new()
	grid.columns = 2
	column.add_child(grid)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	grid.add_child(left)
	grid.add_child(right)
	_setting(left, "الرسوم: " + GRAPHICS[graphics], func(): graphics = (graphics + 1) % 3)
	_setting(left, "الإطارات بالثانية: %d" % fps_cap, func(): fps_cap = 30 if fps_cap == 60 else 60)
	_setting(left, "حساسية المقود: " + ["هادئة", "عادية", "حادة"][steering], func(): steering = (steering + 1) % 3)
	_setting(left, "الصعوبة: " + LEVELS[difficulty], func(): difficulty = (difficulty + 1) % 3)
	_setting(left, "اللفات: %d" % laps, func(): laps = 5 if laps == 3 else (10 if laps == 5 else 3))
	_setting(right, "مساعد الفرامل: " + ("يشتغل" if brake_assist else "مطفي"), func(): brake_assist = not brake_assist)
	_setting(right, "مساعد الجر: " + ("يشتغل" if traction_assist else "مطفي"), func(): traction_assist = not traction_assist)
	_setting(right, "اهتزاز الكاميرا: " + ("يشتغل" if camera_shake else "مطفي"), func(): camera_shake = not camera_shake)
	_setting(right, "المؤثرات: %d%%" % int(LOUDNESS[effects_level] * 100), func(): effects_level = (effects_level + 1) % 4)
	_setting(right, "صوت الشخصيات: %d%%" % int(LOUDNESS[voice_level] * 100), func(): voice_level = (voice_level + 1) % 4)
	_setting(right, "صوت الأغاني: %d%%" % int(LOUDNESS[music_level] * 100), func(): music_level = (music_level + 1) % 4)
	column.add_child(_button("رجوع", _show_hub))
	column.add_child(_label("Maps © OpenStreetMap contributors (ODbL) • Buildings: Microsoft / Overture Maps", 13, Color(0.6, 0.65, 0.7)))

func _apply_settings() -> void:
	Engine.max_fps = fps_cap
	hud.steer_range = [150.0, 110.0, 75.0][steering]
	Sound.set_level("Voice", LOUDNESS[voice_level])
	Sound.set_level("Effects", LOUDNESS[effects_level])
	music.set_volume(LOUDNESS[music_level])
	_apply_graphics()

## Three presets that differ where the eye can tell: sharpness, edges,
## shadows, glow and how far the city is drawn.
func _apply_graphics() -> void:
	var view_port := get_viewport()
	# never fewer than 1080 lines (1920 x 1080 held sideways), whatever the preset
	var screen := get_window().size
	var floor_scale := 1080.0 / maxf(mini(screen.x, screen.y), 1.0)
	view_port.scaling_3d_scale = minf(maxf([0.62, 0.82, 1.0][graphics], floor_scale), 1.0)
	view_port.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][graphics]
	sun.shadow_enabled = graphics > 0
	sun.directional_shadow_max_distance = [60.0, 90.0, 190.0][graphics]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if graphics == 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][graphics], true)
	environment.glow_enabled = graphics > 0
	camera.far = [1100.0, 1700.0, 2600.0][graphics]
	if _race_root:
		_reach(_race_root, [0.55, 0.85, 1.35][graphics])

func _reach(node: Node, factor: float) -> void:
	if node is GeometryInstance3D and node.visibility_range_end > 0.0:
		if not node.has_meta("reach"):
			node.set_meta("reach", node.visibility_range_end)
		node.visibility_range_end = node.get_meta("reach") * factor
	for child in node.get_children():
		_reach(child, factor)

# MARK: music and team

func _show_music() -> void:
	shot_view = "garage"
	var column := _panel(1)
	column.add_child(_label("الأغاني", 34))
	if music.tracks.is_empty():
		var help := _label("ماكو أغاني بعد.\nافتح تطبيق «الملفات» ← على الآيفون ← Formula 1 ← Music\nوخلي أغانيك هناك (mp3 أو ogg أو wav) وبعدين اضغط «تحديث».", 19)
		column.add_child(help)
	else:
		column.add_child(_label(("الآن:  " if music.playing else "متوقف:  ") + music.title(), 22, Color(0.4, 0.85, 1.0)))
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(720, 170)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		for k in music.tracks.size():
			list.add_child(_button(music.tracks[k].get_file().get_basename(), func():
				music.play(k)
				_show_music(), k == music.index and music.playing, 700.0))
		column.add_child(scroll)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(_button("السابقة", func():
			music.previous()
			_show_music(), false, 150.0))
		row.add_child(_button("إيقاف" if music.playing else "تشغيل", func():
			if music.playing:
				music.stop()
			else:
				music.play()
			_show_music(), true, 150.0))
		row.add_child(_button("التالية", func():
			music.play(music.index + 1)
			_show_music(), false, 150.0))
		column.add_child(row)
	var options := HBoxContainer.new()
	options.alignment = BoxContainer.ALIGNMENT_CENTER
	if Music.has_picker():
		options.add_child(_button("أضف أغاني", func(): music.pick(), true, 200.0))
	options.add_child(_button("تحديث", func():
		music.scan()
		_show_music(), false, 150.0))
	options.add_child(_button("عشوائي: " + ("نعم" if music.shuffle else "لا"), func():
		music.shuffle = not music.shuffle
		_show_music(), false, 180.0))
	options.add_child(_button("بالسباق: " + ("نعم" if music.in_race else "لا"), func():
		music.in_race = not music.in_race
		_save_settings()
		_show_music(), false, 180.0))
	column.add_child(options)
	column.add_child(_button("رجوع", _show_hub))

func _show_team() -> void:
	shot_view = "garage"
	var column := _panel()
	column.add_child(_label("الفريق", 34))
	column.add_child(_label("اختار فريقك", 18))
	for k in Career.LIVERIES.size():
		column.add_child(_button(Career.TEAMS[k] + " — " + Career.LIVERIES[k][0], func():
			career.livery = k
			career.team_name = Career.TEAMS[k]
			career.save()
			_enter_garage()
			_show_team(), k == career.livery))
	column.add_child(_label("أو اكتب اسم فريقك", 18))
	var field := LineEdit.new()
	field.text = career.team_name
	field.max_length = 28
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.custom_minimum_size = Vector2(340, 50)
	field.add_theme_font_override("font", font)
	field.add_theme_font_size_override("font_size", 22)
	column.add_child(field)
	column.add_child(_button("احفظ الاسم", func():
		if field.text.strip_edges() != "":
			career.team_name = field.text.strip_edges()
			career.save()
			_enter_garage()
		_show_team(), true))
	column.add_child(_button("رجوع", _show_hub))

# MARK: race weekend

func _brief(entry: Dictionary, counts: bool) -> void:
	circuit = entry
	career_round = counts
	state = State.BRIEFING
	shot_view = "boss"
	var line: String = "brief_" + entry.id
	sound.say(line, true)
	var column := _panel(2)
	column.add_child(_label(entry.subtitle, 27, Color(1.0, 0.85, 0.25)))
	column.add_child(_label(Sound.speaker(line), 17, Color(0.4, 0.85, 1.0)))
	var words := _label(Sound.text(line), 20)
	words.custom_minimum_size = Vector2(900, 0)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(words)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.add_child(_button("يلا للحلبة", _start, true, 300.0))
	row.add_child(_button("رجوع", func():
		sound.hush()
		_show_hub(), false, 200.0))
	column.add_child(row)

func _start() -> void:
	state = State.LOADING
	hud.visible = false
	sound.hush()
	_show_loading("جاري تجهيز %s…" % circuit.name)
	# let the picture reach the screen before the work starts
	await get_tree().process_frame
	await get_tree().process_frame
	await _enter_circuit()
	_cam_pos = race.player.position - race.player.forward() * 6.5 + Vector3(0, 2.2, 0)
	view = 0
	_follow(0.1)
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_loading()
	_close_menu()
	hud.reset_touch()
	hud.visible = true
	hud.message_time = 0.0
	_results_delay = 0.0
	state = State.RACE
	sound.ambience("crowd", 0.0 if circuit.get("city", false) else 0.3)
	if circuit.wet > 0.0:
		sound.ambience("rain", 0.4)
	sound.say("grid")
	hud.show_message(Sound.subtitle("grid"), 4.0)

func _pause() -> void:
	if state != State.RACE:
		return
	state = State.PAUSED
	hud.visible = false
	sound.stop_all()
	sound.silence_world()
	sound.hush()
	var column := _panel(1)
	column.add_child(_label("توقف مؤقت", 40))
	column.add_child(_button("استمرار", func():
		_close_menu()
		hud.reset_touch()
		hud.visible = true
		sound.ambience("crowd", 0.0 if circuit.get("city", false) else 0.3)
		if circuit.wet > 0.0:
			sound.ambience("rain", 0.4)
		state = State.RACE, true))
	column.add_child(_button("إعادة السباق", _start))
	column.add_child(_button("الرجوع للكراج", _leave))

func _leave() -> void:
	_enter_garage()
	_show_hub()

func _show_podium() -> void:
	state = State.PODIUM
	hud.visible = false
	sound.stop_all()
	var order := race.order.duplicate()
	var place := order.find(race.player) + 1
	if career_round:
		career.record(order, race.player)
	# clear the straight for the ceremony
	for car in race.cars:
		car.visible = car == race.player
	race.player.place(42.0, -minf(4.6, track.half_width - 1.4))
	race.player.animate(0.016)
	podium = Podium.build(track, order)
	sound.clip("cheer", -3.0)
	sound.hush()
	sound.say("winner" if place == 1 else "podium")
	var over := career_round and career.season_over()
	if over:
		sound.say("champion" if career.standings()[0][0] == race.player.driver else "season_over")
	var column := _panel()
	column.add_child(_label("فزت بالسباق!" if place == 1 else "المركز %d" % place, 40, Color(1.0, 0.85, 0.2)))
	if career_round:
		column.add_child(_label("+%d نقطة    +%d رصيد" % [Career.POINTS[place - 1], Career.PRIZES[place - 1]], 20, Color(0.5, 1.0, 0.65)))
	for k in order.size():
		var car: Car = order[k]
		var time_text := Hud.clock(car.finish_time) if car.finished else "بعده بالحلبة"
		column.add_child(_label("%d.  %s  —  %s" % [k + 1, career.team_name if car == race.player else car.driver, time_text], 17, Color(0.4, 0.85, 1.0) if car == race.player else Color.WHITE))
	column.add_child(_button("متابعة", func():
		_enter_garage()
		if career_round:
			_show_career()
		else:
			_show_hub(), true))

func _on_radio(id: String) -> void:
	hud.show_message(Sound.subtitle(id))
	sound.say(id)

# MARK: frame

func _physics_process(delta: float) -> void:
	_clock += delta
	match state:
		State.RACE:
			var car := race.player
			# gentle around the middle, so a resting thumb does not wander
			car.steer = hud.steer * (0.7 + 0.3 * absf(hud.steer))
			car.throttle = 1.0 if hud.throttle else 0.0
			car.brake = 1.0 if hud.brake else 0.0
			_read_keys(car)
			race.step(delta, _shots != "")
			sound.update(car, race.started, delta)
			if car.finished:
				if _results_delay == 0.0:
					hud.show_message("خط النهاية!", 3.0)
				_results_delay += delta
				if _results_delay > 1.2:
					_show_podium()
			_follow(delta)
		State.PODIUM:
			_look_at_podium()
		State.HUB, State.BRIEFING:
			_look_around_garage()
	if rain:
		rain.position = camera.position + Vector3(0, 7, 0) - camera.global_transform.basis.z * 9.0

func _read_keys(car: Car) -> void:
	var pad := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	if absf(pad) > 0.08:
		car.steer = pad
	car.throttle = maxf(car.throttle, maxf(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT), Input.get_action_strength("ui_up")))
	car.brake = maxf(car.brake, maxf(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT), Input.get_action_strength("ui_down")))
	var keys := Input.get_axis("ui_left", "ui_right")
	if keys != 0.0:
		car.steer = keys

## Looks at a point while keeping it to the right of the menu.
func _aim(from: Vector3, at: Vector3, fov: float, shift: float) -> void:
	camera.position = from
	camera.fov = fov
	var side := (at - from).normalized().cross(Vector3.UP).normalized()
	camera.look_at(at - side * shift)

func _look_around_garage() -> void:
	if shot_view == "boss" and garage.boss:
		var man := garage.boss
		var front := Vector3(sin(man.rotation.y), 0, cos(man.rotation.y))
		var drift := sin(_clock * 0.3) * 0.12
		_aim(man.position + front * 2.7 + Vector3(drift, 1.5, 0), man.position + Vector3(0, 1.02, 0), 40.0, 0.0)
		return
	var close := shot_view == "garage"
	var a := (0.62 if close else 0.42) + sin(_clock * 0.12) * (0.3 if close else 0.45)
	var reach := 5.4 if close else 7.0
	_aim(Vector3(sin(a) * reach, 1.55 if close else 1.85, cos(a) * reach), Vector3(0, 0.7, 0), 50.0, 1.75)

func _look_at_podium() -> void:
	var forward := Vector3(sin(podium.rotation.y), 0, cos(podium.rotation.y))
	var sway := sin(_clock * 0.25) * 0.7
	var side := Vector3(-forward.z, 0, forward.x)
	_aim(podium.position + forward * 6.0 + side * sway + Vector3(0, 2.0, 0), podium.position + Vector3(0, 1.75, 0), 46.0, 1.55)

func _follow(delta: float) -> void:
	var car := race.player
	var f := car.forward()
	var v := absf(car.speed)
	_trauma = maxf(_trauma - delta * 1.4, minf(car.impact, 1.0))
	var rough := 0.012 if car.off_track and v > 5.0 else (0.007 if car.on_kerb and v > 5.0 else 0.0)
	var shake := _trauma * _trauma * 0.16 + rough + v * v * 0.0000009
	var t := Time.get_ticks_msec() * 0.001
	var jitter := Vector3(sin(t * 47.0) + sin(t * 71.0), sin(t * 59.0) + sin(t * 37.0), sin(t * 29.0)) * 0.5 * shake
	if not camera_shake:
		jitter = Vector3.ZERO
	if view == 1:
		camera.position = car.position - f * 0.28 + Vector3(0, 1.08, 0) + jitter * 0.4
		camera.look_at(car.position + f * 14.0 + Vector3(0, 0.55, 0))
		camera.fov = lerpf(72.0, 86.0, v / 100.0)
		return
	var back := 6.3 if view == 0 else 10.5
	var height := 2.05 if view == 0 else 4.2
	var wanted := car.position - f * back + Vector3(0, height, 0)
	# follow tightly along the car and softly sideways
	_cam_pos = _cam_pos.lerp(wanted, clampf(delta * 9.0, 0.0, 1.0))
	var offset := _cam_pos - car.position
	offset -= f * (offset.dot(f) + back)
	camera.position = car.position - f * back + Vector3(offset.x, height, offset.z) + jitter
	# look a little into the corner, as the driver does
	_lean = lerpf(_lean, car.steer, 1.0 - exp(-4.0 * delta))
	var right := f.cross(Vector3.UP)
	camera.look_at(car.position + f * 5.0 + right * _lean * 1.1 + Vector3(0, 0.75, 0))
	camera.fov = lerpf(62.0, 80.0, v / 100.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _shots == "":
		_pause()

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") != OK:
		return
	difficulty = cfg.get_value("race", "difficulty", 1)
	laps = cfg.get_value("race", "laps", 3)
	brake_assist = cfg.get_value("race", "brake_assist", true)
	traction_assist = cfg.get_value("race", "traction_assist", true)
	graphics = cfg.get_value("video", "graphics", 2)
	camera_shake = cfg.get_value("video", "shake", true)
	fps_cap = cfg.get_value("video", "fps", 60)
	steering = cfg.get_value("race", "steering", 1)
	voice_level = cfg.get_value("audio", "voice", 0)
	effects_level = cfg.get_value("audio", "effects", 0)
	music_level = cfg.get_value("audio", "music", 0)
	music.in_race = cfg.get_value("audio", "music_in_race", false)

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("race", "difficulty", difficulty)
	cfg.set_value("race", "laps", laps)
	cfg.set_value("race", "brake_assist", brake_assist)
	cfg.set_value("race", "traction_assist", traction_assist)
	cfg.set_value("video", "graphics", graphics)
	cfg.set_value("video", "shake", camera_shake)
	cfg.set_value("video", "fps", fps_cap)
	cfg.set_value("race", "steering", steering)
	cfg.set_value("audio", "voice", voice_level)
	cfg.set_value("audio", "effects", effects_level)
	cfg.set_value("audio", "music", music_level)
	cfg.set_value("audio", "music_in_race", music.in_race)
	cfg.save("user://settings.cfg")

# MARK: automated checks

## Runs a whole race on every circuit without rendering and prints what happened.
func _simulate() -> void:
	for entry: Dictionary in Circuits.LIST:
		var line := Track.new()
		add_child(line)
		line.half_width = entry.get("half_width", Track.HALF_WIDTH)
		line.wall_at = entry.get("wall", Track.WALL)
		line.build_line(Circuits.points(entry))
		var cars := Node3D.new()
		add_child(cars)
		var test := Race.new()
		test.difficulty = 1
		test.laps = 1 if entry.get("city", false) else 3
		test.setup(cars, line, car_model, [], entry.grip, entry.wet)
		var dt := 1.0 / 60.0
		var off := {}
		var hits := {}
		var top := 0.0
		while test.time < 900.0:
			test.step(dt, true)
			for car in test.cars:
				if car.off_track:
					off[car.driver] = off.get(car.driver, 0.0) + dt
				if car.impact > 0.5:
					hits[car.driver] = hits.get(car.driver, 0.0) + dt
				top = maxf(top, car.speed * 3.6)
			if test.cars.all(func(c: Car) -> bool: return c.finished):
				break
		print("SIM %s track length %.0f m, top speed %.0f km/h" % [entry.id, line.length, top])
		for car in test.order:
			print("SIM %s finished=%s time=%.2f best=%.2f off=%.1f hit=%.1f" % [car.driver, car.finished, car.finish_time, car.best_lap, off.get(car.driver, 0.0), hits.get(car.driver, 0.0)])
		cars.free()
		line.free()
	get_tree().quit()

## Draws only while a picture is wanted, so slow software rendering keeps up.
func _shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for k in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name])
	RenderingServer.render_loop_enabled = false
	printerr("shot %s at %d ms" % [name, Time.get_ticks_msec()])

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout

## Where along the lap the circuit passes closest to a point.
func _nearest_s(at: Vector3) -> float:
	return track.locate(at, -1).index * track.step

func _capture() -> void:
	RenderingServer.render_loop_enabled = false
	await _wait(1.5)
	await _shot("01-hub")
	career.money = 2000
	_show_garage()
	await _wait(1.0)
	await _shot("02-garage")
	_show_settings()
	await _wait(0.5)
	await _shot("03-settings")
	_brief(Circuits.LIST[0], true)
	await _wait(1.0)
	await _shot("04-briefing")
	await _start()
	await _wait(3.0)
	await _shot("05-grid")
	await _wait(14.0)
	await _shot("06-adhamiya")
	view = 1
	await _wait(3.0)
	await _shot("07-cockpit")
	view = 0
	for mark: Array in City.data(circuit).landmarks:
		var s := _nearest_s(Vector3(mark[1], 0, mark[2]))
		race.player.place(s - 60.0, 0.0)
		race.player.speed = 30.0
		_cam_pos = race.player.position
		await _wait(1.0)
		await _shot("08-near-%s" % mark[0])
	# the bridge and two views from above, to compare with the map
	for k in track.count:
		if track.pos[k].distance_to(Vector3(-46, 0, 155)) < 60.0:
			race.player.place(k * track.step - 120.0, 0.0)
			_cam_pos = race.player.position
			await _wait(1.0)
			await _shot("09-bridge")
			break
	state = State.LOADING
	hud.visible = false
	for spot: Array in [["10-air-start", track.pos[0], 190.0], ["11-air-shrine", Vector3(City.data(circuit).landmarks[0][1], 0, City.data(circuit).landmarks[0][2]), 230.0]]:
		var at: Vector3 = spot[1]
		camera.fov = 60.0
		camera.position = at + Vector3(0, spot[2], spot[2] * 0.8)
		camera.look_at(at)
		await _shot(spot[0])
	state = State.RACE
	hud.visible = true
	_show_podium()
	await _wait(2.0)
	await _shot("12-podium")
	var number := 13
	for k in range(1, Circuits.LIST.size()):
		circuit = Circuits.LIST[k]
		career_round = false
		await _start()
		await _wait(12.0)
		await _shot("%02d-%s" % [number, circuit.id])
		number += 1
		if circuit.get("city", false):
			state = State.LOADING
			var at := track.pos[track.count / 3]
			camera.position = at + Vector3(0, 190, 150)
			camera.look_at(at)
			await _shot("%02d-%s-air" % [number, circuit.id])
			number += 1
			state = State.RACE
	_leave()
	await _wait(0.5)
	get_tree().quit()
