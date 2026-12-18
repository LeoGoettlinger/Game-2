extends Node
## Visual Render Smoke Test: Renders real frames of MainMenu, Garage, Coastal Sunset,
## and Neon Metro to user://screenshots/ (or OS env SCREENSHOT_DIR) for CI inspection!

func _ready() -> void:
	var out_dir := OS.get_environment("SCREENSHOT_DIR")
	if out_dir.is_empty():
		out_dir = ProjectSettings.globalize_path("user://screenshots")
	DirAccess.make_dir_recursive_absolute(out_dir)

	# Keep the captured image focused on the menu, not its launch-intro overlay.
	GameState.intro_played_this_session = true
	await _capture_scene("res://scenes/MainMenu.tscn", out_dir.path_join("01_main_menu.png"), 6)
	await _capture_scene("res://scenes/GarageScene.tscn", out_dir.path_join("02_garage.png"), 8)
	await _capture_scene("res://scenes/MultiplayerScene.tscn", out_dir.path_join("05_multiplayer.png"), 6)

	GameState.selected_track_id = "coastal_sunset"
	GameState.selected_car_id = "solaris_gt"
	GameState.race_mode = GameState.RaceMode.SINGLE_RACE
	await _capture_scene("res://scenes/RaceScene.tscn", out_dir.path_join("03_race_coastal.png"), 12)

	GameState.selected_track_id = "neon_metro"
	GameState.selected_car_id = "apex_prototype"
	GameState.weather_mode = "clear"
	GameState.mirror_mode = false
	GameState.race_mode = GameState.RaceMode.SINGLE_RACE
	await _capture_scene("res://scenes/RaceScene.tscn", out_dir.path_join("04_race_neon.png"), 12)

	GameState.selected_track_id = "sakura_harbor"
	GameState.selected_car_id = "kaze_drifter"
	GameState.weather_mode = "rain"
	GameState.mirror_mode = false
	GameState.race_mode = GameState.RaceMode.DRIFT_ATTACK
	await _capture_scene("res://scenes/RaceScene.tscn", out_dir.path_join("06_race_sakura.png"), 12)

	GameState.selected_track_id = "volcano_caldera"
	GameState.selected_car_id = "titan_v8"
	GameState.weather_mode = "clear"
	GameState.mirror_mode = false
	GameState.race_mode = GameState.RaceMode.ELIMINATION
	await _capture_scene("res://scenes/RaceScene.tscn", out_dir.path_join("07_race_volcano.png"), 12)

	GameState.weather_mode = "clear"
	AudioManager.stop_vehicle_audio()
	print("Visual smoke screenshots saved to: " + out_dir)
	get_tree().quit(0)


func _capture_scene(scene_path: String, save_path: String, frames: int) -> void:
	var ps := load(scene_path) as PackedScene
	if ps == null:
		push_error("VisualSmoke: Could not load " + scene_path)
		return
	var inst := ps.instantiate()
	add_child(inst)
	for _i in range(frames):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(save_path)
		print("Captured screenshot: " + save_path)
	inst.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
