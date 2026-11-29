class_name RaceManager
extends Node3D
## Master Race Coordinator for Single Race, Grand Prix Championship, and Time Trial.
## Owns TrackBuilder, CarControllers, Ghost Car, Countdown Sequence, Standings, and Rewards.

@onready var track_builder: TrackBuilder = $TrackBuilder
@onready var racers_root: Node3D = $Racers
@onready var chase_camera: ChaseCamera = $ChaseCamera
@onready var hud: Control = $UILayer/RaceHUD
@onready var pause_menu: Control = $UILayer/PauseMenu
@onready var results_overlay: Control = $UILayer/ResultsOverlay

var track_data: Dictionary = {}
var spline: TrackSpline
var racers: Array[CarController] = []
var player_car: CarController

# Time Trial Ghost
var ghost_recorder: GhostRecorder
var ghost_visuals: CarVisuals

# Race Lifecycle State
var race_phase: int = 0 # 0=countdown, 1=racing, 2=finished
var total_laps: int = 3
var countdown_timer: float = 3.2
var _last_countdown_step: int = 4
var race_elapsed: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	setup_race(
		GameState.selected_track_id,
		GameState.selected_car_id,
		GameState.selected_laps,
		GameState.race_mode,
		GameState.difficulty
	)


func setup_race(
	track_id: String,
	player_car_id: String,
	laps: int,
	mode: int,
	difficulty: int
) -> void:
	get_tree().paused = false
	for c in racers_root.get_children():
		c.queue_free()
	racers.clear()
	player_car = null
	ghost_visuals = null

	track_data = DataManager.get_track(track_id)
	total_laps = maxi(1, laps)
	spline = track_builder.build_track(track_data)

	var is_night := bool(track_data.get("environment", {}).get("is_night", false))
	var is_trial := (mode == GameState.RaceMode.TIME_TRIAL)

	# Build Starting Grid (Player starts P4 in pack for exciting overtaking, or P1 in Time Trial!)
	var grid_entries: Array[Dictionary] = []
	if is_trial:
		grid_entries.append({
			"id": "player",
			"name": "YOU",
			"car_id": player_car_id,
			"livery": SaveManager.get_car_livery_index(player_car_id),
			"is_player": true,
			"ai_cfg": {},
		})
	else:
		var ai_list: Array = DataManager.championship.get("ai_drivers", [])
		for i in range(mini(5, ai_list.size())):
			var ai_d: Dictionary = ai_list[i]
			grid_entries.append({
				"id": "ai_%d" % i,
				"name": str(ai_d.get("name", "Rival %d" % (i + 1))),
				"car_id": str(ai_d.get("car_id", "solaris_gt")),
				"livery": int(ai_d.get("livery_index", i)),
				"is_player": false,
				"ai_cfg": ai_d,
			})
		# Insert player at Grid Slot 4 (index 3) so you immediately battle the pack!
		var p_slot := mini(3, grid_entries.size())
		grid_entries.insert(p_slot, {
			"id": "player",
			"name": "YOU",
			"car_id": player_car_id,
			"livery": SaveManager.get_car_livery_index(player_car_id),
			"is_player": true,
			"ai_cfg": {},
		})

	for slot in range(grid_entries.size()):
		var entry := grid_entries[slot]
		var ctrl := CarController.new()
		ctrl.name = str(entry["id"])
		racers_root.add_child(ctrl)
		ctrl.setup(
			str(entry["id"]),
			str(entry["name"]),
			str(entry["car_id"]),
			int(entry["livery"]),
			bool(entry["is_player"]),
			entry["ai_cfg"],
			difficulty,
			slot,
			is_night,
			self
		)
		var back_dist := 11.0 + float(slot) * 7.2
		var start_s := fposmod(spline.total_length - back_dist, spline.total_length)
		var lat := (-2.8 if (slot % 2 == 0) else 2.8) if not is_trial else 0.0
		ctrl.place_on_grid(spline, start_s, lat)
		racers.append(ctrl)
		if ctrl.is_player:
			player_car = ctrl

	# Setup Ghost Recorder & Optional Saved Ghost Car for Time Trial
	ghost_recorder = GhostRecorder.new()
	ghost_recorder.begin_lap_recording()
	var saved_ghost := SaveManager.get_ghost(track_id)
	if is_trial and ghost_recorder.load_playback(saved_ghost):
		ghost_visuals = CarVisuals.new()
		ghost_visuals.name = "GhostCar"
		racers_root.add_child(ghost_visuals)
		var g_car := DataManager.get_car(ghost_recorder.playback_car_id)
		ghost_visuals.setup(g_car, 0, true, false)
		ghost_visuals.global_transform = ghost_recorder.sample_playback_transform(0.0)

	chase_camera.set_target(player_car)

	# Initialize HUD & Overlays
	if hud != null and hud.has_method("bind_race"):
		hud.call("bind_race", self)
	if pause_menu != null:
		pause_menu.visible = false
	if results_overlay != null:
		results_overlay.visible = false

	# Reset Countdown State
	race_phase = 0
	countdown_timer = 3.2
	_last_countdown_step = 4
	race_elapsed = 0.0
	track_builder.set_countdown_lights(0, false)
	GameState.change_state(GameState.State.COUNTDOWN)

	# Start Track Music & Vehicle Engine Audio
	AudioManager.play_music(str(track_data.get("music", "res://assets/audio/music/music_coastal.wav")))
	AudioManager.start_vehicle_audio()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and race_phase != 2:
		toggle_pause()
		get_viewport().set_input_as_handled()


