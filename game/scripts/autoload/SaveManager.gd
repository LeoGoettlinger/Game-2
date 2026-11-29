extends Node
## Versioned Save/Load System, Settings Manager, Ghost Replay Storage, and Input Rebinding.

const SAVE_VERSION: int = 1
const DEFAULT_SAVE_PATH: String = "user://save_data.json"

var save_path: String = DEFAULT_SAVE_PATH
var data: Dictionary = {}

const REBINDABLE_ACTIONS: Array[String] = [
	"throttle",
	"brake",
	"steer_left",
	"steer_right",
	"drift",
	"nitro",
	"camera_switch",
	"reset_car",
]

const DEFAULT_KEYBINDS: Dictionary = {
	"throttle": [KEY_W, KEY_UP],
	"brake": [KEY_S, KEY_DOWN],
	"steer_left": [KEY_A, KEY_LEFT],
	"steer_right": [KEY_D, KEY_RIGHT],
	"drift": [KEY_SPACE],
	"nitro": [KEY_SHIFT, KEY_N],
	"camera_switch": [KEY_C],
	"reset_car": [KEY_R],
	"look_back": [KEY_B],
	"pause": [KEY_ESCAPE, KEY_P],
}


func _ready() -> void:
	load_game()
	apply_settings()
	setup_input_actions()


func create_default_data() -> Dictionary:
	var sys_lang := "de" if OS.get_locale_language().to_lower() == "de" else "en"
	return {
		"version": SAVE_VERSION,
		"player_name": "LEGEND DRIVER",
		"credits": 250,
		"unlocked_cars": ["solaris_gt", "kaze_drifter"],
		"selected_car": "solaris_gt",
		"selected_liveries": {
			"solaris_gt": 0,
			"kaze_drifter": 0,
			"titan_v8": 0,
			"aero_vector": 0,
			"apex_prototype": 0,
		},
		"championships_won": 0,
		"races_completed": 0,
		"total_drift_score": 0,
		"track_records": {},
		"ghosts": {},
		"settings": {
			"language": sys_lang,
			"units": "kmh",
			"master_volume": 0.85,
			"music_volume": 0.65,
			"sfx_volume": 0.85,
			"fullscreen": false,
			"vsync": true,
			"show_minimap": true,
			"colorblind_mode": "none",
			"keybinds": {},
		},
	}


func load_game(custom_path: String = "") -> void:
	if not custom_path.is_empty():
		save_path = custom_path
	data = create_default_data()
	if not FileAccess.file_exists(save_path):
		return
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return
	var raw := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(raw) != OK or typeof(json.data) != TYPE_DICTIONARY:
		push_warning("SaveManager: Corrupted save file, restoring defaults.")
		return
	var loaded: Dictionary = json.data
	_merge_into(data, loaded)
	data["version"] = SAVE_VERSION


func save_game() -> bool:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		push_warning("SaveManager: Could not write save file at %s" % save_path)
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	EventBus.save_data_changed.emit()
	return true


func _merge_into(target: Dictionary, source: Dictionary) -> void:
	for k in source.keys():
		if target.has(k) and typeof(target[k]) == TYPE_DICTIONARY and typeof(source[k]) == TYPE_DICTIONARY:
			_merge_into(target[k], source[k])
		else:
			target[k] = source[k]


func get_credits() -> int:
	return int(data.get("credits", 0))


func add_credits(amount: int) -> void:
	data["credits"] = max(0, get_credits() + amount)
	save_game()


func is_car_unlocked(car_id: String) -> bool:
	var unlocked: Array = data.get("unlocked_cars", [])
	return unlocked.has(car_id)


func unlock_car(car_id: String, price: int) -> bool:
	if is_car_unlocked(car_id):
		return true
	if get_credits() < price:
		return false
	data["credits"] = get_credits() - price
	var unlocked: Array = data.get("unlocked_cars", [])
	unlocked.append(car_id)
	data["unlocked_cars"] = unlocked
	save_game()
	return true


func get_selected_car() -> String:
	var cid: String = str(data.get("selected_car", "solaris_gt"))
	if not is_car_unlocked(cid):
		return "solaris_gt"
	return cid


func get_player_name() -> String:
	var n: String = str(data.get("player_name", "LEGEND DRIVER")).strip_edges()
	return n if not n.is_empty() else "LEGEND DRIVER"


