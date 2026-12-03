class_name CarPhysics
extends RefCounted
## Pure Deterministic 60Hz Arcade-Sim Vehicle Physics.
## Spline-surface coupled for zero mesh-seam snags, deep 3-tier Drift-to-Boost,
## Nitro afterburner, Slipstream drafting, Boost Pads, and clean barrier deflection.

const DRIFT_TIER1_TIME: float = 0.65
const DRIFT_TIER2_TIME: float = 1.55
const DRIFT_TIER3_TIME: float = 2.55
const WHEEL_RADIUS: float = 0.34
const COLLISION_RADIUS: float = 1.45

# Tunable vehicle parameters loaded from car JSON
var top_speed: float = 69.0
var acceleration: float = 31.0
var brake_force: float = 54.0
var steer_rate: float = 2.35
var grip_normal: float = 11.5
var grip_drift: float = 3.4
var drift_steer_boost: float = 1.32
var nitro_accel: float = 22.0
var nitro_top_bonus: float = 15.0
var nitro_capacity: float = 100.0
var nitro_burn_rate: float = 26.0
var mass: float = 1.0
var engine_pitch_base: float = 1.0

# Dynamic transform & kinematic state
var world_pos: Vector3 = Vector3.ZERO
var heading_yaw: float = 0.0
var velocity: Vector3 = Vector3.ZERO
var forward_speed: float = 0.0
var lateral_speed: float = 0.0
var speed_mps: float = 0.0
var slip_angle: float = 0.0

# Drivetrain simulation
var gear: int = 1
var rpm_norm: float = 0.22

# Drift & Boost state
var is_drifting: bool = false
var drift_dir: float = 0.0 # -1 left, +1 right
var drift_timer: float = 0.0
var drift_tier: int = 0
var active_drift_points: int = 0
var total_drift_points: int = 0
var mini_turbo_timer: float = 0.0
var mini_turbo_strength: float = 0.0

# Nitro & Slipstream
var nitro_fuel: float = 60.0
var nitro_active: bool = false
var slipstream_factor: float = 0.0
var boost_pad_cooldown: float = 0.0
var drift_charge_rate: float = 1.0
var weather_grip_mult: float = 1.0

# Track projection state
var spline_index: int = -1
var spline_distance: float = 0.0
var lateral_offset: float = 0.0
var is_offroad: bool = false
var wrong_way: bool = false
var surface_pos: Vector3 = Vector3.ZERO
var surface_forward: Vector3 = Vector3.FORWARD
var surface_right: Vector3 = Vector3.RIGHT
var surface_up: Vector3 = Vector3.UP

# Visual suspension feel
var steer_angle: float = 0.0
var body_pitch: float = 0.0
var body_roll: float = 0.0
var is_braking: bool = false
var wheel_spin: float = 0.0

var _prev_forward_speed: float = 0.0


func configure(car_data: Dictionary) -> void:
	var p: Dictionary = car_data.get("physics", {})
	top_speed = float(p.get("top_speed", 69.0))
	acceleration = float(p.get("acceleration", 31.0))
	brake_force = float(p.get("brake_force", 54.0))
	steer_rate = float(p.get("steer_rate", 2.35))
	grip_normal = float(p.get("grip_normal", 11.5))
	grip_drift = float(p.get("grip_drift", 3.4))
	drift_steer_boost = float(p.get("drift_steer_boost", 1.32))
	drift_charge_rate = float(p.get("drift_charge_rate", 1.0))
	nitro_accel = float(p.get("nitro_accel", 22.0))
	nitro_top_bonus = float(p.get("nitro_top_bonus", 15.0))
	nitro_capacity = float(p.get("nitro_capacity", 100.0))
	nitro_burn_rate = float(p.get("nitro_burn_rate", 26.0))
	mass = float(p.get("mass", 1.0))
	engine_pitch_base = float(p.get("engine_pitch_base", 1.0))
	nitro_fuel = nitro_capacity * 0.55


