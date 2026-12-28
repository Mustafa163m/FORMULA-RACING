class_name MenuStyle
## The look of every button in the menus, drawn here: a slanted racing plate
## with a colour flash, an icon and an arrow.

const RED := Color(0.93, 0.11, 0.09)
const DEEP_RED := Color(0.45, 0.0, 0.07)
const CYAN := Color(0.0, 0.82, 1.0)
const GOLD := Color(1.0, 0.8, 0.22)
const INK := Color(0.03, 0.04, 0.075)

## The outline: a parallelogram with its two sharp corners cut.
static func plate(rect: Rect2, lean := 14.0, cut := 8.0) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([Vector2(a.x + lean + cut, a.y), Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut),
		Vector2(b.x - lean, b.y - cut), Vector2(b.x - lean - cut, b.y), Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut),
		Vector2(a.x + lean, a.y + cut)])

static func shaded(on: CanvasItem, points: PackedVector2Array, top: Color, bottom: Color) -> void:
	var lo := INF
	var hi := -INF
	for p in points:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var colors := PackedColorArray()
	for p in points:
		colors.append(top.lerp(bottom, (p.y - lo) / maxf(hi - lo, 0.01)))
	on.draw_polygon(points, colors)

static func outline(on: CanvasItem, points: PackedVector2Array, color: Color, width: float) -> void:
	var closed := points.duplicate()
	closed.append(points[0])
	on.draw_polyline(closed, color, width, true)

