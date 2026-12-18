extends Node
## Game State Machine + Active Race / Championship Session Coordinator.

enum State {
	BOOT,
	MAIN_MENU,
	RACE_SETUP,
	GARAGE,
	MULTIPLAYER_LOBBY,
	COUNTDOWN,
	RACING,
	PAUSED,
	RESULTS,
}

enum RaceMode {
	SINGLE_RACE,
	CHAMPIONSHIP,
	TIME_TRIAL,
	ELIMINATION,
	DRIFT_ATTACK,
	MULTIPLAYER,
	TUTORIAL,
}

enum Difficulty {
	EASY,
	NORMAL,
	PRO,
}

const WEATHER_MODES: Array[String] = ["clear", "rain", "snow", "fog"]

var current_state: State = State.BOOT
var race_mode: RaceMode = RaceMode.SINGLE_RACE
var difficulty: Difficulty = Difficulty.NORMAL

var selected_track_id: String = "coastal_sunset"
var selected_car_id: String = "solaris_gt"
var selected_laps: int = 3
var weather_mode: String = "clear"
var mirror_mode: bool = false
var stock_cars_only: bool = false
var mp_sub_mode: String = "race" # "race" or "elimination"
var tutorial_active: bool = false
var intro_played_this_session: bool = false

# Grand Prix Championship tracking
var champ_active: bool = false
var champ_round_index: int = 0
var champ_standings: Dictionary = {} # driver_name -> total_points

# Online Multiplayer active match config
var mp_race_config: Dictionary = {}


func _ready() -> void:
	selected_car_id = SaveManager.get_selected_car()
	change_state(State.MAIN_MENU)


func change_state(new_state: State) -> void:
	if current_state == new_state:
		return
	var old := current_state
	current_state = new_state
	EventBus.game_state_changed.emit(int(old), int(new_state))


func start_tutorial(track_id: String, car_id: String) -> void:
	start_single_race(track_id, car_id, 1, Difficulty.EASY, "clear", false)
	tutorial_active = true
	race_mode = RaceMode.TUTORIAL


func start_single_race(track_id: String, car_id: String, laps: int, diff: Difficulty, weather: String = "clear", mirror: bool = false) -> void:
	tutorial_active = false
	race_mode = RaceMode.SINGLE_RACE
	champ_active = false
	selected_track_id = track_id
	selected_car_id = car_id
	selected_laps = clampi(laps, 1, 5)
	difficulty = diff
	weather_mode = weather
	mirror_mode = mirror
	stock_cars_only = false
	SaveManager.set_selected_car(car_id)
	_goto_scene("res://scenes/RaceScene.tscn")


func start_elimination(track_id: String, car_id: String, diff: Difficulty, weather: String = "clear", mirror: bool = false) -> void:
	race_mode = RaceMode.ELIMINATION
	champ_active = false
	selected_track_id = track_id
	selected_car_id = car_id
	selected_laps = 99
	difficulty = diff
	weather_mode = weather
	mirror_mode = mirror
	stock_cars_only = false
	SaveManager.set_selected_car(car_id)
	_goto_scene("res://scenes/RaceScene.tscn")


func start_drift_attack(track_id: String, car_id: String, weather: String = "clear", mirror: bool = false) -> void:
	race_mode = RaceMode.DRIFT_ATTACK
	champ_active = false
	selected_track_id = track_id
	selected_car_id = car_id
	selected_laps = 99
	difficulty = Difficulty.NORMAL
	weather_mode = weather
	mirror_mode = mirror
	stock_cars_only = false
	SaveManager.set_selected_car(car_id)
	_goto_scene("res://scenes/RaceScene.tscn")


func start_time_trial(track_id: String, car_id: String, weather: String = "clear", mirror: bool = false) -> void:
	race_mode = RaceMode.TIME_TRIAL
	champ_active = false
	selected_track_id = track_id
	selected_car_id = car_id
	selected_laps = 3
	difficulty = Difficulty.NORMAL
	weather_mode = weather
	mirror_mode = mirror
	stock_cars_only = false
	SaveManager.set_selected_car(car_id)
	_goto_scene("res://scenes/RaceScene.tscn")