func place_on_spline(spline: TrackSpline, dist: float, lat_offset: float) -> void:
	var f := spline.sample_at_distance(dist)
	surface_pos = f["pos"]
	surface_forward = f["forward"]
	surface_right = f["right"]
	surface_up = f["up"]
	world_pos = surface_pos + surface_right * lat_offset
	heading_yaw = atan2(-surface_forward.x, -surface_forward.z)
	velocity = Vector3.ZERO
	forward_speed = 0.0
	lateral_speed = 0.0
	speed_mps = 0.0
	slip_angle = 0.0
	spline_index = int(f["index"])
	spline_distance = float(f["distance"])
	lateral_offset = lat_offset
	is_drifting = false
	drift_dir = 0.0
	drift_timer = 0.0
	drift_tier = 0
	active_drift_points = 0
	mini_turbo_timer = 0.0
	mini_turbo_strength = 0.0
	nitro_active = false
	slipstream_factor = 0.0
	is_offroad = false
	wrong_way = false
	body_pitch = 0.0
	body_roll = 0.0
	steer_angle = 0.0
	_prev_forward_speed = 0.0


func reset_to_track(spline: TrackSpline) -> void:
	var keep_dist := spline_distance
	var keep_nitro := nitro_fuel
	var keep_pts := total_drift_points
	place_on_spline(spline, keep_dist, 0.0)
	nitro_fuel = keep_nitro
	total_drift_points = keep_pts


