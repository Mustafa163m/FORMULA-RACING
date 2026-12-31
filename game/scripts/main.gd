extends Node3D
## Runs the team hub, the season, the race weekends and the camera.

enum State { HUB, BRIEFING, RACE, PAUSED, PODIUM, LOADING, FINISH }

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
var podium: Podium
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
var haptics := true
var speed_blur := true
var _effects: Effects
var _flight := FlightLog.new()
var _told := -1 # last tenth of a load written down
var records: Dictionary = {} # circuit id -> fastest lap ever driven
var _new_record := 0.0
var _buzz_wait := 0.0
var _percent: Label
var music := Music.new()
var _music_screen: Control
var _music_note := ""
var voice_level := 0
var effects_level := 0
var music_level := 0

var _clock := 0.0
var _cam_pos := Vector3.ZERO
var _shots := ""
var _finish_clock := 0.0 # seconds since the player took the flag
var _finish_order: Array[Car] = []
var _still := false # the next menu is the same screen again: no entrance
var wipe: Wipe
var _garage_root: Node3D
var _garage_key := ""
var _gaze := Vector3(0, 0.7, 0)
var _orbit := 0.0 # how far the player has walked round the car in the garage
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
	if "--load" in args:
		set_physics_process(false)
		_load_check()
		return
	if _shots == "":
		_load_settings()
		career.load_file()
	_build_environment()
	add_child(camera)
	camera.current = true
	add_child(sound)
	add_child(music)
	music.arrived.connect(_songs_arrived)
	add_child(layer)
	layer.add_child(hud)
	hud.font = font
	hud.visible = false
	hud.pause_pressed.connect(_pause)
	hud.camera_pressed.connect(func(): view = (view + 1) % 3)
	var curtain := CanvasLayer.new()
	curtain.layer = 10
	add_child(curtain)
	wipe = Wipe.new()
	wipe.font = font
	curtain.add_child(wipe)
	_apply_settings()
	_boot()

## Everything small is read once here, behind a picture and a progress bar.
func _boot() -> void:
	state = State.LOADING
	_show_loading("جاري تشغيل اللعبة…")
	await get_tree().process_frame
	var files := PackedStringArray()
	for folder: String in ["res://assets/audio", "res://assets/sfx", "res://assets/voice"]:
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
	_percent = _label("0%", 18, MenuStyle.GOLD)
	column.add_child(_percent)
	var tips: Array[String] = ["اضغط البريك قبل المنعطف مو بنصه", "الرصيف الأصفر والأسود يزحّلك إذا دخلت عليه بقوة",
		"تگدر تسحب إبهامك بين البنزين والبريك بدون ما ترفعه", "طوّر البريك بالكراج قبل حلبات الشوارع",
		"اللفة الحقيقية بالأعظمية حوالي 17 كيلومتر", "اضغط زر الكاميرا وسوق من داخل السيارة"]
	column.add_child(_label(tips.pick_random(), 16, Color(0.75, 0.82, 0.95)))
	var tyre := Control.new()
	tyre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tyre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tyre.draw.connect(func():
		var c := Vector2(tyre.size.x - 70.0, tyre.size.y - 64.0)
		var spin := Time.get_ticks_msec() * 0.008
		tyre.draw_circle(c, 30.0, Color(0.02, 0.02, 0.025))
		tyre.draw_arc(c, 22.0, 0.0, TAU, 32, MenuStyle.RED, 3.0, true)
		for k in 5:
			tyre.draw_line(c, c + Vector2.from_angle(spin + k * TAU / 5.0) * 18.0, Color(0.85, 0.87, 0.92), 3.5, true)
		tyre.draw_circle(c, 5.0, Color.WHITE))
	_loading.add_child(tyre)
	if _shots == "":
		tyre.ready.connect(func():
			tyre.create_tween().set_loops().tween_callback(tyre.queue_redraw).set_delay(0.033))

func _progress(part: float) -> void:
	# one line in the black box for every tenth of the way
	if int(part * 10.0) > _told:
		_told = int(part * 10.0)
		_flight.note("load %d%%" % int(part * 100.0))
	if _bar:
		_bar.value = part
		_percent.text = "%d%%" % int(clampf(part, 0.0, 1.0) * 100.0)

func _hide_loading() -> void:
	if _loading:
		var old := _loading
		_loading = null
		_bar = null
		_percent = null
		if _shots != "" or not _booted:
			old.queue_free()
		else:
			# the race fades up out of the loading picture
			old.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var fade := old.create_tween()
			fade.tween_property(old, "modulate:a", 0.0, 0.45)
			fade.tween_callback(old.queue_free)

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
	_drop_podium()
	_free_circuit()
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
		garage.build(car_model, career.colours(), career.team_name, career.titles)
		_garage_key = key
	elif _garage_root:
		garage.welcome()
	_garage_root.visible = true
	world = _garage_root
	shot_view = "hub"

## A phone cannot hold a district of Baghdad and the garage at the same time:
## everything that belongs to the circuit goes, down to its pictures.
func _free_circuit() -> void:
	if _race_root == null:
		return
	sound.attach_rivals([] as Array[Car])
	_race_root.free()
	_race_root = null
	_race_key = ""
	race = null
	track = null
	_skies.clear()
	for folder: String in ["res://assets/textures", "res://assets/props"]:
		Assets.release(folder)

