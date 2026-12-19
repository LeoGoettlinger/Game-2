class_name PauseMenu
extends Control
## Pause Menu Overlay (PROCESS_MODE_ALWAYS) with inline Settings access.

var _settings_menu: SettingsMenu
var _title_lbl: Label
var _resume_btn: Button
var _restart_btn: Button
var _settings_btn: Button
var _menu_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build_ui()
	visibility_changed.connect(_on_visibility_changed)
	EventBus.language_changed.connect(_on_language_changed)


func _on_visibility_changed() -> void:
	if visible:
		UITheme.animate_menu_in(self)


func _on_language_changed(_lang: String) -> void:
	_refresh_texts()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.08, 0.72)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_BG_PANEL, UITheme.COL_ACCENT, 14, 2, 28, 24))
	center.add_child(panel)
	UITheme.fit_panel_to_viewport(panel, Vector2(420, 390), 32.0)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var kicker := UITheme.make_menu_kicker(Localization.t("menu_kicker_pause"), UITheme.COL_ACCENT)
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(kicker)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 28)
	_title_lbl.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(_title_lbl)

	_resume_btn = Button.new()
	UITheme.style_button(_resume_btn, true)
	_resume_btn.pressed.connect(func():
		var rm := get_tree().current_scene as RaceManager
		if rm != null:
			rm.toggle_pause()
	)
	vbox.add_child(_resume_btn)

	_restart_btn = Button.new()
	UITheme.style_button(_restart_btn, false, UITheme.COL_CYAN)
	_restart_btn.pressed.connect(func():
		if GameState.race_mode == GameState.RaceMode.MULTIPLAYER:
			if NetworkManager.is_host():
				NetworkManager.host_return_to_lobby()
			else:
				GameState.goto_multiplayer()
			return
		var rm := get_tree().current_scene as RaceManager
		if rm != null:
			rm.restart_race()
	)
	vbox.add_child(_restart_btn)

	_settings_btn = Button.new()
	UITheme.style_button(_settings_btn, false, UITheme.COL_CYAN)
	_settings_btn.pressed.connect(func():
		_settings_menu.visible = true
	)
	vbox.add_child(_settings_btn)

	_menu_btn = Button.new()
	UITheme.style_button(_menu_btn, false, UITheme.COL_ACCENT)
	_menu_btn.pressed.connect(func():
		if GameState.race_mode == GameState.RaceMode.MULTIPLAYER:
			NetworkManager.stop_session(false)
		GameState.goto_main_menu()
	)
	vbox.add_child(_menu_btn)

	_settings_menu = SettingsMenu.new()
	_settings_menu.visible = false
	add_child(_settings_menu)

	_refresh_texts()


func _refresh_texts() -> void:
	_title_lbl.text = Localization.t("pause_title")
	_resume_btn.text = Localization.t("btn_resume")
	if GameState.race_mode == GameState.RaceMode.MULTIPLAYER:
		_restart_btn.text = Localization.t("mp_return_lobby")
	else:
		_restart_btn.text = Localization.t("btn_restart")
	_settings_btn.text = Localization.t("menu_settings")
	_menu_btn.text = Localization.t("btn_main_menu")
