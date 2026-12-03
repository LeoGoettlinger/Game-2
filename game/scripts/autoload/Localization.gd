extends Node
## Live Localization Framework supporting English (en) and German (de).

const SUPPORTED_LANGUAGES: Array[String] = ["en", "de"]

var current_language: String = "en"
var _tables: Dictionary = {}


func _ready() -> void:
	for lang in SUPPORTED_LANGUAGES:
		_tables[lang] = _load_table("res://data/localization/%s.json" % lang)
	var sys_locale := OS.get_locale_language().to_lower()
	if sys_locale == "de":
		current_language = "de"
	else:
		current_language = "en"


func set_language(lang_code: String) -> void:
	var clean := lang_code.to_lower()
	if not _tables.has(clean):
		clean = "en"
	if current_language != clean:
		current_language = clean
		EventBus.language_changed.emit(current_language)


func t(key: String) -> String:
	var table: Dictionary = _tables.get(current_language, {})
	if table.has(key):
		return str(table[key])
	var fallback: Dictionary = _tables.get("en", {})
	if fallback.has(key):
		return str(fallback[key])
	return key


func format_time(seconds: float) -> String:
	if seconds <= 0.0 or is_nan(seconds) or is_inf(seconds):
		return t("no_record")
	var mins := int(seconds / 60.0)
	var secs := int(seconds) % 60
	var hundredths := int(floor((seconds - floor(seconds)) * 100.0))
	return "%02d:%02d.%02d" % [mins, secs, hundredths]


func format_position(pos: int) -> String:
	if current_language == "de":
		return "%d." % pos
	match pos:
		1:
			return "1st"
		2:
			return "2nd"
		3:
			return "3rd"
		_:
			return "%dth" % pos


func _load_table(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Localization: Missing file %s" % path)
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) == OK and typeof(json.data) == TYPE_DICTIONARY:
		return json.data
	return {}
