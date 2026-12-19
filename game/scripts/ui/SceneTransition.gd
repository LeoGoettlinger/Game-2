extends CanvasLayer
## Cinematic pit-lane launch sequence shown on startup and during scene changes.

const MINIMUM_DISPLAY_SECONDS: float = 2.35
const TOTAL_SECONDS: float = 2.8
const LIGHT_COUNT: int = 5

var _active: bool = false
var _switched: bool = false
var _started_msec: int = 0
var _target_scene: String = ""
var _change_scene_when_done: bool = false
var _progress: ProgressBar
var _phase_label: Label
var _track_label: Label
var _streaks: Array[Control] = []
var _start_lights: Array[PanelContainer] = []
var _last_light_stage: int = -1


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

	var track := DataManager.get_track(GameState.selected_track_id)
	var thumbnail_path := str(track.get("thumbnail", ""))
	var backdrop := TextureRect.new()
	backdrop.name = "TrackBackdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.modulate = Color(0.72, 0.88, 1.0, 0.34)
	if ResourceLoader.exists(thumbnail_path):
		backdrop.texture = load(thumbnail_path) as Texture2D
	root.add_child(backdrop)

	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.012, 0.022, 0.05, 0.78)
	root.add_child(scrim)

	# A sharp cyan pit-wall stripe gives the sequence a clear visual anchor.
	var accent := ColorRect.new()
	accent.color = UITheme.COL_CYAN
	accent.position = Vector2(56.0, 0.0)
	accent.size = Vector2(4.0, 0.0)
	accent.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	accent.offset_left = 56.0
	accent.offset_right = 60.0
	accent.offset_top = 0.0
	accent.offset_bottom = 0.0
	root.add_child(accent)

	for i in range(9):
		var streak := ColorRect.new()
		streak.color = Color(0.12, 0.82, 1.0, 0.08 + float(i % 3) * 0.035)
		streak.size = Vector2(140.0 + float(i % 3) * 90.0, 2.0 + float(i % 2) * 2.0)
		streak.position = Vector2(-520.0 - float(i) * 145.0, 110.0 + float(i) * 76.0)
		root.add_child(streak)
		_streaks.append(streak)

	var content := VBoxContainer.new()
	content.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	content.offset_left = 92.0
	content.offset_right = 720.0
	content.offset_top = -194.0
	content.offset_bottom = 200.0
	content.add_theme_constant_override("separation", 14)
	root.add_child(content)

	var eyebrow := Label.new()
	eyebrow.text = "RACING LEGENDS     /     PIT LANE SYSTEMS"
	eyebrow.add_theme_font_size_override("font_size", 13)
	eyebrow.add_theme_color_override("font_color", Color(0.57, 0.84, 0.91))
	content.add_child(eyebrow)

	var title := Label.new()
	title.text = "RACING LEGENDS"
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.75, 0.94, 0.30))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 3)
	content.add_child(title)

	var track_info := HBoxContainer.new()
	track_info.add_theme_constant_override("separation", 12)
	content.add_child(track_info)
	var track_chip := Label.new()
	track_chip.text = Localization.t("transition_track_label")
	track_chip.add_theme_font_size_override("font_size", 15)
	track_chip.add_theme_color_override("font_color", UITheme.COL_CYAN)
	track_info.add_child(track_chip)
	_track_label = Label.new()
	_track_label.text = Localization.t(str(track.get("name_key", "track_coastal_name"))).to_upper()
	_track_label.add_theme_font_size_override("font_size", 15)
	_track_label.add_theme_color_override("font_color", UITheme.COL_TEXT)
	track_info.add_child(_track_label)

	var subtitle := Label.new()
	if is_startup:
		subtitle.text = Localization.t("startup_loading")
	else:
		subtitle.text = "%s  /  %s" % [Localization.t("transition_preparing"), _track_label.text]
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", UITheme.COL_TEXT_DIM)
	content.add_child(subtitle)

	var lights_row := HBoxContainer.new()
	lights_row.add_theme_constant_override("separation", 9)
	content.add_child(lights_row)
	for i in range(LIGHT_COUNT):
		var light := PanelContainer.new()
		light.custom_minimum_size = Vector2(24.0, 24.0)
		light.add_theme_stylebox_override("panel", _make_light_style(Color(0.10, 0.14, 0.20, 1.0)))
		lights_row.add_child(light)
		_start_lights.append(light)
	var lights_caption := Label.new()
	lights_caption.text = "     " + Localization.t("transition_grid_sequence")
	lights_caption.add_theme_font_size_override("font_size", 12)
	lights_caption.add_theme_color_override("font_color", Color(0.58, 0.68, 0.78))
	lights_row.add_child(lights_caption)

	var progress_row := HBoxContainer.new()
	progress_row.add_theme_constant_override("separation", 16)
	content.add_child(progress_row)
	_phase_label = Label.new()
	_phase_label.custom_minimum_size = Vector2(210.0, 0.0)
	_phase_label.add_theme_font_size_override("font_size", 13)
	_phase_label.add_theme_color_override("font_color", UITheme.COL_CYAN)
	progress_row.add_child(_phase_label)
	_progress = ProgressBar.new()
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress.custom_minimum_size = Vector2(320.0, 15.0)
	_progress.max_value = 100.0
	_progress.show_percentage = false
	var empty_bar := _make_bar_style(Color(0.045, 0.075, 0.12, 0.96))
	_progress.add_theme_stylebox_override("background", empty_bar)
	_progress.add_theme_stylebox_override("fill", _make_bar_style(UITheme.COL_CYAN))
	progress_row.add_child(_progress)

	var tip := Label.new()
	tip.text = Localization.t("startup_tip") if is_startup else Localization.t("transition_tip")
	tip.add_theme_font_size_override("font_size", 14)
	tip.add_theme_color_override("font_color", Color(0.72, 0.79, 0.89))
	content.add_child(tip)

	root.modulate.a = 0.0


