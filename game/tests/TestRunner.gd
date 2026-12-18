extends Node
## Automated Headless Integration & Unit Test Suite for RACING LEGENDS.
## Run via: godot --headless --path game res://tests/TestScene.tscn

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


func _ready() -> void:
	print("=== RACING LEGENDS AUTOMATED TEST SUITE ===")
	_run_data_tests()
	_run_localization_tests()
	_run_spline_tests()
	_run_physics_tests()
	_run_ai_race_simulation_test()
	_run_save_and_ghost_tests()
	_run_v3_tuning_and_achievements_tests()
	_run_championship_tests()
	await _run_multiplayer_tests()
	await _run_scene_smoke_tests()

	print("=== RESULTS: %d passed, %d failed ===" % [_passed, _failed])
	if _failed > 0:
		for e in _errors:
			push_error("TEST FAILURE: " + e)
			print("FAIL: " + e)
		get_tree().quit(1)
	else:
		print("ALL TESTS PASSED!")
		get_tree().quit(0)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_errors.append(msg)
		print("[FAIL] " + msg)


func _run_data_tests() -> void:
	print("-- Testing DataManager & Assets --")
	var cars := DataManager.get_all_cars()
	_assert(cars.size() == 12, "Expected 12 cars, got %d" % cars.size())
	for texture_path in [
		"res://assets/textures/asphalt_normal.png",
		"res://assets/textures/asphalt_roughness.png",
		"res://assets/textures/ground_normal.png",
		"res://assets/textures/ground_roughness.png",
		"res://assets/textures/water_normal.png",
		"res://assets/textures/car_paint_normal.png",
		"res://assets/textures/car_paint_roughness.png",
	]:
		_assert(ResourceLoader.exists(texture_path), "Missing PBR texture: %s" % texture_path)
	var seen_models: Dictionary = {}
	var seen_physics: Dictionary = {}
	for c in cars:
		var cid: String = str(c["id"])
		_assert(ResourceLoader.exists(str(c["model"])), "Missing car model: %s" % str(c["model"]))
		_assert(not seen_models.has(str(c["model"])), "Car %s reuses another car's model" % cid)
		seen_models[str(c["model"])] = true
		_assert((c.get("liveries", []) as Array).size() >= 3, "Car %s needs >= 3 liveries" % cid)
		var car_stats: Dictionary = c.get("stats", {})
		var car_physics: Dictionary = c.get("physics", {})
		for stat_name in ["speed", "acceleration", "handling", "drift", "nitro"]:
			_assert(car_stats.has(stat_name) and int(car_stats.get(stat_name, -1)) in range(0, 101), "%s has missing/out-of-range %s stat" % [cid, stat_name])
		var configured := CarPhysics.new()
		configured.configure(c)
		_assert(is_equal_approx(configured.top_speed, float(car_physics.get("top_speed", -1.0))), "%s top speed was not loaded from car data" % cid)
		_assert(configured.acceleration > 0.0 and configured.grip_normal > 0.0 and configured.nitro_capacity > 0.0, "%s has invalid driving parameters" % cid)
		var physics_signature := "%0.2f/%0.2f/%0.2f/%0.2f/%0.2f" % [configured.top_speed, configured.acceleration, configured.grip_normal, configured.drift_charge_rate, configured.nitro_capacity]
		_assert(not seen_physics.has(physics_signature), "Car %s duplicates another car's driving profile" % cid)
		seen_physics[physics_signature] = cid

	var tracks := DataManager.get_all_tracks()
	_assert(tracks.size() == 6, "Expected 6 tracks, got %d" % tracks.size())
	for tr in tracks:
		_assert(ResourceLoader.exists(str(tr["thumbnail"])), "Missing track thumbnail: %s" % str(tr["thumbnail"]))
		_assert(ResourceLoader.exists(str(tr["music"])), "Missing track music: %s" % str(tr["music"]))
		_assert((tr.get("control_points", []) as Array).size() >= 8, "Track %s needs >= 8 control points" % str(tr["id"]))

	_assert((DataManager.championship.get("rounds", []) as Array).size() == 6, "Championship must have 6 rounds")
	_assert((DataManager.championship.get("ai_drivers", []) as Array).size() == 5, "Championship must have 5 AI drivers")
	_assert(DataManager.ACHIEVEMENTS.size() == 10, "Expected 10 achievements, got %d" % DataManager.ACHIEVEMENTS.size())