func step(
	dt: float,
	input_state: Dictionary,
	spline: TrackSpline,
	boost_pad_distances: Array[float] = [],
	can_drive: bool = true
) -> Dictionary:
	var events := {
		"drift_boost_tier": 0,
		"drift_points_banked": 0,
		"wall_hit": 0.0,
		"boost_pad_hit": false,
	}

	var throttle := clampf(float(input_state.get("throttle", 0.0)), 0.0, 1.0)
	var brake := clampf(float(input_state.get("brake", 0.0)), 0.0, 1.0)
	var steer_in := clampf(float(input_state.get("steer", 0.0)), -1.0, 1.0)
	var drift_held := bool(input_state.get("drift", false))
	var nitro_held := bool(input_state.get("nitro", false))

	if not can_drive:
		# Allow engine revving during countdown!
		rpm_norm = lerpf(rpm_norm, 0.22 + throttle * 0.68, dt * 8.0)
		steer_angle = lerpf(steer_angle, steer_in * 0.42, dt * 10.0)
		is_braking = brake > 0.1
		return events

	if boost_pad_cooldown > 0.0:
		boost_pad_cooldown = maxf(0.0, boost_pad_cooldown - dt)

	# 1. Project onto Track Spline to read surface slope, elevation & boundaries
	var proj := spline.project_point(world_pos, spline_index)
	spline_index = int(proj["index"])
	spline_distance = float(proj["distance"])
	lateral_offset = float(proj["lateral"])
	var frame: Dictionary = proj["frame"]
	surface_pos = frame["pos"]
	surface_forward = frame["forward"]
	surface_right = frame["right"]
	surface_up = frame["up"]
	var half_width := float(frame["half_width"])

	# 2. Car local horizontal basis (-Z forward in Godot)
	var car_fwd := Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))
	var car_right := Vector3(cos(heading_yaw), 0.0, -sin(heading_yaw))

	var vel_xz := Vector3(velocity.x, 0.0, velocity.z)
	forward_speed = vel_xz.dot(car_fwd)
	lateral_speed = vel_xz.dot(car_right)
	speed_mps = vel_xz.length()

	# 3. Steering & Drift State Machine
	steer_angle = lerpf(steer_angle, steer_in * 0.44, dt * 12.0)

	var can_start_drift := drift_held and forward_speed > 15.0 and absf(steer_in) > 0.14 and absf(lateral_offset) <= half_width + 2.1
	if not is_drifting and can_start_drift:
		is_drifting = true
		drift_dir = signf(steer_in)
		drift_timer = 0.0
		drift_tier = 0
		active_drift_points = 0
	elif is_drifting:
		if not drift_held or forward_speed < 12.5:
			# Exit drift & fire Mini-Turbo if charged!
			if drift_tier > 0:
				events["drift_boost_tier"] = drift_tier
				events["drift_points_banked"] = active_drift_points
				total_drift_points += active_drift_points
				match drift_tier:
					1:
						mini_turbo_timer = 0.65
						mini_turbo_strength = 0.20
					2:
						mini_turbo_timer = 1.05
						mini_turbo_strength = 0.30
					3:
						mini_turbo_timer = 1.50
						mini_turbo_strength = 0.42
			is_drifting = false
			drift_dir = 0.0
			drift_timer = 0.0
			drift_tier = 0
			active_drift_points = 0
		else:
			# Sustain drift: charge boost tier & drift score + refill nitro
			var charge_mult := 1.0 + clampf(absf(slip_angle) * 1.4, 0.0, 0.85)
			if signf(steer_in) == drift_dir:
				charge_mult += 0.25
			drift_timer += dt * charge_mult * drift_charge_rate
			if drift_timer >= DRIFT_TIER3_TIME:
				drift_tier = 3
			elif drift_timer >= DRIFT_TIER2_TIME:
				drift_tier = 2
			elif drift_timer >= DRIFT_TIER1_TIME:
				drift_tier = 1
			var rate := 85.0 + forward_speed * 2.4 + float(drift_tier) * 55.0
			active_drift_points += int(round(rate * dt))
			nitro_fuel = minf(nitro_capacity, nitro_fuel + (8.5 + float(drift_tier) * 2.5) * dt)

	# Speed-sensitive steering response
	var speed_ratio := clampf(absf(forward_speed) / maxf(1.0, top_speed), 0.0, 1.2)
	var low_speed_ramp := clampf(absf(forward_speed) / 7.5, 0.0, 1.0)
	var high_speed_damping := lerpf(1.0, 0.56, clampf(speed_ratio, 0.0, 1.0))
	var reverse_sign := -1.0 if forward_speed < -0.5 else 1.0

	var effective_steer := steer_in
	var turn_mult := steer_rate * low_speed_ramp * high_speed_damping * reverse_sign
	if is_drifting:
		# Responsive arcade drift arc (Mario Kart / OutRun style):
		# steer INTO turn (+1) -> tight apex carve; neutral (0) -> sweeping arc; counter-steer (-1) -> wide exit glide
		var into := steer_in * drift_dir
		var arc := lerpf(0.08, 0.92, clampf((into + 1.0) * 0.5, 0.0, 1.0))
		effective_steer = drift_dir * arc
		turn_mult = clampf(steer_rate * 0.52 * drift_steer_boost, 1.45, 2.25) * lerpf(1.0, 0.78, clampf(speed_ratio, 0.0, 1.0))

	# Positive steer_in = Steer Right -> decreases heading_yaw (right-hand Y-up)
	heading_yaw -= effective_steer * turn_mult * dt
	heading_yaw = wrapf(heading_yaw, -PI, PI)

	# Recompute local axes after yaw update
	car_fwd = Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))
	car_right = Vector3(cos(heading_yaw), 0.0, -sin(heading_yaw))
	forward_speed = vel_xz.dot(car_fwd)
	lateral_speed = vel_xz.dot(car_right)

	# 4. Nitro, Mini-Turbo & Slipstream
	if mini_turbo_timer > 0.0:
		mini_turbo_timer = maxf(0.0, mini_turbo_timer - dt)
		if mini_turbo_timer <= 0.0:
			mini_turbo_strength = 0.0

	var wants_nitro := nitro_held and forward_speed > 8.0 and (nitro_fuel > (1.5 if nitro_active else 6.0))
	nitro_active = wants_nitro
	if nitro_active:
		nitro_fuel = maxf(0.0, nitro_fuel - nitro_burn_rate * dt)
	else:
		# Slow passive nitro trickle + slipstream bonus recharge
		var regen := 1.8 + slipstream_factor * 9.0
		nitro_fuel = minf(nitro_capacity, nitro_fuel + regen * dt)

	# Boost Pad Check
	if boost_pad_cooldown <= 0.0 and absf(lateral_offset) < 3.6:
		for pad_dist in boost_pad_distances:
			var diff := absf(spline_distance - pad_dist)
			diff = minf(diff, spline.total_length - diff)
			if diff < 6.0:
				mini_turbo_timer = maxf(mini_turbo_timer, 1.15)
				mini_turbo_strength = maxf(mini_turbo_strength, 0.36)
				nitro_fuel = minf(nitro_capacity, nitro_fuel + 18.0)
				boost_pad_cooldown = 1.6
				events["boost_pad_hit"] = true
				break

	# 5. Longitudinal Forces (Engine, Braking, Reverse, Aero Drag, Off-road, Slope)
	is_offroad = absf(lateral_offset) > (half_width + 1.15)
	var max_v := top_speed
	if nitro_active:
		max_v += nitro_top_bonus
	if mini_turbo_timer > 0.0:
		max_v += top_speed * mini_turbo_strength * 0.52
	if slipstream_factor > 0.05:
		max_v += 7.5 * slipstream_factor
	if is_offroad and not nitro_active and mini_turbo_timer <= 0.0:
		max_v *= 0.68

	var accel_total := 0.0
	is_braking = false

	if throttle > 0.01:
		# Strong punch off the line, smooth taper approaching top speed
		var torque_curve := lerpf(1.25, 0.38, clampf(forward_speed / maxf(1.0, max_v), 0.0, 1.0))
		accel_total += throttle * acceleration * torque_curve

	if brake > 0.01:
		if forward_speed > 2.0:
			accel_total -= brake * brake_force
			is_braking = true
		else:
			accel_total -= brake * acceleration * 0.55
			is_braking = true

	if nitro_active:
		accel_total += nitro_accel
	if mini_turbo_timer > 0.0:
		accel_total += acceleration * mini_turbo_strength * 1.45
	if slipstream_factor > 0.05 and throttle > 0.2:
		accel_total += 9.5 * slipstream_factor

	# Subtle hill slope gravity effect (feels tactile without bogging down uphill!)
	var road_slope := clampf(surface_forward.y, -0.35, 0.35)
	var facing_dot := car_fwd.dot(Vector3(surface_forward.x, 0.0, surface_forward.z).normalized())
	accel_total -= road_slope * facing_dot * 9.0

	# Rolling + aerodynamic + off-road drag
	var drag := 0.24 if not is_offroad else 1.25
	if is_drifting:
		drag += 0.14
	accel_total -= forward_speed * drag * (0.35 + 0.65 * clampf(absf(forward_speed) / maxf(1.0, top_speed), 0.0, 1.0))

	forward_speed += accel_total * dt
	# Soft top-speed cap & reverse limit
	if forward_speed > max_v:
		forward_speed = lerpf(forward_speed, max_v, dt * 4.5)
	forward_speed = maxf(forward_speed, -16.0)

	# 6. Lateral Tire Grip & Drift Slip Dynamics (weather affects wet/snowy grip!)
	var lat_grip := (grip_drift if is_drifting else grip_normal) * weather_grip_mult
	if is_offroad:
		lat_grip *= 0.65
	lateral_speed = lerpf(lateral_speed, 0.0, clampf(lat_grip * dt, 0.0, 1.0))
	# Cap extreme sideways slide so car stays crisp & controllable
	var max_lat := (19.0 if is_drifting else 9.0)
	lateral_speed = clampf(lateral_speed, -max_lat, max_lat)

	# Recombine world XZ velocity & integrate position
	vel_xz = car_fwd * forward_speed + car_right * lateral_speed
	world_pos.x += vel_xz.x * dt
	world_pos.z += vel_xz.z * dt

	# 7. Re-project onto Spline for Barrier Deflection & Smooth 3D Surface Snapping
	var proj2 := spline.project_point(world_pos, spline_index)
	spline_index = int(proj2["index"])
	spline_distance = float(proj2["distance"])
	lateral_offset = float(proj2["lateral"])
	var f2: Dictionary = proj2["frame"]
	surface_pos = f2["pos"]
	surface_forward = f2["forward"]
	surface_right = f2["right"]
	surface_up = f2["up"]
	var wall_limit := float(f2["half_width"]) + 2.85

	if absf(lateral_offset) > wall_limit:
		var side := signf(lateral_offset)
		var pen := absf(lateral_offset) - wall_limit
		world_pos -= surface_right * (side * pen)
		lateral_offset = side * wall_limit

		var outward_n := surface_right * side
		var vel_into_wall := vel_xz.dot(outward_n)
		if vel_into_wall > 0.0:
			events["wall_hit"] = clampf(vel_into_wall / 28.0, 0.08, 1.0)
			# Reflect normal velocity gently & scrape speed smoothly along barrier
			vel_xz -= outward_n * (vel_into_wall * 1.32)
			vel_xz *= lerpf(0.95, 0.78, clampf(vel_into_wall / 35.0, 0.0, 1.0))
			# Nudge car heading slightly back toward track tangent so player doesn't stay glued to wall
			var track_yaw := atan2(-surface_forward.x, -surface_forward.z)
			var yaw_err := wrapf(track_yaw - heading_yaw, -PI, PI)
			heading_yaw = wrapf(heading_yaw + yaw_err * 0.20, -PI, PI)

	# Exact ground elevation on banked road plane
	var target_y := surface_pos.y + (surface_right.y * lateral_offset)
	world_pos.y = target_y
	velocity = Vector3(vel_xz.x, 0.0, vel_xz.z)

	# 8. Telemetry, Slip Angle, Wrong-Way, Gearbox & Visual Suspension Feel
	speed_mps = vel_xz.length()
	forward_speed = vel_xz.dot(car_fwd)
	lateral_speed = vel_xz.dot(car_right)
	slip_angle = atan2(lateral_speed, maxf(4.0, absf(forward_speed)))

	var fwd_flat := Vector3(surface_forward.x, 0.0, surface_forward.z).normalized()
	wrong_way = (speed_mps > 5.0 and vel_xz.normalized().dot(fwd_flat) < -0.35)

	wheel_spin = wrapf(wheel_spin + (forward_speed / WHEEL_RADIUS) * dt, 0.0, TAU)
	_update_drivetrain(dt, throttle)

	var long_accel := (forward_speed - _prev_forward_speed) / maxf(0.001, dt)
	_prev_forward_speed = forward_speed
	var target_pitch := clampf(long_accel * 0.0022, -0.065, 0.060)
	if nitro_active or mini_turbo_timer > 0.0:
		target_pitch += 0.025
	var target_roll := clampf(-effective_steer * clampf(speed_mps / 42.0, 0.0, 1.0) * 0.095 - slip_angle * 0.14, -0.14, 0.14)
	body_pitch = lerpf(body_pitch, target_pitch, dt * 9.0)
	body_roll = lerpf(body_roll, target_roll, dt * 9.0)

	return events