static func write(on: CanvasItem, font: Font, at: Vector2, text: String, px: int, color: Color, width: float,
		align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var size_px := px
	while size_px > 11 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > width:
		size_px -= 1
	on.draw_string_outline(font, at, text, align, width, size_px, 5, Color(0, 0, 0, 0.5))
	on.draw_string(font, at, text, align, width, size_px, color)

## A button with empty styling, whose face `paint` draws.
static func blank(paint: Callable) -> Button:
	var b := Button.new()
	for key: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(key, StyleBoxEmpty.new())
	b.draw.connect(paint.bind(b))
	b.button_down.connect(b.queue_redraw)
	b.button_up.connect(b.queue_redraw)
	return b

## The face of an ordinary menu button.
static func face(on: Button, font: Font, text: String, primary: bool, icon_name: String) -> void:
	var held := on.get_draw_mode() == BaseButton.DRAW_PRESSED or on.get_draw_mode() == BaseButton.DRAW_HOVER_PRESSED
	var rect := Rect2(Vector2.ZERO, on.size)
	var shape := plate(rect)
	var under := plate(Rect2(Vector2(0, 4), on.size))
	on.draw_colored_polygon(under, Color(0, 0, 0, 0.38))
	if primary:
		shaded(on, shape, RED.lightened(0.18 if held else 0.04), DEEP_RED.lightened(0.15 if held else 0.0))
		outline(on, shape, Color(1.0, 0.65, 0.55, 0.9), 1.6)
	else:
		shaded(on, shape, Color(0.16, 0.2, 0.31, 0.96) if held else Color(0.11, 0.14, 0.23, 0.95), Color(INK, 0.96))
		outline(on, shape, Color(CYAN, 0.95 if held else 0.45), 1.6)
	var h := on.size.y
	# the flash on the leading edge
	on.draw_colored_polygon(PackedVector2Array([Vector2(17, 4), Vector2(25, 4), Vector2(14, h - 4), Vector2(6, h - 4)]), GOLD if primary else CYAN)
	on.draw_colored_polygon(PackedVector2Array([Vector2(29, 4), Vector2(33, 4), Vector2(22, h - 4), Vector2(18, h - 4)]),
		Color(1, 1, 1, 0.55) if primary else Color(RED, 0.9))
	# a band of light crosses the main button now and then
	if primary and on.has_meta("shine"):
		var x: float = float(on.get_meta("shine")) * on.size.x * 2.4 - on.size.x * 0.4
		if x > 24.0 and x < on.size.x - 40.0:
			on.draw_colored_polygon(PackedVector2Array([Vector2(x, 2), Vector2(x + 22, 2), Vector2(x + 8, h - 2), Vector2(x - 14, h - 2)]), Color(1, 1, 1, 0.16))
	# gloss along the top
	on.draw_line(Vector2(30, 2.5), Vector2(on.size.x - 12, 2.5), Color(1, 1, 1, 0.28), 1.5)
	var narrow := on.size.x < 240.0
	var tip := Vector2(on.size.x - 28, h / 2.0)
	if not narrow:
		on.draw_polyline(PackedVector2Array([tip + Vector2(-5, -8), tip + Vector2(4, 0), tip + Vector2(-5, 8)]), Color(1, 1, 1, 0.8), 3.0, true)
	var left := 30.0 if narrow else 38.0
	if icon_name != "":
		icon(on, icon_name, Vector2(54, h / 2.0), GOLD if primary else CYAN)
		left = 76.0
	write(on, font, Vector2(left, h / 2.0 + 8.0), text, 23, Color.WHITE, on.size.x - left - (14.0 if narrow else 40.0))

## Small drawn symbols, so that no font has to supply them.
static func icon(on: CanvasItem, name: String, c: Vector2, color: Color) -> void:
	match name:
		"trophy":
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, -11), c + Vector2(9, -11), c + Vector2(6, -1), c + Vector2(0, 3), c + Vector2(-6, -1)]), color)
			on.draw_arc(c + Vector2(-9, -7), 4.0, PI * 0.5, PI * 1.5, 12, color, 2.0, true)
			on.draw_arc(c + Vector2(9, -7), 4.0, -PI * 0.5, PI * 0.5, 12, color, 2.0, true)
			on.draw_rect(Rect2(c.x - 2, c.y + 2, 4, 6), color)
			on.draw_rect(Rect2(c.x - 7, c.y + 8, 14, 4), color)
		"flag":
			on.draw_line(c + Vector2(-10, -12), c + Vector2(-10, 13), color, 3.0, true)
			for x in 4:
				for y in 3:
					if (x + y) % 2 == 0:
						on.draw_rect(Rect2(c.x - 8 + x * 5, c.y - 11 + y * 5, 5, 5), color)
			on.draw_rect(Rect2(c.x - 8, c.y - 11, 20, 15), color, false, 1.0)
		"wrench":
			on.draw_line(c + Vector2(-9, 9), c + Vector2(3, -3), color, 5.0, true)
			on.draw_arc(c + Vector2(6, -6), 6.0, PI * -0.05, PI * 1.55, 20, color, 3.5, true)
		"music":
			on.draw_circle(c + Vector2(-6, 8), 4.5, color)
			on.draw_circle(c + Vector2(8, 5), 4.5, color)
			on.draw_line(c + Vector2(-2, 8), c + Vector2(-2, -9), color, 2.5, true)
			on.draw_line(c + Vector2(12, 5), c + Vector2(12, -12), color, 2.5, true)
			on.draw_line(c + Vector2(-2, -9), c + Vector2(12, -12), color, 4.0, true)
		"team":
			for p: Vector2 in [Vector2(-8, -3), Vector2(8, -3), Vector2(0, -7)]:
				on.draw_circle(c + p, 4.0, color)
				on.draw_arc(c + p + Vector2(0, 14), 6.5, PI, TAU, 12, color, 3.0, true)
		"gear":
			on.draw_arc(c, 7.0, 0, TAU, 24, color, 4.5, true)
			for k in 8:
				var dir := Vector2.from_angle(k * TAU / 8.0)
				on.draw_line(c + dir * 8.0, c + dir * 12.5, color, 4.0, true)
		"loop":
			on.draw_arc(c, 8.0, 0.5, TAU - 0.5, 24, color, 3.0, true)
			var tip := c + Vector2.from_angle(TAU - 0.5) * 8.0
			on.draw_colored_polygon(PackedVector2Array([tip + Vector2(6, -2), tip + Vector2(-5, -3), tip + Vector2(1, 6)]), color)
		"disc":
			on.draw_arc(c, 10.0, 0, TAU, 28, color, 2.0, true)
			on.draw_circle(c, 3.5, color)
			for k in 6:
				on.draw_circle(c + Vector2.from_angle(k * TAU / 6.0) * 6.5, 1.3, color)
			on.draw_arc(c, 12.5, -0.9, 0.9, 12, RED, 4.0, true)
		"tyre":
			on.draw_arc(c, 9.0, 0, TAU, 28, color, 5.0, true)
			on.draw_circle(c, 2.5, color)
		"screen":
			on.draw_rect(Rect2(c.x - 12, c.y - 9, 24, 16), color, false, 2.0)
			on.draw_line(c + Vector2(-6, 11), c + Vector2(6, 11), color, 3.0)
			on.draw_line(c + Vector2(-7, 2), c + Vector2(1, -5), Color(color, 0.7), 2.0, true)
		"dial":
			on.draw_arc(c + Vector2(0, 3), 11.0, PI, TAU, 20, color, 2.5, true)
			on.draw_line(c + Vector2(0, 3), c + Vector2(6, -5), RED, 2.5, true)
			on.draw_circle(c + Vector2(0, 3), 2.5, color)
		"wheel":
			on.draw_arc(c, 10.0, 0, TAU, 28, color, 2.5, true)
			for a: float in [0.0, PI, PI / 2.0]:
				on.draw_line(c, c + Vector2.from_angle(a) * 9.0, color, 2.5, true)
		"camera":
			on.draw_rect(Rect2(c.x - 12, c.y - 6, 17, 13), color)
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(5, 0), c + Vector2(12, -7), c + Vector2(12, 8)]), color)
		"speaker", "mic":
			if name == "speaker":
				on.draw_colored_polygon(PackedVector2Array([c + Vector2(-11, -4), c + Vector2(-6, -4), c + Vector2(0, -10), c + Vector2(0, 10), c + Vector2(-6, 4), c + Vector2(-11, 4)]), color)
				on.draw_arc(c, 6.0, -0.9, 0.9, 10, color, 2.0, true)
				on.draw_arc(c, 11.0, -0.9, 0.9, 14, color, 2.0, true)
			else:
				on.draw_rect(Rect2(c.x - 4, c.y - 11, 8, 14), color)
				on.draw_arc(c + Vector2(0, 0), 8.0, 0.0, PI, 16, color, 2.0, true)
				on.draw_line(c + Vector2(0, 8), c + Vector2(0, 12), color, 2.0)
				on.draw_line(c + Vector2(-5, 12), c + Vector2(5, 12), color, 2.0)
		"buzz":
			on.draw_rect(Rect2(c.x - 6, c.y - 11, 12, 22), color, false, 2.0)
			for side: float in [-1.0, 1.0]:
				on.draw_line(c + Vector2(side * 10, -6), c + Vector2(side * 10, 6), color, 2.0)
				on.draw_line(c + Vector2(side * 14, -3), c + Vector2(side * 14, 3), color, 2.0)
