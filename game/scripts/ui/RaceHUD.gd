class_name RaceHUD
extends Control
## Motorsport Racing HUD: Speedometer/Tachometer, Nitro Speed Lines, Position & Lap,
## Timers, Live Drift Score Combo, Real-Time 2D Minimap, Countdown, Banners & Wrong-Way Alert.

var _race_manager: RaceManager
var _pos_label: Label
var _pos_total_label: Label
var _lap_label: Label
var _track_label: Label
var _time_label: Label
var _best_label: Label
var _split_label: Label
var _drift_label: Label
var _slipstream_label: Label
var _wrong_way_label: Label
var _countdown_label: Label
var _banner_label: Label
var _hint_label: Label

var _tacho: TachometerControl
var _minimap: MinimapControl

var _banner_timer: float = 0.0
var _split_timer: float = 0.0
var _countdown_fade: float = 0.0
var _boost_visual: float = 0.0
var _hint_fade: float = 8.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hud()

	EventBus.countdown_tick.connect(_on_countdown_tick)
	EventBus.drift_score_updated.connect(_on_drift_score)
	EventBus.drift_boost_triggered.connect(_on_drift_boost)
	EventBus.wrong_way_changed.connect(_on_wrong_way)
	EventBus.slipstream_changed.connect(_on_slipstream)
	EventBus.hud_banner_requested.connect(_on_banner_requested)
	EventBus.sector_split_updated.connect(_on_sector_split)
	EventBus.camera_mode_changed.connect(_on_camera_changed)
	EventBus.settings_changed.connect(_apply_visibility_settings)


func bind_race(rm: RaceManager) -> void:
	_race_manager = rm
	_hint_fade = 8.5
	_banner_timer = 0.0
	_split_timer = 0.0
	_banner_label.visible = false
	if _split_label != null:
		_split_label.visible = false
	_wrong_way_label.visible = false
	_slipstream_label.visible = false
	_drift_label.visible = false
	_countdown_label.visible = false

	var track_name_key := str(rm.track_data.get("name_key", "track_coastal_name"))
	_track_label.text = Localization.t(track_name_key)
	_minimap.set_track_and_racers(rm.spline, rm.racers)
	_apply_visibility_settings()


func _apply_visibility_settings() -> void:
	if _minimap != null:
		_minimap.visible = bool(SaveManager.get_setting("show_minimap", true))
	if _hint_label != null:
		_hint_label.text = Localization.t("hud_controls_hint")