func _free_garage() -> void:
	if _garage_root == null:
		return
	_garage_root.free()
	_garage_root = null
	garage = null
	_garage_key = ""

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
	_free_garage()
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
		_flight.note("clearing the last place")
		_free_circuit()
		# the old place is really gone before the new one is read
		await get_tree().process_frame
		var files := PackedStringArray([_sky_file()])
		for surface: String in ["asphalt_02", "gravel_floor", "concrete_wall_008", circuit.get("ground", "aerial_grass_rock")]:
			for kind: String in ["diff", "nor_gl", "rough"]:
				var file := "res://assets/textures/%s_%s.jpg" % [surface, kind]
				if ResourceLoader.exists(file) and not files.has(file):
					files.append(file)
		await Assets.load_all(get_tree(), files, func(part: float): _progress(part * 0.2))
		_flight.note("textures in")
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
		await Scenery.build(track, circuit, func(part: float): _progress(0.3 + part * 0.55))
		_progress(0.85)
		_flight.note("scenery built")
		var cars := Node3D.new()
		_race_root.add_child(cars)
		race = Race.new()
		race.setup(cars, track, car_model, career.colours(), circuit.grip, circuit.wet)
		race.radio.connect(_on_radio)
		race.light.connect(func(n: int): sound.lamp(n > 0))
		var effects := Effects.new()
		_race_root.add_child(effects)
		effects.setup(race, circuit.wet)
		_race_root.set_meta("effects", effects)
		sound.attach_rivals(race.cars)
		rain = null
		if circuit.wet > 0.0:
			rain = _make_rain()
			_race_root.add_child(rain)
		_race_root.set_meta("track", track)
		_race_root.set_meta("race", race)
		_race_root.set_meta("rain", rain)
		_race_key = key
	_effects = _race_root.get_meta("effects")
	_effects.blur = speed_blur
	race.difficulty = difficulty
	race.laps = _laps_for(circuit)
	race.brake_assist = brake_assist
	race.traction_assist = traction_assist
	race.reset()
	career.apply(race.player)
	hud.race = race
	hud.build_map()
	_flight.note("cars in")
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

func _button(text: String, action: Callable, primary := false, width := 340.0, icon_name := "") -> Button:
	var b := MenuStyle.blank(func(on: Button): MenuStyle.face(on, font, text, primary, icon_name))
	b.custom_minimum_size = Vector2(width, 56)
	b.pressed.connect(func():
		sound.tap()
		action.call())
	_springy(b)
	if primary and _shots == "":
		b.ready.connect(func():
			b.create_tween().set_loops().tween_method(func(v: float):
				b.set_meta("shine", v)
				b.queue_redraw(), 0.0, 1.0, 2.6))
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
func _panel(side := 0, back := Callable()) -> VBoxContainer:
	_new_menu(back)
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# the empty space around a panel must not swallow touches
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if side == 0:
		holder.anchor_right = 0.4
		if back.is_valid():
			holder.offset_left = 76.0
	elif side == 2:
		holder.anchor_top = 0.5
	menu.add_child(holder)
	# smoked glass behind the words so they read over any scene
	var glass := PanelContainer.new()
	var smoke := StyleBoxFlat.new()
	smoke.bg_color = Color(0.015, 0.02, 0.045, 0.78)
	smoke.set_corner_radius_all(4)
	smoke.corner_radius_top_right = 30
	smoke.corner_radius_bottom_left = 30
	smoke.border_width_top = 4
	smoke.border_width_left = 1
	smoke.border_width_right = 1
	smoke.border_width_bottom = 1
	smoke.border_color = MenuStyle.RED
	smoke.shadow_color = Color(0, 0, 0, 0.45)
	smoke.shadow_size = 12
	smoke.set_content_margin_all(16)
	glass.add_theme_stylebox_override("panel", smoke)
	holder.add_child(glass)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	glass.add_child(column)
	return column

func _new_menu(back: Callable) -> void:
	_close_menu()
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(menu)
	Hud.fit_safe_area(menu)
	if back.is_valid():
		var button := _back_button(back)
		menu.add_child(button)
		# Touches go to whatever was added last, not to what is drawn on top:
		# once the screen is built the arrow has to be the last child.
		button.move_to_front.call_deferred()
	if not _still:
		_enter(menu)
	_still = false

## A screen arrives from the side while it fades up.
func _enter(screen: Control) -> void:
	screen.modulate.a = 0.0
	var home := screen.position.x
	screen.position.x = home - 60.0
	var tween := screen.create_tween().set_parallel()
	tween.tween_property(screen, "modulate:a", 1.0, 0.26)
	tween.tween_property(screen, "position:x", home, 0.36).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_cascade.call_deferred(screen)

func _cascade(screen: Control) -> void:
	if not is_instance_valid(screen):
		return
	var k := 0
	for b: Button in screen.find_children("*", "Button", true, false):
		var whole := b.modulate.a
		b.modulate.a = 0.0
		b.pivot_offset = b.size / 2.0
		b.scale = Vector2(0.82, 0.82)
		var tween := b.create_tween().set_parallel()
		tween.tween_property(b, "modulate:a", whole, 0.22).set_delay(0.08 + k * 0.045)
		tween.tween_property(b, "scale", Vector2.ONE, 0.4).set_delay(0.08 + k * 0.045).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		k += 1

static func _springy(b: Button) -> void:
	b.button_down.connect(func():
		b.pivot_offset = b.size / 2.0
		b.create_tween().tween_property(b, "scale", Vector2(0.94, 0.94), 0.07))
	b.button_up.connect(func():
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))

## A round arrow in the top corner, drawn so no font has to supply it.
func _back_button(back: Callable) -> Button:
	var b := Button.new()
	b.position = Vector2(14, 12)
	b.size = Vector2(68, 68)
	b.z_index = 1
	for key: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(key, StyleBoxEmpty.new())
	b.draw.connect(func():
		var c := b.size / 2.0
		var hex := PackedVector2Array()
		var under := PackedVector2Array()
		for k in 6:
			var corner := Vector2.from_angle(k * TAU / 6.0) * 33.0
			hex.append(c + corner)
			under.append(c + corner + Vector2(0, 4))
		b.draw_colored_polygon(under, Color(0, 0, 0, 0.4))
		MenuStyle.shaded(b, hex, MenuStyle.RED, MenuStyle.DEEP_RED)
		MenuStyle.outline(b, hex, Color.WHITE, 2.0)
		b.draw_polyline(PackedVector2Array([c + Vector2(-1, -12), c + Vector2(-13, 0), c + Vector2(-1, 12)]), Color.WHITE, 5.0, true)
		b.draw_line(c + Vector2(-12, 0), c + Vector2(14, 0), Color.WHITE, 5.0, true))
	b.pressed.connect(func():
		sound.tap()
		back.call())
	return b

