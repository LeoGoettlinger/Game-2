class_name CarController
extends Node3D
## Integrates CarPhysics, CarVisuals, Player/AI input, Lap/Checkpoint validation, and Audio/EventBus hooks.

var racer_id: String = "player"
var display_name: String = "YOU"
var car_id: String = "solaris_gt"
var car_name: String = "SOLARIS GT"
var is_player: bool = false
var is_remote_networked: bool = false
var is_human_racer: bool = false

var physics: CarPhysics
var visuals: CarVisuals
var ai_driver: AIDriver

# Lap, Checkpoint & Sector Split Progress
var current_lap: int = 1
var completed_laps: int = 0
var checkpoint_mask: int = 0 # 4 bits: 20%, 45%, 70%, 90%
var lap_timer: float = 0.0
var total_race_time: float = 0.0
var best_lap_time: float = 0.0
var finished: bool = false
var eliminated: bool = false
var finish_time: float = 0.0
var race_position: int = 1
var drift_combo: int = 1
var drift_combo_timer: float = 0.0
var drift_attack_score: int = 0

var _lap_splits: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _best_splits: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _prev_gear: int = 1

# Remote interpolation targets (Online Multiplayer)
var _net_has_state: bool = false
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_vel: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0
var _net_progress: float = 0.0

var _prev_spline_dist: float = 0.0
var _prev_wrong_way: bool = false
var _prev_slipstream: bool = false
var _last_drift_pts: int = 0
var _reset_cooldown: float = 0.0


func setup(
	p_racer_id: String,
	p_display_name: String,
	p_car_id: String,
	livery_index: int,
	p_is_player: bool,
	ai_cfg: Dictionary,
	difficulty: int,
	slot_index: int,
	is_night: bool,
	world_parent: Node3D,
	p_is_remote_networked: bool = false,
	p_is_human_racer: bool = false,
	p_weather: String = "clear",
	p_ignore_upgrades: bool = false
) -> void:
	racer_id = p_racer_id
	display_name = p_display_name
	car_id = p_car_id
	is_player = p_is_player
	is_remote_networked = p_is_remote_networked
	is_human_racer = p_is_player or p_is_human_racer
	eliminated = false
	drift_combo = 1
	drift_combo_timer = 0.0
	drift_attack_score = 0

	var car_data: Dictionary = SaveManager.get_effective_car_data(car_id, p_ignore_upgrades) if is_player else DataManager.get_car(car_id)
	car_name = str(car_data.get("name", car_id))

	physics = CarPhysics.new()
	physics.configure(car_data)
	if p_weather == "rain":
		physics.weather_grip_mult = 0.84
	elif p_weather == "snow":
		physics.weather_grip_mult = 0.78
	else:
		physics.weather_grip_mult = 1.0

	visuals = CarVisuals.new()
	visuals.name = "Visuals"
	add_child(visuals)
	visuals.setup(car_data, livery_index, false, is_night or p_weather == "fog" or p_weather == "rain")
	visuals.set_weather(p_weather)
	if is_player:
		visuals.setup_skidmark_pool(world_parent)
	else:
		visuals.setup_nameplate(display_name, is_human_racer)

	if not is_player and not is_remote_networked:
		ai_driver = AIDriver.new()
		ai_driver.configure(ai_cfg, difficulty, slot_index)


func place_on_grid(spline: TrackSpline, start_dist: float, lat_offset: float) -> void:
	physics.place_on_spline(spline, start_dist, lat_offset)
	global_transform = physics.get_world_transform()
	_prev_spline_dist = physics.spline_distance
	_net_target_pos = physics.world_pos
	_net_target_yaw = physics.heading_yaw
	_net_target_vel = Vector3.ZERO
	_net_has_state = false
	_net_progress = start_dist - spline.total_length if start_dist > spline.total_length * 0.75 else start_dist
	current_lap = 1
	completed_laps = 0
	checkpoint_mask = 0
	lap_timer = 0.0
	total_race_time = 0.0
	best_lap_time = 0.0
	finished = false
	finish_time = 0.0
	_lap_splits = [0.0, 0.0, 0.0, 0.0]
	_best_splits = [0.0, 0.0, 0.0, 0.0]
	_prev_gear = 1


