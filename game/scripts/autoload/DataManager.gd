extends Node
## Data-Driven Registry loading all Car, Track, and Championship JSON configs.

const CAR_IDS: Array[String] = [
	"solaris_gt",
	"kaze_drifter",
	"titan_v8",
	"aero_vector",
	"apex_prototype",
]

const TRACK_IDS: Array[String] = [
	"coastal_sunset",
	"alpine_pass",
	"canyon_rush",
	"neon_metro",
]

var cars: Dictionary = {}
var tracks: Dictionary = {}
var championship: Dictionary = {}


func _ready() -> void:
	reload_all()


func reload_all() -> void:
	cars.clear()
	tracks.clear()
	for car_id in CAR_IDS:
		var path := "res://data/cars/%s.json" % car_id
		var parsed := _load_json(path)
		if not parsed.is_empty():
			cars[car_id] = parsed
	for track_id in TRACK_IDS:
		var path := "res://data/tracks/%s.json" % track_id
		var parsed := _load_json(path)
		if not parsed.is_empty():
			tracks[track_id] = parsed
	championship = _load_json("res://data/championship.json")


func get_car(car_id: String) -> Dictionary:
	if cars.has(car_id):
		return cars[car_id]
	if cars.size() > 0:
		return cars[CAR_IDS[0]]
	return {}


func get_all_cars() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for car_id in CAR_IDS:
		if cars.has(car_id):
			result.append(cars[car_id])
	return result


func get_track(track_id: String) -> Dictionary:
	if tracks.has(track_id):
		return tracks[track_id]
	if tracks.size() > 0:
		return tracks[TRACK_IDS[0]]
	return {}


func get_all_tracks() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for track_id in TRACK_IDS:
		if tracks.has(track_id):
			result.append(tracks[track_id])
	return result


func get_car_livery(car_id: String, livery_index: int) -> Dictionary:
	var car := get_car(car_id)
	var liveries: Array = car.get("liveries", [])
	if liveries.is_empty():
		return {"name": "Default", "primary": "#dc1f29", "accent": "#f4f6fa"}
	var idx: int = posmod(livery_index, liveries.size())
	return liveries[idx]


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("DataManager: Missing JSON file: %s" % path)
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("DataManager: Cannot open JSON file: %s" % path)
		return {}
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_error("DataManager: JSON parse error in %s at line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	if typeof(json.data) == TYPE_DICTIONARY:
		return json.data
	return {}