func _update_drivetrain(dt: float, throttle: float) -> void:
	if forward_speed < -0.5:
		gear = 0
		rpm_norm = lerpf(rpm_norm, clampf(0.25 + absf(forward_speed) / 18.0 * 0.65, 0.2, 0.95), dt * 10.0)
		return
	var norm := clampf(forward_speed / maxf(1.0, top_speed), 0.0, 1.25)
	var thresholds := [0.0, 0.18, 0.36, 0.55, 0.74, 0.92, 1.30]
	var g := 1
	for i in range(1, 7):
		if norm <= thresholds[i]:
			g = i
			break
		g = 6
	gear = g
	var lo := float(thresholds[g - 1])
	var hi := float(thresholds[g])
	var in_gear := clampf((norm - lo) / maxf(0.05, hi - lo), 0.0, 1.0)
	var target_rpm := clampf(0.24 + in_gear * 0.74 + throttle * 0.06, 0.18, 1.02)
	rpm_norm = lerpf(rpm_norm, target_rpm, dt * 11.0)


func get_speed_kmh() -> float:
	return speed_mps * 3.6


func get_speed_mph() -> float:
	return speed_mps * 2.23694


func get_world_transform() -> Transform3D:
	var car_fwd := Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))
	var up := surface_up.normalized()
	var right := car_fwd.cross(up).normalized()
	if right.length_squared() < 0.001:
		right = Vector3(cos(heading_yaw), 0.0, -sin(heading_yaw))
	var aligned_fwd := up.cross(right).normalized()
	var basis := Basis(right, up, -aligned_fwd).orthonormalized()
	return Transform3D(basis, world_pos)


