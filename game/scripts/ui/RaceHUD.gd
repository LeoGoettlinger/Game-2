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
var _tutorial_label: Label
var _tutorial_elapsed: float = 0.0

var _tacho: TachometerControl
var _minimap: MinimapControl

# v3.0 Motorsport HUD Elements
var _tower_panel: PanelContainer
var _tower_vbox: VBoxContainer
var _mode_pill: PanelContainer
var _mode_pill_label: Label
var _spectate_label: Label
var _ach_panel: PanelContainer
var _ach_title: Label
var _ach_sub: Label
var _ach_timer: float = 0.0
var _chat_vbox: VBoxContainer
var _chat_lines: Array[Dictionary] = []
var _rear_warnings: Array[Dictionary] = []

var _banner_timer: float = 0.0
var _split_timer: float = 0.0
var _countdown_fade: float = 0.0
var _boost_visual: float = 0.0
var _hint_fade: float = 8.0
var _tower_refresh_timer: float = 0.0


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
	EventBus.achievement_unlocked.connect(_on_achievement_unlocked)
	EventBus.chat_message_received.connect(_on_chat_message)
	EventBus.spectate_target_changed.connect(_on_spectate_changed)


func bind_race(rm: RaceManager) -> void:
	_race_manager = rm
	_hint_fade = 8.5
	_tutorial_elapsed = 0.0
	_tutorial_label.visible = GameState.tutorial_active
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
	var mirror_suffix: String = ("  •  " + Localization.t("mirror_badge")) if GameState.mirror_mode else ""
	_track_label.text = Localization.t(track_name_key) + mirror_suffix
	_minimap.set_track_and_racers(rm.spline, rm.racers)
	if _tower_panel != null:
		_tower_panel.visible = (rm.racers.size() > 1)
	if _mode_pill != null:
		_mode_pill.visible = rm.is_elimination or rm.is_drift_attack
	if _spectate_label != null:
		_spectate_label.visible = false
	_chat_lines.clear()
	_rebuild_chat_ui()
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

	_tutorial_label = Label.new()
	_tutorial_label.set_anchors_preset(PRESET_TOP_WIDE)
	_tutorial_label.offset_top = 112
	_tutorial_label.offset_bottom = 162
	_tutorial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tutorial_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tutorial_label.add_theme_font_size_override("font_size", 22)
	_tutorial_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
	_tutorial_label.visible = false
	add_child(_tutorial_label)

	# BOTTOM-RIGHT: Vector Tachometer & Speedometer
	_tacho = TachometerControl.new()
	_tacho.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	_tacho.offset_left = -220
	_tacho.offset_right = -20
	_tacho.offset_top = -210
	_tacho.offset_bottom = -16
	add_child(_tacho)

	# LEFT: F1-Style Live Standings Tower (below Top-Left position pill)
	_tower_panel = PanelContainer.new()
	_tower_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.04, 0.06, 0.11, 0.72), Color(0.22, 0.30, 0.45, 0.65), 8, 1, 10, 7))
	_tower_panel.position = Vector2(22, 134)
	_tower_panel.custom_minimum_size = Vector2(182, 0)
	_tower_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tower_panel)

	_tower_vbox = VBoxContainer.new()
	_tower_vbox.add_theme_constant_override("separation", 3)
	_tower_panel.add_child(_tower_vbox)

	# TOP-CENTER: Elimination / Drift Attack Live Status Pill
	_mode_pill = PanelContainer.new()
	_mode_pill.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.06, 0.08, 0.14, 0.86), UITheme.COL_GOLD, 10, 2, 18, 8))
	_mode_pill.set_anchors_preset(PRESET_CENTER_TOP)
	_mode_pill.offset_left = -210
	_mode_pill.offset_right = 210
	_mode_pill.offset_top = 18
	_mode_pill.offset_bottom = 62
	_mode_pill.visible = false
	add_child(_mode_pill)

	_mode_pill_label = Label.new()
	_mode_pill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_pill_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mode_pill_label.add_theme_font_size_override("font_size", 17)
	_mode_pill_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
	_mode_pill.add_child(_mode_pill_label)

	# SPECTATOR BADGE (bottom center above hints)
	_spectate_label = Label.new()
	_spectate_label.set_anchors_preset(PRESET_BOTTOM_WIDE)
	_spectate_label.offset_top = -66
	_spectate_label.offset_bottom = -38
	_spectate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spectate_label.add_theme_font_size_override("font_size", 17)
	_spectate_label.add_theme_color_override("font_color", UITheme.COL_CYAN)
	_spectate_label.visible = false
	add_child(_spectate_label)

	# TOP-RIGHT (under Timer): Achievement Unlocked Toast
	_ach_panel = PanelContainer.new()
	_ach_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.10, 0.08, 0.03, 0.94), UITheme.COL_GOLD, 10, 2, 14, 10))
	_ach_panel.set_anchors_preset(PRESET_TOP_RIGHT)
	_ach_panel.offset_left = -330
	_ach_panel.offset_right = -22
	_ach_panel.offset_top = 116
	_ach_panel.offset_bottom = 182
	_ach_panel.visible = false
	add_child(_ach_panel)

	var ach_vb := VBoxContainer.new()
	ach_vb.add_theme_constant_override("separation", 2)
	_ach_panel.add_child(ach_vb)

	_ach_title = Label.new()
	_ach_title.add_theme_font_size_override("font_size", 14)
	_ach_title.add_theme_color_override("font_color", UITheme.COL_GOLD)
	ach_vb.add_child(_ach_title)

	_ach_sub = Label.new()
	_ach_sub.add_theme_font_size_override("font_size", 15)
	_ach_sub.add_theme_color_override("font_color", Color.WHITE)
	ach_vb.add_child(_ach_sub)

	# BOTTOM-LEFT (above Minimap): Live Multiplayer Chat / Emote Feed
	_chat_vbox = VBoxContainer.new()
	_chat_vbox.set_anchors_preset(PRESET_BOTTOM_LEFT)
	_chat_vbox.offset_left = 22
	_chat_vbox.offset_right = 340
	_chat_vbox.offset_top = -325
	_chat_vbox.offset_bottom = -212
	_chat_vbox.alignment = BoxContainer.ALIGNMENT_END
	_chat_vbox.add_theme_constant_override("separation", 3)
	_chat_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chat_vbox)