func _run_localization_tests() -> void:
	print("-- Testing Localization (EN/DE) --")
	Localization.set_language("en")
	_assert(Localization.t("menu_single_race") == "SINGLE RACE", "EN translation mismatch")
	_assert(Localization.format_position(1) == "1st", "EN 1st position mismatch")
	Localization.set_language("de")
	_assert(Localization.t("menu_single_race") == "EINZELRENNEN", "DE translation mismatch")
	_assert(Localization.format_position(1) == "1.", "DE 1. position mismatch")
	_assert(Localization.format_time(75.42) == "01:15.42", "Time formatting mismatch: %s" % Localization.format_time(75.42))
	Localization.set_language("en")


func _run_spline_tests() -> void:
	print("-- Testing TrackSpline Geometry --")
	for tr in DataManager.get_all_tracks():
		var tid := str(tr["id"])
		var sp := TrackSpline.new()
		sp.build_from_control_points(tr["control_points"], 4.5)
		_assert(sp.total_length > 1200.0 and sp.total_length < 3500.0, "Track %s length out of range: %.1f" % [tid, sp.total_length])
		_assert(sp.get_sample_count() >= 150, "Track %s sample count too low" % tid)

		# Test projection accuracy round-trip
		var f := sp.sample_at_distance(sp.total_length * 0.37)
		var test_pt: Vector3 = f["pos"] + (f["right"] as Vector3) * 3.25
		var proj := sp.project_point(test_pt, -1)
		_assert(absf(float(proj["lateral"]) - 3.25) < 0.35, "Track %s lateral projection error: %.2f" % [tid, float(proj["lateral"])])
		_assert(sp.get_2d_outline().size() >= 40, "Track %s minimap outline too sparse" % tid)

		# Verify Mirror Mode flips X cleanly with matching closed loop length
		var sp_mir := TrackSpline.new()
		sp_mir.build_from_control_points(tr["control_points"], 4.5, true)
		_assert(absf(sp_mir.total_length - sp.total_length) < 2.0, "Mirror spline length diverged on %s" % tid)
		var f_norm := sp.sample_at_distance(sp.total_length * 0.25)
		var f_mir := sp_mir.sample_at_distance(sp_mir.total_length * 0.25)
		_assert(absf((f_norm["pos"] as Vector3).x + (f_mir["pos"] as Vector3).x) < 1.5, "Mirror spline did not invert X on %s" % tid)