func _process(delta: float) -> void:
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

	var fade_in := clampf(elapsed / 0.28, 0.0, 1.0)
	var fade_duration := TOTAL_SECONDS - MINIMUM_DISPLAY_SECONDS
	var fade_out := clampf((elapsed - MINIMUM_DISPLAY_SECONDS) / fade_duration, 0.0, 1.0)
	var root := get_node_or_null("TransitionOverlay") as Control
	if root != null:
		root.modulate.a = minf(fade_in, 1.0 - fade_out)
	if _progress != null:
		_progress.value = clampf(elapsed / MINIMUM_DISPLAY_SECONDS * 100.0, 0.0, 100.0)
	if _phase_label != null:
		_phase_label.text = Localization.t(_phase_text_key(elapsed))
		_phase_label.modulate.a = 0.72 + sin(elapsed * 7.0) * 0.18
	for i in range(_streaks.size()):
		var streak := _streaks[i]
		streak.position.x += (300.0 + float(i % 4) * 90.0) * delta
		if streak.position.x > 1900.0:
			streak.position.x = -520.0 - float(i) * 120.0
	_update_start_lights(elapsed)
	if root != null:
		var backdrop := root.get_node_or_null("TrackBackdrop") as TextureRect
		if backdrop != null:
			backdrop.position.x = sin(elapsed * 0.65) * 10.0
	if elapsed >= TOTAL_SECONDS:
		_end_transition()


func _phase_text_key(elapsed: float) -> String:
	if elapsed < 0.85:
		return "transition_phase_systems"
	if elapsed < 1.65:
		return "transition_phase_track"
	if elapsed < 2.3:
		return "transition_phase_grid"
	return "transition_phase_go"


func _update_start_lights(elapsed: float) -> void:
	var lit_count := mini(LIGHT_COUNT, int(elapsed * 2.7))
	var stage := LIGHT_COUNT + 1 if elapsed > 2.25 else lit_count
	if stage == _last_light_stage:
		return
	_last_light_stage = stage
	for i in range(_start_lights.size()):
		var color := Color(0.10, 0.14, 0.20, 1.0)
		if stage > LIGHT_COUNT or i < lit_count:
			color = UITheme.COL_GREEN if stage > LIGHT_COUNT else Color(1.0, 0.20, 0.12, 1.0)
		_start_lights[i].add_theme_stylebox_override("panel", _make_light_style(color))


func _make_light_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(12)
	style.shadow_color = (
		Color(color.r, color.g, color.b, 0.34)
		if color.g > 0.35 or color.r > 0.7
		else Color.TRANSPARENT
	)
	style.shadow_size = 8 if style.shadow_color.a > 0.0 else 0
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style


func _make_bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	return style


func _end_transition() -> void:
	_active = false
	set_process(false)
	_streaks.clear()
	_start_lights.clear()
	for child in get_children():
		child.queue_free()
