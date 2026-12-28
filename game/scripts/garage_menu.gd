class_name GarageMenu
extends Control
## The workshop screen: upgrade cards along the bottom, what the car can do on
## the right, the paint pots on the left. The car in the middle stays in view.

signal bought(part: String)
signal painted(livery: int)

const CYAN := Color(0.0, 0.8, 1.0)
const GOLD := Color(1.0, 0.82, 0.25)
const EFFECTS := {"engine": "قوة أكثر +4%", "aero": "ثبات بالمنعطف +5%", "tyres": "تماسك +2.5%", "brakes": "فرملة أقوى +4%"}

var career: Career
var font: Font

func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title := _canvas(_draw_title)
	_place(title, Vector2(0.5, 0), Rect2(-150, 14, 300, 62))
	var money := _canvas(_draw_money)
	_place(money, Vector2(1, 0), Rect2(-236, 16, 218, 58))
	var stats := _canvas(_draw_stats)
	_place(stats, Vector2(1, 0), Rect2(-288, 90, 270, 252))
	var paint_name := _canvas(_draw_paint_name)
	_place(paint_name, Vector2(0, 0), Rect2(18, 94, 190, 34))
	for k in Career.LIVERIES.size():
		var swatch := _button(_draw_swatch.bind(k), func(): painted.emit(k))
		_place(swatch, Vector2(0, 0), Rect2(22 + (k % 2) * 78, 136 + (k / 2) * 76, 68, 68))
	var parts := Career.PARTS.keys()
	for k in parts.size():
		var part: String = parts[k]
		var card := _button(_draw_card.bind(part), func(): bought.emit(part))
		card.disabled = career.levels[part] >= Career.MAX_LEVEL or career.money < career.price(part)
		_place(card, Vector2(0.5, 1), Rect2(-526 + k * 266, -196, 254, 180))

func _place(node: Control, anchor: Vector2, rect: Rect2) -> void:
	add_child(node)
	node.anchor_left = anchor.x
	node.anchor_right = anchor.x
	node.anchor_top = anchor.y
	node.anchor_bottom = anchor.y
	node.offset_left = rect.position.x
	node.offset_top = rect.position.y
	node.offset_right = rect.end.x
	node.offset_bottom = rect.end.y

func _canvas(painter: Callable) -> Control:
	var node := Control.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.draw.connect(painter.bind(node))
	return node

func _button(painter: Callable, action: Callable) -> Button:
	var b := Button.new()
	for key: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(key, StyleBoxEmpty.new())
	b.draw.connect(painter.bind(b))
	b.pressed.connect(action)
	b.button_down.connect(b.queue_redraw)
	b.button_up.connect(b.queue_redraw)
	return b