func _close_menu() -> void:
	if menu:
		menu.queue_free()
		menu = null

# MARK: hub screens

func _show_hub() -> void:
	_flight.note("menu")
	state = State.HUB
	shot_view = "hub"
	hud.visible = false
	var column := _panel()
	column.add_child(_label("FORMULA 1", 56))
	column.add_child(_label(career.team_name, 22, Color(0.4, 0.85, 1.0)))
	column.add_child(_button("المسيرة", _show_career, true, 360.0, "trophy"))
	column.add_child(_button("سباق سريع", _show_quick, false, 360.0, "flag"))
	column.add_child(_button("الكراج", _show_garage, false, 360.0, "wrench"))
	column.add_child(_button("الأغاني", _show_music, false, 360.0, "music"))
	column.add_child(_button("الفريق", _show_team, false, 360.0, "team"))
	column.add_child(_button("الإعدادات", _show_settings, false, 360.0, "gear"))
	if career.titles > 0:
		column.add_child(_label("ألقاب الموسم: %d" % career.titles, 19, Color(1.0, 0.85, 0.25)))

func _show_career() -> void:
	# also reached straight from the podium, which is gone by now
	state = State.HUB
	shot_view = "hub"
	var column := _panel(1, _show_hub)
	column.add_child(_label("المسيرة", 34))
	column.add_child(_label("الرصيد: %d" % career.money, 19, MenuStyle.GOLD))
	var both := HBoxContainer.new()
	both.add_theme_constant_override("separation", 18)
	column.add_child(both)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	both.add_child(list)
	var table := career.standings()
	for k in table.size():
		var mine: bool = table[k][0] == Race.TEAMS[0][0]
		var colour: Color = career.colours()[1]
		for team in range(1, Race.TEAMS.size()):
			if Race.TEAMS[team][0] == table[k][0]:
				colour = Race.TEAMS[team][1]
		list.add_child(_standing(k, career.team_name if mine else Race.team_of(table[k][0]), "%d نقطة" % table[k][1], colour, mine, k))
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 10)
	both.add_child(side)
	if career.season_over():
		side.add_child(_label("خلص الموسم", 22))
		side.add_child(_button("موسم جديد", func():
			career.new_season()
			_show_career(), true))
	else:
		var next: Dictionary = Circuits.LIST[career.round_index]
		side.add_child(_label("الجولة %d من %d" % [career.round_index + 1, Circuits.LIST.size()], 19, MenuStyle.CYAN))
		side.add_child(_circuit_card(next, true, Vector2(340, 250)))

func _show_quick() -> void:
	var column := _panel(1, _show_hub)
	column.add_child(_label("سباق سريع", 32))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	for entry: Dictionary in Circuits.LIST:
		grid.add_child(_circuit_card(entry, false, Vector2(262, 196)))
	column.add_child(grid)

## The shape of a circuit with a light running round it.
func _route(entry: Dictionary, size: Vector2) -> Control:
	var map := Control.new()
	map.custom_minimum_size = size
	var points := Circuits.points(entry)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p: Vector2 in points:
		lo = lo.min(p)
		hi = hi.max(p)
	var scale := minf((size.x - 24.0) / maxf(hi.x - lo.x, 1.0), (size.y - 24.0) / maxf(hi.y - lo.y, 1.0))
	var line := PackedVector2Array()
	for p: Vector2 in points:
		line.append((p - (lo + hi) / 2.0) * scale + size / 2.0)
	line.append(line[0])
	var lengths := PackedFloat32Array([0.0])
	for k in range(1, line.size()):
		lengths.append(lengths[k - 1] + line[k].distance_to(line[k - 1]))
	map.draw.connect(func():
		map.draw_polyline(line, Color(0, 0, 0, 0.8), 9.0, true)
		map.draw_polyline(line, MenuStyle.CYAN, 3.5, true)
		var along := fposmod(Time.get_ticks_msec() * 0.00012, 1.0) * lengths[lengths.size() - 1]
		var k := clampi(lengths.bsearch(along), 1, line.size() - 1)
		var here := line[k - 1].lerp(line[k], (along - lengths[k - 1]) / maxf(lengths[k] - lengths[k - 1], 0.001))
		map.draw_circle(here, 9.0, Color(MenuStyle.GOLD, 0.35))
		map.draw_circle(here, 4.5, MenuStyle.GOLD))
	if _shots == "":
		map.ready.connect(func():
			map.create_tween().set_loops().tween_callback(map.queue_redraw).set_delay(0.033))
	return map

## A circuit you can press: its shape drawn, its name and its length.
func _circuit_card(entry: Dictionary, career_race: bool, size: Vector2) -> Button:
	var points := Circuits.points(entry)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p: Vector2 in points:
		lo = lo.min(p)
		hi = hi.max(p)
	var area := Vector2(size.x - 40, size.y - 84)
	var scale := minf(area.x / maxf(hi.x - lo.x, 1.0), area.y / maxf(hi.y - lo.y, 1.0))
	var line := PackedVector2Array()
	for p: Vector2 in points:
		line.append((p - (lo + hi) / 2.0) * scale + Vector2(size.x / 2.0, 14 + area.y / 2.0))
	line.append(line[0])
	var city: bool = entry.get("city", false)
	var accent := MenuStyle.RED if city else MenuStyle.CYAN
	var length := "%.1f كم" % (_lap_length(entry) / 1000.0)
	if records.has(entry.id):
		length += "  •  أسرع لفة %s" % Hud.clock(float(records[entry.id]))
	var b := MenuStyle.blank(func(on: Button):
		var held := on.get_draw_mode() == BaseButton.DRAW_PRESSED
		var shape := MenuStyle.plate(Rect2(Vector2.ZERO, on.size), 0.0, 18.0)
		MenuStyle.shaded(on, shape, Color(0.17, 0.22, 0.36, 0.96) if held else Color(0.1, 0.13, 0.23, 0.95), Color(0.015, 0.02, 0.045, 0.97))
		MenuStyle.outline(on, shape, Color(accent, 0.95 if held or career_race else 0.55), 1.8)
		on.draw_polyline(line, Color(0, 0, 0, 0.8), 9.0, true)
		on.draw_polyline(line, accent, 4.0, true)
		on.draw_polyline(line, Color(1, 1, 1, 0.8), 1.2, true)
		on.draw_circle(line[0], 5.0, Color.WHITE)
		on.draw_circle(line[0], 2.6, Color.BLACK)
		MenuStyle.write(on, font, Vector2(10, on.size.y - 36), entry.name, 19, Color.WHITE, on.size.x - 20)
		MenuStyle.write(on, font, Vector2(10, on.size.y - 12), ("شوارع حقيقية  •  " if city else "") + length, 14, MenuStyle.GOLD, on.size.x - 20))
	b.custom_minimum_size = size
	b.pressed.connect(func():
		sound.tap()
		_brief(entry, career_race))
	_springy(b)
	return b

