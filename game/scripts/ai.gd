class_name AIDriver
## Follows a racing line, brakes for what is coming, attacks, defends and sometimes gets it wrong.

static func control(car: Car, others: Array[Car], dt: float) -> void:
	var track := car.track
	var v := maxf(car.speed, 0.0)
	var room := track.half_width - 1.2
	car.ai_hold = maxf(car.ai_hold - dt, 0.0)
	car.ai_late = maxf(car.ai_late - dt, 0.0)
	car.ai_wobble = maxf(car.ai_wobble - dt, 0.0)

	# the corner that is coming, and the one right here
	var here := track.curv[track.index_at(car.s + 8.0)]
	var coming := 0.0
	var distance := 24.0
	while distance <= 120.0 and coming == 0.0:
		var k := track.curv[track.index_at(car.s + distance)]
		if absf(k) > 0.008:
			coming = signf(k)
		distance += 16.0
	if absf(here) > 0.008:
		car.ai_defended = false

	# racing line: wide on the way in, towards the inside of the corner just ahead
	var ahead := track.index_at(car.s + 12.0 + v * 0.55)
	var wanted := clampf(track.curv[ahead] * 260.0, -1.0, 1.0) * (track.half_width - 2.0)
	if absf(track.curv[ahead]) < 0.003 and coming != 0.0:
		wanted = -coming * (track.half_width - 2.0) * 0.6

	# the nearest car in the way, and the nearest one chasing
	var front: Car = null
	var front_gap := 9.0 + v * 0.45
	var rear: Car = null
	var rear_gap := 14.0
	for other in others:
		if other == car:
			continue
		var gap := wrapf(other.s - car.s, -track.length * 0.5, track.length * 0.5)
		if gap > 0.0 and gap < front_gap and absf(other.lateral - car.lateral) < 3.0:
			front = other
			front_gap = gap
		elif gap < -4.0 and -gap < rear_gap:
			rear = other
			rear_gap = -gap

	var attacking := false
	if front != null and (v > front.speed - 2.0 or front_gap < 9.0):
		attacking = true
		if car.ai_hold <= 0.0 or car.ai_side == 0.0:
			# the inside of the next corner if there is room, else the wider side
			var side := coming if coming != 0.0 else (-1.0 if front.lateral > 0.0 else 1.0)
			if absf(front.lateral + side * 2.6) > room:
				side = -side
			car.ai_side = side
			car.ai_hold = 1.6 - car.aggression * 0.6
		wanted = clampf(front.lateral + car.ai_side * (3.6 - car.aggression * 0.7), -room, room)
	else:
		car.ai_side = 0.0
		# one defensive move to the inside, then stay there
		if rear != null and coming != 0.0 and car.aggression > 0.45 and rear.speed > car.speed - 1.0:
			if absf(here) < 0.004 and not car.ai_defended:
				car.ai_defended = true
			if car.ai_defended:
				wanted = coming * (track.half_width - 2.0) * car.aggression

	# leave a car's width to whoever is alongside
	for other in others:
		if other == car:
			continue
		if absf(wrapf(other.s - car.s, -track.length * 0.5, track.length * 0.5)) < 5.5:
			var side := 1.0 if car.lateral >= other.lateral else -1.0
			if (wanted - other.lateral) * side < 2.5:
				wanted = clampf(other.lateral + side * 2.5, -room, room)

	# braking: the brave brake later, above all when attacking
	var late := 0.9 + 0.16 * car.aggression + (0.06 if attacking else 0.0)
	var target := target_speed(car, car.skill, late)
	if front != null and front_gap < 7.5 and absf(front.lateral - car.lateral) < 1.9:
		target = minf(target, front.speed + 1.0)

	# mistakes happen on the way into a corner, more often with someone close behind
	var must_brake := v > target + 1.0
	if must_brake and not car.ai_braking and v > 30.0:
		var chance := (1.0 - car.consistency) * (1.6 if rear != null else 1.0)
		if randf() < chance * 0.5:
			if randf() < 0.55:
				car.ai_late = randf_range(0.12, 0.32)
			else:
				car.ai_wobble = randf_range(0.6, 1.3)
				car.ai_error = randf_range(1.2, 2.8) * (-1.0 if randf() < 0.5 else 1.0)
	car.ai_braking = must_brake
	if car.ai_wobble > 0.0:
		wanted = clampf(wanted + car.ai_error, -room, room)

	car.lane = move_toward(car.lane, wanted, dt * (3.5 + 2.0 * car.aggression))

	var look := 9.0 + v * 0.28
	var goal := track.point_at(car.s + look, car.lane)
	var to := goal - car.position
	# aim by where the car is really travelling, which lags the nose when the tyres slip
	var heading := car.yaw
	if v > 10.0:
		heading = lerp_angle(car.yaw, atan2(car.velocity.x, car.velocity.z), 0.5)
	var angle := wrapf(atan2(to.x, to.z) - heading, -PI, PI)
	# pure pursuit: the turn rate that reaches the goal, as a share of the available rate
	var rate := 2.0 * maxf(v, 4.0) * sin(angle) / maxf(to.length(), 1.0)
	car.steer = clampf(-rate / car.turn_limit(v), -1.0, 1.0)

	if car.ai_late > 0.0:
		car.brake = 0.0
		car.throttle = 0.3
	elif must_brake:
		car.brake = clampf((v - target) / 7.0, 0.15, 1.0)
		car.throttle = 0.0
	else:
		car.brake = 0.0
		car.throttle = clampf((target - v) * 0.5 + 0.25, 0.0, 1.0) * clampf(car.skill + 0.06, 0.0, 1.0)
		if absf(car.steer) > 0.8 and v > 25.0:
			car.throttle *= 0.6

## The fastest speed now that still allows every corner ahead to be made.
static func target_speed(car: Car, skill: float, late := 1.0) -> float:
	var track := car.track
	var target := 101.0
	var rubber := car.surface * car.tyres * car.tyre_grip()
	var brake_rate := minf(27.0 * skill * late, 29.0) * car.surface * car.brakes
	var distance := 0.0
	while distance < 320.0:
		var i := track.index_at(car.s + distance)
		var k := absf(track.curv[i])
		if k > 0.0015:
			var radius := 1.0 / k
			var denom := 1.0 - 0.0046 * rubber * radius
			var corner := 101.0
			if denom > 0.05:
				corner = sqrt(Car.G * 1.75 * skill * rubber * radius / denom) * 1.02
			target = minf(target, sqrt(corner * corner + 2.0 * brake_rate * maxf(distance - 8.0, 0.0)))
		distance += 8.0
	return target