func set_player_name(new_name: String) -> void:
	var clean: String = new_name.strip_edges().substr(0, 18)
	if clean.is_empty():
		clean = "LEGEND DRIVER"
	data["player_name"] = clean
	save_game()


func set_selected_car(car_id: String) -> void:
	if is_car_unlocked(car_id):
		data["selected_car"] = car_id
		save_game()


func get_car_livery_index(car_id: String) -> int:
	var map: Dictionary = data.get("selected_liveries", {})
	return int(map.get(car_id, 0))


func set_car_livery_index(car_id: String, livery_idx: int) -> void:
	var map: Dictionary = data.get("selected_liveries", {})
	map[car_id] = livery_idx
	data["selected_liveries"] = map
	save_game()


func get_track_record(track_id: String) -> Dictionary:
	var recs: Dictionary = data.get("track_records", {})
	return recs.get(track_id, {})


func record_lap_result(track_id: String, lap_time: float, total_time: float = -1.0, medal: String = "") -> bool:
	var recs: Dictionary = data.get("track_records", {})
	var rec: Dictionary = recs.get(track_id, {})
	var is_new_best := false
	var prev_best := float(rec.get("best_lap", 0.0))
	if lap_time > 0.0 and (prev_best <= 0.0 or lap_time < prev_best):
		rec["best_lap"] = snappedf(lap_time, 0.001)
		is_new_best = true
	if total_time > 0.0:
		var prev_total := float(rec.get("best_race", 0.0))
		if prev_total <= 0.0 or total_time < prev_total:
			rec["best_race"] = snappedf(total_time, 0.001)
	if not medal.is_empty():
		var rank := {"none": 0, "bronze": 1, "silver": 2, "gold": 3}
		var prev_medal := str(rec.get("medal", "none"))
		if int(rank.get(medal, 0)) > int(rank.get(prev_medal, 0)):
			rec["medal"] = medal
	recs[track_id] = rec
	data["track_records"] = recs
	save_game()
	return is_new_best


func save_ghost(track_id: String, ghost_payload: Dictionary) -> void:
	var ghosts: Dictionary = data.get("ghosts", {})
	ghosts[track_id] = ghost_payload
	data["ghosts"] = ghosts
	save_game()


func get_ghost(track_id: String) -> Dictionary:
	var ghosts: Dictionary = data.get("ghosts", {})
	return ghosts.get(track_id, {})


func get_setting(key: String, default_value: Variant = null) -> Variant:
	var s: Dictionary = data.get("settings", {})
	return s.get(key, default_value)


func set_setting(key: String, value: Variant) -> void:
	var s: Dictionary = data.get("settings", {})
	s[key] = value
	data["settings"] = s
	apply_settings()
	save_game()


func apply_settings() -> void:
	var lang := str(get_setting("language", "en"))
	Localization.set_language(lang)

	var master_v := clampf(float(get_setting("master_volume", 0.85)), 0.0, 1.0)
	var music_v := clampf(float(get_setting("music_volume", 0.65)), 0.0, 1.0)
	var sfx_v := clampf(float(get_setting("sfx_volume", 0.85)), 0.0, 1.0)
	_set_bus_linear("Master", master_v)
	_set_bus_linear("Music", music_v)
	_set_bus_linear("SFX", sfx_v)

	if DisplayServer.get_name() != "headless":
		var want_fs := bool(get_setting("fullscreen", false))
		var target_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if want_fs else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != target_mode:
			DisplayServer.window_set_mode(target_mode)
		var want_vsync := bool(get_setting("vsync", true))
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if want_vsync else DisplayServer.VSYNC_DISABLED
		)

	EventBus.settings_changed.emit()