func _process(dt: float) -> void:
	if _race_manager == null or _race_manager.player_car == null:
		return

	var car := _race_manager.player_car
	var phys := car.physics
	if GameState.tutorial_active:
		var elapsed := _race_manager.race_elapsed
		var tutorial_key := "tutorial_step_1"
		if elapsed >= 28.0:
			tutorial_key = "tutorial_step_5"
		elif elapsed >= 20.0:
			tutorial_key = "tutorial_step_4"
		elif elapsed >= 12.0:
			tutorial_key = "tutorial_step_3"
		elif elapsed >= 5.0:
			tutorial_key = "tutorial_step_2"
		_tutorial_label.text = Localization.t(tutorial_key)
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

	if _race_manager.is_drift_attack:
		_pos_label.text = Localization.t("menu_drift_attack")
		_pos_label.add_theme_font_size_override("font_size", 20)
		_pos_total_label.text = ""
		_lap_label.text = "%s: %d" % [Localization.t("hud_drift_score"), maxi(car.drift_attack_score, phys.total_drift_points)]
	elif _race_manager.racers.size() <= 1:
		_pos_label.text = Localization.t("menu_time_trial")
		_pos_label.add_theme_font_size_override("font_size", 22)
		_pos_total_label.text = ""
		_lap_label.text = "%s %d / %d" % [Localization.t("hud_lap"), mini(car.current_lap, _race_manager.total_laps), _race_manager.total_laps]
	else:
		_pos_label.text = Localization.format_position(car.race_position)
		_pos_label.add_theme_font_size_override("font_size", 38)
		_pos_total_label.text = "/ %d" % _race_manager.racers.size()
		if _race_manager.is_elimination:
			var alive_cnt: int = 0
			for rc in _race_manager.racers:
				if not rc.eliminated:
					alive_cnt += 1
			_lap_label.text = "%s: %d / %d" % [Localization.t("hud_alive"), alive_cnt, _race_manager.racers.size()]
		else:
			_lap_label.text = "%s %d / %d" % [Localization.t("hud_lap"), mini(car.current_lap, _race_manager.total_laps), _race_manager.total_laps]

	# Mode status pill (Elimination countdown or Drift Attack timer + multiplier)
	if _mode_pill != null and _mode_pill.visible:
		if _race_manager.is_drift_attack:
			var d_pts: int = maxi(car.drift_attack_score, phys.total_drift_points)
			_mode_pill_label.text = "%s  %s  |  %d PTS  ×%d" % [
				Localization.t("menu_drift_attack"),
				Localization.format_time(_race_manager.drift_attack_timer),
				d_pts,
				car.drift_combo
			]
			_mode_pill_label.add_theme_color_override("font_color", UITheme.COL_CYAN if car.drift_combo >= 3 else UITheme.COL_GOLD)
		elif _race_manager.is_elimination:
			var danger: bool = _race_manager.elimination_timer <= 5.0
			_mode_pill_label.text = "%s  %.1fs" % [Localization.t("hud_elim_in"), maxf(0.0, _race_manager.elimination_timer)]
			_mode_pill_label.add_theme_color_override("font_color", Color(1.0, 0.24, 0.30) if danger else UITheme.COL_GOLD)

	# Refresh F1-style live standings tower ~6 times/sec
	_tower_refresh_timer -= dt
	if _tower_refresh_timer <= 0.0 and _tower_panel != null and _tower_panel.visible:
		_tower_refresh_timer = 0.16
		_refresh_standings_tower()

	# Achievement toast fade
	if _ach_timer > 0.0:
		_ach_timer -= dt
		if _ach_panel != null:
			_ach_panel.modulate.a = clampf(_ach_timer * 1.4, 0.0, 1.0)
			if _ach_timer <= 0.0:
				_ach_panel.visible = false

	# Expire chat messages gently
	var chat_dirty: bool = false
	for idx in range(_chat_lines.size() - 1, -1, -1):
		_chat_lines[idx]["ttl"] = float(_chat_lines[idx]["ttl"]) - dt
		if float(_chat_lines[idx]["ttl"]) <= 0.0:
			_chat_lines.remove_at(idx)
			chat_dirty = true
	if chat_dirty:
		_rebuild_chat_ui()

	# Compute Rear Rival Proximity Warnings (rivals within 18m behind the player!)
	var prev_warn: int = _rear_warnings.size()
	_rear_warnings.clear()
	if _race_manager.racers.size() > 1 and not car.eliminated and not car.finished:
		var p_fwd: Vector3 = Vector3(-sin(phys.heading_yaw), 0.0, -cos(phys.heading_yaw))
		var p_right: Vector3 = Vector3(cos(phys.heading_yaw), 0.0, -sin(phys.heading_yaw))
		for other in _race_manager.racers:
			if other == car or other.eliminated:
				continue
			var delta_v: Vector3 = other.physics.world_pos - phys.world_pos
			var along: float = delta_v.dot(p_fwd)
			var side: float = delta_v.dot(p_right)
			if along < -1.5 and along > -19.0 and absf(side) < 9.5:
				var closeness: float = clampf(1.0 - (absf(along) - 1.5) / 17.5, 0.15, 1.0)
				_rear_warnings.append({"side": clampf(side / 7.5, -1.0, 1.0), "closeness": closeness})
	if prev_warn > 0 or not _rear_warnings.is_empty():
		queue_redraw()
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
	# 1. Rear Rival Proximity Warning Arrows along bottom edge
	for w in _rear_warnings:
		var side: float = float(w["side"])
		var closeness: float = float(w["closeness"])
		var ax: float = size.x * 0.5 + side * (size.x * 0.24)
		var ay: float = size.y - 54.0
		var col: Color = Color(1.0, lerpf(0.72, 0.16, closeness), 0.14, 0.45 + 0.50 * closeness)
		var sz: float = 11.0 + 7.0 * closeness
		var pts := PackedVector2Array([
			Vector2(ax, ay + sz),
			Vector2(ax - sz * 0.9, ay - sz * 0.35),
			Vector2(ax + sz * 0.9, ay - sz * 0.35),
		])
		draw_colored_polygon(pts, col)

	# 2. Radial Nitro / Boost Speed Lines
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


