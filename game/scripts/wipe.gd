class_name Wipe
extends Control
## The curtain between two screens: slanted bands in the team colours sweep
## in, the scene is changed behind them, and they sweep out the other side.

var cover := 0.0: # 0 open, 1 closed, 2 open again
	set(value):
		cover = value
		queue_redraw()
var busy := false
var font: Font

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Closes, calls `swap` (which may take several frames), waits for the new
## picture to be drawn once or twice, and opens.
func run(swap: Callable) -> void:
	busy = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	cover = 0.0
	var closing := create_tween()
	closing.tween_property(self, "cover", 1.0, 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await closing.finished
	await swap.call()
	for k in 3:
		await get_tree().process_frame
	var opening := create_tween()
	opening.tween_property(self, "cover", 2.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await opening.finished
	cover = 0.0
	busy = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	if cover <= 0.0 or cover >= 2.0:
		return
	var w := size.x
	var h := size.y
	var lean := h * 0.45
	var bands := [[Color(0.0, 0.8, 1.0), 0.0], [Color(0.93, 0.95, 1.0), 0.07], [Color(0.015, 0.02, 0.05), 0.14]]
	for band: Array in bands:
		var lag: float = band[1]
		var closing := clampf((cover - lag) / (1.0 - 0.14), 0.0, 1.0)
		var opening := clampf((cover - 1.0 - (0.14 - lag)) / (1.0 - 0.14), 0.0, 1.0)
		var left := -lean + (w + lean * 2.0) * opening
		var right := -lean + (w + lean * 2.0) * closing
		if right - left < 2.0:
			continue
		draw_colored_polygon(PackedVector2Array([Vector2(left + lean, 0), Vector2(right + lean, 0),
			Vector2(right - lean, h), Vector2(left - lean, h)]), band[0])
	# the name rides the dark band while the screen is covered
	var shown := clampf(1.0 - absf(cover - 1.0) * 3.0, 0.0, 1.0)
	if shown > 0.0 and font:
		draw_string(font, Vector2(0, h / 2.0 + 18.0), "FORMULA 1", HORIZONTAL_ALIGNMENT_CENTER, w, 58, Color(1, 1, 1, shown))
		draw_rect(Rect2(w / 2.0 - 140.0 * shown, h / 2.0 + 36.0, 280.0 * shown, 4.0), Color(0.0, 0.8, 1.0, shown))
