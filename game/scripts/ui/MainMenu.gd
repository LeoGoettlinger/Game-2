class_name MainMenu
extends Control
## Title Screen & Integrated Race Setup Screen with Key Art Backdrop, Track Preview Cards,
## Career Status Badge, Mode Launcher, and Live Localization.

var _home_panel: Control
var _setup_panel: Control
var _settings_menu: SettingsMenu

var _setup_mode: int = GameState.RaceMode.SINGLE_RACE
var _chosen_track: String = "coastal_sunset"
var _chosen_car: String = "solaris_gt"
var _chosen_laps: int = 3
var _chosen_diff: int = GameState.Difficulty.NORMAL

var _credits_lbl: Label
var _title_sub_lbl: Label
var _bg_rect: TextureRect
var _bg_time: float = 0.0
var _home_buttons: Dictionary = {}
var _setup_vbox: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_chosen_track = GameState.selected_track_id
	_chosen_car = SaveManager.get_selected_car()
	_chosen_laps = GameState.selected_laps
	_chosen_diff = GameState.difficulty

	_build_ui()
	AudioManager.play_music("res://assets/audio/music/music_menu.wav")
	EventBus.language_changed.connect(_on_language_changed)
	EventBus.save_data_changed.connect(_refresh_career_bar)


func _on_language_changed(_lang: String) -> void:
	_refresh_all_texts()


func _process(delta: float) -> void:
	if _bg_rect != null:
		_bg_time += delta * 0.35
		_bg_rect.pivot_offset = _bg_rect.size * 0.5
		var s: float = 1.035 + sin(_bg_time) * 0.022
		_bg_rect.scale = Vector2(s, s)