func _run_physics_tests() -> void:
	print("-- Testing CarPhysics (Accel, Brake, Drift-Boost, Nitro, Walls) --")
	var tr := DataManager.get_track("coastal_sunset")
	var sp := TrackSpline.new()
	sp.build_from_control_points(tr["control_points"], 4.5)

	var phys := CarPhysics.new()
	phys.configure(DataManager.get_car("kaze_drifter"))
	phys.place_on_spline(sp, 0.0, 0.0)

	# 1. Acceleration test (3 seconds full throttle)
	var dt := 1.0 / 60.0
	for _i in range(180):
		phys.step(dt, {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "drift": false, "nitro": false}, sp, [], true)
	_assert(phys.forward_speed > 45.0, "Car failed to accelerate properly: %.2f m/s" % phys.forward_speed)
	_assert(phys.gear >= 4, "Car gearbox did not shift up: gear=%d" % phys.gear)

	# 2. Drift-to-Boost test (start cleanly on asphalt at racing speed, hold controlled powerslide for 1.2s, then release!)
	phys.place_on_spline(sp, 5.0, -5.0)
	var start_f := sp.sample_at_distance(5.0)
	phys.velocity = (start_f["forward"] as Vector3) * 44.0
	var drift_boost_fired := false
	var drift_tier_achieved := 0
	for i in range(72):
		# Initiate right drift, then counter-steer cleanly to widen arc and stay on asphalt
		var st_cmd := 0.45 if i < 8 else -0.90
		phys.step(dt, {"throttle": 1.0, "brake": 0.0, "steer": st_cmd, "drift": true, "nitro": false}, sp, [], true)
	_assert(phys.is_drifting, "Car did not enter drift state (spd=%.1f, lat=%.1f)" % [phys.forward_speed, phys.lateral_offset])
	_assert(phys.drift_tier >= 1, "Drift did not build tier >= 1 (tier=%d, timer=%.2f)" % [phys.drift_tier, phys.drift_timer])
	var rel_ev := phys.step(dt, {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "drift": false, "nitro": false}, sp, [], true)
	if int(rel_ev["drift_boost_tier"]) >= 1:
		drift_boost_fired = true
		drift_tier_achieved = int(rel_ev["drift_boost_tier"])
	_assert(drift_boost_fired and phys.mini_turbo_timer > 0.4, "Drift release did not fire mini-turbo (tier=%d)" % drift_tier_achieved)

	# 3. Nitro burn test
	var nitro_before := phys.nitro_fuel
	for _i in range(45):
		phys.step(dt, {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "drift": false, "nitro": true}, sp, [], true)
	_assert(phys.nitro_fuel < nitro_before, "Nitro fuel did not decrease when active")

	# 4. Barrier containment test (steer hard into right wall)
	phys.place_on_spline(sp, 10.0, 0.0)
	var wall_hit_seen := false
	for _i in range(120):
		var ev := phys.step(dt, {"throttle": 1.0, "brake": 0.0, "steer": 1.0, "drift": false, "nitro": false}, sp, [], true)
		if float(ev["wall_hit"]) > 0.0:
			wall_hit_seen = true
	_assert(wall_hit_seen, "Barrier collision was not triggered")
	_assert(absf(phys.lateral_offset) <= 13.0, "Car escaped barrier limit: %.2f" % phys.lateral_offset)

	# 5. Pairwise Car-to-Car collision test
	var phys_b := CarPhysics.new()
	phys_b.configure(DataManager.get_car("titan_v8"))
	phys.place_on_spline(sp, 50.0, 0.0)
	phys_b.place_on_spline(sp, 50.0, 1.0)
	phys.velocity = Vector3(10.0, 0.0, 0.0)
	var col := CarPhysics.resolve_car_pair(phys, phys_b)
	_assert(bool(col["hit"]), "Pairwise car collision failed to detect overlap")


func _run_ai_race_simulation_test() -> void:
	print("-- Testing AI Driver Multi-Lap Completion Simulation --")
	var tr := DataManager.get_track("coastal_sunset")
	var sp := TrackSpline.new()
	sp.build_from_control_points(tr["control_points"], 4.5)

	var skid_root := Node3D.new()
	add_child(skid_root)
	var car := CarController.new()
	add_child(car)
	var ai_cfg: Dictionary = DataManager.championship["ai_drivers"][0]
	car.setup("test_ai", "AI Test", "solaris_gt", 0, false, ai_cfg, GameState.Difficulty.PRO, 0, false, skid_root)
	car.place_on_grid(sp, sp.total_length - 12.0, 0.0)

	# Simulate up to 65 seconds at 60Hz (3900 ticks) — AI must complete at least 1 full validated lap!
	var dt := 1.0 / 60.0
	var lap_done := false
	var lap_t := 0.0
	for _step in range(3900):
		var prog := car.get_total_progress(sp.total_length)
		var info := car.step_vehicle(dt, sp, [], [car], prog, true, 2)
		if not info.is_empty():
			lap_done = true
			lap_t = float(info["lap_time"])
			break

	_assert(lap_done, "AI racer failed to complete 1 full validated lap on coastal_sunset within 65s (dist=%.1f, mask=%d)" % [car.physics.spline_distance, car.checkpoint_mask])
	_assert(lap_t > 15.0 and lap_t < 65.0, "AI lap time unrealistic: %.2fs" % lap_t)
	print("   -> AI completed Coastal Sunset lap in %.2fs!" % lap_t)
	car.queue_free()
	skid_root.queue_free()