func _lap_length(entry: Dictionary) -> int:
	var points := Circuits.points(entry)
	var total := 0.0
	for k in points.size():
		total += (points[k] as Vector2).distance_to(points[(k + 1) % points.size()])
	return int(round(total / 10.0)) * 10

func _show_garage() -> void:
	shot_view = "garage"
	_new_menu(_show_hub)
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var screen := GarageMenu.new()
	screen.career = career
	screen.font = font
	menu.add_child(screen)
	menu.move_child(screen, 0)
	screen.build()
	screen.bought.connect(func(part: String):
		if career.upgrade(part):
			sound.clip("upgrade", -3.0)
			sound.say("upgraded", true)
			garage.celebrate(MenuStyle.GOLD)
			_still = true
			_show_garage())
	screen.painted.connect(func(k: int):
		if k == career.livery:
			return
		sound.tap()
		career.livery = k
		career.save()
		_enter_garage()
		garage.celebrate(Career.LIVERIES[k][2])
		_still = true
		_show_garage())

## One row of the settings: its name, and a switch, a level or a choice.
func _setting(column: VBoxContainer, symbol: String, title: String, kind: String, value: Variant, change: Callable) -> void:
	var b := MenuStyle.blank(func(on: Button):
		_paint_setting(on, title, kind, value)
		MenuStyle.icon(on, symbol, Vector2(on.size.x - 38.0, on.size.y / 2.0), MenuStyle.CYAN))
	b.custom_minimum_size = Vector2(372, 58)
	b.pressed.connect(func():
		sound.tap()
		change.call()
		_save_settings()
		_apply_settings()
		_still = true
		_show_settings())
	_springy(b)
	column.add_child(b)

func _paint_setting(on: Button, title: String, kind: String, value: Variant) -> void:
	var held := on.get_draw_mode() == BaseButton.DRAW_PRESSED
	var shape := MenuStyle.plate(Rect2(Vector2.ZERO, on.size), 8.0, 6.0)
	MenuStyle.shaded(on, shape, Color(0.19, 0.23, 0.34) if held else Color(0.11, 0.14, 0.22), Color(0.035, 0.045, 0.085))
	MenuStyle.outline(on, shape, Color(1, 1, 1, 0.14), 1.2)
	on.draw_rect(Rect2(on.size.x - 14, 10, 4, on.size.y - 20), MenuStyle.RED)
	MenuStyle.write(on, font, Vector2(on.size.x - 234, 36), title, 19, Color.WHITE, 176.0, HORIZONTAL_ALIGNMENT_RIGHT)
	match kind:
		"switch":
			var yes: bool = value
			var track := Rect2(20, 16, 70, 27)
			on.draw_colored_polygon(Hud._rounded(track, 13.5), Color(0.05, 0.62, 0.35) if yes else Color(0.22, 0.24, 0.3))
			var knob := Vector2(track.end.x - 14 if yes else track.position.x + 14, track.get_center().y)
			on.draw_circle(knob, 12.0, Color.WHITE)
			MenuStyle.write(on, font, Vector2(100, 36), "يشتغل" if yes else "مطفي", 15, Color(0.75, 0.8, 0.9), 60.0, HORIZONTAL_ALIGNMENT_LEFT)
		"level":
			var share: float = value
			for k in 10:
				var tall := 8.0 + k * 1.8
				on.draw_rect(Rect2(20 + k * 10.0, 42 - tall, 7, tall), MenuStyle.CYAN if k < int(round(share * 10.0)) else Color(1, 1, 1, 0.12))
			MenuStyle.write(on, font, Vector2(124, 36), "%d%%" % int(round(share * 100.0)), 15, Color.WHITE, 50.0, HORIZONTAL_ALIGNMENT_LEFT)
		_:
			var chip := Rect2(16, 11, 156, 36)
			on.draw_colored_polygon(Hud._rounded(chip, 9.0), Color(0.0, 0.0, 0.0, 0.5))
			MenuStyle.outline(on, Hud._rounded(chip, 9.0), Color(MenuStyle.CYAN, 0.6), 1.2)
			for side: float in [-1.0, 1.0]:
				var tip := Vector2(chip.get_center().x + side * 66.0, chip.get_center().y)
				on.draw_polyline(PackedVector2Array([tip + Vector2(-side * 4, -6), tip + Vector2(side * 3, 0), tip + Vector2(-side * 4, 6)]), MenuStyle.CYAN, 2.5, true)
			MenuStyle.write(on, font, Vector2(chip.position.x + 22, 36), str(value), 16, MenuStyle.GOLD, chip.size.x - 44)