func _set_bus_linear(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	if linear <= 0.001:
		AudioServer.set_bus_mute(idx, true)
	else:
		AudioServer.set_bus_mute(idx, false)
		AudioServer.set_bus_volume_db(idx, linear_to_db(linear))


func get_hud_palette() -> Dictionary:
	var mode := str(get_setting("colorblind_mode", "none"))
	match mode:
		"protanopia":
			return {
				"accent": Color("#38bdf8"),
				"nitro": Color("#0ea5e9"),
				"danger": Color("#f59e0b"),
				"drift1": Color("#38bdf8"),
				"drift2": Color("#fbbf24"),
				"drift3": Color("#f8fafc"),
				"player_dot": Color("#fbbf24"),
				"ai_dot": Color("#60a5fa"),
			}
		"deuteranopia":
			return {
				"accent": Color("#60a5fa"),
				"nitro": Color("#06b6d4"),
				"danger": Color("#f97316"),
				"drift1": Color("#38bdf8"),
				"drift2": Color("#facc15"),
				"drift3": Color("#e879f9"),
				"player_dot": Color("#facc15"),
				"ai_dot": Color("#93c5fd"),
			}
		"tritanopia":
			return {
				"accent": Color("#fb7185"),
				"nitro": Color("#2dd4bf"),
				"danger": Color("#ef4444"),
				"drift1": Color("#2dd4bf"),
				"drift2": Color("#fb7185"),
				"drift3": Color("#ffffff"),
				"player_dot": Color("#fb7185"),
				"ai_dot": Color("#5eead4"),
			}
		_:
			return {
				"accent": Color("#f43f5e"),
				"nitro": Color("#00e5ff"),
				"danger": Color("#ff3b4e"),
				"drift1": Color("#00e5ff"),
				"drift2": Color("#ff9800"),
				"drift3": Color("#e040fb"),
				"player_dot": Color("#ff3b4e"),
				"ai_dot": Color("#38bdf8"),
			}


func setup_input_actions() -> void:
	var custom_keys: Dictionary = get_setting("keybinds", {})
	for action_name in DEFAULT_KEYBINDS.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		InputMap.action_erase_events(action_name)

		# Keyboard bindings (custom primary + default secondary)
		if custom_keys.has(action_name):
			var ev := InputEventKey.new()
			ev.physical_keycode = int(custom_keys[action_name]) as Key
			InputMap.action_add_event(action_name, ev)
		else:
			for kc in DEFAULT_KEYBINDS[action_name]:
				var ev := InputEventKey.new()
				ev.physical_keycode = int(kc) as Key
				InputMap.action_add_event(action_name, ev)

	# Gamepad / Controller support out of the box
	_add_joy_axis("throttle", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_joy_axis("brake", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_add_joy_axis("steer_left", JOY_AXIS_LEFT_X, -1.0)
	_add_joy_axis("steer_right", JOY_AXIS_LEFT_X, 1.0)
	_add_joy_button("steer_left", JOY_BUTTON_DPAD_LEFT)
	_add_joy_button("steer_right", JOY_BUTTON_DPAD_RIGHT)
	_add_joy_button("drift", JOY_BUTTON_B)
	_add_joy_button("drift", JOY_BUTTON_LEFT_SHOULDER)
	_add_joy_button("nitro", JOY_BUTTON_A)
	_add_joy_button("nitro", JOY_BUTTON_RIGHT_SHOULDER)
	_add_joy_button("camera_switch", JOY_BUTTON_Y)
	_add_joy_button("reset_car", JOY_BUTTON_X)
	_add_joy_button("pause", JOY_BUTTON_START)


func rebind_action_key(action_name: String, keycode: int) -> void:
	var binds: Dictionary = get_setting("keybinds", {})
	binds[action_name] = keycode
	var s: Dictionary = data.get("settings", {})
	s["keybinds"] = binds
	data["settings"] = s
	setup_input_actions()
	save_game()


func reset_keybinds() -> void:
	var s: Dictionary = data.get("settings", {})
	s["keybinds"] = {}
	data["settings"] = s
	setup_input_actions()
	save_game()


func get_action_key_label(action_name: String) -> String:
	var binds: Dictionary = get_setting("keybinds", {})
	if binds.has(action_name):
		return OS.get_keycode_string(int(binds[action_name]) as Key)
	var defs: Array = DEFAULT_KEYBINDS.get(action_name, [])
	if defs.size() > 0:
		return OS.get_keycode_string(int(defs[0]) as Key)
	return "?"


func _add_joy_axis(action_name: String, axis: JoyAxis, axis_val: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = axis_val
	InputMap.action_add_event(action_name, ev)


func _add_joy_button(action_name: String, btn: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = btn
	InputMap.action_add_event(action_name, ev)