func _run_save_and_ghost_tests() -> void:
	print("-- Testing SaveManager & GhostRecorder --")
	var malformed_path := "user://test_save_malformed_ci.json"
	var malformed_file := FileAccess.open(malformed_path, FileAccess.WRITE)
	_assert(malformed_file != null, "Could not create malformed-save regression fixture")
	if malformed_file != null:
		malformed_file.store_string(JSON.stringify({
			"player_name": "Recovered Driver",
			"credits": "not-a-number",
			"unlocked_cars": "not-an-array",
			"car_upgrades": {"solaris_gt": "not-a-dictionary"},
			"settings": "not-a-dictionary",
		}))
		malformed_file.close()
	SaveManager.load_game(malformed_path)
	_assert(SaveManager.get_player_name() == "Recovered Driver", "Valid fields were lost while recovering malformed save data")
	_assert(SaveManager.get_credits() == 250, "Invalid credit type should retain the safe default")
	_assert(SaveManager.is_car_unlocked("solaris_gt"), "Invalid unlocked_cars type should retain starter cars")
	_assert(SaveManager.get_upgrade_level("solaris_gt", "engine") == 0, "Invalid nested upgrade data should retain a safe default")
	_assert(typeof(SaveManager.get_setting("language", "")) == TYPE_STRING, "Invalid settings type should retain default settings")
	SaveManager.apply_settings()
	if FileAccess.file_exists(malformed_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(malformed_path))

	var test_path := "user://test_save_ci.json"
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))

	SaveManager.load_game(test_path)
	SaveManager.data = SaveManager.create_default_data()
	SaveManager.save_game()

	_assert(SaveManager.is_car_unlocked("solaris_gt"), "Starter car solaris_gt must be unlocked")
	_assert(not SaveManager.is_car_unlocked("titan_v8"), "titan_v8 should start locked")
	SaveManager.add_credits(600)
	_assert(SaveManager.unlock_car("titan_v8", 500), "Unlocking titan_v8 with sufficient credits failed")
	_assert(SaveManager.is_car_unlocked("titan_v8"), "titan_v8 should now be unlocked")

	# Ghost serialization & interpolation test
	var gr := GhostRecorder.new()
	gr.begin_lap_recording()
	var ph := CarPhysics.new()
	ph.world_pos = Vector3(1.0, 2.0, 3.0)
	gr.record_step(0.10, ph)
	ph.world_pos = Vector3(11.0, 2.0, 3.0)
	gr.record_step(0.10, ph)
	var payload := gr.build_payload("solaris_gt", 33.5)
	SaveManager.save_ghost("coastal_sunset", payload)

	# Reload from disk and verify persistence
	SaveManager.load_game(test_path)
	_assert(SaveManager.is_car_unlocked("titan_v8"), "Unlocked car did not persist across reload")
	var loaded_ghost := SaveManager.get_ghost("coastal_sunset")
	var gr2 := GhostRecorder.new()
	_assert(gr2.load_playback(loaded_ghost), "Saved ghost failed to load")
	var mid_xf := gr2.sample_playback_transform(0.05)
	_assert(absf(mid_xf.origin.x - 6.0) < 0.2, "Ghost interpolation error: x=%.2f" % mid_xf.origin.x)

	# Clean up test save file
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	SaveManager.load_game(SaveManager.DEFAULT_SAVE_PATH)


func _run_championship_tests() -> void:
	print("-- Testing Championship Scoring --")
	GameState.champ_standings.clear()
	GameState.champ_standings["YOU"] = 0
	GameState.champ_standings["Elena Vance"] = 0
	GameState.champ_round_index = 0
	var order: Array[String] = ["YOU", "Elena Vance"]
	var res := GameState.record_championship_round_results(order)
	_assert(int(GameState.champ_standings["YOU"]) == 10, "1st place should earn 10 championship points")
	_assert(int(GameState.champ_standings["Elena Vance"]) == 6, "2nd place should earn 6 championship points")
	_assert(not bool(res["is_final_round"]), "Round 0 should not be final round")


