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
var racer_by_id: Dictionary = {}
var player_car: CarController

# Time Trial Ghost
var ghost_recorder: GhostRecorder
var ghost_visuals: CarVisuals

# Race Lifecycle State
var race_phase: int = 0 # -1=mp_wait_sync, 0=countdown, 1=racing, 2=finished
var total_laps: int = 3
var countdown_timer: float = 3.2
var _last_countdown_step: int = 4
var race_elapsed: float = 0.0
var is_multiplayer: bool = false

# Perfect Launch & Overtake feel state
var _launch_throttle_held_time: float = 0.0
var _prev_player_pos: int = 6
var _overtake_cooldown: float = 0.0

# Network telemetry timers
var _net_send_timer: float = 0.0
var _net_ai_timer: float = 0.0
var _mp_signals_bound: bool = false

# v3.0 Modes: Elimination / Drift Attack / Slow-Mo Finish / Spectator
var is_elimination: bool = false
var is_drift_attack: bool = false
var elimination_timer: float = 18.0
var _elim_last_beep: int = 6
var drift_attack_timer: float = 90.0
var _finish_slowmo_timer: float = 0.0
var _spectate_idx: int = 0


func _exit_tree() -> void:
	Engine.time_scale = 1.0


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
	Engine.time_scale = 1.0
	_finish_slowmo_timer = 0.0
	get_tree().paused = false
	for c in racers_root.get_children():
		c.queue_free()
	racers.clear()
	racer_by_id.clear()
	player_car = null
	ghost_visuals = null

	track_data = DataManager.get_track(track_id)
	total_laps = maxi(1, laps)
	var weather_mode: String = GameState.weather_mode
	var mirror_mode: bool = GameState.mirror_mode
	spline = track_builder.build_track(track_data, weather_mode, mirror_mode)

	var is_night := bool(track_data.get("environment", {}).get("is_night", false))
	var is_trial := (mode == GameState.RaceMode.TIME_TRIAL)
	is_drift_attack = (mode == GameState.RaceMode.DRIFT_ATTACK)
	is_multiplayer = (mode == GameState.RaceMode.MULTIPLAYER) and NetworkManager.is_multiplayer_active()
	is_elimination = (mode == GameState.RaceMode.ELIMINATION) or (is_multiplayer and GameState.mp_sub_mode == "elimination")
	if is_elimination or is_drift_attack:
		total_laps = 99
	var ignore_upgrades: bool = is_multiplayer and GameState.stock_cars_only
	elimination_timer = 18.0
	_elim_last_beep = 6
	drift_attack_timer = 90.0

	# Build Starting Grid (Multiplayer synced grid, Solo pack P4, or Time Trial P1)
	var grid_entries: Array[Dictionary] = []
	if is_multiplayer:
		var mp_grid: Array = GameState.mp_race_config.get("grid", [])
		for raw_entry in mp_grid:
			var e: Dictionary = raw_entry as Dictionary
			var eid: String = str(e.get("id", ""))
			var is_human: bool = bool(e.get("is_human", false))
			var is_local: bool = (eid == NetworkManager.local_peer_id)
			# Host simulates AI cars locally; Clients receive AI telemetry remotely
			var is_remote: bool = (not is_local) and (is_human or NetworkManager.is_client())
			grid_entries.append({
				"id": eid,
				"name": str(e.get("name", "RACER")),
				"car_id": str(e.get("car_id", "solaris_gt")),
				"livery": int(e.get("livery", 0)),
				"is_player": is_local,
				"is_remote": is_remote,
				"is_human": is_human,
				"ai_cfg": e.get("ai_cfg", {}),
			})
	elif is_trial or is_drift_attack:
		grid_entries.append({
			"id": "player",
			"name": SaveManager.get_player_name(),
			"car_id": player_car_id,
			"livery": SaveManager.get_car_livery_index(player_car_id),
			"is_player": true,
			"is_remote": false,
			"is_human": true,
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
				"is_remote": false,
				"is_human": false,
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
			"is_remote": false,
			"is_human": true,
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
			self,
			bool(entry.get("is_remote", false)),
			bool(entry.get("is_human", false)),
			weather_mode,
			ignore_upgrades
		)
		var back_dist := 11.0 + float(slot) * 7.2
		var start_s := fposmod(spline.total_length - back_dist, spline.total_length)
		var lat := (-2.8 if (slot % 2 == 0) else 2.8) if not (is_trial or is_drift_attack) else 0.0
		ctrl.place_on_grid(spline, start_s, lat)
		racers.append(ctrl)
		racer_by_id[ctrl.racer_id] = ctrl
		if ctrl.is_player:
			player_car = ctrl

	# Safety fallback if player_car somehow missing
	if player_car == null and not racers.is_empty():
		player_car = racers[0]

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

	chase_camera.cinematic_finish = false
	chase_camera.spectating_mode = false
	chase_camera.set_target(player_car)

	# Initialize HUD & Overlays
	if hud != null and hud.has_method("bind_race"):
		hud.call("bind_race", self)
	if pause_menu != null:
		pause_menu.visible = false
	if results_overlay != null:
		results_overlay.visible = false

	# Reset Countdown & Juice State
	_launch_throttle_held_time = 0.0
	_prev_player_pos = racers.size()
	_overtake_cooldown = 0.0
	countdown_timer = 3.2
	_last_countdown_step = 4
	race_elapsed = 0.0
	track_builder.set_countdown_lights(0, false)

	if is_multiplayer:
		_bind_mp_signals()
		race_phase = -1
		EventBus.hud_banner_requested.emit(Localization.t("mp_waiting_players"), Color("#00e5ff"), 4.0)
		GameState.change_state(GameState.State.COUNTDOWN)
		NetworkManager.notify_race_scene_loaded()
	else:
		race_phase = 0
		GameState.change_state(GameState.State.COUNTDOWN)

	# Start Track Music & Vehicle Engine Audio
	AudioManager.play_music(str(track_data.get("music", "res://assets/audio/music/music_coastal.wav")))
	AudioManager.start_vehicle_audio()


func _bind_mp_signals() -> void:
	if _mp_signals_bound:
		return
	_mp_signals_bound = true
	NetworkManager.race_countdown_go.connect(_on_mp_countdown_go)
	NetworkManager.remote_telemetry_received.connect(_on_mp_remote_telemetry)
	NetworkManager.ai_telemetry_received.connect(_on_mp_ai_telemetry)
	NetworkManager.session_disconnected.connect(_on_mp_disconnected)
	NetworkManager.peer_eliminated_received.connect(_on_mp_peer_eliminated)


func _on_mp_peer_eliminated(racer_id: String) -> void:
	if racer_by_id.has(racer_id):
		_apply_elimination(racer_by_id[racer_id])


func _on_mp_countdown_go() -> void:
	if race_phase == -1:
		race_phase = 0
		countdown_timer = 3.2
		_last_countdown_step = 4


func _on_mp_remote_telemetry(peer_id: String, payload: Dictionary) -> void:
	if racer_by_id.has(peer_id):
		var c: CarController = racer_by_id[peer_id]
		if c.is_remote_networked:
			c.apply_network_state(payload)


func _on_mp_ai_telemetry(ai_list: Array) -> void:
	for item in ai_list:
		var d: Dictionary = item as Dictionary
		var aid: String = str(d.get("id", ""))
		if racer_by_id.has(aid):
			var c: CarController = racer_by_id[aid]
			if c.is_remote_networked:
				c.apply_network_state(d)


func _on_mp_disconnected(_reason: String) -> void:
	if is_multiplayer and is_inside_tree():
		GameState.goto_main_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and race_phase != 2:
		toggle_pause()
		get_viewport().set_input_as_handled()
		return

	# Multiplayer Quick Emotes (Keys 1-4) & Spectator Target Cycling (C)
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: int = event.keycode
		if is_multiplayer and race_phase >= 0:
			if kc == KEY_1:
				NetworkManager.send_chat_message(Localization.t("mp_emote_1"), true)
			elif kc == KEY_2:
				NetworkManager.send_chat_message(Localization.t("mp_emote_2"), true)
			elif kc == KEY_3:
				NetworkManager.send_chat_message(Localization.t("mp_emote_3"), true)
			elif kc == KEY_4:
				NetworkManager.send_chat_message(Localization.t("mp_emote_4"), true)
		if (player_car != null and (player_car.eliminated or (is_multiplayer and player_car.finished))) and kc == KEY_C:
			cycle_spectate_target()


func cycle_spectate_target() -> void:
	var candidates: Array[CarController] = []
	for c in racers:
		if not c.eliminated and not c.finished:
			candidates.append(c)
	if candidates.is_empty():
		candidates = racers.duplicate()
	if candidates.is_empty():
		return
	_spectate_idx = (_spectate_idx + 1) % candidates.size()
	chase_camera.set_spectate_target(candidates[_spectate_idx])


func toggle_pause() -> void:
	if race_phase == 2:
		return
	if is_multiplayer:
		# Online match stays live while pause overlay is open!
		if pause_menu != null:
			pause_menu.visible = not pause_menu.visible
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

	# Keep dynamic weather particles anchored around camera
	if track_builder != null and chase_camera != null:
		track_builder.update_weather_anchor(chase_camera.global_position)

	# Finish-line heroic slow-motion decay (real time)
	if _finish_slowmo_timer > 0.0:
		var real_dt: float = dt / maxf(0.1, Engine.time_scale)
		_finish_slowmo_timer -= real_dt
		if _finish_slowmo_timer <= 0.0:
			Engine.time_scale = 1.0

	# Countdown Phase (3 -> 2 -> 1 -> GO!)
	if race_phase == 0:
		countdown_timer -= dt
		if Input.get_action_strength("throttle") > 0.35:
			_launch_throttle_held_time += dt
		else:
			_launch_throttle_held_time = maxf(0.0, _launch_throttle_held_time - dt * 2.0)

		var step_now := int(ceil(countdown_timer))
		if step_now < _last_countdown_step and step_now >= 1 and step_now <= 3:
			_last_countdown_step = step_now
			var reds := 4 - step_now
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
			# PERFECT LAUNCH! Sweet spot: pressing gas during the final ~1.2s before GO
			if Input.get_action_strength("throttle") > 0.35 and _launch_throttle_held_time > 0.05 and _launch_throttle_held_time < 1.35:
				player_car.physics.mini_turbo_timer = 0.90
				player_car.physics.mini_turbo_strength = 0.34
				player_car.physics.nitro_fuel = minf(player_car.physics.nitro_capacity, player_car.physics.nitro_fuel + 12.0)
				EventBus.perfect_launch_triggered.emit()
				EventBus.hud_banner_requested.emit(Localization.t("hud_perfect_launch"), Color("#ffbe0b"), 1.9)
				AudioManager.play_sfx("drift_boost", -1.0, 1.25)
				SaveManager.unlock_achievement("perfect_launch")

	var can_drive := (race_phase >= 1)
	if race_phase == 1:
		race_elapsed += dt
		if _overtake_cooldown > 0.0:
			_overtake_cooldown -= dt

		# Drift Attack 90-second timer
		if is_drift_attack:
			drift_attack_timer = maxf(0.0, drift_attack_timer - dt)
			if drift_attack_timer <= 0.0:
				player_car.finished = true
				player_car.finish_time = race_elapsed
				_finish_race()

		# Elimination / Knockout countdown & last-place elimination
		if is_elimination and (not is_multiplayer or NetworkManager.is_host()):
			var active_racers: Array[CarController] = []
			for c in racers:
				if not c.eliminated:
					active_racers.append(c)
			if active_racers.size() <= 1:
				if not active_racers.is_empty():
					active_racers[0].finished = true
					active_racers[0].finish_time = race_elapsed
				_finish_race()
			else:
				elimination_timer -= dt
				var last_racer: CarController = active_racers[0]
				for c in active_racers:
					if c.race_position > last_racer.race_position:
						last_racer = c
				if elimination_timer <= 5.0 and elimination_timer > 0.0:
					var sec_i: int = int(ceil(elimination_timer))
					EventBus.elimination_countdown.emit(elimination_timer, last_racer.display_name)
					if sec_i < _elim_last_beep:
						_elim_last_beep = sec_i
						AudioManager.play_sfx("countdown_beep", -5.0, 1.25)
				if elimination_timer <= 0.0:
					elimination_timer = 18.0
					_elim_last_beep = 6
					if is_multiplayer:
						NetworkManager.host_broadcast_eliminated(last_racer.racer_id)
					_apply_elimination(last_racer)

	var player_prog := player_car.get_total_progress(spline.total_length)

	# 1. Step all racers (local physics for player & host-AI; smooth network interpolation for remote cars)
	for car in racers:
		if car.is_remote_networked:
			car.step_remote_interpolated(dt, spline)
		else:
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

	# 2. Pairwise Car-to-Car Collision Resolution (skip remote-vs-remote)
	for i in range(racers.size()):
		for j in range(i + 1, racers.size()):
			if racers[i].is_remote_networked and racers[j].is_remote_networked:
				continue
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

	# 4. Update Live Race Positions (1st..6th) & Overtake Callout
	_update_standings()
	if race_phase == 1 and race_elapsed > 2.5 and not player_car.finished:
		if player_car.race_position < _prev_player_pos and _overtake_cooldown <= 0.0:
			EventBus.hud_banner_requested.emit(
				Localization.t("hud_overtake") % Localization.format_position(player_car.race_position),
				Color("#22d3ee"),
				1.35
			)
			_overtake_cooldown = 2.0
		_prev_player_pos = player_car.race_position
	elif race_phase == 1:
		_prev_player_pos = player_car.race_position

	# 5. Multiplayer 25Hz Telemetry Sync & Host 20Hz AI Broadcast
	if is_multiplayer:
		_net_send_timer += dt
		if _net_send_timer >= 0.04:
			_net_send_timer = 0.0
			NetworkManager.send_race_telemetry(player_car.export_network_state(spline.total_length))
		if NetworkManager.is_host():
			_net_ai_timer += dt
			if _net_ai_timer >= 0.05:
				_net_ai_timer = 0.0
				var ai_batch: Array[Dictionary] = []
				for c in racers:
					if not c.is_human_racer and not c.is_remote_networked:
						ai_batch.append(c.export_network_state(spline.total_length))
				if not ai_batch.is_empty():
					NetworkManager.host_broadcast_ai_telemetry(ai_batch)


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


func _apply_elimination(victim: CarController) -> void:
	if victim == null or victim.eliminated:
		return
	victim.eliminated = true
	victim.finish_time = race_elapsed
	EventBus.racer_eliminated.emit(victim.racer_id, victim.display_name)
	EventBus.hud_banner_requested.emit(Localization.t("hud_eliminated_banner") % victim.display_name, Color("#ff3b5c"), 2.4)
	AudioManager.play_sfx("collision", -4.0, 0.72)

	var remaining: Array[CarController] = []
	for c in racers:
		if not c.eliminated:
			remaining.append(c)

	if victim.is_player:
		if is_multiplayer and remaining.size() > 1:
			# Spectate remaining friends live!
			chase_camera.set_spectate_target(remaining[0])
		else:
			_finish_race()
	elif remaining.size() <= 1:
		if not remaining.is_empty():
			remaining[0].finished = true
			remaining[0].finish_time = race_elapsed
		EventBus.hud_banner_requested.emit(Localization.t("hud_last_standing"), Color("#ffbe0b"), 2.6)
		_finish_race()


func _update_standings() -> void:
	var sorted: Array[CarController] = racers.duplicate()
	sorted.sort_custom(func(a: CarController, b: CarController) -> bool:
		if a.eliminated != b.eliminated:
			return not a.eliminated
		if a.eliminated and b.eliminated:
			return a.finish_time > b.finish_time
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

	# Heroic Finish-Line Slow-Mo + Confetti + Cinematic Orbit Camera (offline / victory!)
	if not is_multiplayer and not player_car.eliminated:
		Engine.time_scale = 0.38
		_finish_slowmo_timer = 1.65
		if chase_camera != null:
			chase_camera.start_cinematic_finish()
		if player_car.race_position <= 3 and player_car.visuals != null:
			player_car.visuals.trigger_victory_confetti()
	elif is_multiplayer and player_car.race_position == 1 and player_car.visuals != null:
		player_car.visuals.trigger_victory_confetti()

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
	if is_drift_attack:
		var d_score: int = maxi(player_car.drift_attack_score, player_car.physics.total_drift_points)
		if d_score >= 6000:
			medal = "gold"
			race_credits = 340
			SaveManager.unlock_achievement("drift_attack_gold")
		elif d_score >= 3500:
			medal = "silver"
			race_credits = 210
		elif d_score >= 1500:
			medal = "bronze"
			race_credits = 120
		else:
			medal = "none"
			race_credits = 65
		SaveManager.record_drift_attack_score(track_id, d_score, medal)
	elif GameState.race_mode == GameState.RaceMode.TIME_TRIAL:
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

	# Evaluate v3.0 Achievements & grant instant credit bonuses!
	if player_pos == 1 and not is_drift_attack and GameState.race_mode != GameState.RaceMode.TIME_TRIAL:
		SaveManager.unlock_achievement("first_win")
		if GameState.weather_mode == "rain":
			SaveManager.unlock_achievement("rain_master")
		if GameState.mirror_mode:
			SaveManager.unlock_achievement("mirror_master")
		if is_elimination and not player_car.eliminated:
			SaveManager.unlock_achievement("knockout_survivor")
	if player_car.physics.total_drift_points >= 5000 or player_car.drift_attack_score >= 5000:
		SaveManager.unlock_achievement("drift_king")
	if is_multiplayer:
		SaveManager.unlock_achievement("online_racer")

	var champ_info := {}
	if GameState.race_mode == GameState.RaceMode.CHAMPIONSHIP:
		champ_info = GameState.record_championship_round_results(ordered_names)

	var results := {
		"mode": GameState.race_mode,
		"track_id": track_id,
		"player_position": player_pos,
		"player_time": player_car.finish_time,
		"player_best_lap": best_l,
		"drift_points": maxi(player_car.drift_attack_score, player_car.physics.total_drift_points),
		"medal": medal,
		"race_credits": race_credits,
		"drift_bonus": drift_bonus,
		"rows": rows,
		"championship": champ_info,
		"is_drift_attack": is_drift_attack,
		"is_elimination": is_elimination,
	}

	EventBus.race_finished.emit(results)
	if results_overlay != null and results_overlay.has_method("show_results"):
		results_overlay.call("show_results", results)
