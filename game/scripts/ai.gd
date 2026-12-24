class_name AIDriver
## Follows a racing line, brakes for what is coming and moves around slower cars.

static func control(car: Car, others: Array[Car], dt: float) -> void:
	var track := car.track
	var v := maxf(car.speed, 0.0)

	var target := target_speed(car, car.skill)

	# racing line: towards the inside of the corner just ahead
	var ahead := track.index_at(car.s + 12.0 + v * 0.55)
	var wanted := clampf(track.curv[ahead] * 260.0, -1.0, 1.0) * (track.half_width - 2.0)
	for other in others:
		if other == car:
			continue
		var gap := fposmod(other.s - car.s, track.length)
		if gap > 0.0 and gap < 9.0 + v * 0.22 and absf(other.lateral - car.lateral) < 2.6:
			var dir := -1.0 if other.lateral > 0.0 else 1.0
			wanted = clampf(other.lateral + dir * 3.4, -track.half_width + 1.2, track.half_width - 1.2)
			if gap < 7.0 and absf(other.lateral - car.lateral) < 1.9:
				target = minf(target, other.speed + 1.0)
	car.lane = move_toward(car.lane, wanted, dt * 4.5)

	var look := 9.0 + v * 0.28
	var goal := track.point_at(car.s + look, car.lane)
	var to := goal - car.position
	var angle := wrapf(atan2(to.x, to.z) - car.yaw, -PI, PI)
	# pure pursuit: the turn rate that reaches the goal, as a share of the available rate
	var rate := 2.0 * maxf(v, 4.0) * sin(angle) / maxf(to.length(), 1.0)
	var grip := minf(Car.G * 1.75 + 0.0046 * v * v, 48.0)
	var available := minf(2.3, grip / maxf(v, 1.0))
	car.steer = clampf(-rate / available, -1.0, 1.0)

	if v > target + 1.0:
		car.brake = clampf((v - target) / 7.0, 0.15, 1.0)
		car.throttle = 0.0
	else:
		car.brake = 0.0
		car.throttle = clampf((target - v) * 0.5 + 0.25, 0.0, 1.0) * clampf(car.skill + 0.06, 0.0, 1.0)
		if absf(car.steer) > 0.8 and v > 25.0:
			car.throttle *= 0.6

## The fastest speed now that still allows every corner ahead to be made.
static func target_speed(car: Car, skill: float) -> float:
	var track := car.track
	var target := 101.0
	var brake_rate := 27.0 * skill * car.surface * car.brakes
	var distance := 0.0
	while distance < 320.0:
		var i := track.index_at(car.s + distance)
		var k := absf(track.curv[i])
		if k > 0.0015:
			var radius := 1.0 / k
			var denom := 1.0 - 0.0046 * radius
			var corner := 101.0
			if denom > 0.05:
				corner = sqrt(Car.G * 1.75 * skill * car.surface * car.tyres * radius / denom) * 1.04
			target = minf(target, sqrt(corner * corner + 2.0 * brake_rate * maxf(distance - 8.0, 0.0)))
		distance += 8.0
	return target