func _show_settings() -> void:
	var column := _panel(1, _show_hub)
	column.add_child(_label("الإعدادات", 34))
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 14)
	column.add_child(grid)
	var cards: Array[VBoxContainer] = []
	for heading: String in ["الصوت", "الشاشة", "السباق"]:
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 8)
		card.add_child(_label(heading, 20, MenuStyle.CYAN))
		grid.add_child(card)
		cards.append(card)
	_setting(cards[2], "flag", "الصعوبة", "choice", LEVELS[difficulty], func(): difficulty = (difficulty + 1) % 3)
	_setting(cards[2], "loop", "اللفات", "choice", laps, func(): laps = 5 if laps == 3 else (10 if laps == 5 else 3))
	_setting(cards[2], "disc", "مساعد الفرامل", "switch", brake_assist, func(): brake_assist = not brake_assist)
	_setting(cards[2], "tyre", "مساعد الجر", "switch", traction_assist, func(): traction_assist = not traction_assist)
	_setting(cards[2], "buzz", "اهتزاز اللمس", "switch", haptics, func():
		haptics = not haptics
		_buzz(60, 0.7))
	_setting(cards[1], "screen", "الرسوم", "choice", GRAPHICS[graphics], func(): graphics = (graphics + 1) % 3)
	_setting(cards[1], "dial", "إطارات بالثانية", "choice", fps_cap, func(): fps_cap = 30 if fps_cap == 60 else 60)
	_setting(cards[1], "wheel", "حساسية المقود", "choice", ["هادئة", "عادية", "حادة"][steering], func(): steering = (steering + 1) % 3)
	_setting(cards[1], "camera", "اهتزاز الكاميرا", "switch", camera_shake, func(): camera_shake = not camera_shake)
	_setting(cards[1], "dial", "ضبابية السرعة", "switch", speed_blur, func(): speed_blur = not speed_blur)
	_setting(cards[0], "speaker", "المؤثرات", "level", LOUDNESS[effects_level], func(): effects_level = (effects_level + 1) % 4)
	_setting(cards[0], "mic", "صوت الشخصيات", "level", LOUDNESS[voice_level], func(): voice_level = (voice_level + 1) % 4)
	_setting(cards[0], "music", "صوت الأغاني", "level", LOUDNESS[music_level], func(): music_level = (music_level + 1) % 4)
	cards[0].add_child(_button("دز تقارير الكراش", func(): FlightLog.share(), false, 372.0))
	var pixels := get_window().size
	column.add_child(_label("دقة الرسم: %d × %d" % [maxi(pixels.x, pixels.y), mini(pixels.x, pixels.y)], 15, Color(0.75, 0.8, 0.9)))
	column.add_child(_label("Maps © OpenStreetMap contributors (ODbL) • Buildings: Microsoft / Overture Maps", 12, Color(0.55, 0.6, 0.66)))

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
	# every preset draws every pixel the screen has; they differ in the rest
	view_port.scaling_3d_scale = 1.0
	view_port.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X][graphics]
	sun.shadow_enabled = graphics > 0
	# every metre of shadow draws the city again; past 120 m nobody sees them
	sun.directional_shadow_max_distance = [60.0, 90.0, 120.0][graphics]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 2048][graphics], true)
	environment.glow_enabled = graphics > 0
	camera.far = [1100.0, 1700.0, 2600.0][graphics]
	if _race_root:
		var factor: float = [0.55, 0.85, 1.35][graphics]
		var far := track.get_node_or_null("Streamer") as Streamer
		if far:
			far.factor = factor
		_reach(_race_root, factor)

func _reach(node: Node, factor: float) -> void:
	if node is GeometryInstance3D and node.visibility_range_end > 0.0:
		if not node.has_meta("reach"):
			node.set_meta("reach", node.visibility_range_end)
			node.set_meta("from", node.visibility_range_begin)
		node.visibility_range_end = node.get_meta("reach") * factor
		node.visibility_range_begin = node.get_meta("from") * factor
	for child in node.get_children():
		_reach(child, factor)

# MARK: music and team

func _show_music() -> void:
	shot_view = "garage"
	var column := _panel(1, _show_hub)
	column.add_child(_label("الأغاني", 34))
	if music.tracks.is_empty():
		var help := _label("ماكو أغاني بعد.\nاضغط «أضف أغاني» واختار من ملفات الآيفون (mp3 أو m4a وغيرها).\nأغاني Apple Music المشتراكية محمية وما تنقرأ.", 19)
		column.add_child(help)
	_music_screen = column
	column.add_child(_deck())
	if _music_note != "":
		column.add_child(_label(_music_note, 17, Color(0.45, 1.0, 0.65)))
		_music_note = ""
	if not music.tracks.is_empty():
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(720, 130)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		for k in music.tracks.size():
			var song := _button(music.tracks[k].get_file().get_basename(), func():
				music.play(k)
				_show_music(), k == music.index and music.playing, 700.0)
			# let a finger drag the list through its buttons
			song.mouse_filter = Control.MOUSE_FILTER_PASS
			list.add_child(song)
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
		music.convert_songs()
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

