extends Node3D
## Loads the world, runs the menus and the race, and follows the car with the camera.

enum State { MENU, RACE, PAUSED, RESULTS }

var state := State.MENU
var track: Track
var race := Race.new()
var sound := Sound.new()
var hud := Hud.new()
var camera := Camera3D.new()
var font: Font
var view := 0
var menu: Control
var sun: DirectionalLight3D
var _clock := 0.0
var _cam_pos := Vector3.ZERO
var _shots := ""
var _results_delay := 0.0

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_shots = arg.trim_prefix("--shots=")
	font = load("res://assets/fonts/cairo.ttf") if ResourceLoader.exists("res://assets/fonts/cairo.ttf") else ThemeDB.fallback_font
	_load_settings()
	_build_world()
	if "--sim" in OS.get_cmdline_user_args():
		set_physics_process(false)
		_simulate()
		return
	add_child(camera)
	camera.current = true
	camera.far = 1600.0
	add_child(sound)
	sound.attach_rivals(race.cars)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.race = race
	hud.font = font
	hud.build_map()
	hud.visible = false
	hud.pause_pressed.connect(_pause)
	hud.camera_pressed.connect(func(): view = (view + 1) % 3)
	race.radio.connect(_on_radio)
	race.light.connect(func(n: int): sound.one_shot("beep" if n > 0 else "go", -4.0))
	_show_menu(layer)
	if _shots != "":
		_capture()

func _build_world() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	if ResourceLoader.exists("res://assets/sky.hdr"):
		var panorama := PanoramaSkyMaterial.new()
		panorama.panorama = load("res://assets/sky.hdr")
		sky.sky_material = panorama
	else:
		sky.sky_material = ProceduralSkyMaterial.new()
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.85
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 6.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.35
	environment.glow_bloom = 0.04
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.66, 0.76, 0.88)
	environment.fog_density = 0.00055
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 110.0
	add_child(sun)
	track = Track.new()
	add_child(track)
	track.build_line()
	Scenery.build(track)
	var cars := Node3D.new()
	add_child(cars)
	race.setup(cars, track, load("res://assets/car.glb"))

# MARK: menus

func _button(text: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(330, 62)
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 25)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.0, 0.55, 0.8, 0.92) if primary else Color(0.03, 0.05, 0.1, 0.82)
	box.set_corner_radius_all(8)
	box.border_width_left = 5
	box.border_color = Color(0.0, 0.85, 1.0)
	for key: String in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(key, box)
	b.pressed.connect(action)
	return b

func _label(text: String, size_px: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _panel(layer: Node, centred: bool) -> VBoxContainer:
	if menu:
		menu.queue_free()
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(menu)
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not centred:
		holder.anchor_right = 0.42
	menu.add_child(holder)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	holder.add_child(column)
	return column

func _show_menu(layer: Node) -> void:
	state = State.MENU
	hud.visible = false
	sound.stop_all()
	race.reset()
	var column := _panel(layer, false)
	column.add_child(_label("FORMULA RACING", 54))
	column.add_child(_label("جائزة بابل الكبرى", 26, Color(0.4, 0.85, 1.0)))
	column.add_child(_button("ابدأ السباق", _start, true))
	var levels := ["سهل", "متوسط", "صعب"]
	var level := _button("الصعوبة: " + levels[race.difficulty], func(): pass)
	level.pressed.connect(func():
		race.difficulty = (race.difficulty + 1) % 3
		level.text = "الصعوبة: " + levels[race.difficulty]
		_save_settings())
	column.add_child(level)
	var laps := _button("اللفات: %d" % race.laps, func(): pass)
	laps.pressed.connect(func():
		race.laps = 5 if race.laps == 3 else (10 if race.laps == 5 else 3)
		laps.text = "اللفات: %d" % race.laps
		_save_settings())
	column.add_child(laps)
	var assist := _button("مساعد الفرامل: " + ("يشتغل" if race.brake_assist else "مطفي"), func(): pass)
	assist.pressed.connect(func():
		race.brake_assist = not race.brake_assist
		assist.text = "مساعد الفرامل: " + ("يشتغل" if race.brake_assist else "مطفي")
		_save_settings())
	column.add_child(assist)

func _start() -> void:
	if menu:
		menu.queue_free()
		menu = null
	race.reset()
	hud.reset_touch()
	hud.visible = true
	hud.message_time = 0.0
	_results_delay = 0.0
	state = State.RACE
	_cam_pos = race.player.position - race.player.forward() * 6.5 + Vector3(0, 2.2, 0)

func _pause() -> void:
	if state != State.RACE:
		return
	state = State.PAUSED
	hud.visible = false
	sound.stop_all()
	var layer := hud.get_parent()
	var column := _panel(layer, true)
	column.add_child(_label("توقف مؤقت", 40))
	column.add_child(_button("استمرار", func():
		menu.queue_free()
		menu = null
		hud.reset_touch()
		hud.visible = true
		state = State.RACE, true))
	column.add_child(_button("إعادة السباق", _start))
	column.add_child(_button("القائمة الرئيسية", func(): _show_menu(layer)))

func _show_results() -> void:
	state = State.RESULTS
	hud.visible = false
	var layer := hud.get_parent()
	var column := _panel(layer, true)
	var place := race.order.find(race.player) + 1
	column.add_child(_label("فزت بالسباق!" if place == 1 else "المركز %d" % place, 46, Color(1.0, 0.85, 0.2)))
	for k in race.order.size():
		var car := race.order[k]
		var time_text := Hud.clock(car.finish_time) if car.finished else "بعده بالحلبة"
		column.add_child(_label("%d.   %s   —   %s" % [k + 1, car.driver, time_text], 21, Color(0.4, 0.85, 1.0) if car == race.player else Color.WHITE))
	column.add_child(_button("سباق جديد", _start, true))
	column.add_child(_button("القائمة الرئيسية", func(): _show_menu(layer)))

func _on_radio(id: String) -> void:
	hud.show_message("المهندس:  " + Sound.RADIO[id])
	sound.say(id)

# MARK: frame

func _physics_process(delta: float) -> void:
	_clock += delta
	if _shots != "" and Engine.get_physics_frames() % 60 == 0:
		printerr("sim second %.0f, drawn frames %d, wall %d ms" % [_clock, Engine.get_frames_drawn(), Time.get_ticks_msec()])
	if state == State.RACE:
		var car := race.player
		car.steer = hud.steer
		car.throttle = 1.0 if hud.throttle else 0.0
		car.brake = 1.0 if hud.brake else 0.0
		_read_keys(car)
		race.step(delta, _shots != "")
		if car.finished:
			_results_delay += delta
			if _results_delay > 3.0:
				_show_results()
	elif state == State.RESULTS:
		race.step(delta, true)
	if state != State.PAUSED:
		sound.update(race.player, state == State.RACE and race.started, delta)
	_follow(delta)

func _read_keys(car: Car) -> void:
	var pad := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	if absf(pad) > 0.08:
		car.steer = pad
	car.throttle = maxf(car.throttle, maxf(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT), Input.get_action_strength("ui_up")))
	car.brake = maxf(car.brake, maxf(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT), Input.get_action_strength("ui_down")))
	var keys := Input.get_axis("ui_left", "ui_right")
	if keys != 0.0:
		car.steer = keys