func get_total_progress(track_length: float) -> float:
	if is_remote_networked and _net_has_state:
		return _net_progress
	# Handle cars sitting behind start line before lap 1 starts
	var s := physics.spline_distance
	if completed_laps == 0 and checkpoint_mask == 0 and s > track_length * 0.75:
		return s - track_length
	return float(completed_laps) * track_length + s


func export_network_state(track_length: float) -> Dictionary:
	return {
		"id": racer_id,
		"x": snappedf(physics.world_pos.x, 0.01),
		"y": snappedf(physics.world_pos.y, 0.01),
		"z": snappedf(physics.world_pos.z, 0.01),
		"yaw": snappedf(physics.heading_yaw, 0.002),
		"vx": snappedf(physics.velocity.x, 0.05),
		"vz": snappedf(physics.velocity.z, 0.05),
		"st": snappedf(physics.steer_angle, 0.01),
		"dr": physics.is_drifting,
		"dt": physics.drift_tier,
		"ni": physics.nitro_active,
		"mt": physics.mini_turbo_timer > 0.0,
		"br": physics.is_braking,
		"lap": current_lap,
		"cl": completed_laps,
		"pr": snappedf(get_total_progress(track_length), 0.1),
		"fin": finished,
		"ft": snappedf(finish_time, 0.01),
		"bl": snappedf(best_lap_time, 0.01),
	}


func apply_network_state(d: Dictionary) -> void:
	_net_has_state = true
	_net_target_pos = Vector3(float(d.get("x", physics.world_pos.x)), float(d.get("y", physics.world_pos.y)), float(d.get("z", physics.world_pos.z)))
	_net_target_vel = Vector3(float(d.get("vx", 0.0)), 0.0, float(d.get("vz", 0.0)))
	_net_target_yaw = float(d.get("yaw", physics.heading_yaw))
	physics.steer_angle = float(d.get("st", 0.0))
	physics.is_drifting = bool(d.get("dr", false))
	physics.drift_tier = int(d.get("dt", 0))
	physics.nitro_active = bool(d.get("ni", false))
	physics.mini_turbo_timer = 0.25 if bool(d.get("mt", false)) else 0.0
	physics.is_braking = bool(d.get("br", false))
	current_lap = int(d.get("lap", current_lap))
	completed_laps = int(d.get("cl", completed_laps))
	_net_progress = float(d.get("pr", _net_progress))
	finished = bool(d.get("fin", finished))
	finish_time = float(d.get("ft", finish_time))
	best_lap_time = float(d.get("bl", best_lap_time))


func step_remote_interpolated(dt: float, spline: TrackSpline) -> void:
	if _net_has_state:
		# Dead-reckon target slightly along velocity for buttery motion between 25Hz packets
		_net_target_pos += _net_target_vel * dt * 0.65
		var dist_err: float = physics.world_pos.distance_to(_net_target_pos)
		if dist_err > 18.0:
			physics.world_pos = _net_target_pos
			physics.heading_yaw = _net_target_yaw
		else:
			physics.world_pos = physics.world_pos.lerp(_net_target_pos, clampf(dt * 14.0, 0.0, 1.0))
			var yaw_diff: float = wrapf(_net_target_yaw - physics.heading_yaw, -PI, PI)
			physics.heading_yaw = wrapf(physics.heading_yaw + yaw_diff * clampf(dt * 14.0, 0.0, 1.0), -PI, PI)
		physics.velocity = _net_target_vel
		physics.speed_mps = _net_target_vel.length()
		physics.forward_speed = physics.speed_mps
		physics.wheel_spin = wrapf(physics.wheel_spin + (physics.speed_mps / CarPhysics.WHEEL_RADIUS) * dt, 0.0, TAU)
		var proj := spline.project_point(physics.world_pos, physics.spline_index)
		physics.spline_index = int(proj["index"])
		physics.spline_distance = float(proj["distance"])
		physics.lateral_offset = float(proj["lateral"])
		var f: Dictionary = proj["frame"]
		physics.surface_up = f["up"]
		physics.surface_forward = f["forward"]
		physics.surface_right = f["right"]
		physics.world_pos.y = (f["pos"] as Vector3).y + physics.surface_right.y * physics.lateral_offset

	global_transform = physics.get_world_transform()
	visuals.update_from_physics(physics, dt)


