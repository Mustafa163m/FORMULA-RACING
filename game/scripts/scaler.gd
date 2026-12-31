class_name Scaler
extends RefCounted
## Dynamic resolution, as the big racing games do it: the picture is drawn at
## full sharpness while the phone keeps up, and only when frames start to run
## late is the 3D drawn a little smaller and sharpened back up.

const LOWEST := 0.72

var scale := 1.0
var _sum := 0.0
var _frames := 0
var _good := 0.0 # seconds on time in a row
var _patience := 6.0 # grows each time going back up does not hold
var _raised := false

func step(view: Viewport, delta: float, cap: int, racing: bool) -> void:
	if not racing:
		if scale != 1.0:
			_apply(view, 1.0)
		_sum = 0.0
		_frames = 0
		_good = 0.0
		return
	# a single hitch is not a busy GPU
	_sum += minf(delta, 0.1)
	_frames += 1
	if _sum < 1.0:
		return
	var average := _sum / _frames
	var budget := 1.0 / cap
	if average > budget * 1.18:
		if _raised:
			_patience = minf(_patience * 2.0, 60.0)
		_raised = false
		_good = 0.0
		_apply(view, maxf(scale - 0.07, LOWEST))
	elif average < budget * 1.06:
		_good += _sum
		if _good >= _patience and scale < 1.0:
			_apply(view, minf(scale + 0.07, 1.0))
			_raised = true
			_good = 0.0
	_sum = 0.0
	_frames = 0

func _apply(view: Viewport, to: float) -> void:
	scale = to
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if to >= 0.999 else Viewport.SCALING_3D_MODE_FSR
	view.scaling_3d_scale = to