func _build_hud() -> void:
	# TOP-LEFT: Position + Lap + Circuit Pill
	var tl_panel := PanelContainer.new()
	tl_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.05, 0.07, 0.13, 0.80), UITheme.COL_ACCENT, 10, 2, 16, 10))
	tl_panel.position = Vector2(22, 18)
	add_child(tl_panel)

	var tl_vbox := VBoxContainer.new()
	tl_vbox.add_theme_constant_override("separation", 2)
	tl_panel.add_child(tl_vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 14)
	tl_vbox.add_child(top_row)

	_pos_label = Label.new()
	_pos_label.text = "1st"
	_pos_label.add_theme_font_size_override("font_size", 38)
	_pos_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
	top_row.add_child(_pos_label)

	_pos_total_label = Label.new()
	_pos_total_label.text = "/ 6"
	_pos_total_label.add_theme_font_size_override("font_size", 20)
	_pos_total_label.add_theme_color_override("font_color", UITheme.COL_TEXT_DIM)
	_pos_total_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	top_row.add_child(_pos_total_label)

	_lap_label = Label.new()
	_lap_label.text = "LAP 1 / 3"
	_lap_label.add_theme_font_size_override("font_size", 20)
	_lap_label.add_theme_color_override("font_color", Color.WHITE)
	tl_vbox.add_child(_lap_label)

	_track_label = Label.new()
	_track_label.text = "COASTAL SUNSET"
	_track_label.add_theme_font_size_override("font_size", 13)
	_track_label.add_theme_color_override("font_color", UITheme.COL_CYAN)
	tl_vbox.add_child(_track_label)

	# TOP-RIGHT: Lap Timer & Best Lap
	var tr_panel := PanelContainer.new()
	tr_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.05, 0.07, 0.13, 0.80), UITheme.COL_CYAN, 10, 2, 16, 10))
	tr_panel.set_anchors_preset(PRESET_TOP_RIGHT)
	tr_panel.offset_left = -245
	tr_panel.offset_right = -22
	tr_panel.offset_top = 18
	tr_panel.offset_bottom = 104
	add_child(tr_panel)

	var tr_vbox := VBoxContainer.new()
	tr_panel.add_child(tr_vbox)

	_time_label = Label.new()
	_time_label.text = "00:00.00"
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_time_label.add_theme_font_size_override("font_size", 28)
	_time_label.add_theme_color_override("font_color", Color.WHITE)
	tr_vbox.add_child(_time_label)

	_best_label = Label.new()
	_best_label.text = "BEST --:--.--"
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_best_label.add_theme_font_size_override("font_size", 15)
	_best_label.add_theme_color_override("font_color", UITheme.COL_CYAN)
	tr_vbox.add_child(_best_label)

	_split_label = Label.new()
	_split_label.text = ""
	_split_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_split_label.add_theme_font_size_override("font_size", 16)
	_split_label.visible = false
	tr_vbox.add_child(_split_label)

	# CENTER: Countdown, Event Banner, Wrong Way, Drift Combo, Slipstream
	var center_vbox := VBoxContainer.new()
	center_vbox.set_anchors_preset(PRESET_CENTER_TOP)
	center_vbox.offset_left = -320
	center_vbox.offset_right = 320
	center_vbox.offset_top = 86
	center_vbox.offset_bottom = 360
	center_vbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	center_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center_vbox)

	_wrong_way_label = Label.new()
	_wrong_way_label.text = Localization.t("hud_wrong_way")
	_wrong_way_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wrong_way_label.add_theme_font_size_override("font_size", 42)
	_wrong_way_label.add_theme_color_override("font_color", Color(1.0, 0.18, 0.22))
	_wrong_way_label.visible = false
	center_vbox.add_child(_wrong_way_label)

	_countdown_label = Label.new()
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.add_theme_font_size_override("font_size", 96)
	_countdown_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
	_countdown_label.visible = false
	center_vbox.add_child(_countdown_label)

	_banner_label = Label.new()
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.add_theme_font_size_override("font_size", 36)
	_banner_label.visible = false
	center_vbox.add_child(_banner_label)

	_slipstream_label = Label.new()
	_slipstream_label.text = Localization.t("hud_slipstream")
	_slipstream_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slipstream_label.add_theme_font_size_override("font_size", 22)
	_slipstream_label.add_theme_color_override("font_color", UITheme.COL_CYAN)
	_slipstream_label.visible = false
	center_vbox.add_child(_slipstream_label)

	_drift_label = Label.new()
	_drift_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drift_label.add_theme_font_size_override("font_size", 26)
	_drift_label.visible = false
	center_vbox.add_child(_drift_label)

	# BOTTOM-LEFT: Real-Time 2D Circuit Minimap
	_minimap = MinimapControl.new()
	_minimap.set_anchors_preset(PRESET_BOTTOM_LEFT)
	_minimap.offset_left = 22
	_minimap.offset_right = 202
	_minimap.offset_top = -202
	_minimap.offset_bottom = -22
	add_child(_minimap)

	# BOTTOM-CENTER: Subtle Controls Hint (auto-fades once driving)
	_hint_label = Label.new()
	_hint_label.text = Localization.t("hud_controls_hint")
	_hint_label.set_anchors_preset(PRESET_BOTTOM_WIDE)
	_hint_label.offset_top = -34
	_hint_label.offset_bottom = -10
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98, 0.85))
	add_child(_hint_label)

	# BOTTOM-RIGHT: Vector Tachometer & Speedometer
	_tacho = TachometerControl.new()
	_tacho.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	_tacho.offset_left = -220
	_tacho.offset_right = -20
	_tacho.offset_top = -210
	_tacho.offset_bottom = -16
	add_child(_tacho)


func _process(dt: float) -> void:
	if _race_manager == null or _race_manager.player_car == null:
		return

	var car := _race_manager.player_car
	var phys := car.physics
	var use_mph := str(SaveManager.get_setting("units", "kmh")) == "mph"
	var spd := phys.get_speed_mph() if use_mph else phys.get_speed_kmh()
	var unit_txt := "MPH" if use_mph else "KM/H"

	_tacho.update_telemetry(
		spd,
		unit_txt,
		phys.rpm_norm,
		phys.gear,
		phys.nitro_fuel / maxf(1.0, phys.nitro_capacity),
		phys.nitro_active or phys.mini_turbo_timer > 0.0,
		phys.drift_tier if phys.is_drifting else 0
	)

	if _race_manager.racers.size() <= 1:
		_pos_label.text = Localization.t("menu_time_trial")
		_pos_label.add_theme_font_size_override("font_size", 22)
		_pos_total_label.text = ""
	else:
		_pos_label.text = Localization.format_position(car.race_position)
		_pos_label.add_theme_font_size_override("font_size", 38)
		_pos_total_label.text = "/ %d" % _race_manager.racers.size()

	_lap_label.text = "%s %d / %d" % [Localization.t("hud_lap"), mini(car.current_lap, _race_manager.total_laps), _race_manager.total_laps]
	_time_label.text = Localization.format_time(car.lap_timer)

	var track_id := str(_race_manager.track_data.get("id", ""))
	var saved_rec := SaveManager.get_track_record(track_id)
	var best_display := car.best_lap_time
	if best_display <= 0.0:
		best_display = float(saved_rec.get("best_lap", 0.0))
	_best_label.text = "%s %s" % [Localization.t("hud_best"), Localization.format_time(best_display)]

	# Countdown fade
	if _countdown_fade > 0.0:
		_countdown_fade -= dt
		_countdown_label.modulate.a = clampf(_countdown_fade, 0.0, 1.0)
		if _countdown_fade <= 0.0:
			_countdown_label.visible = false

	# Event banner timer
	if _banner_timer > 0.0:
		_banner_timer -= dt
		_banner_label.modulate.a = clampf(_banner_timer * 1.5, 0.0, 1.0)
		if _banner_timer <= 0.0:
			_banner_label.visible = false

	# Live Sector Split delta timer
	if _split_timer > 0.0:
		_split_timer -= dt
		if _split_label != null:
			_split_label.modulate.a = clampf(_split_timer * 1.4, 0.0, 1.0)
			if _split_timer <= 0.0:
				_split_label.visible = false

	# Controls hint fade-out after initial seconds of racing
	if _race_manager.race_phase == 1 and _hint_fade > 0.0:
		_hint_fade -= dt
		_hint_label.modulate.a = clampf(_hint_fade * 0.4, 0.0, 0.85)

	# Radial Nitro / Boost Speed Lines animation
	var target_boost := 1.0 if (phys.nitro_active or phys.mini_turbo_timer > 0.0) else 0.0
	var prev_b := _boost_visual
	_boost_visual = lerpf(_boost_visual, target_boost, dt * 8.0)
	if _boost_visual > 0.02 or prev_b > 0.02:
		queue_redraw()