static func resolve_car_pair(a: CarPhysics, b: CarPhysics) -> Dictionary:
	var diff := b.world_pos - a.world_pos
	diff.y = 0.0
	var dist := diff.length()
	var min_dist := COLLISION_RADIUS * 2.0
	if dist <= 0.0001 or dist >= min_dist:
		return {"hit": false, "intensity": 0.0, "pos": Vector3.ZERO}

	var normal := diff / dist
	var overlap := min_dist - dist
	var total_mass := a.mass + b.mass
	var ratio_a := b.mass / total_mass
	var ratio_b := a.mass / total_mass

	a.world_pos -= normal * (overlap * ratio_a)
	b.world_pos += normal * (overlap * ratio_b)

	var rel_vel := b.velocity - a.velocity
	var vel_along := rel_vel.dot(normal)
	var intensity := 0.0
	if vel_along < 0.0:
		var restitution := 0.38
		var impulse := -(1.0 + restitution) * vel_along / (1.0 / a.mass + 1.0 / b.mass)
		a.velocity -= normal * (impulse / a.mass)
		b.velocity += normal * (impulse / b.mass)
		intensity = clampf(absf(vel_along) / 24.0, 0.1, 1.0)

	return {
		"hit": true,
		"intensity": intensity,
		"pos": (a.world_pos + b.world_pos) * 0.5,
	}