func step_vehicle(
	dt: float,
	spline: TrackSpline,
	boost_pad_distances: Array[float],
	all_cars: Array,
	player_progress: float,
	can_drive: bool,
	total_laps: int
) -> Dictionary:
	var lap_completed_info := {}

	if _reset_cooldown > 0.0:
		_reset_cooldown = maxf(0.0, _reset_cooldown - dt)

	var input_state: Dictionary
	if eliminated:
		input_state = {"throttle": 0.0, "brake": 1.0, "steer": 0.0, "drift": false, "nitro": false}
	elif is_player and not finished:
		input_state = _read_player_input()
		if can_drive and Input.is_action_just_pressed("reset_car") and _reset_cooldown <= 0.0:
			physics.reset_to_track(spline)
			_reset_cooldown = 1.2
	else:
		# AI drives opponents AND takes over player car gracefully after crossing finish line!
		if ai_driver == null:
			ai_driver = AIDriver.new()
			ai_driver.configure({"name": display_name, "skill": 0.90, "aggression": 0.5}, GameState.Difficulty.NORMAL, 0)
		var self_prog := get_total_progress(spline.total_length)
		input_state = ai_driver.compute_input(physics, spline, all_cars, player_progress, self_prog, dt)

	# Slipstream check behind cars ahead
	_update_slipstream(dt, all_cars)

	var events := physics.step(dt, input_state, spline, boost_pad_distances, can_drive)
	if physics.gear > _prev_gear and physics.forward_speed > 26.0:
		visuals.trigger_backfire()
	_prev_gear = physics.gear
	global_transform = physics.get_world_transform()
	visuals.update_from_physics(physics, dt)

	if can_drive and not finished:
		lap_timer += dt
		total_race_time += dt
		lap_completed_info = _update_lap_progress(spline.total_length, total_laps)

	# Emit player telemetry events & audio feedback
	if is_player:
		if drift_combo_timer > 0.0 and not physics.is_drifting:
			drift_combo_timer -= dt
			if drift_combo_timer <= 0.0:
				drift_combo = 1

		var tier := int(events.get("drift_boost_tier", 0))
		if tier > 0:
			var banked := int(events.get("drift_points_banked", 0))
			var mult_pts: int = banked * drift_combo
			drift_attack_score += mult_pts
			drift_combo = mini(5, drift_combo + 1)
			drift_combo_timer = 4.2
			EventBus.drift_boost_triggered.emit(tier, mult_pts)
			AudioManager.play_sfx("drift_boost", -2.0, 0.92 + float(tier) * 0.14)

		if physics.is_drifting:
			if physics.active_drift_points != _last_drift_pts:
				_last_drift_pts = physics.active_drift_points
				EventBus.drift_score_updated.emit(physics.active_drift_points, physics.drift_tier)
		elif _last_drift_pts != 0:
			_last_drift_pts = 0
			EventBus.drift_score_updated.emit(0, 0)

		if bool(events.get("boost_pad_hit", false)):
			EventBus.boost_pad_hit.emit(racer_id)
			AudioManager.play_sfx("drift_boost", -1.5, 1.22)

		var wall_hit := float(events.get("wall_hit", 0.0))
		if wall_hit > 0.05:
			EventBus.car_collision.emit(racer_id, wall_hit, physics.world_pos)
			AudioManager.play_sfx("collision", lerpf(-14.0, -2.0, wall_hit), randf_range(0.88, 1.12))

		if physics.wrong_way != _prev_wrong_way:
			_prev_wrong_way = physics.wrong_way
			EventBus.wrong_way_changed.emit(physics.wrong_way)

		var slip_active := physics.slipstream_factor > 0.35
		if slip_active != _prev_slipstream:
			_prev_slipstream = slip_active
			EventBus.slipstream_changed.emit(slip_active, physics.slipstream_factor)

		var drift_aud := clampf(absf(physics.slip_angle) * 2.4, 0.0, 1.0) if (physics.is_drifting and physics.speed_mps > 12.0) else 0.0
		AudioManager.update_vehicle_audio(
			physics.rpm_norm,
			physics.engine_pitch_base,
			clampf(physics.speed_mps / maxf(1.0, physics.top_speed), 0.0, 1.2),
			drift_aud,
			physics.nitro_active or physics.mini_turbo_timer > 0.0,
			get_tree().paused
		)

	return lap_completed_info