func _draw() -> void:
	if _boost_visual <= 0.02:
		return
	var center := size * 0.5
	var max_r := center.length()
	var rays := 24
	var t := float(Time.get_ticks_msec()) * 0.015
	for i in range(rays):
		var ang := (TAU * float(i) / float(rays)) + sin(t + float(i)) * 0.03
		var dir := Vector2(cos(ang), sin(ang))
		var inner_r := max_r * (0.64 + 0.08 * sin(t * 2.0 + float(i) * 1.7))
		var p0 := center + dir * inner_r
		var p1 := center + dir * (max_r * 1.05)
		draw_line(p0, p1, Color(0.25, 0.92, 1.0, 0.34 * _boost_visual), 2.5, true)


func _on_countdown_tick(step: int) -> void:
	_countdown_label.visible = true
	_countdown_label.modulate.a = 1.0
	if step > 0:
		_countdown_label.text = str(step)
		_countdown_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
		_countdown_fade = 0.95
		if step == 1 and _hint_label != null:
			_hint_label.text = Localization.t("hud_launch_hint")
			_hint_label.modulate.a = 0.95
	else:
		_countdown_label.text = Localization.t("hud_go")
		_countdown_label.add_theme_color_override("font_color", Color(0.2, 1.0, 0.45))
		_countdown_fade = 1.15
		if _hint_label != null:
			_hint_label.text = Localization.t("hud_controls_hint")


func _on_drift_score(active_points: int, tier: int) -> void:
	if active_points <= 0:
		_drift_label.visible = false
		return
	var pal := SaveManager.get_hud_palette()
	var col := Color.WHITE
	var tier_suffix := ""
	match tier:
		1:
			col = pal["drift1"]
			tier_suffix = "  •  TURBO I"
		2:
			col = pal["drift2"]
			tier_suffix = "  •  TURBO II"
		3:
			col = pal["drift3"]
			tier_suffix = "  •  MAX TURBO III!"
	_drift_label.visible = true
	_drift_label.text = "%s +%d%s" % [Localization.t("hud_drift"), active_points, tier_suffix]
	_drift_label.add_theme_color_override("font_color", col)


func _on_drift_boost(tier: int, points: int) -> void:
	var pal := SaveManager.get_hud_palette()
	var col: Color = pal["drift1"] if tier == 1 else (pal["drift2"] if tier == 2 else pal["drift3"])
	_on_banner_requested("DRIFT BOOST +%d!" % points, col, 1.25)


func _on_wrong_way(is_wrong: bool) -> void:
	_wrong_way_label.text = Localization.t("hud_wrong_way")
	_wrong_way_label.visible = is_wrong


func _on_slipstream(active: bool, _intensity: float) -> void:
	_slipstream_label.text = Localization.t("hud_slipstream")
	_slipstream_label.visible = active


func _on_camera_changed(_idx: int, mode_key: String) -> void:
	_on_banner_requested(Localization.t(mode_key), UITheme.COL_CYAN, 1.1)


func _on_banner_requested(text: String, color: Color, duration: float) -> void:
	_banner_label.text = text
	_banner_label.add_theme_color_override("font_color", color)
	_banner_label.visible = true
	_banner_label.modulate.a = 1.0
	_banner_timer = duration


func _on_sector_split(sector_idx: int, delta_sec: float, has_ref: bool) -> void:
	if _split_label == null:
		return
	if not has_ref:
		_split_label.text = "%s%d  SET" % [Localization.t("hud_sector"), sector_idx]
		_split_label.add_theme_color_override("font_color", UITheme.COL_CYAN)
	else:
		var sign_s: String = "+" if delta_sec >= 0.0 else ""
		_split_label.text = "%s%d  %s%.2fs" % [Localization.t("hud_sector"), sector_idx, sign_s, delta_sec]
		_split_label.add_theme_color_override("font_color", UITheme.COL_GREEN if delta_sec <= 0.0 else UITheme.COL_RED)
	_split_label.visible = true
	_split_label.modulate.a = 1.0
	_split_timer = 2.6