func _refresh_standings_tower() -> void:
	if _tower_vbox == null or _race_manager == null:
		return
	for c in _tower_vbox.get_children():
		c.queue_free()
	var ordered: Array[CarController] = _race_manager.racers.duplicate()
	ordered.sort_custom(func(a: CarController, b: CarController) -> bool:
		return a.race_position < b.race_position
	)
	for c in ordered:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var p_lbl := Label.new()
		p_lbl.text = "%d" % c.race_position
		p_lbl.custom_minimum_size = Vector2(18, 0)
		p_lbl.add_theme_font_size_override("font_size", 13)
		p_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD if c.is_player else UITheme.COL_CYAN)
		row.add_child(p_lbl)

		var n_lbl := Label.new()
		var short_name: String = c.display_name.substr(0, 12)
		n_lbl.text = short_name + (" [OUT]" if c.eliminated else "")
		n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n_lbl.add_theme_font_size_override("font_size", 13)
		if c.eliminated:
			n_lbl.add_theme_color_override("font_color", Color(0.95, 0.30, 0.35, 0.72))
		elif c.is_player:
			n_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD)
		else:
			n_lbl.add_theme_color_override("font_color", Color(0.90, 0.93, 0.98))
		row.add_child(n_lbl)
		_tower_vbox.add_child(row)


func _on_achievement_unlocked(_ach_id: String, title_key: String, reward_credits: int) -> void:
	if _ach_panel == null:
		return
	_ach_title.text = "%s  +%d CR" % [Localization.t("ach_unlocked_toast"), reward_credits]
	_ach_sub.text = Localization.t(title_key)
	_ach_panel.visible = true
	_ach_panel.modulate.a = 1.0
	_ach_timer = 4.2


func _on_chat_message(sender: String, text: String, is_emote: bool) -> void:
	_chat_lines.append({"sender": sender, "text": text, "is_emote": is_emote, "ttl": 6.5})
	if _chat_lines.size() > 5:
		_chat_lines.remove_at(0)
	_rebuild_chat_ui()


func _rebuild_chat_ui() -> void:
	if _chat_vbox == null:
		return
	for c in _chat_vbox.get_children():
		c.queue_free()
	for entry in _chat_lines:
		var lbl := Label.new()
		lbl.text = "[%s] %s" % [str(entry["sender"]), str(entry["text"])]
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", UITheme.COL_GOLD if bool(entry["is_emote"]) else Color.WHITE)
		_chat_vbox.add_child(lbl)


func _on_spectate_changed(target_name: String) -> void:
	if _spectate_label != null:
		_spectate_label.text = "%s: %s  [C]" % [Localization.t("hud_spectating"), target_name]
		_spectate_label.visible = true