func start_championship(car_id: String, diff: Difficulty, weather: String = "clear", mirror: bool = false) -> void:
	race_mode = RaceMode.CHAMPIONSHIP
	champ_active = true
	champ_round_index = 0
	difficulty = diff
	selected_car_id = car_id
	weather_mode = weather
	mirror_mode = mirror
	stock_cars_only = false
	SaveManager.set_selected_car(car_id)

	champ_standings.clear()
	champ_standings["YOU"] = 0
	var drivers: Array = DataManager.championship.get("ai_drivers", [])
	for d in drivers:
		champ_standings[str(d.get("name", "AI"))] = 0

	launch_championship_round()


func launch_championship_round() -> void:
	var rounds: Array = DataManager.championship.get("rounds", [])
	if champ_round_index >= rounds.size():
		champ_active = false
		goto_main_menu()
		return
	var r: Dictionary = rounds[champ_round_index]
	selected_track_id = str(r.get("track_id", "coastal_sunset"))
	selected_laps = int(r.get("laps", 3))
	_goto_scene("res://scenes/RaceScene.tscn")


func record_championship_round_results(ordered_names: Array[String]) -> Dictionary:
	var pts_table: Array = DataManager.championship.get("points_table", [10, 6, 4, 3, 2, 1])
	for i in range(ordered_names.size()):
		var dname := ordered_names[i]
		var pts := int(pts_table[i]) if i < pts_table.size() else 0
		champ_standings[dname] = int(champ_standings.get(dname, 0)) + pts

	var rounds: Array = DataManager.championship.get("rounds", [])
	var is_final_round := (champ_round_index >= rounds.size() - 1)
	var sorted_standings := get_sorted_championship_standings()
	var bonus_credits := 0

	if is_final_round:
		var player_rank := 1
		for idx in range(sorted_standings.size()):
			if sorted_standings[idx]["name"] == "YOU":
				player_rank = idx + 1
				break
		var bonus_table: Array = DataManager.championship.get("championship_bonus", [800, 450, 250, 120, 80, 50])
		if player_rank - 1 < bonus_table.size():
			bonus_credits = int(bonus_table[player_rank - 1])
		if player_rank == 1:
			SaveManager.data["championships_won"] = int(SaveManager.data.get("championships_won", 0)) + 1
			SaveManager.unlock_achievement("grand_prix_champ")
		SaveManager.add_credits(bonus_credits)

	return {
		"is_final_round": is_final_round,
		"round_number": champ_round_index + 1,
		"total_rounds": rounds.size(),
		"standings": sorted_standings,
		"bonus_credits": bonus_credits,
	}


func advance_championship_round() -> void:
	champ_round_index += 1
	launch_championship_round()


func get_sorted_championship_standings() -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	for dname in champ_standings.keys():
		arr.append({"name": dname, "points": int(champ_standings[dname])})
	arr.sort_custom(func(a, b):
		if a["points"] == b["points"]:
			return a["name"] == "YOU"
		return a["points"] > b["points"]
	)
	return arr


func goto_main_menu() -> void:
	get_tree().paused = false
	AudioManager.stop_vehicle_audio()
	change_state(State.MAIN_MENU)
	_goto_scene("res://scenes/MainMenu.tscn")


func goto_garage() -> void:
	get_tree().paused = false
	AudioManager.stop_vehicle_audio()
	change_state(State.GARAGE)
	_goto_scene("res://scenes/GarageScene.tscn")


func goto_multiplayer() -> void:
	get_tree().paused = false
	AudioManager.stop_vehicle_audio()
	change_state(State.MULTIPLAYER_LOBBY)
	_goto_scene("res://scenes/MultiplayerScene.tscn")


func start_multiplayer_race(config: Dictionary) -> void:
	race_mode = RaceMode.MULTIPLAYER
	champ_active = false
	mp_race_config = config.duplicate(true)
	selected_track_id = str(config.get("track_id", "coastal_sunset"))
	selected_laps = clampi(int(config.get("laps", 3)), 1, 5)
	difficulty = clampi(int(config.get("difficulty", int(Difficulty.NORMAL))), 0, 2) as Difficulty
	weather_mode = str(config.get("weather", "clear"))
	mirror_mode = bool(config.get("mirror", false))
	stock_cars_only = bool(config.get("stock_only", false))
	mp_sub_mode = str(config.get("mp_mode", "race"))
	_goto_scene("res://scenes/RaceScene.tscn")


func _goto_scene(path: String) -> void:
	if race_mode != RaceMode.TUTORIAL:
		tutorial_active = false
	get_tree().paused = false
	if path == "res://scenes/RaceScene.tscn":
		SceneTransition.go_to(path)
		return
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("GameState: Failed to change scene to %s (err=%d)" % [path, err])