func _run_multiplayer_tests() -> void:
	print("-- Testing Multiplayer Cloudflare Tunnel URL Normalization & 4-Digit PIN Handshake --")
	# 1. Short slug only -> builds https://<slug>.trycloudflare.com + wss://
	var r1: Dictionary = NetworkManager.normalize_room_input("myapp123")
	_assert(bool(r1["ok"]) and str(r1["slug"]) == "myapp123", "Short slug parse failed: %s" % str(r1))
	_assert(str(r1["ws_url"]) == "wss://myapp123.trycloudflare.com", "WSS URL mismatch: %s" % str(r1["ws_url"]))
	_assert(str(r1["display_url"]) == "https://myapp123.trycloudflare.com", "Display URL mismatch: %s" % str(r1["display_url"]))

	# 2. Pasted full URL -> auto-strips https:// and .trycloudflare.com!
	var r2: Dictionary = NetworkManager.normalize_room_input("https://Cool-Fox-42.trycloudflare.com/race")
	_assert(bool(r2["ok"]) and str(r2["slug"]) == "cool-fox-42", "Full URL strip failed: %s" % str(r2))
	_assert(str(r2["ws_url"]) == "wss://cool-fox-42.trycloudflare.com", "Full URL WSS rebuild failed")

	# 3. Log extraction of cloudflared Quick Tunnel banner
	var fake_log: String = "2026-11-29 INF +----------------------------------------------------+\n2026-11-29 INF |  https://sunset-drift-902.trycloudflare.com       |\n"
	_assert(NetworkManager.extract_tunnel_slug(fake_log) == "sunset-drift-902", "Failed to extract tunnel slug from cloudflared log")

	# 4. Live Local WebSocket + 4-Digit PIN Handshake + Wrong-PIN Rejection + Right-PIN Approval + Telemetry!
	var started: bool = NetworkManager.start_host("HostPlayer", "solaris_gt", 0, false)
	_assert(started and NetworkManager.local_port >= NetworkManager.PORT_MIN, "Host failed to bind local WebSocket port")

	var test_ws := WebSocketPeer.new()
	var cerr: int = test_ws.connect_to_url("ws://127.0.0.1:%d" % NetworkManager.local_port)
	_assert(cerr == OK, "Test WebSocket client failed to initiate localhost connection: %d" % cerr)

	var received_pin: String = ""
	var approved_seen: bool = false
	var hello_sent: bool = false
	var telem_box: Dictionary = {"ok": false}
	var telem_cb := func(pid: String, payload: Dictionary):
		if not pid.is_empty() and payload.has("p"):
			telem_box["ok"] = true
	NetworkManager.remote_telemetry_received.connect(telem_cb)

	# Pump connection & wait for 4-digit PIN assigned to connecting client
	for _i in range(60):
		test_ws.poll()
		if test_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			if not hello_sent:
				hello_sent = true
				test_ws.send_text(JSON.stringify({"t": "hello", "name": "GuestRacer", "car_id": "kaze_drifter", "livery": 1}))
			while test_ws.get_available_packet_count() > 0:
				var raw_txt: String = test_ws.get_packet().get_string_from_utf8()
				var parsed: Variant = JSON.parse_string(raw_txt)
				if parsed is Dictionary:
					var d: Dictionary = parsed as Dictionary
					if str(d.get("t", "")) == "pin_assigned":
						received_pin = str(d.get("pin", ""))
		await get_tree().process_frame
		if received_pin.length() == 4:
			break

	_assert(received_pin.length() == 4, "Connecting client did not receive a 4-digit PIN (got '%s')" % received_pin)
	var reqs: Array[Dictionary] = NetworkManager.get_pending_requests()
	_assert(reqs.size() == 1 and str(reqs[0]["name"]) == "GuestRacer", "Host did not register pending join request")

	if reqs.size() == 1:
		var req_id: String = str(reqs[0]["req_id"])
		# Wrong PIN must fail & keep client unverified!
		var wrong_pin: String = "0000" if received_pin != "0000" else "9999"
		_assert(not NetworkManager.submit_host_pin(req_id, wrong_pin), "Wrong PIN was erroneously accepted!")
		_assert(NetworkManager.lobby_players.size() == 1, "Unverified client leaked into lobby_players!")

		# Correct 4-digit PIN must succeed immediately ("Boom, fertig!")
		_assert(NetworkManager.submit_host_pin(req_id, received_pin), "Valid 4-digit PIN was rejected!")
		_assert(NetworkManager.lobby_players.size() == 2, "Verified client did not join lobby_players!")

		for _j in range(40):
			test_ws.poll()
			while test_ws.get_available_packet_count() > 0:
				var raw2: String = test_ws.get_packet().get_string_from_utf8()
				var parsed2: Variant = JSON.parse_string(raw2)
				if parsed2 is Dictionary and str((parsed2 as Dictionary).get("t", "")) == "approved":
					approved_seen = true
			await get_tree().process_frame
			if approved_seen:
				break
		_assert(approved_seen, "Client did not receive 'approved' confirmation packet after host PIN entry")

		# Verify live race telemetry packet relay & v3.0 chat/extra settings sync
		test_ws.send_text(JSON.stringify({"t": "state", "d": {"p": [10.0, 0.5, -22.0], "y": 1.2, "v": [0.0, 0.0, -30.0]}}))
		for _k in range(30):
			test_ws.poll()
			await get_tree().process_frame
			if bool(telem_box["ok"]):
				break
		_assert(bool(telem_box["ok"]), "Host did not receive live race telemetry packet from verified peer")

		# Verify v3.0 Host Extra Settings & Lobby Chat/Emotes
		NetworkManager.host_update_extra_settings("rain", true, "elimination", true)
		_assert(str(NetworkManager.lobby_settings.get("weather", "")) == "rain", "MP weather setting failed")
		_assert(bool(NetworkManager.lobby_settings.get("mirror", false)) == true, "MP mirror setting failed")
		_assert(str(NetworkManager.lobby_settings.get("mp_mode", "")) == "elimination", "MP elimination mode setting failed")
		_assert(bool(NetworkManager.lobby_settings.get("stock_only", false)) == true, "MP stock_only setting failed")
		var chat_box: Dictionary = {"seen": false}
		var chat_cb := func(sender: String, txt: String, is_em: bool):
			if sender == "HostPlayer" and txt == "GG!" and is_em:
				chat_box["seen"] = true
		NetworkManager.chat_message_received.connect(chat_cb)
		NetworkManager.send_chat_message("GG!", true)
		NetworkManager.chat_message_received.disconnect(chat_cb)
		_assert(bool(chat_box["seen"]), "MP chat emote signal failed to fire")

	NetworkManager.remote_telemetry_received.disconnect(telem_cb)
	test_ws.close(1000, "test done")
	NetworkManager.stop_session(false)
	print("   -> Cloudflare URL sanitizer + live 2-peer WebSocket + 4-digit PIN + v3.0 MP settings/chat passed!")