## A turning record with level bars, and what is on it.
func _deck() -> Control:
	var deck := Control.new()
	deck.custom_minimum_size = Vector2(720, 90)
	deck.draw.connect(func():
		var t := Time.get_ticks_msec() * 0.001
		var shape := MenuStyle.plate(Rect2(Vector2.ZERO, deck.size), 12.0, 10.0)
		MenuStyle.shaded(deck, shape, Color(0.13, 0.17, 0.3, 0.96), Color(0.015, 0.02, 0.05, 0.97))
		MenuStyle.outline(deck, shape, Color(MenuStyle.CYAN, 0.55), 1.6)
		var c := Vector2(deck.size.x - 60.0, deck.size.y / 2.0)
		var spin := t * 3.5 if music.playing else 0.0
		deck.draw_circle(c, 38.0, Color(0.01, 0.01, 0.015))
		for r: float in [33.0, 28.0, 23.0, 18.0]:
			deck.draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.09), 1.0, true)
		deck.draw_arc(c, 34.0, spin, spin + 0.9, 16, Color(1, 1, 1, 0.3), 4.0, true)
		deck.draw_circle(c, 13.0, MenuStyle.RED)
		deck.draw_line(c, c + Vector2.from_angle(spin) * 12.0, Color.WHITE, 2.0, true)
		deck.draw_circle(c, 2.5, Color.WHITE)
		for k in 26:
			var high := 5.0
			if music.playing:
				high += absf(sin(t * 5.3 + k * 0.9) * sin(t * 2.1 + k * 0.37)) * 52.0
			deck.draw_rect(Rect2(24.0 + k * 8.0, deck.size.y - 12.0 - high, 5.0, high), MenuStyle.CYAN.lerp(MenuStyle.RED, k / 25.0))
		var name := music.title() if not music.tracks.is_empty() else "ماكو أغاني بعد"
		MenuStyle.write(deck, font, Vector2(248.0, 40.0), name, 22, Color.WHITE, 360.0)
		var state_text := "دا تشتغل" if music.playing else ("متوقفة" if not music.tracks.is_empty() else "ضيف أغانيك")
		MenuStyle.write(deck, font, Vector2(248.0, 70.0), "%s  •  %d أغنية" % [state_text, music.tracks.size()], 15, MenuStyle.GOLD, 360.0))
	if _shots == "":
		deck.ready.connect(func():
			deck.create_tween().set_loops().tween_callback(deck.queue_redraw).set_delay(0.033))
	return deck

func _songs_arrived(added: int, failed: int) -> void:
	if added > 0:
		_music_note = "انضافت %d أغنية" % added
	if failed > 0:
		_music_note += ("  •  " if added > 0 else "") + "%d ما انقرت (محمية أو صيغة غير معروفة)" % failed
	if is_instance_valid(_music_screen) and _music_screen.is_visible_in_tree():
		_still = true
		_show_music()

func _show_team() -> void:
	shot_view = "garage"
	var column := _panel(1, _show_hub)
	column.add_child(_label("الفريق", 34))
	column.add_child(_label("اختار فريقك", 18))
	var teams := GridContainer.new()
	teams.columns = 2
	column.add_child(teams)
	for k in Career.LIVERIES.size():
		teams.add_child(_button(Career.TEAMS[k] + " — " + Career.LIVERIES[k][0], func():
			career.livery = k
			career.team_name = Career.TEAMS[k]
			career.save()
			_enter_garage()
			_show_team(), k == career.livery, 360.0))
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
	words.custom_minimum_size = Vector2(720, 0)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var beside := HBoxContainer.new()
	beside.alignment = BoxContainer.ALIGNMENT_CENTER
	beside.add_theme_constant_override("separation", 18)
	beside.add_child(words)
	beside.add_child(_route(entry, Vector2(200, 72)))
	column.add_child(beside)
	if _shots == "":
		words.visible_ratio = 0.0
		words.create_tween().tween_property(words, "visible_ratio", 1.0, 5.0)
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
	_flight.new_race()
	_told = -1
	_flight.note("loading %s, graphics %d, cap %d" % [circuit.id, graphics, fps_cap])
	# The loading picture hides the world, so nothing of it is drawn while it is
	# built: drawing a half-built city of thousands of pieces needed more memory
	# than racing in the finished one.
	get_viewport().disable_3d = true
	await _enter_circuit()
	get_viewport().disable_3d = false
	_flight.note("circuit built, warming up")
	await _warm_up()
	_flight.note("ready " + circuit.id)
	_cam_pos = race.player.position - race.player.forward() * 6.5 + Vector3(0, 2.2, 0)
	view = 0
	_follow(0.1)
	await get_tree().process_frame
	await get_tree().process_frame
	_flight.note("first frames drawn")
	_hide_loading()
	_close_menu()
	hud.reset_touch()
	hud.visible = true
	hud.message_time = 0.0
	_finish_clock = 0.0
	_finish_order = []
	hud.begin(circuit.name)
	state = State.RACE
	sound.ambience("crowd", 0.0 if circuit.get("city", false) else 0.3)
	if circuit.wet > 0.0:
		sound.ambience("rain", 0.4)
	sound.say("grid")
	hud.show_message(Sound.subtitle("grid"), 4.0)

func _pause() -> void:
	if state != State.RACE:
		return
	_flight.note("paused")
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
	_curtain(func():
		_enter_garage()
		_show_hub())

## Changes the scene behind the sweeping bands.
func _curtain(swap: Callable) -> void:
	if _shots != "":
		swap.call()
	elif not wipe.busy:
		sound.clip("whoosh", -8.0)
		wipe.run(swap)

## The camera walks round the car as it cools down after the flag.
func _circle_the_winner() -> void:
	var car := race.player
	var f := car.forward()
	var right := f.cross(Vector3.UP)
	var turn := 0.5 + _finish_clock * 0.55
	var out := 6.6 - minf(_finish_clock, 4.0) * 0.45
	camera.position = car.position + f * cos(turn) * out + right * sin(turn) * minf(out, 4.2) + Vector3(0, 1.0 + _finish_clock * 0.12, 0)
	camera.look_at(car.position + Vector3(0, 0.55, 0))
	camera.fov = 52.0

## Before the lights: from in front of the car round to the driver's shoulder.
func _intro_camera() -> bool:
	if race.started or view != 0 or race.countdown >= 4.2:
		return false
	var car := race.player
	var f := car.forward()
	var t := smoothstep(0.0, 1.0, race.countdown / 4.2)
	var angle := PI * 0.9 * (1.0 - t)
	var out := lerpf(8.5, 6.3, t)
	camera.position = car.position - f * cos(angle) * out + f.cross(Vector3.UP) * sin(angle) * minf(out, 4.0) + Vector3(0, lerpf(0.75, 2.05, t), 0)
	camera.look_at(car.position + f * 5.0 * t + Vector3(0, 0.75, 0))
	camera.fov = lerpf(46.0, 62.0, t)
	return true

