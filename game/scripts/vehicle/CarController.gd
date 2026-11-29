class_name CarController
extends Node3D
## Integrates CarPhysics, CarVisuals, Player/AI input, Lap/Checkpoint validation, and Audio/EventBus hooks.

var racer_id: String = "player"
var display_name: String = "YOU"
var car_id: String = "solaris_gt"
var car_name: String = "SOLARIS GT"
var is_player: bool = false

var physics: CarPhysics
var visuals: CarVisuals
var ai_driver: AIDriver

# Lap & Checkpoint Progress
var current_lap: int = 1
var completed_laps: int = 0
var checkpoint_mask: int = 0 # 4 bits: 20%, 45%, 70%, 90%
var lap_timer: float = 0.0
var total_race_time: float = 0.0
var best_lap_time: float = 0.0
var finished: bool = false
var finish_time: float = 0.0
var race_position: int = 1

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
	world_parent: Node3D
) -> void:
	racer_id = p_racer_id
	display_name = p_display_name
	car_id = p_car_id
	is_player = p_is_player

	var car_data := DataManager.get_car(car_id)
	car_name = str(car_data.get("name", car_id))

	physics = CarPhysics.new()
	physics.configure(car_data)

	visuals = CarVisuals.new()
	visuals.name = "Visuals"
	add_child(visuals)
	visuals.setup(car_data, livery_index, false, is_night)
	if is_player:
		visuals.setup_skidmark_pool(world_parent)

	if not is_player:
		ai_driver = AIDriver.new()
		ai_driver.configure(ai_cfg, difficulty, slot_index)


func place_on_grid(spline: TrackSpline, start_dist: float, lat_offset: float) -> void:
	physics.place_on_spline(spline, start_dist, lat_offset)
	global_transform = physics.get_world_transform()
	_prev_spline_dist = physics.spline_distance
	current_lap = 1
	completed_laps = 0
	checkpoint_mask = 0
	lap_timer = 0.0
	total_race_time = 0.0
	best_lap_time = 0.0
	finished = false
	finish_time = 0.0


func get_total_progress(track_length: float) -> float:
	# Handle cars sitting behind start line before lap 1 starts
	var s := physics.spline_distance
	if completed_laps == 0 and checkpoint_mask == 0 and s > track_length * 0.75:
		return s - track_length
	return float(completed_laps) * track_length + s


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
	if is_player and not finished:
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
	global_transform = physics.get_world_transform()
	visuals.update_from_physics(physics, dt)

	if can_drive and not finished:
		lap_timer += dt
		total_race_time += dt
		lap_completed_info = _update_lap_progress(spline.total_length, total_laps)

	# Emit player telemetry events & audio feedback
	if is_player:
		var tier := int(events.get("drift_boost_tier", 0))
		if tier > 0:
			var banked := int(events.get("drift_points_banked", 0))
			EventBus.drift_boost_triggered.emit(tier, banked)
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
	if frac >= 0.18 and frac < 0.38:
		checkpoint_mask |= 1
	elif frac >= 0.42 and frac < 0.62:
		checkpoint_mask |= 2
	elif frac >= 0.66 and frac < 0.85:
		checkpoint_mask |= 4
	elif frac >= 0.86:
		checkpoint_mask |= 8

	var result := {}
	# Detect clean crossing from end of lap (> 82%) to start (< 20%) with all 4 checkpoints hit
	if _prev_spline_dist > track_length * 0.82 and cur < track_length * 0.20 and checkpoint_mask == 15:
		var finished_lap_time := lap_timer
		var is_best := false
		if best_lap_time <= 0.0 or finished_lap_time < best_lap_time:
			best_lap_time = finished_lap_time
			is_best = true
		completed_laps += 1
		checkpoint_mask = 0
		lap_timer = 0.0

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