func _write(on: Control, at: Vector2, text: String, px: int, color := Color.WHITE, width := 200.0, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var origin := at
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		origin.x -= width / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		origin.x -= width
	on.draw_string_outline(font, origin, text, align, width, px, 5, Color(0, 0, 0, 0.55))
	on.draw_string(font, origin, text, align, width, px, color)

func _plate(on: Control, rect: Rect2, edge: Color, lit := 0.0) -> void:
	var shape := MenuStyle.plate(rect, 0.0, 16.0)
	MenuStyle.shaded(on, shape, Color(0.12 + lit, 0.15 + lit, 0.25 + lit, 0.93), Color(0.02, 0.025, 0.055 + lit, 0.95))
	MenuStyle.outline(on, shape, edge, 1.6)
	on.draw_colored_polygon(PackedVector2Array([rect.position + Vector2(20, 0), rect.position + Vector2(70, 0),
		rect.position + Vector2(62, 6), rect.position + Vector2(28, 6)]), MenuStyle.RED)

func _draw_title(on: Control) -> void:
	_plate(on, Rect2(Vector2.ZERO, on.size), Color(CYAN, 0.7))
	_write(on, Vector2(150, 34), "الكراج", 30)
	_write(on, Vector2(150, 54), career.team_name, 14, CYAN, 280.0)

func _draw_money(on: Control) -> void:
	_plate(on, Rect2(Vector2.ZERO, on.size), Color(GOLD, 0.75))
	var coin := Vector2(on.size.x - 32, 29)
	on.draw_circle(coin, 17.0, Color(0.7, 0.5, 0.08))
	on.draw_circle(coin, 14.0, GOLD)
	on.draw_arc(coin, 9.0, 0, TAU, 24, Color(0.62, 0.44, 0.05), 2.0, true)
	_write(on, Vector2(on.size.x - 60, 26), "%d" % career.money, 26, GOLD, 140.0, HORIZONTAL_ALIGNMENT_RIGHT)
	_write(on, Vector2(on.size.x - 60, 48), "الرصيد", 13, Color(0.8, 0.82, 0.9), 140.0, HORIZONTAL_ALIGNMENT_RIGHT)

func _draw_stats(on: Control) -> void:
	_plate(on, Rect2(Vector2.ZERO, on.size), Color(CYAN, 0.55))
	_write(on, Vector2(135, 30), "أداء السيارة", 19)
	var v: Dictionary = career.levels
	var rows := [["السرعة", float(v.engine)], ["التسارع", v.engine * 0.8 + v.tyres * 0.2],
		["المنعطفات", v.aero * 0.6 + v.tyres * 0.4], ["الفرملة", float(v.brakes)], ["التماسك", v.tyres * 0.7 + v.aero * 0.3]]
	for k in rows.size():
		var y := 52.0 + k * 39.0
		var value: float = 0.6 + rows[k][1] / Career.MAX_LEVEL * 0.4
		_write(on, Vector2(254, y + 9), rows[k][0], 14, Color(0.82, 0.86, 0.95), 120.0, HORIZONTAL_ALIGNMENT_RIGHT)
		_write(on, Vector2(16, y + 9), "%d" % int(round(value * 100.0)), 15, Color.WHITE, 40.0, HORIZONTAL_ALIGNMENT_LEFT)
		for n in 20:
			var on_it := n < int(round(value * 20.0))
			var color := CYAN.lerp(Color(0.2, 1.0, 0.5), n / 19.0)
			on.draw_rect(Rect2(16 + n * 12.0, y + 16, 9, 9), color if on_it else Color(1, 1, 1, 0.09))

func _draw_paint_name(on: Control) -> void:
	_plate(on, Rect2(Vector2.ZERO, on.size), Color(1, 1, 1, 0.3))
	_write(on, Vector2(on.size.x / 2, 23), career.colours()[0], 15, Color.WHITE, 186.0)

func _draw_swatch(on: Button, k: int) -> void:
	var c := on.size / 2.0
	var chosen := career.livery == k
	on.draw_circle(c + Vector2(0, 2), 33.0, Color(0, 0, 0, 0.45))
	on.draw_circle(c, 32.0 if chosen else 29.0, Color.WHITE if chosen else Color(0.35, 0.38, 0.45))
	on.draw_circle(c, 27.0, Career.LIVERIES[k][1])
	var half := PackedVector2Array()
	for n in 17:
		half.append(c + Vector2.from_angle(-PI * 0.25 + PI * n / 16.0) * 27.0)
	on.draw_colored_polygon(half, Career.LIVERIES[k][2])
	on.draw_circle(c - Vector2(9, 10), 5.0, Color(1, 1, 1, 0.3))

func _draw_card(on: Button, part: String) -> void:
	var level: int = career.levels[part]
	var full := level >= Career.MAX_LEVEL
	var can := not on.disabled
	var held := on.button_pressed or on.get_draw_mode() == BaseButton.DRAW_PRESSED
	_plate(on, Rect2(Vector2.ZERO, on.size), Color(MenuStyle.CYAN, 0.9) if can else Color(1, 1, 1, 0.22), 0.09 if held else 0.0)
	var mid := on.size.x / 2.0
	_icon(on, part, Vector2(46, 48))
	_write(on, Vector2(on.size.x - 14, 34), Career.PARTS[part], 16 if part == "aero" else 19, Color.WHITE, 162.0, HORIZONTAL_ALIGNMENT_RIGHT)
	_write(on, Vector2(on.size.x - 14, 60), EFFECTS[part], 13, Color(0.55, 1.0, 0.7), 162.0, HORIZONTAL_ALIGNMENT_RIGHT)
	for n in Career.MAX_LEVEL:
		var pip := Rect2(16 + n * 56.5, 92, 50, 11)
		on.draw_colored_polygon(Hud._rounded(pip, 4.0), CYAN if n < level else Color(1, 1, 1, 0.13))
	_write(on, Vector2(mid, 124), "المستوى %d من %d" % [level, Career.MAX_LEVEL], 13, Color(0.75, 0.8, 0.9))
	var buy := Rect2(16, 134, on.size.x - 32, 36)
	var fill := MenuStyle.RED if can else (Color(0.62, 0.46, 0.06) if full else Color(0.17, 0.19, 0.26))
	MenuStyle.shaded(on, MenuStyle.plate(buy, 10.0, 6.0), fill.lightened(0.08), fill.darkened(0.45))
	var label := "مكتمل" if full else ("طوّر  •  %d" % career.price(part) if can else "تحتاج  %d" % career.price(part))
	_write(on, Vector2(mid, 159), label, 18, Color.WHITE if can or full else Color(0.65, 0.68, 0.75), buy.size.x)

func _icon(on: Control, part: String, c: Vector2) -> void:
	on.draw_circle(c, 33.0, Color(0, 0, 0, 0.45))
	on.draw_arc(c, 33.0, 0, TAU, 40, Color(CYAN, 0.55), 1.4, true)
	var steel := Color(0.76, 0.8, 0.86)
	match part:
		"engine":
			on.draw_rect(Rect2(c.x - 18, c.y - 6, 36, 22), steel)
			on.draw_rect(Rect2(c.x - 18, c.y + 8, 36, 8), steel.darkened(0.35))
			for x: float in [-12.0, 0.0, 12.0]:
				on.draw_rect(Rect2(c.x + x - 4, c.y - 17, 8, 11), steel.darkened(0.15))
				on.draw_line(Vector2(c.x + x, c.y - 17), Vector2(c.x + x, c.y - 22), Color(1.0, 0.45, 0.1), 3.0)
			on.draw_circle(c + Vector2(-18, 6), 7.0, Color(0.9, 0.2, 0.12))
			on.draw_circle(c + Vector2(18, 6), 5.0, steel.darkened(0.5))
		"aero":
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(-25, -14), c + Vector2(25, -14), c + Vector2(22, -5), c + Vector2(-22, -5)]), steel)
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(-22, -2), c + Vector2(22, -2), c + Vector2(20, 4), c + Vector2(-20, 4)]), steel.darkened(0.25))
			for x: float in [-25.0, 21.0]:
				on.draw_rect(Rect2(c.x + x, c.y - 17, 4, 34), Color(0.9, 0.2, 0.12))
			for x: float in [-9.0, 6.0]:
				on.draw_rect(Rect2(c.x + x, c.y + 3, 3, 16), steel.darkened(0.45))
		"tyres":
			on.draw_circle(c, 24.0, Color(0.05, 0.05, 0.06))
			on.draw_arc(c, 20.0, 0, TAU, 40, Color(0.95, 0.75, 0.1), 2.5, true)
			on.draw_circle(c, 12.0, steel)
			for n in 5:
				on.draw_line(c, c + Vector2.from_angle(n * TAU / 5.0) * 11.0, steel.darkened(0.55), 3.0, true)
			on.draw_circle(c, 4.0, Color(0.9, 0.2, 0.12))
			for n in 28:
				var dir := Vector2.from_angle(n * TAU / 28.0)
				on.draw_line(c + dir * 23.0, c + dir * 26.0, Color(0.35, 0.36, 0.4), 1.5)
		"brakes":
			on.draw_circle(c, 23.0, steel.darkened(0.2))
			on.draw_circle(c, 10.0, steel)
			on.draw_circle(c, 4.0, Color(0.1, 0.1, 0.12))
			for n in 12:
				on.draw_circle(c + Vector2.from_angle(n * TAU / 12.0) * 17.0, 2.2, Color(0.08, 0.08, 0.1))
			on.draw_arc(c, 22.0, -1.2, 0.5, 20, Color(0.9, 0.14, 0.1), 10.0, true)