func _show_podium() -> void:
	state = State.PODIUM
	hud.visible = false
	sound.stop_all()
	var order: Array[Car] = _finish_order if not _finish_order.is_empty() else race.order.duplicate()
	var place := order.find(race.player) + 1
	if career_round:
		career.record(order, race.player)
	# clear the straight for the ceremony
	for car in race.cars:
		car.visible = car == race.player
	race.player.place(42.0, -minf(4.6, track.half_width - 1.4))
	race.player.animate(0.016)
	if podium == null:
		podium = Podium.build(track, order, circuit.name)
	podium.start()
	_look_at_podium()
	sound.clip("cheer", -3.0)
	sound.clip("fanfare", -2.0)
	_later(3.6, func(): sound.clip("champagne", -4.0))
	_later(2.6, func(): sound.clip("fireworks", -6.0))
	sound.hush()
	sound.say("winner" if place == 1 else "podium")
	var over := career_round and career.season_over()
	if over:
		sound.say("champion" if career.standings()[0][0] == Race.TEAMS[0][0] else "season_over")
	var column := _panel()
	column.add_theme_constant_override("separation", 3)
	column.add_child(_label("فزت بالسباق!" if place == 1 else "المركز %d" % place, 38, MenuStyle.GOLD))
	if _new_record > 0.0:
		column.add_child(_label("رقم قياسي جديد للفة: %s" % Hud.clock(_new_record), 18, Color(0.8, 0.5, 1.0)))
	if career_round:
		column.add_child(_reward(Career.POINTS[place - 1], Career.PRIZES[place - 1]))
	for k in order.size():
		var car: Car = order[k]
		var time_text := Hud.clock(car.finish_time) if car.finished else "بالحلبة"
		column.add_child(_standing(k, career.team_name if car == race.player else car.driver, time_text, car.team_color, car == race.player, k))
	column.add_child(_button("متابعة", func():
		_curtain(func():
			_enter_garage()
			if career_round:
				_show_career()
			else:
				_show_hub()), true))

## Does something after a while, unless the ceremony has been left by then.
func _later(seconds: float, action: Callable) -> void:
	var show := podium
	get_tree().create_timer(seconds).timeout.connect(func():
		if is_instance_valid(show) and state == State.PODIUM:
			action.call())

## Points and prize money, counting up.
func _reward(points: int, money: int) -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(340, 34)
	box.set_meta("t", 1.0 if _shots != "" else 0.0)
	box.draw.connect(func():
		var t: float = box.get_meta("t")
		MenuStyle.write(box, font, Vector2(0, 25), "+%d نقطة      +%d رصيد" % [int(points * t), int(money * t)], 21, Color(0.45, 1.0, 0.65), box.size.x))
	if _shots == "":
		box.create_tween().tween_method(func(v: float):
			box.set_meta("t", v)
			box.queue_redraw(), 0.0, 1.0, 1.6).set_delay(0.8)
	return box

## One line of a classification: medal, team colour, name and time; it slides in.
func _standing(k: int, who: String, value: String, colour: Color, mine: bool, order_in: int) -> Control:
	var row := Control.new()
	row.custom_minimum_size = Vector2(344, 33)
	row.set_meta("t", 1.0 if _shots != "" else 0.0)
	row.draw.connect(func():
		var t: float = row.get_meta("t")
		var shift := (1.0 - t) * -90.0
		var shape := MenuStyle.plate(Rect2(shift, 1, row.size.x, row.size.y - 2), 8.0, 5.0)
		MenuStyle.shaded(row, shape, Color(0.0, 0.45, 0.75, 0.85 * t) if mine else Color(0.14, 0.17, 0.27, 0.85 * t), Color(0.03, 0.04, 0.08, 0.9 * t))
		var medal: Color = [Podium.GOLD, Podium.SILVER, Podium.BRONZE][k] if k < 3 else Color(0.3, 0.34, 0.45)
		var c := Vector2(row.size.x - 22 + shift, row.size.y / 2.0)
		row.draw_circle(c, 12.0, Color(medal, t))
		row.draw_string(font, c + Vector2(-12, 6), str(k + 1), HORIZONTAL_ALIGNMENT_CENTER, 24, 15, Color(0.03, 0.04, 0.08, t))
		row.draw_rect(Rect2(row.size.x - 44 + shift, 6, 4, row.size.y - 12), Color(colour.lightened(0.3), t))
		MenuStyle.write(row, font, Vector2(row.size.x - 240 + shift, 23), who, 17, Color(1, 1, 1, t), 188.0, HORIZONTAL_ALIGNMENT_RIGHT)
		MenuStyle.write(row, font, Vector2(16 + shift, 23), value, 15, Color(0.75, 0.82, 0.95, t), 90.0, HORIZONTAL_ALIGNMENT_LEFT))
	if _shots == "":
		row.create_tween().tween_method(func(v: float):
			row.set_meta("t", v)
			row.queue_redraw(), 0.0, 1.0, 0.45).set_delay(0.45 + order_in * 0.09).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	return row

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
			_feel(car, delta)
			_flight.race(circuit.id, car, delta)
			if car.finished:
				state = State.FINISH
				_finish_clock = 0.0
				hud.finish(race.order.find(car) + 1)
				sound.clip("finish_horn", -4.0)
				sound.clip("cheer", -6.0)
				_buzz(220, 0.8)
				_keep_record(car)
			_follow(delta)
		State.FINISH:
			race.step(delta, _shots != "")
			sound.update(race.player, true, delta)
			_finish_clock += delta
			_circle_the_winner()
			# the steps are put together while the camera is still on the car
			if _finish_clock > 2.6 and _finish_order.is_empty():
				_finish_order = race.order.duplicate()
				podium = Podium.build(track, _finish_order, circuit.name)
			if _finish_clock > 4.4 and not wipe.busy:
				sound.clip("whoosh", -8.0)
				wipe.run(_show_podium)
		State.PODIUM:
			_look_at_podium()
		State.HUB, State.BRIEFING:
			_look_around_garage()
	if rain:
		rain.position = camera.position + Vector3(0, 7, 0) - camera.global_transform.basis.z * 9.0

