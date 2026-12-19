class_name ResultsOverlay
extends Control
## Post-Race Podium & Standings Overlay with Medals, Career Credits, and Championship Table.

var _content_vbox: VBoxContainer
var _last_results: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build_shell()


func _build_shell() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.08, 0.78)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_BG_PANEL, UITheme.COL_GOLD, 16, 2, 28, 22))
	center.add_child(panel)
	UITheme.fit_panel_to_viewport(panel, Vector2(940, 620), 32.0)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)

	_content_vbox = VBoxContainer.new()
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_theme_constant_override("separation", 12)
	scroll.add_child(_content_vbox)


func show_results(results: Dictionary) -> void:
	_last_results = results
	visible = true
	UITheme.animate_menu_in(self, 0.28)
	for c in _content_vbox.get_children():
		c.queue_free()

	var mode := int(results.get("mode", GameState.RaceMode.SINGLE_RACE))
	var is_trial := (mode == GameState.RaceMode.TIME_TRIAL)
	var is_drift := bool(results.get("is_drift_attack", mode == GameState.RaceMode.DRIFT_ATTACK))
	var player_pos := int(results.get("player_position", 1))
	var medal := str(results.get("medal", "none"))

	# Title Header
	var kicker := UITheme.make_menu_kicker(Localization.t("menu_kicker_results"), UITheme.COL_GOLD)
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content_vbox.add_child(kicker)
	var title := Label.new()
	if is_drift:
		title.text = "%s — %d PTS" % [Localization.t("menu_drift_attack"), int(results.get("drift_points", 0))]
	elif is_trial:
		title.text = Localization.t("results_trial_title")
	else:
		title.text = "%s — %s" % [Localization.t("results_title"), Localization.format_position(player_pos)]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", UITheme.COL_GOLD if player_pos <= 3 else Color.WHITE)
	_content_vbox.add_child(title)

	# Medal & Best Lap Summary Banner
	var summary := HBoxContainer.new()
	summary.alignment = BoxContainer.ALIGNMENT_CENTER
	summary.add_theme_constant_override("separation", 28)
	_content_vbox.add_child(summary)

	var medal_col := Color(0.65, 0.70, 0.80)
	match medal:
		"gold":
			medal_col = Color("#fbbf24")
		"silver":
			medal_col = Color("#e2e8f0")
		"bronze":
			medal_col = Color("#d97706")

	var medal_lbl := Label.new()
	medal_lbl.text = "%s: %s" % [Localization.t("results_medal"), Localization.t("medal_%s" % medal)]
	medal_lbl.add_theme_font_size_override("font_size", 20)
	medal_lbl.add_theme_color_override("font_color", medal_col)
	summary.add_child(medal_lbl)

	var best_lbl := Label.new()
	best_lbl.text = "%s: %s" % [Localization.t("results_best_lap"), Localization.format_time(float(results.get("player_best_lap", 0.0)))]
	best_lbl.add_theme_font_size_override("font_size", 20)
	best_lbl.add_theme_color_override("font_color", UITheme.COL_CYAN)
	summary.add_child(best_lbl)

	# Race Standings Table
	var table_panel := PanelContainer.new()
	table_panel.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_BG_CARD, UITheme.COL_BORDER, 10, 1, 14, 10))
	_content_vbox.add_child(table_panel)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 6)
	table_panel.add_child(grid)

	for h in [
		Localization.t("hud_pos"),
		Localization.t("results_driver"),
		Localization.t("results_vehicle"),
		Localization.t("results_total_time"),
		Localization.t("results_best_lap"),
	]:
		var hl := Label.new()
		hl.text = h
		hl.add_theme_font_size_override("font_size", 14)
		hl.add_theme_color_override("font_color", UITheme.COL_CYAN)
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(hl)

	var rows: Array = results.get("rows", [])
	for r in rows:
		var is_p := bool(r.get("is_player", false))
		var row_col := UITheme.COL_GOLD if is_p else UITheme.COL_TEXT
		var cells := [
			Localization.format_position(int(r.get("position", 1))),
			str(r.get("name", "")),
			str(r.get("car_name", "")),
			Localization.format_time(float(r.get("total_time", 0.0))),
			Localization.format_time(float(r.get("best_lap", 0.0))),
		]
		for txt in cells:
			var cl := Label.new()
			cl.text = txt
			cl.add_theme_font_size_override("font_size", 15)
			cl.add_theme_color_override("font_color", row_col)
			cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(cl)

	# Credits Reward Breakdown
	var reward_box := HBoxContainer.new()
	reward_box.alignment = BoxContainer.ALIGNMENT_CENTER
	reward_box.add_theme_constant_override("separation", 24)
	_content_vbox.add_child(reward_box)

	var r_race := int(results.get("race_credits", 0))
	var r_drift := int(results.get("drift_bonus", 0))
	var rew_lbl := Label.new()
	rew_lbl.text = "%s: +%d CR   |   %s: +%d CR   |   %s: %d CR" % [
		Localization.t("results_reward_race"),
		r_race,
		Localization.t("results_reward_drift"),
		r_drift,
		Localization.t("credits_label"),
		SaveManager.get_credits(),
	]
	rew_lbl.add_theme_font_size_override("font_size", 16)
	rew_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD)
	reward_box.add_child(rew_lbl)

	# Championship Standings (if Grand Prix mode)
	var champ: Dictionary = results.get("championship", {})
	var is_champ := (mode == GameState.RaceMode.CHAMPIONSHIP and not champ.is_empty())
	if is_champ:
		var c_hdr := Label.new()
		var c_done := bool(champ.get("is_final_round", false))
		c_hdr.text = Localization.t("champ_complete") if c_done else "%s (%s %d / %d)" % [
			Localization.t("champ_standings"),
			Localization.t("champ_round"),
			int(champ.get("round_number", 1)),
			int(champ.get("total_rounds", 4)),
		]
		c_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c_hdr.add_theme_font_size_override("font_size", 20)
		c_hdr.add_theme_color_override("font_color", UITheme.COL_CYAN)
		_content_vbox.add_child(c_hdr)

		var c_grid := GridContainer.new()
		c_grid.columns = 3
		c_grid.add_theme_constant_override("h_separation", 24)
		_content_vbox.add_child(c_grid)
		var standings: Array = champ.get("standings", [])
		for idx in range(standings.size()):
			var entry: Dictionary = standings[idx]
			var is_you := str(entry["name"]) == "YOU"
			var col := UITheme.COL_GOLD if is_you else UITheme.COL_TEXT
			for val in [Localization.format_position(idx + 1), str(entry["name"]), "%d %s" % [int(entry["points"]), Localization.t("results_pts")]]:
				var l := Label.new()
				l.text = val
				l.add_theme_color_override("font_color", col)
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				c_grid.add_child(l)

		var bonus_cr := int(champ.get("bonus_credits", 0))
		if bonus_cr > 0:
			var b_lbl := Label.new()
			b_lbl.text = "%s: +%d CR!" % [Localization.t("results_reward_champ"), bonus_cr]
			b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b_lbl.add_theme_font_size_override("font_size", 18)
			b_lbl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
			_content_vbox.add_child(b_lbl)

	# Action Buttons
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 18)
	_content_vbox.add_child(btn_row)

	if GameState.race_mode == GameState.RaceMode.MULTIPLAYER:
		var lobby_btn := Button.new()
		lobby_btn.text = Localization.t("mp_return_lobby")
		lobby_btn.custom_minimum_size = Vector2(220, 46)
		UITheme.style_button(lobby_btn, true, UITheme.COL_CYAN)
		lobby_btn.pressed.connect(func():
			if NetworkManager.is_host():
				NetworkManager.host_return_to_lobby()
			else:
				GameState.goto_multiplayer()
		)
		btn_row.add_child(lobby_btn)
	elif is_champ and not bool(champ.get("is_final_round", false)):
		var next_btn := Button.new()
		next_btn.text = Localization.t("btn_next_round")
		next_btn.custom_minimum_size = Vector2(210, 46)
		UITheme.style_button(next_btn, true, UITheme.COL_ACCENT)
		next_btn.pressed.connect(func(): GameState.advance_championship_round())
		btn_row.add_child(next_btn)
	else:
		var retry_btn := Button.new()
		retry_btn.text = Localization.t("btn_restart")
		retry_btn.custom_minimum_size = Vector2(180, 46)
		UITheme.style_button(retry_btn, true, UITheme.COL_ACCENT)
		retry_btn.pressed.connect(func():
			var rm := get_tree().current_scene as RaceManager
			if rm != null:
				rm.restart_race()
		)
		btn_row.add_child(retry_btn)

	var garage_btn := Button.new()
	garage_btn.text = Localization.t("menu_garage")
	garage_btn.custom_minimum_size = Vector2(160, 46)
	UITheme.style_button(garage_btn, false, UITheme.COL_CYAN)
	garage_btn.pressed.connect(func():
		if GameState.race_mode == GameState.RaceMode.MULTIPLAYER:
			NetworkManager.stop_session(false)
		GameState.goto_garage()
	)
	btn_row.add_child(garage_btn)

	var menu_btn := Button.new()
	menu_btn.text = Localization.t("btn_main_menu")
	menu_btn.custom_minimum_size = Vector2(180, 46)
	UITheme.style_button(menu_btn, false, UITheme.COL_BORDER)
	menu_btn.pressed.connect(func():
		if GameState.race_mode == GameState.RaceMode.MULTIPLAYER:
			NetworkManager.stop_session(false)
		GameState.goto_main_menu()
	)
	btn_row.add_child(menu_btn)
