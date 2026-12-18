extends CanvasLayer
## Cinematic, minimum-duration scene transition that survives scene replacement.

const MINIMUM_DISPLAY_SECONDS: float = 2.35
const TOTAL_SECONDS: float = 2.8

var _active: bool = false
var _switched: bool = false
var _started_msec: int = 0
var _target_scene: String = ""
var _change_scene_when_done: bool = false
var _scrim: ColorRect
var _background: TextureRect
var _title: Label
var _subtitle: Label
var _progress: ProgressBar
var _streaks: Array[Control] = []


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func play_startup() -> void:
	if _active:
		return
	_change_scene_when_done = false
	_switched = true
	_active = true
	_started_msec = Time.get_ticks_msec()
	_build_overlay(true)
	set_process(true)


func go_to(scene_path: String) -> void:
	if _active:
		return
	_target_scene = scene_path
	_change_scene_when_done = true
	_switched = false
	_active = true
	_started_msec = Time.get_ticks_msec()
	_build_overlay(false)
	set_process(true)


func _build_overlay(is_startup: bool) -> void:
	var root := Control.new()
	root.name = "TransitionOverlay"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	_scrim = ColorRect.new()
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.color = Color(0.015, 0.025, 0.055, 1.0)
	root.add_child(_scrim)

	var track_id := GameState.selected_track_id
	var thumbnail_path := str(DataManager.get_track(track_id).get("thumbnail", ""))
	_background = TextureRect.new()
	_background.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_background.offset_left = -780
	_background.offset_right = 0
	_background.offset_top = -360
	_background.offset_bottom = 360
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.modulate = Color(0.72, 0.88, 1.0, 0.42)
	if ResourceLoader.exists(thumbnail_path):
		_background.texture = load(thumbnail_path) as Texture2D
	root.add_child(_background)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.01, 0.025, 0.06, 0.70)
	root.add_child(shade)

	for i in range(7):
		var streak := ColorRect.new()
		streak.color = Color(0.10, 0.86, 1.0, 0.12 + float(i % 3) * 0.045)
		streak.size = Vector2(150.0 + float(i % 3) * 100.0, 2.0 + float(i % 2) * 2.0)
		streak.position = Vector2(-420.0 - float(i) * 160.0, 150.0 + float(i) * 58.0)
		root.add_child(streak)
		_streaks.append(streak)

	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	center.offset_left = 82
	center.offset_right = 650
	center.offset_top = -112
	center.offset_bottom = 138
	center.add_theme_constant_override("separation", 12)
	root.add_child(center)

	_title = Label.new()
	_title.text = "RACING LEGENDS"
	_title.add_theme_font_size_override("font_size", 38)
	_title.add_theme_color_override("font_color", Color.WHITE)
	center.add_child(_title)

	var track_name := Localization.t(str(DataManager.get_track(track_id).get("name_key", "track_coastal_name")))
	_subtitle = Label.new()
	if is_startup:
		_subtitle.text = Localization.t("startup_loading")
	else:
		_subtitle.text = "%s  /  %s" % [Localization.t("transition_preparing"), track_name]
	_subtitle.add_theme_font_size_override("font_size", 17)
	_subtitle.add_theme_color_override("font_color", Color(0.25, 0.92, 1.0))
	center.add_child(_subtitle)

	_progress = ProgressBar.new()
	_progress.custom_minimum_size = Vector2(500, 14)
	_progress.max_value = 100.0
	_progress.value = 0.0
	_progress.show_percentage = false
	center.add_child(_progress)

	var footnote := Label.new()
	footnote.text = Localization.t("startup_tip") if is_startup else Localization.t("transition_tip")
	footnote.add_theme_font_size_override("font_size", 14)
	footnote.add_theme_color_override("font_color", Color(0.72, 0.79, 0.89))
	center.add_child(footnote)

	root.modulate.a = 0.0


func _process(_delta: float) -> void:
	if not _active:
		return
	var elapsed := float(Time.get_ticks_msec() - _started_msec) / 1000.0
	if _change_scene_when_done and not _switched and elapsed >= 0.22:
		_switched = true
		var err := get_tree().change_scene_to_file(_target_scene)
		if err != OK:
			push_error("SceneTransition: Could not open %s (error %d)" % [_target_scene, err])
			_end_transition()
			return

	var fade_in := clampf(elapsed / 0.24, 0.0, 1.0)
	var fade_out := clampf((elapsed - MINIMUM_DISPLAY_SECONDS) / (TOTAL_SECONDS - MINIMUM_DISPLAY_SECONDS), 0.0, 1.0)
	var opacity := minf(fade_in, 1.0 - fade_out)
	var root := get_node_or_null("TransitionOverlay") as Control
	if root != null:
		root.modulate.a = opacity
	if _progress != null:
		_progress.value = clampf(elapsed / MINIMUM_DISPLAY_SECONDS * 100.0, 0.0, 100.0)
	if _background != null:
		_background.position.x = -780.0 + sin(elapsed * 0.75) * 16.0
	for i in range(_streaks.size()):
		var streak := _streaks[i]
		streak.position.x += (8.0 + float(i % 4) * 3.0)
		if streak.position.x > 1500.0:
			streak.position.x = -450.0 - float(i) * 95.0
	if elapsed >= TOTAL_SECONDS:
		_end_transition()


func _end_transition() -> void:
	_active = false
	set_process(false)
	_streaks.clear()
	for child in get_children():
		child.queue_free()
