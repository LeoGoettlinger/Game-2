class_name AIDriver
extends RefCounted
## Competitive Racing AI with Curvature Lookahead, Apex Line Selection,
## Dynamic Overtaking Avoidance, Intentional Drifting, Nitro Usage, and Fair Pacing.

var driver_name: String = "AI Racer"
var base_skill: float = 0.92
var aggression: float = 0.70
var preferred_lane: float = 0.0
var _overtake_offset: float = 0.0
var _lane_seed: float = 0.0


func configure(cfg: Dictionary, difficulty: int, slot_index: int) -> void:
	driver_name = str(cfg.get("name", "AI %d" % slot_index))
	var raw_skill := float(cfg.get("skill", 0.92))
	aggression = float(cfg.get("aggression", 0.70))
	_lane_seed = float(slot_index) * 1.73
	preferred_lane = clampf((float(slot_index % 3) - 1.0) * 2.2, -3.5, 3.5)

	var diff_mult := 0.92
	match difficulty:
		GameState.Difficulty.EASY:
			diff_mult = 0.80
		GameState.Difficulty.NORMAL:
			diff_mult = 0.92
		GameState.Difficulty.PRO:
			diff_mult = 1.02
	base_skill = raw_skill * diff_mult


func compute_input(
	phys: CarPhysics,
	spline: TrackSpline,
	all_cars: Array,
	player_progress: float,
	self_progress: float,
	dt: float
) -> Dictionary:
	# 1. Sample upcoming curvature at 3 lookahead distances
	var look_near := spline.sample_at_distance(phys.spline_distance + 24.0)
	var look_mid := spline.sample_at_distance(phys.spline_distance + 48.0)
	var look_far := spline.sample_at_distance(phys.spline_distance + 78.0)

	var curv_near := float(look_near["curvature"])
	var curv_mid := float(look_mid["curvature"])
	var curv_far := float(look_far["curvature"])
	var max_curv := maxf(absf(curv_near), maxf(absf(curv_mid), absf(curv_far) * 0.85))

	# 2. Apex racing line + overtaking obstacle avoidance
	var hw := float(look_near["half_width"])
	var apex_target := preferred_lane * 0.45
	if absf(curv_mid) > 0.008:
		# Cut toward the inside of upcoming corner
		apex_target = signf(curv_mid) * (hw * 0.56)

	var avoid_shift := 0.0
	for other in all_cars:
		if other == null or other.physics == phys:
			continue
		var rel: Vector3 = other.physics.world_pos - phys.world_pos
		var d_sq := rel.x * rel.x + rel.z * rel.z
		if d_sq > 1.0 and d_sq < 420.0:
			var forward_gap: float = rel.dot(phys.surface_forward)
			if forward_gap > 1.0 and forward_gap < 19.0:
				var lat_gap: float = other.physics.lateral_offset - phys.lateral_offset
				if absf(lat_gap) < 3.6:
					var pass_dir := -1.0 if lat_gap >= 0.0 else 1.0
					if absf(phys.lateral_offset + pass_dir * 4.2) > hw - 1.5:
						pass_dir = -pass_dir
					avoid_shift = pass_dir * (4.0 + aggression * 1.4)
					break

	_overtake_offset = lerpf(_overtake_offset, avoid_shift, dt * 4.5)
	var desired_lat := clampf(apex_target + _overtake_offset, -(hw - 1.6), hw - 1.6)

	# 3. Pure-Pursuit Steering Target
	var aim_dist := clampf(16.0 + phys.speed_mps * 0.34, 16.0, 42.0)
	var aim_frame := spline.sample_at_distance(phys.spline_distance + aim_dist)
	var aim_pos: Vector3 = aim_frame["pos"] + (aim_frame["right"] as Vector3) * desired_lat
	var to_aim := aim_pos - phys.world_pos
	to_aim.y = 0.0

	var desired_yaw := atan2(-to_aim.x, -to_aim.z)
	var yaw_err := wrapf(desired_yaw - phys.heading_yaw, -PI, PI)
	# Positive steer = turn right (negative yaw delta)
	var steer := clampf(-yaw_err * 2.25, -1.0, 1.0)

	# 4. Corner Speed Target + Subtle Fair Rubber-Banding
	var gap := self_progress - player_progress # > 0 means AI is ahead of player
	var rubber_band := 1.0
	if gap > 55.0:
		rubber_band = clampf(1.0 - (gap - 55.0) * 0.0014, 0.88, 1.0)
	elif gap < -55.0:
		rubber_band = clampf(1.0 + (-gap - 55.0) * 0.0012, 1.0, 1.09)

	var pace := base_skill * rubber_band
	var corner_speed := phys.top_speed * pace
	if max_curv > 0.006:
		corner_speed = minf(corner_speed, clampf(2.45 / maxf(0.008, max_curv), 28.0, phys.top_speed) * pace)

	var throttle := 1.0
	var brake := 0.0
	if phys.forward_speed > corner_speed + 5.5:
		throttle = 0.15
		brake = clampf((phys.forward_speed - corner_speed) / 22.0, 0.15, 0.85)
	elif phys.forward_speed > corner_speed + 1.0:
		throttle = 0.65

	# 5. Drift through sharper curves & Nitro on open straights
	var want_drift := (absf(curv_near) > 0.014 or absf(yaw_err) > 0.30) and phys.forward_speed > 26.0 and absf(steer) > 0.42
	var want_nitro := (max_curv < 0.007 and absf(yaw_err) < 0.14 and phys.nitro_fuel > 45.0 and phys.forward_speed > 35.0 and pace >= 0.88)

	# Recovery if stuck facing wrong way
	if phys.wrong_way and phys.speed_mps < 8.0:
		throttle = 0.8
		brake = 0.0
		want_drift = false

	return {
		"throttle": throttle,
		"brake": brake,
		"steer": steer,
		"drift": want_drift,
		"nitro": want_nitro,
	}