func toggle_pause() -> void:
	if race_phase == 2:
		return
	var will_pause := not get_tree().paused
	get_tree().paused = will_pause
	if pause_menu != null:
		pause_menu.visible = will_pause
	if will_pause:
		GameState.change_state(GameState.State.PAUSED)
		AudioManager.update_vehicle_audio(0.2, 1.0, 0.0, 0.0, false, true)
	else:
		GameState.change_state(GameState.State.RACING if race_phase == 1 else GameState.State.COUNTDOWN)


func restart_race() -> void:
	get_tree().paused = false
	setup_race(
		GameState.selected_track_id,
		GameState.selected_car_id,
		GameState.selected_laps,
		GameState.race_mode,
		GameState.difficulty
	)


func _physics_process(dt: float) -> void:
	if player_car == null or spline == null:
		return

	# Countdown Phase (3 -> 2 -> 1 -> GO!)
	if race_phase == 0:
		countdown_timer -= dt
		var step_now := int(ceil(countdown_timer))
		if step_now < _last_countdown_step and step_now >= 1 and step_now <= 3:
			_last_countdown_step = step_now
			var reds := 4 - step_now # 1->3->5? Map cleanly: 3->2 lights, 2->4 lights, 1->5 lights
			track_builder.set_countdown_lights(mini(5, reds * 2 - 1), false)
			EventBus.countdown_tick.emit(step_now)
			AudioManager.play_sfx("countdown_beep", -2.0, 1.0)
		elif countdown_timer <= 0.0:
			race_phase = 1
			track_builder.set_countdown_lights(5, true)
			EventBus.countdown_tick.emit(0)
			EventBus.race_started.emit()
			AudioManager.play_sfx("countdown_go", -1.0, 1.0)
			GameState.change_state(GameState.State.RACING)

	var can_drive := (race_phase >= 1)
	if race_phase == 1:
		race_elapsed += dt

	var player_prog := player_car.get_total_progress(spline.total_length)

	# 1. Step all racers
	for car in racers:
		var lap_info := car.step_vehicle(
			dt,
			spline,
			track_builder.boost_pad_distances,
			racers,
			player_prog,
			can_drive,
			total_laps
		)
		if not lap_info.is_empty():
			_handle_lap_completed(car, lap_info)

	# 2. Pairwise Car-to-Car Collision Resolution
	for i in range(racers.size()):
		for j in range(i + 1, racers.size()):
			var col := CarPhysics.resolve_car_pair(racers[i].physics, racers[j].physics)
			if bool(col["hit"]) and float(col["intensity"]) > 0.08:
				if racers[i].is_player or racers[j].is_player:
					EventBus.car_collision.emit("player", float(col["intensity"]), col["pos"])
					AudioManager.play_sfx("collision", lerpf(-12.0, -3.0, float(col["intensity"])), randf_range(0.9, 1.15))

	# 3. Record & Playback Ghost Car
	if race_phase == 1 and not player_car.finished:
		ghost_recorder.record_step(dt, player_car.physics)
		if ghost_visuals != null and ghost_recorder.has_playback():
			ghost_visuals.global_transform = ghost_recorder.sample_playback_transform(player_car.lap_timer)

	# 4. Update Live Race Positions (1st..6th)
	_update_standings()


func _handle_lap_completed(car: CarController, lap_info: Dictionary) -> void:
	var lap_num := int(lap_info["lap_completed"])
	var lap_time := float(lap_info["lap_time"])
	var is_best := bool(lap_info["is_best"])
	var done := bool(lap_info["race_finished"])

	EventBus.lap_completed.emit(car.racer_id, lap_num, lap_time, is_best)

	if car.is_player:
		var track_id := str(track_data.get("id", "coastal_sunset"))
		var new_record := SaveManager.record_lap_result(track_id, lap_time)
		if new_record:
			SaveManager.save_ghost(track_id, ghost_recorder.build_payload(car.car_id, lap_time))
			EventBus.hud_banner_requested.emit(Localization.t("hud_new_best"), Color("#00e5ff"), 2.2)

		ghost_recorder.begin_lap_recording()

		if done:
			_finish_race()
		else:
			AudioManager.play_sfx("lap_chime", -2.0, 1.0)
			if car.current_lap == total_laps:
				EventBus.final_lap_started.emit()
				EventBus.hud_banner_requested.emit(Localization.t("hud_final_lap"), Color("#ffbe0b"), 2.4)