func _follow(delta: float) -> void:
	var car := race.player
	var f := car.forward()
	var right := Vector3(-f.z, 0, f.x)
	if state == State.MENU:
		var a := _clock * 0.18 + 0.7
		var orbit := f * cos(a) * 6.4 + right * sin(a) * 6.4
		camera.position = car.position + orbit + Vector3(0, 1.5, 0)
		camera.fov = 48.0
		# the menu covers the left part of the screen, so the car sits to the right
		var to := (car.position - camera.position).normalized()
		camera.look_at(car.position + Vector3(0, 0.4, 0) - to.cross(Vector3.UP).normalized() * 1.7)
		return
	var v := absf(car.speed)
	var shake := car.impact * 0.12 + (0.025 if car.off_track and v > 5.0 else 0.0) + v * v * 0.0000007
	var jitter := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * shake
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
	camera.look_at(car.position + f * 5.0 + Vector3(0, 0.75, 0))
	camera.fov = lerpf(62.0, 80.0, v / 100.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _shots == "":
		_pause()

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		race.difficulty = cfg.get_value("race", "difficulty", 1)
		race.laps = cfg.get_value("race", "laps", 3)
		race.brake_assist = cfg.get_value("race", "brake_assist", true)

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("race", "difficulty", race.difficulty)
	cfg.set_value("race", "laps", race.laps)
	cfg.set_value("race", "brake_assist", race.brake_assist)
	cfg.save("user://settings.cfg")

# MARK: automated checks

## Runs a whole race without rendering and prints what happened.
func _simulate() -> void:
	race.difficulty = 1
	race.laps = 3
	race.reset()
	var dt := 1.0 / 60.0
	var off := {}
	var hits := {}
	var top := 0.0
	var next_report := 20.0
	while race.time < 600.0:
		race.step(dt, true)
		for car in race.cars:
			if car.off_track:
				off[car.driver] = off.get(car.driver, 0.0) + dt
			if car.impact > 0.5:
				hits[car.driver] = hits.get(car.driver, 0.0) + dt
			top = maxf(top, car.speed * 3.6)
		if race.time > next_report:
			next_report += 20.0
			var p := race.player
			print("t=%.0f lap=%d s=%.0f speed=%.0f lateral=%.1f" % [race.time, p.lap, p.s, p.speed * 3.6, p.lateral])
		if race.cars.all(func(c: Car) -> bool: return c.finished):
			break
	print("SIM track length %.0f m, top speed %.0f km/h" % [track.length, top])
	for car in race.order:
		print("SIM %s finished=%s time=%.2f best=%.2f off=%.1f hit=%.1f" % [car.driver, car.finished, car.finish_time, car.best_lap, off.get(car.driver, 0.0), hits.get(car.driver, 0.0)])
	get_tree().quit()

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name])
	print("shot ", name)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout

func _capture() -> void:
	await _wait(1.0)
	await _shot("1-menu")
	_start()
	await _wait(4.5)
	await _shot("2-grid")
	await _wait(8.0)
	await _shot("3-racing")
	await _wait(7.0)
	await _shot("4-corner")
	view = 1
	await _wait(3.0)
	await _shot("5-cockpit")
	view = 2
	await _wait(6.0)
	await _shot("6-far")
	view = 0
	await _wait(12.0)
	await _shot("7-later")
	_show_results()
	await _wait(0.5)
	await _shot("8-results")
	get_tree().quit()