func _buzz(milliseconds: int, strength: float) -> void:
	if haptics and _shots == "":
		Input.vibrate_handheld(milliseconds, strength)

## Kerbs and grass, under the thumbs. Crashes are silent there on purpose.
func _feel(car: Car, delta: float) -> void:
	_buzz_wait -= delta
	if (car.on_kerb or car.off_track) and absf(car.speed) > 8.0 and _buzz_wait <= 0.0:
		_buzz(18, 0.45 if car.off_track else 0.3)
		_buzz_wait = 0.09

func _keep_record(car: Car) -> void:
	_new_record = 0.0
	if _shots != "" or car.best_lap <= 0.0:
		return
	if not records.has(circuit.id) or car.best_lap < float(records[circuit.id]):
		records[circuit.id] = car.best_lap
		_new_record = car.best_lap
		_save_settings()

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
	if shot_view == "garage":
		# the car sits in the middle, above the cards
		var turn := 0.7 + _orbit + sin(_clock * 0.12) * 0.12
		_glide(Vector3(sin(turn) * 6.4, 2.0, cos(turn) * 6.4), Vector3(0, 0.0, 0), 48.0, 0.0)
		return
	var a := 0.42 + sin(_clock * 0.12) * 0.45
	_glide(Vector3(sin(a) * 7.0, 1.85, cos(a) * 7.0), Vector3(0, 0.7, 0), 50.0, 1.75)

## Like _aim, but the camera travels there instead of jumping.
func _glide(from: Vector3, at: Vector3, fov: float, shift: float) -> void:
	var side := (at - from).normalized().cross(Vector3.UP).normalized()
	var ease := 1.0 if _shots != "" else 0.08
	_gaze = _gaze.lerp(at - side * shift, ease)
	camera.position = camera.position.lerp(from, ease)
	camera.fov = lerpf(camera.fov, fov, ease)
	camera.look_at(_gaze)

func _input(event: InputEvent) -> void:
	if shot_view != "garage" or state != State.HUB or not event is InputEventScreenDrag:
		return
	var drag := event as InputEventScreenDrag
	if drag.position.y < get_viewport().get_visible_rect().size.y - 215.0:
		_orbit = clampf(_orbit - drag.relative.x * 0.006, -2.3, 0.9)

func _look_at_podium() -> void:
	var forward := Vector3(sin(podium.rotation.y), 0, cos(podium.rotation.y))
	var side := Vector3(-forward.z, 0, forward.x)
	var t := podium.age
	var near := smoothstep(0.0, 3.4, t)
	var sweep := sin(t * 0.3) * 0.9 + (1.0 - near) * 3.5
	var out := lerpf(10.0, 6.1, near)
	var height := lerpf(0.7, 2.15, near)
	_aim(podium.position + forward * out + side * sweep + Vector3(0, height, 0), podium.position + Vector3(0, lerpf(2.6, 1.95, near), 0),
		lerpf(58.0, 46.0, near), lerpf(0.0, 1.75, near))

func _follow(delta: float) -> void:
	if _intro_camera():
		_cam_pos = race.player.position - race.player.forward() * 6.3 + Vector3(0, 2.05, 0)
		return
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
	music.in_race = cfg.get_value("audio", "songs_in_race", true)
	haptics = cfg.get_value("race", "haptics", true)
	speed_blur = cfg.get_value("video", "blur", true)
	records = cfg.get_value("race", "records", {})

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
	cfg.set_value("audio", "songs_in_race", music.in_race)
	cfg.set_value("race", "haptics", haptics)
	cfg.set_value("video", "blur", speed_blur)
	cfg.set_value("race", "records", records)
	cfg.save("user://settings.cfg")

## Flies the camera down the first stretch while the loading picture still
## covers it, so that shaders are built and meshes sent to the GPU before the
## lights go out rather than in the middle of a corner.
func _warm_up() -> void:
	if _shots != "":
		return
	_effects.warm(true)
	for k in 14:
		var at := track.point_at(k * 45.0 - 20.0) + Vector3(0, 2.4, 0)
		camera.position = at
		camera.look_at(track.point_at(k * 45.0 + 10.0) + Vector3(0, 1.0, 0))
		await get_tree().process_frame
		await get_tree().process_frame
		if k % 3 == 0:
			_flight.note("warmed %d of 14" % k)
	_effects.warm(false)

# MARK: automated checks

## Builds every circuit the way the game does, without racing on it.
func _load_check() -> void:
	_build_environment()
	add_child(camera)
	add_child(sound)
	add_child(music)
	add_child(layer)
	layer.add_child(hud)
	hud.font = font
	hud.visible = false
	for entry: Dictionary in Circuits.LIST:
		circuit = entry
		await _enter_circuit()
		await get_tree().process_frame
		var palms := 0
		for node: MultiMeshInstance3D in world.find_children("*", "MultiMeshInstance3D", true, false):
			palms += 1
		print("LOAD OK %s cars %d multimeshes %d" % [entry.id, race.cars.size(), palms])
	print("LOAD CHECK DONE")
	get_tree().quit()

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
	_show_team()
	await _wait(0.5)
	await _shot("03-team")
	_show_career()
	await _wait(0.5)
	await _shot("03b-career")
	_show_quick()
	await _wait(0.5)
	await _shot("03c-quick")
	_show_hub()
	await _wait(0.5)
	_show_garage()
	garage.celebrate(MenuStyle.GOLD)
	await _wait(0.6)
	await _shot("03d-garage-party")
	await _wait(3.0)
	await _shot("03e-garage-later")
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
	state = State.FINISH
	hud.visible = true
	_finish_clock = 0.0
	hud.finish(2)
	await _wait(1.8)
	await _shot("12-finish")
	_show_podium()
	await _wait(1.6)
	await _shot("12-podium-rising")
	await _wait(3.6)
	await _shot("12-podium")
	await _wait(2.0)
	await _shot("12-podium-later")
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