func _run_v3_tuning_and_achievements_tests() -> void:
	print("-- Testing v3.0 Garage Tuning Upgrades, Fair Stock Toggle & Achievements --")
	var v3_path := "user://test_v3_save.json"
	SaveManager.load_game(v3_path)
	SaveManager.data = SaveManager.create_default_data()
	SaveManager.add_credits(9000)
	_assert(not SaveManager.is_car_unlocked("tempest_rally"), "Tempest Rally should start locked")
	_assert(not SaveManager.is_car_unlocked("borealis_electric"), "Borealis E should start locked")
	var base_car: Dictionary = SaveManager.get_effective_car_data("solaris_gt", true)
	var base_top: float = float((base_car["physics"] as Dictionary)["top_speed"])
	var base_nitro: float = float((base_car["physics"] as Dictionary)["nitro_accel"])
	var base_grip: float = float((base_car["physics"] as Dictionary)["grip_normal"])

	_assert(SaveManager.purchase_upgrade("solaris_gt", "engine"), "Failed to purchase Engine Lv1")
	_assert(SaveManager.purchase_upgrade("solaris_gt", "engine"), "Failed to purchase Engine Lv2")
	_assert(SaveManager.purchase_upgrade("solaris_gt", "engine"), "Failed to purchase Engine Lv3")
	_assert(not SaveManager.purchase_upgrade("solaris_gt", "engine"), "Engine exceeded max level 3!")
	_assert(SaveManager.purchase_upgrade("solaris_gt", "turbo"), "Failed to purchase Turbo Lv1")
	_assert(SaveManager.purchase_upgrade("solaris_gt", "handling"), "Failed to purchase Handling Lv1")
	_assert(SaveManager.is_achievement_unlocked("tuner_pro"), "tuner_pro achievement did not unlock at Max Lv3")

	var tuned_car: Dictionary = SaveManager.get_effective_car_data("solaris_gt", false)
	var stock_car: Dictionary = SaveManager.get_effective_car_data("solaris_gt", true)
	_assert(float((tuned_car["physics"] as Dictionary)["top_speed"]) > base_top * 1.08, "Engine upgrade did not boost top_speed")
	_assert(float((tuned_car["physics"] as Dictionary)["nitro_accel"]) > base_nitro * 1.04, "Turbo upgrade did not boost nitro_accel")
	_assert(float((tuned_car["physics"] as Dictionary)["grip_normal"]) > base_grip * 1.03, "Handling upgrade did not boost grip_normal")
	_assert(absf(float((stock_car["physics"] as Dictionary)["top_speed"]) - base_top) < 0.01, "Fair Stock Cars bypass failed")

	# The new cars use the same career unlock and upgrade path as the existing garage cars.
	_assert(SaveManager.unlock_car("tempest_rally", 2600), "Could not unlock Tempest Rally from the garage")
	SaveManager.set_selected_car("tempest_rally")
	_assert(SaveManager.get_selected_car() == "tempest_rally", "Garage failed to select Tempest Rally")
	var tempest_stock: Dictionary = SaveManager.get_effective_car_data("tempest_rally", true)
	_assert(SaveManager.purchase_upgrade("tempest_rally", "engine"), "Tempest Rally engine upgrade purchase failed")
	var tempest_tuned: Dictionary = SaveManager.get_effective_car_data("tempest_rally", false)
	_assert(float((tempest_tuned["physics"] as Dictionary)["top_speed"]) > float((tempest_stock["physics"] as Dictionary)["top_speed"]), "Tempest Rally upgrade did not affect driving physics")
	_assert(SaveManager.unlock_car("borealis_electric", 4200), "Could not unlock Borealis E from the garage")

	# Achievement unlock & idempotency
	var cr_before: int = SaveManager.get_credits()
	_assert(SaveManager.unlock_achievement("first_win"), "Failed to unlock first_win achievement")
	var cr_after: int = SaveManager.get_credits()
	_assert(cr_after > cr_before, "Achievement unlock did not award credits")
	_assert(not SaveManager.unlock_achievement("first_win"), "Duplicate achievement unlock should return false")
	_assert(SaveManager.get_credits() == cr_after, "Duplicate achievement awarded credits twice")

	# Drift Attack record persistence
	_assert(SaveManager.record_drift_attack_score("sakura_harbor", 6400, "gold"), "Drift Attack new record failed")
	_assert(not SaveManager.record_drift_attack_score("sakura_harbor", 4200, "silver"), "Lower Drift Attack score overwrote record")

	if FileAccess.file_exists(v3_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(v3_path))
	SaveManager.load_game(SaveManager.DEFAULT_SAVE_PATH)