func _build_ui() -> void:
	# Fullscreen Stylized Key Art Wallpaper
	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists("res://assets/ui/title_bg.png"):
		_bg_rect.texture = load("res://assets/ui/title_bg.png")
	add_child(_bg_rect)

	# Smooth dark readability gradient scrim on the left side
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	scrim.color = Color(0.03, 0.04, 0.09, 0.48)
	add_child(scrim)

	# Top-Right Career Credits & Trophies Pill
	var top_bar := PanelContainer.new()
	top_bar.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.05, 0.07, 0.13, 0.88), UITheme.COL_GOLD, 10, 2, 18, 10))
	top_bar.set_anchors_preset(PRESET_TOP_RIGHT)
	top_bar.offset_left = -360
	top_bar.offset_right = -24
	top_bar.offset_top = 20
	top_bar.offset_bottom = 68
	add_child(top_bar)

	_credits_lbl = Label.new()
	_credits_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_credits_lbl.add_theme_font_size_override("font_size", 18)
	_credits_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD)
	top_bar.add_child(_credits_lbl)

	# HOME PANEL (Left-aligned Motorsport Menu)
	_home_panel = PanelContainer.new()
	_home_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.05, 0.07, 0.13, 0.86), UITheme.COL_ACCENT, 16, 2, 30, 24))
	_home_panel.set_anchors_preset(PRESET_CENTER_LEFT)
	_home_panel.offset_left = 48
	_home_panel.offset_right = 478
	_home_panel.offset_top = -310
	_home_panel.offset_bottom = 310
	add_child(_home_panel)

	var home_vb := VBoxContainer.new()
	home_vb.add_theme_constant_override("separation", 10)
	_home_panel.add_child(home_vb)

	var title_lbl := Label.new()
	title_lbl.text = "RACING LEGENDS"
	title_lbl.add_theme_font_size_override("font_size", 38)
	title_lbl.add_theme_color_override("font_color", Color.WHITE)
	home_vb.add_child(title_lbl)

	_title_sub_lbl = Label.new()
	_title_sub_lbl.add_theme_font_size_override("font_size", 14)
	_title_sub_lbl.add_theme_color_override("font_color", UITheme.COL_CYAN)
	home_vb.add_child(_title_sub_lbl)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	home_vb.add_child(spacer)

	var menu_defs := [
		["champ", "menu_championship", true, UITheme.COL_ACCENT],
		["multi", "menu_multiplayer", true, UITheme.COL_CYAN],
		["single", "menu_single_race", false, UITheme.COL_CYAN],
		["trial", "menu_time_trial", false, UITheme.COL_CYAN],
		["garage", "menu_garage", false, UITheme.COL_GOLD],
		["settings", "menu_settings", false, UITheme.COL_BORDER],
		["quit", "menu_quit", false, UITheme.COL_BORDER],
	]
	for item in menu_defs:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 46)
		btn.add_theme_font_size_override("font_size", 18)
		UITheme.style_button(btn, bool(item[2]), item[3] as Color)
		home_vb.add_child(btn)
		_home_buttons[str(item[0])] = [btn, str(item[1])]

	(_home_buttons["champ"][0] as Button).pressed.connect(func(): _open_setup(GameState.RaceMode.CHAMPIONSHIP))
	(_home_buttons["multi"][0] as Button).pressed.connect(func(): GameState.goto_multiplayer())
	(_home_buttons["single"][0] as Button).pressed.connect(func(): _open_setup(GameState.RaceMode.SINGLE_RACE))
	(_home_buttons["trial"][0] as Button).pressed.connect(func(): _open_setup(GameState.RaceMode.TIME_TRIAL))
	(_home_buttons["garage"][0] as Button).pressed.connect(func(): GameState.goto_garage())
	(_home_buttons["settings"][0] as Button).pressed.connect(func(): _settings_menu.visible = true)
	(_home_buttons["quit"][0] as Button).pressed.connect(func(): get_tree().quit())

	# RACE SETUP PANEL (Hidden initially)
	_setup_panel = PanelContainer.new()
	_setup_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.05, 0.07, 0.13, 0.93), UITheme.COL_CYAN, 16, 2, 26, 22))
	_setup_panel.set_anchors_preset(PRESET_FULL_RECT)
	_setup_panel.offset_left = 44
	_setup_panel.offset_right = -44
	_setup_panel.offset_top = 80
	_setup_panel.offset_bottom = -36
	_setup_panel.visible = false
	add_child(_setup_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_setup_panel.add_child(scroll)

	_setup_vbox = VBoxContainer.new()
	_setup_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_setup_vbox.add_theme_constant_override("separation", 14)
	scroll.add_child(_setup_vbox)

	# SETTINGS MODAL
	_settings_menu = SettingsMenu.new()
	_settings_menu.visible = false
	add_child(_settings_menu)

	_refresh_all_texts()


func _refresh_career_bar() -> void:
	if _credits_lbl == null:
		return
	var cr := SaveManager.get_credits()
	var tr := int(SaveManager.data.get("championships_won", 0))
	_credits_lbl.text = "%s: %d CR   •   %s: %d" % [
		Localization.t("credits_label"),
		cr,
		Localization.t("trophies_label"),
		tr,
	]


func _refresh_all_texts() -> void:
	_title_sub_lbl.text = Localization.t("game_subtitle")
	for key in _home_buttons.keys():
		var pair: Array = _home_buttons[key]
		(pair[0] as Button).text = Localization.t(str(pair[1]))
	_refresh_career_bar()
	if _setup_panel != null and _setup_panel.visible:
		_rebuild_setup_panel()


func _open_setup(mode: int) -> void:
	_setup_mode = mode
	_chosen_car = SaveManager.get_selected_car()
	_home_panel.visible = false
	_setup_panel.visible = true
	GameState.change_state(GameState.State.RACE_SETUP)
	_rebuild_setup_panel()


func _close_setup() -> void:
	_setup_panel.visible = false
	_home_panel.visible = true
	GameState.change_state(GameState.State.MAIN_MENU)


func _rebuild_setup_panel() -> void:
	for c in _setup_vbox.get_children():
		c.queue_free()

	# Header Row
	var hdr := HBoxContainer.new()
	_setup_vbox.add_child(hdr)

	var mode_title_key := "setup_title_single"
	if _setup_mode == GameState.RaceMode.TIME_TRIAL:
		mode_title_key = "setup_title_trial"
	elif _setup_mode == GameState.RaceMode.CHAMPIONSHIP:
		mode_title_key = "setup_title_champ"

	var title := Label.new()
	title.text = Localization.t(mode_title_key)
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var back_btn := Button.new()
	back_btn.text = Localization.t("btn_back")
	UITheme.style_button(back_btn, false, UITheme.COL_BORDER)
	back_btn.pressed.connect(_close_setup)
	hdr.add_child(back_btn)

	# Track Selection Cards (for Single Race & Time Trial; Championship shows all 4 rounds)
	var t_lbl := Label.new()
	t_lbl.text = Localization.t("setup_select_track") if _setup_mode != GameState.RaceMode.CHAMPIONSHIP else Localization.t("champ_name")
	t_lbl.add_theme_font_size_override("font_size", 16)
	t_lbl.add_theme_color_override("font_color", UITheme.COL_CYAN)
	_setup_vbox.add_child(t_lbl)

	var track_grid := GridContainer.new()
	track_grid.columns = 4
	track_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_grid.add_theme_constant_override("h_separation", 12)
	track_grid.add_theme_constant_override("v_separation", 12)
	_setup_vbox.add_child(track_grid)

	var all_tracks := DataManager.get_all_tracks()
	for idx in range(all_tracks.size()):
		var tr := all_tracks[idx]
		var tid := str(tr["id"])
		var is_sel := (tid == _chosen_track) or (_setup_mode == GameState.RaceMode.CHAMPIONSHIP)
		var border := UITheme.COL_ACCENT if (tid == _chosen_track and _setup_mode != GameState.RaceMode.CHAMPIONSHIP) else (UITheme.COL_CYAN if _setup_mode == GameState.RaceMode.CHAMPIONSHIP else UITheme.COL_BORDER)

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_CARD, border, 10, 3 if is_sel else 1, 10, 10))
		track_grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		var thumb := TextureRect.new()
		thumb.custom_minimum_size = Vector2(0, 120)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		var tpath := str(tr.get("thumbnail", ""))
		if ResourceLoader.exists(tpath):
			thumb.texture = load(tpath)
		cv.add_child(thumb)

		var nm := Label.new()
		var prefix := "R%d: " % (idx + 1) if _setup_mode == GameState.RaceMode.CHAMPIONSHIP else ""
		nm.text = prefix + Localization.t(str(tr.get("name_key", tid)))
		nm.add_theme_font_size_override("font_size", 16)
		nm.add_theme_color_override("font_color", Color.WHITE)
		cv.add_child(nm)

		var sub := Label.new()
		sub.text = Localization.t(str(tr.get("subtitle_key", "")))
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD
		sub.add_theme_font_size_override("font_size", 12)
		sub.add_theme_color_override("font_color", UITheme.COL_TEXT_DIM)
		cv.add_child(sub)

		var rec := SaveManager.get_track_record(tid)
		var best_str := Localization.format_time(float(rec.get("best_lap", 0.0)))
		var medal_s := str(rec.get("medal", "none"))
		var rec_lbl := Label.new()
		rec_lbl.text = "%s: %s  [%s]" % [Localization.t("best_lap_label"), best_str, Localization.t("medal_%s" % medal_s)]
		rec_lbl.add_theme_font_size_override("font_size", 12)
		rec_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD)
		cv.add_child(rec_lbl)

		if _setup_mode != GameState.RaceMode.CHAMPIONSHIP:
			var pick_btn := Button.new()
			pick_btn.text = Localization.t("btn_selected") if tid == _chosen_track else Localization.t("btn_select")
			UITheme.style_button(pick_btn, tid == _chosen_track, UITheme.COL_ACCENT)
			var cap_tid := tid
			pick_btn.pressed.connect(func():
				_chosen_track = cap_tid
				_rebuild_setup_panel()
			)
			cv.add_child(pick_btn)

	# Vehicle Quick Selector Row
	var c_lbl := Label.new()
	c_lbl.text = Localization.t("setup_select_car")
	c_lbl.add_theme_font_size_override("font_size", 16)
	c_lbl.add_theme_color_override("font_color", UITheme.COL_CYAN)
	_setup_vbox.add_child(c_lbl)

	var car_row := HBoxContainer.new()
	car_row.add_theme_constant_override("separation", 10)
	_setup_vbox.add_child(car_row)

	for car in DataManager.get_all_cars():
		var cid := str(car["id"])
		var unlocked := SaveManager.is_car_unlocked(cid)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 48)
		btn.text = str(car["name"]) if unlocked else "%s (%d CR)" % [str(car["name"]), int(car["price"])]
		btn.disabled = not unlocked
		UITheme.style_button(btn, cid == _chosen_car, UITheme.COL_GOLD if cid == _chosen_car else UITheme.COL_CYAN)
		var cap_cid := cid
		btn.pressed.connect(func():
			_chosen_car = cap_cid
			SaveManager.set_selected_car(cap_cid)
			_rebuild_setup_panel()
		)
		car_row.add_child(btn)

	# Options Row (Difficulty & Laps)
	var opt_row := HBoxContainer.new()
	opt_row.add_theme_constant_override("separation", 24)
	_setup_vbox.add_child(opt_row)

	if _setup_mode != GameState.RaceMode.TIME_TRIAL:
		var dl := Label.new()
		dl.text = Localization.t("setup_difficulty") + ":"
		dl.add_theme_color_override("font_color", UITheme.COL_TEXT)
		opt_row.add_child(dl)

		var diff_defs := [
			[GameState.Difficulty.EASY, "diff_easy"],
			[GameState.Difficulty.NORMAL, "diff_normal"],
			[GameState.Difficulty.PRO, "diff_pro"],
		]
		for dd in diff_defs:
			var db := Button.new()
			db.text = Localization.t(str(dd[1]))
			UITheme.style_button(db, _chosen_diff == int(dd[0]), UITheme.COL_CYAN)
			var cap_d := int(dd[0])
			db.pressed.connect(func():
				_chosen_diff = cap_d
				_rebuild_setup_panel()
			)
			opt_row.add_child(db)

	if _setup_mode == GameState.RaceMode.SINGLE_RACE:
		var ll := Label.new()
		ll.text = Localization.t("setup_laps") + ":"
		ll.add_theme_color_override("font_color", UITheme.COL_TEXT)
		opt_row.add_child(ll)
		for l_cnt in [1, 2, 3, 5]:
			var lb := Button.new()
			lb.text = str(l_cnt)
			UITheme.style_button(lb, _chosen_laps == l_cnt, UITheme.COL_CYAN)
			var cap_l: int = l_cnt
			lb.pressed.connect(func():
				_chosen_laps = cap_l
				_rebuild_setup_panel()
			)
			opt_row.add_child(lb)

	# Big Launch Race CTA Button
	var cta_row := HBoxContainer.new()
	cta_row.alignment = BoxContainer.ALIGNMENT_END
	cta_row.add_theme_constant_override("separation", 14)
	_setup_vbox.add_child(cta_row)

	var garage_btn := Button.new()
	garage_btn.text = Localization.t("menu_garage")
	garage_btn.custom_minimum_size = Vector2(180, 52)
	UITheme.style_button(garage_btn, false, UITheme.COL_GOLD)
	garage_btn.pressed.connect(func(): GameState.goto_garage())
	cta_row.add_child(garage_btn)

	var start_btn := Button.new()
	start_btn.text = Localization.t("btn_start_race")
	start_btn.custom_minimum_size = Vector2(260, 52)
	start_btn.add_theme_font_size_override("font_size", 22)
	UITheme.style_button(start_btn, true, UITheme.COL_ACCENT)
	start_btn.pressed.connect(_launch_race)
	cta_row.add_child(start_btn)


func _launch_race() -> void:
	match _setup_mode:
		GameState.RaceMode.CHAMPIONSHIP:
			GameState.start_championship(_chosen_car, _chosen_diff as GameState.Difficulty)
		GameState.RaceMode.TIME_TRIAL:
			GameState.start_time_trial(_chosen_track, _chosen_car)
		_:
			GameState.start_single_race(_chosen_track, _chosen_car, _chosen_laps, _chosen_diff as GameState.Difficulty)
