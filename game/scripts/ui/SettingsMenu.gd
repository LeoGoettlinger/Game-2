class_name SettingsMenu
extends Control
## Full Settings Overlay: Audio Volumes, EN/DE Language, km/h-mph Units,
## Display Toggles, Colorblind HUD Palette, and Interactive Key Rebinding.

signal closed()

var _waiting_rebind_action: String = ""
var _rebind_buttons: Dictionary = {}
var _panel: PanelContainer
var _content_vbox: VBoxContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build_ui()
	visibility_changed.connect(_on_visibility_changed)
	EventBus.language_changed.connect(_on_language_changed)


func _on_visibility_changed() -> void:
	if visible and _panel != null:
		UITheme.animate_menu_in(_panel)


func _on_language_changed(_lang: String) -> void:
	_rebuild_content()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.07, 0.78)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_BG_PANEL, UITheme.COL_CYAN, 14, 2, 24, 20))
	center.add_child(_panel)
	UITheme.fit_panel_to_viewport(_panel, Vector2(900, 660), 32.0)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_child(scroll)

	_content_vbox = VBoxContainer.new()
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_theme_constant_override("separation", 12)
	scroll.add_child(_content_vbox)

	_rebuild_content()


func _rebuild_content() -> void:
	if _content_vbox == null:
		return
	for c in _content_vbox.get_children():
		c.queue_free()
	_rebind_buttons.clear()

	# Header
	_content_vbox.add_child(UITheme.make_menu_kicker(Localization.t("menu_kicker_settings")))
	var header := HBoxContainer.new()
	_content_vbox.add_child(header)
	var title := Label.new()
	title.text = Localization.t("settings_title")
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = Localization.t("btn_back")
	UITheme.style_button(close_btn, true)
	close_btn.pressed.connect(func():
		_waiting_rebind_action = ""
		visible = false
		closed.emit()
	)
	header.add_child(close_btn)

	# --- AUDIO SECTION ---
	_add_section_header(Localization.t("settings_audio"))
	_add_slider_row(Localization.t("settings_master"), "master_volume")
	_add_slider_row(Localization.t("settings_music"), "music_volume")
	_add_slider_row(Localization.t("settings_sfx"), "sfx_volume")

	# --- DISPLAY & GAMEPLAY SECTION ---
	_add_section_header(Localization.t("settings_display"))

	# Language toggle
	var lang_opt := OptionButton.new()
	lang_opt.add_item("English", 0)
	lang_opt.add_item("Deutsch", 1)
	UITheme.style_option_button(lang_opt)
	lang_opt.selected = 1 if str(SaveManager.get_setting("language", "en")) == "de" else 0
	lang_opt.item_selected.connect(func(idx: int):
		SaveManager.set_setting("language", "de" if idx == 1 else "en")
	)
	_add_labeled_row(Localization.t("settings_language"), lang_opt)

	# Units toggle
	var unit_opt := OptionButton.new()
	unit_opt.add_item("KM/H", 0)
	unit_opt.add_item("MPH", 1)
	UITheme.style_option_button(unit_opt)
	unit_opt.selected = 1 if str(SaveManager.get_setting("units", "kmh")) == "mph" else 0
	unit_opt.item_selected.connect(func(idx: int):
		SaveManager.set_setting("units", "mph" if idx == 1 else "kmh")
	)
	_add_labeled_row(Localization.t("settings_units"), unit_opt)

	# Colorblind palette
	var cb_opt := OptionButton.new()
	var cb_modes := ["none", "protanopia", "deuteranopia", "tritanopia"]
	var cb_keys := ["cb_none", "cb_protanopia", "cb_deuteranopia", "cb_tritanopia"]
	var cur_cb := str(SaveManager.get_setting("colorblind_mode", "none"))
	UITheme.style_option_button(cb_opt)
	for i in range(cb_modes.size()):
		cb_opt.add_item(Localization.t(cb_keys[i]), i)
		if cb_modes[i] == cur_cb:
			cb_opt.selected = i
	cb_opt.item_selected.connect(func(idx: int):
		SaveManager.set_setting("colorblind_mode", cb_modes[idx])
	)
	_add_labeled_row(Localization.t("settings_colorblind"), cb_opt)

	# Fullscreen, VSync, Minimap CheckButtons
	_add_toggle_row(Localization.t("settings_fullscreen"), "fullscreen")
	_add_toggle_row(Localization.t("settings_vsync"), "vsync")
	_add_toggle_row(Localization.t("settings_minimap"), "show_minimap")

	# --- CONTROLS REBINDING ---
	_add_section_header(Localization.t("settings_controls"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	_content_vbox.add_child(grid)

	for action_name in SaveManager.REBINDABLE_ACTIONS:
		var lbl := Label.new()
		lbl.text = Localization.t("action_%s" % action_name)
		lbl.add_theme_color_override("font_color", UITheme.COL_TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(180, 34)
		btn.text = SaveManager.get_action_key_label(action_name)
		UITheme.style_button(btn, false, UITheme.COL_CYAN)
		var captured := action_name
		btn.pressed.connect(func():
			_waiting_rebind_action = captured
			btn.text = Localization.t("press_any_key")
		)
		grid.add_child(btn)
		_rebind_buttons[action_name] = btn

	var reset_row := HBoxContainer.new()
	reset_row.alignment = BoxContainer.ALIGNMENT_END
	_content_vbox.add_child(reset_row)
	var reset_btn := Button.new()
	reset_btn.text = Localization.t("btn_reset_defaults")
	UITheme.style_button(reset_btn, false, UITheme.COL_GOLD)
	reset_btn.pressed.connect(func():
		_waiting_rebind_action = ""
		SaveManager.reset_keybinds()
		_rebuild_content()
	)
	reset_row.add_child(reset_btn)


func _input(event: InputEvent) -> void:
	if not visible or _waiting_rebind_action.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		if kev.physical_keycode != KEY_ESCAPE:
			SaveManager.rebind_action_key(_waiting_rebind_action, int(kev.physical_keycode))
		var action_done := _waiting_rebind_action
		_waiting_rebind_action = ""
		if _rebind_buttons.has(action_done):
			(_rebind_buttons[action_done] as Button).text = SaveManager.get_action_key_label(action_done)
		get_viewport().set_input_as_handled()


func _add_section_header(text: String) -> void:
	var sep := HSeparator.new()
	UITheme.style_menu_separator(sep, UITheme.COL_CYAN)
	_content_vbox.add_child(sep)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", UITheme.COL_CYAN)
	_content_vbox.add_child(lbl)


func _add_labeled_row(label_text: String, ctrl: Control) -> void:
	var row := HBoxContainer.new()
	_content_vbox.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", UITheme.COL_TEXT)
	row.add_child(lbl)
	ctrl.custom_minimum_size = Vector2(220, 34)
	row.add_child(ctrl)


func _add_slider_row(label_text: String, setting_key: String) -> void:
	var row := HBoxContainer.new()
	_content_vbox.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", UITheme.COL_TEXT)
	row.add_child(lbl)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(54, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = float(SaveManager.get_setting(setting_key, 0.8))
	sl.custom_minimum_size = Vector2(220, 28)
	UITheme.style_slider(sl)
	val_lbl.text = "%d%%" % int(round(sl.value * 100.0))
	sl.value_changed.connect(func(v: float):
		val_lbl.text = "%d%%" % int(round(v * 100.0))
		SaveManager.set_setting(setting_key, v)
	)
	row.add_child(sl)
	row.add_child(val_lbl)


func _add_toggle_row(label_text: String, setting_key: String) -> void:
	var chk := CheckButton.new()
	UITheme.style_check_button(chk)
	chk.button_pressed = bool(SaveManager.get_setting(setting_key, false))
	chk.toggled.connect(func(v: bool):
		SaveManager.set_setting(setting_key, v)
	)
	_add_labeled_row(label_text, chk)