func _run_scene_smoke_tests() -> void:
	print("-- Testing Scene Instantiation (MainMenu, Garage, Multiplayer, All 6 Tracks + Weather/Mirror/Modes) --")
	var menu_sc := load("res://scenes/MainMenu.tscn") as PackedScene
	_assert(menu_sc != null, "Failed to load MainMenu.tscn")
	var menu_inst := menu_sc.instantiate()
	add_child(menu_inst)
	await get_tree().process_frame
	menu_inst.queue_free()
	await get_tree().process_frame

	var garage_sc := load("res://scenes/GarageScene.tscn") as PackedScene
	_assert(garage_sc != null, "Failed to load GarageScene.tscn")
	var garage_inst := garage_sc.instantiate()
	add_child(garage_inst)
	await get_tree().process_frame
	garage_inst.queue_free()
	await get_tree().process_frame

	var mp_sc := load("res://scenes/MultiplayerScene.tscn") as PackedScene
	_assert(mp_sc != null, "Failed to load MultiplayerScene.tscn")
	var mp_inst := mp_sc.instantiate()
	add_child(mp_inst)
	await get_tree().process_frame
	mp_inst.queue_free()
	await get_tree().process_frame

	# Settings is an overlay rather than a standalone scene. Build it and exercise
	# its live language rebuild in both supported locales so UI regressions do not
	# hide behind the scene-load-only checks above.
	var settings_script: Script = load("res://scripts/ui/SettingsMenu.gd") as Script
	_assert(settings_script != null, "Failed to load SettingsMenu.gd")
	if settings_script != null:
		var settings_inst: Control = settings_script.new() as Control
		_assert(settings_inst != null, "SettingsMenu did not instantiate as a Control")
		if settings_inst != null:
			add_child(settings_inst)
			await get_tree().process_frame
			Localization.set_language("de")
			await get_tree().process_frame
			Localization.set_language("en")
			await get_tree().process_frame
			settings_inst.queue_free()
			await get_tree().process_frame

	var race_sc := load("res://scenes/RaceScene.tscn") as PackedScene
	_assert(race_sc != null, "Failed to load RaceScene.tscn")
	var weathers: Array[String] = ["clear", "snow", "rain", "fog", "clear", "rain"]
	for idx in range(DataManager.TRACK_IDS.size()):
		var tid: String = DataManager.TRACK_IDS[idx]
		GameState.selected_track_id = tid
		GameState.selected_car_id = "solaris_gt"
		GameState.selected_laps = 2
		GameState.weather_mode = weathers[idx % weathers.size()]
		GameState.mirror_mode = (idx % 2 == 1)
		GameState.race_mode = GameState.RaceMode.ELIMINATION if tid == "volcano_caldera" else (GameState.RaceMode.DRIFT_ATTACK if tid == "sakura_harbor" else GameState.RaceMode.SINGLE_RACE)
		var race_inst := race_sc.instantiate() as RaceManager
		add_child(race_inst)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var expected_racers: int = 1 if GameState.race_mode == GameState.RaceMode.DRIFT_ATTACK else 6
		_assert(race_inst.racers.size() == expected_racers, "Track %s spawned %d racers (expected %d)" % [tid, race_inst.racers.size(), expected_racers])
		_assert(race_inst.spline != null and race_inst.spline.total_length > 1000.0, "Track %s spline invalid" % tid)
		race_inst.queue_free()
		await get_tree().process_frame
	# Modes not covered by the track matrix above: verify their distinct race grids
	# and that both the solo Time Trial and Championship setup fully initialize.
	var extra_modes: Array[String] = ["time_trial", "championship"]
	for mode_name in extra_modes:
		var expected_racers: int = 0
		match mode_name:
			"time_trial":
				GameState.race_mode = GameState.RaceMode.TIME_TRIAL
				expected_racers = 1
			"championship":
				GameState.race_mode = GameState.RaceMode.CHAMPIONSHIP
				expected_racers = 6
		GameState.selected_track_id = "coastal_sunset"
		GameState.selected_car_id = "solaris_gt"
		GameState.selected_laps = 3
		GameState.weather_mode = "clear"
		GameState.mirror_mode = false
		var mode_inst := race_sc.instantiate() as RaceManager
		add_child(mode_inst)
		await get_tree().physics_frame
		await get_tree().physics_frame
		_assert(mode_inst.racers.size() == expected_racers, "%s spawned %d racers (expected %d)" % [mode_name, mode_inst.racers.size(), expected_racers])
		_assert(mode_inst.spline != null and mode_inst.spline.total_length > 1000.0, "%s did not initialize track geometry" % mode_name)
		mode_inst.queue_free()
		await get_tree().process_frame

	GameState.weather_mode = "clear"
	GameState.mirror_mode = false
	AudioManager.stop_vehicle_audio()
	print("   -> All scenes, all 6 circuits, weather, mirror, all 5 solo race modes, and Settings language switching booted cleanly!")