func _update_standings() -> void:
	var sorted: Array[CarController] = racers.duplicate()
	sorted.sort_custom(func(a: CarController, b: CarController) -> bool:
		if a.finished and b.finished:
			return a.finish_time < b.finish_time
		if a.finished != b.finished:
			return a.finished
		return a.get_total_progress(spline.total_length) > b.get_total_progress(spline.total_length)
	)
	for idx in range(sorted.size()):
		sorted[idx].race_position = idx + 1


func _finish_race() -> void:
	if race_phase == 2:
		return
	race_phase = 2
	_update_standings()
	AudioManager.play_sfx("finish_fanfare", -1.5, 1.0)
	GameState.change_state(GameState.State.RESULTS)

	var track_id := str(track_data.get("id", "coastal_sunset"))
	var medals_cfg: Dictionary = track_data.get("medals", {"gold": 32.0, "silver": 38.0, "bronze": 46.0})
	var best_l := player_car.best_lap_time
	var medal := "none"
	if best_l > 0.0:
		if best_l <= float(medals_cfg.get("gold", 32.0)):
			medal = "gold"
		elif best_l <= float(medals_cfg.get("silver", 38.0)):
			medal = "silver"
		elif best_l <= float(medals_cfg.get("bronze", 46.0)):
			medal = "bronze"

	SaveManager.record_lap_result(track_id, best_l, player_car.finish_time, medal)

	# Build final ordered standings (estimate remaining finish time for unfinished AI cleanly)
	var sorted: Array[CarController] = racers.duplicate()
	sorted.sort_custom(func(a: CarController, b: CarController) -> bool:
		return a.race_position < b.race_position
	)
	var ordered_names: Array[String] = []
	var rows: Array[Dictionary] = []
	var player_pos := player_car.race_position

	for idx in range(sorted.size()):
		var c: CarController = sorted[idx]
		ordered_names.append(c.display_name)
		var disp_time: float = c.finish_time
		if not c.finished:
			var rem_dist := maxf(0.0, float(total_laps) * spline.total_length - c.get_total_progress(spline.total_length))
			disp_time = race_elapsed + rem_dist / maxf(25.0, c.physics.top_speed * 0.85)
		rows.append({
			"position": idx + 1,
			"name": c.display_name,
			"car_name": c.car_name,
			"total_time": disp_time,
			"best_lap": c.best_lap_time,
			"is_player": c.is_player,
		})

	# Compute Career Credits Earned
	var reward_table: Array = DataManager.championship.get("credit_rewards", [320, 220, 160, 110, 80, 50])
	var diff_mult := 1.0
	match GameState.difficulty:
		GameState.Difficulty.EASY:
			diff_mult = 0.85
		GameState.Difficulty.NORMAL:
			diff_mult = 1.0
		GameState.Difficulty.PRO:
			diff_mult = 1.35

	var race_credits := 0
	if GameState.race_mode == GameState.RaceMode.TIME_TRIAL:
		match medal:
			"gold":
				race_credits = 260
			"silver":
				race_credits = 160
			"bronze":
				race_credits = 100
			_:
				race_credits = 60
	else:
		var base_r := int(reward_table[mini(player_pos - 1, reward_table.size() - 1)])
		race_credits = int(round(float(base_r) * diff_mult))

	var drift_bonus := mini(250, int(player_car.physics.total_drift_points / 35.0))
	SaveManager.data["races_completed"] = int(SaveManager.data.get("races_completed", 0)) + 1
	SaveManager.data["total_drift_score"] = int(SaveManager.data.get("total_drift_score", 0)) + player_car.physics.total_drift_points
	SaveManager.add_credits(race_credits + drift_bonus)

	var champ_info := {}
	if GameState.race_mode == GameState.RaceMode.CHAMPIONSHIP:
		champ_info = GameState.record_championship_round_results(ordered_names)

	var results := {
		"mode": GameState.race_mode,
		"track_id": track_id,
		"player_position": player_pos,
		"player_time": player_car.finish_time,
		"player_best_lap": best_l,
		"drift_points": player_car.physics.total_drift_points,
		"medal": medal,
		"race_credits": race_credits,
		"drift_bonus": drift_bonus,
		"rows": rows,
		"championship": champ_info,
	}

	EventBus.race_finished.emit(results)
	if results_overlay != null and results_overlay.has_method("show_results"):
		results_overlay.call("show_results", results)