func _read_player_input() -> Dictionary:
	var throttle := Input.get_action_strength("throttle")
	var brake := Input.get_action_strength("brake")
	var steer := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	return {
		"throttle": throttle,
		"brake": brake,
		"steer": clampf(steer, -1.0, 1.0),
		"drift": Input.is_action_pressed("drift"),
		"nitro": Input.is_action_pressed("nitro"),
	}


func _update_slipstream(dt: float, all_cars: Array) -> void:
	var drafting := false
	if physics.forward_speed > 32.0:
		var car_fwd := Vector3(-sin(physics.heading_yaw), 0.0, -cos(physics.heading_yaw))
		var car_right := Vector3(cos(physics.heading_yaw), 0.0, -sin(physics.heading_yaw))
		for other in all_cars:
			if other == null or other == self:
				continue
			var rel: Vector3 = other.physics.world_pos - physics.world_pos
			var ahead := rel.dot(car_fwd)
			var side := absf(rel.dot(car_right))
			if ahead > 4.5 and ahead < 23.0 and side < 2.4:
				drafting = true
				break
	if drafting:
		physics.slipstream_factor = minf(1.0, physics.slipstream_factor + dt * 1.4)
	else:
		physics.slipstream_factor = maxf(0.0, physics.slipstream_factor - dt * 1.9)


func _update_lap_progress(track_length: float, total_laps: int) -> Dictionary:
	var cur := physics.spline_distance
	var frac := cur / maxf(1.0, track_length)
	var hit_sector: int = -1
	if frac >= 0.18 and frac < 0.38:
		if (checkpoint_mask & 1) == 0:
			hit_sector = 0
		checkpoint_mask |= 1
	elif frac >= 0.42 and frac < 0.62:
		if (checkpoint_mask & 2) == 0:
			hit_sector = 1
		checkpoint_mask |= 2
	elif frac >= 0.66 and frac < 0.85:
		if (checkpoint_mask & 4) == 0:
			hit_sector = 2
		checkpoint_mask |= 4
	elif frac >= 0.86:
		if (checkpoint_mask & 8) == 0:
			hit_sector = 3
		checkpoint_mask |= 8

	if hit_sector >= 0 and is_player:
		_lap_splits[hit_sector] = lap_timer
		if _best_splits[hit_sector] > 0.0:
			var delta_sec: float = lap_timer - _best_splits[hit_sector]
			EventBus.sector_split_updated.emit(hit_sector + 1, delta_sec, true)
		else:
			EventBus.sector_split_updated.emit(hit_sector + 1, 0.0, false)

	var result := {}
	# Detect clean crossing from end of lap (> 82%) to start (< 20%) with all 4 checkpoints hit
	if _prev_spline_dist > track_length * 0.82 and cur < track_length * 0.20 and checkpoint_mask == 15:
		var finished_lap_time := lap_timer
		var is_best := false
		if best_lap_time <= 0.0 or finished_lap_time < best_lap_time:
			best_lap_time = finished_lap_time
			is_best = true
			for s_i in range(4):
				if _lap_splits[s_i] > 0.0:
					_best_splits[s_i] = _lap_splits[s_i]
		completed_laps += 1
		checkpoint_mask = 0
		lap_timer = 0.0
		_lap_splits = [0.0, 0.0, 0.0, 0.0]

		result = {
			"lap_completed": completed_laps,
			"lap_time": finished_lap_time,
			"is_best": is_best,
			"race_finished": completed_laps >= total_laps,
		}
		if completed_laps >= total_laps:
			finished = true
			finish_time = total_race_time
		else:
			current_lap = completed_laps + 1

	_prev_spline_dist = cur
	return result
