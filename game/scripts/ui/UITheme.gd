class_name UITheme
extends RefCounted
## Shared Motorsport UI Styling Factory for cohesive modern arcade racing presentation.

const COL_BG_PANEL := Color(0.06, 0.08, 0.14, 0.88)
const COL_BG_CARD := Color(0.09, 0.12, 0.20, 0.92)
const COL_PANEL := Color(0.06, 0.08, 0.14, 0.88)
const COL_PANEL_LIGHT := Color(0.09, 0.12, 0.20, 0.94)
const COL_BORDER := Color(0.24, 0.30, 0.44, 0.65)
const COL_ACCENT := Color(0.95, 0.20, 0.30, 1.0)
const COL_ACCENT_HOVER := Color(1.0, 0.30, 0.38, 1.0)
const COL_CYAN := Color(0.0, 0.86, 1.0, 1.0)
const COL_GOLD := Color(1.0, 0.78, 0.18, 1.0)
const COL_GREEN := Color(0.22, 0.92, 0.48, 1.0)
const COL_RED := Color(1.0, 0.28, 0.32, 1.0)
const COL_TEXT := Color(0.95, 0.97, 1.0, 1.0)
const COL_TEXT_DIM := Color(0.68, 0.74, 0.84, 1.0)


static func make_label(text_val: String, font_size: int = 16, col: Color = COL_TEXT, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text_val
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	return l


static func make_menu_kicker(text_val: String, accent: Color = COL_CYAN) -> Label:
	var label := make_label("—  " + text_val.to_upper(), 11, accent)
	label.add_theme_constant_override("outline_size", 0)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.40))
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


static func style_menu_separator(separator: HSeparator, accent: Color = COL_BORDER) -> void:
	var line := StyleBoxFlat.new()
	line.bg_color = Color(accent.r, accent.g, accent.b, 0.32)
	line.content_margin_top = 1.0
	line.content_margin_bottom = 1.0
	separator.add_theme_stylebox_override("separator", line)
	separator.custom_minimum_size.y = 5.0


static func make_panel_style(
	bg: Color = COL_BG_PANEL,
	border_col: Color = COL_BORDER,
	radius: int = 12,
	border_w: int = 2,
	pad_x: int = 18,
	pad_y: int = 14
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.36)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0.0, 4.0)
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.25
	return sb


static func make_menu_panel_style(
	bg: Color = COL_BG_PANEL,
	border_col: Color = COL_BORDER,
	radius: int = 14,
	border_w: int = 1,
	pad_x: int = 20,
	pad_y: int = 16
) -> StyleBoxFlat:
	var style := make_panel_style(bg, border_col, radius, border_w, pad_x, pad_y)
	style.border_width_left = maxi(3, border_w + 1)
	style.border_width_top = maxi(1, border_w)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
	style.shadow_size = 16
	style.shadow_offset = Vector2(0.0, 6.0)
	return style


static func style_button(btn: Button, primary: bool = false, accent_col: Color = COL_ACCENT) -> void:
	var normal := StyleBoxFlat.new()
	var hover := StyleBoxFlat.new()
	var pressed := StyleBoxFlat.new()
	var disabled := StyleBoxFlat.new()

	if primary:
		normal.bg_color = accent_col
		normal.border_color = accent_col.lightened(0.28)
		hover.bg_color = accent_col.lightened(0.14)
		hover.border_color = Color.WHITE
		pressed.bg_color = accent_col.darkened(0.18)
		pressed.border_color = accent_col
	else:
		normal.bg_color = Color(0.11, 0.14, 0.23, 0.90)
		normal.border_color = Color(0.28, 0.36, 0.52, 0.75)
		hover.bg_color = Color(0.16, 0.21, 0.34, 0.96)
		hover.border_color = accent_col
		pressed.bg_color = Color(0.08, 0.10, 0.18, 0.96)
		pressed.border_color = accent_col

	disabled.bg_color = Color(0.10, 0.11, 0.15, 0.55)
	disabled.border_color = Color(0.20, 0.22, 0.28, 0.4)

	for sb in [normal, hover, pressed, disabled]:
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		sb.anti_aliasing = true
		sb.anti_aliasing_size = 1.0

	# A slim accent edge stays legible without making every menu control feel heavy.
	normal.border_width_left = 3 if primary else 1
	hover.border_width_left = 4
	pressed.border_width_left = 4
	normal.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	normal.shadow_size = 4
	normal.shadow_offset = Vector2(0.0, 2.0)
	hover.shadow_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.28)
	hover.shadow_size = 9
	hover.shadow_offset = Vector2(0.0, 3.0)
	pressed.shadow_size = 1
	disabled.shadow_size = 0

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.55))
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	if not btn.mouse_entered.is_connected(_on_btn_hover):
		btn.mouse_entered.connect(_on_btn_hover)
	if not btn.focus_entered.is_connected(_on_btn_hover):
		btn.focus_entered.connect(_on_btn_hover)
	if not btn.pressed.is_connected(_on_btn_click):
		btn.pressed.connect(_on_btn_click)
	if not btn.has_meta("ui_press_fx"):
		btn.set_meta("ui_press_fx", true)
		btn.pressed.connect(func(): _animate_button_press(btn))
	if not btn.has_meta("ui_hover_fx"):
		btn.set_meta("ui_hover_fx", true)
		btn.pivot_offset = btn.size * 0.5
		btn.resized.connect(func():
			if is_instance_valid(btn):
				btn.pivot_offset = btn.size * 0.5
		)
		btn.mouse_entered.connect(func(): _animate_button(btn, true))
		btn.mouse_exited.connect(func(): _animate_button(btn, false))
		btn.focus_entered.connect(func(): _animate_button(btn, true))
		btn.focus_exited.connect(func(): _animate_button(btn, false))


static func _animate_button(btn: Button, hovered: bool) -> void:
	if not is_instance_valid(btn):
		return
	var old_tween := btn.get_meta("ui_theme_tween", null) as Tween
	if old_tween != null and old_tween.is_running():
		old_tween.kill()
	var active := hovered and not btn.disabled
	var target_color := Color(1.06, 1.06, 1.06, 1.0) if active else Color.WHITE
	var target_scale := Vector2(1.025, 1.025) if active else Vector2.ONE
	var tween := btn.create_tween()
	btn.set_meta("ui_theme_tween", tween)
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.set_parallel(true)
	tween.tween_property(btn, "modulate", target_color, 0.14)
	tween.tween_property(btn, "scale", target_scale, 0.14)


static func _animate_button_press(btn: Button) -> void:
	if not is_instance_valid(btn) or btn.disabled:
		return
	var old_tween := btn.get_meta("ui_theme_tween", null) as Tween
	if old_tween != null and old_tween.is_running():
		old_tween.kill()
	var target_scale := Vector2(1.025, 1.025) if btn.is_hovered() or btn.has_focus() else Vector2.ONE
	var tween := btn.create_tween()
	btn.set_meta("ui_theme_tween", tween)
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(btn, "scale", Vector2(0.96, 0.96), 0.055)
	tween.tween_property(btn, "scale", target_scale, 0.19)


static func style_line_edit(field: LineEdit) -> void:
	var field_bg := Color(0.035, 0.055, 0.095, 0.96)
	var field_border := Color(0.22, 0.31, 0.44, 0.82)
	var focus_bg := Color(0.045, 0.075, 0.12, 1.0)
	var normal := make_panel_style(field_bg, field_border, 8, 1, 12, 9)
	var focused := make_panel_style(focus_bg, COL_CYAN, 8, 2, 12, 9)
	field.add_theme_stylebox_override("normal", normal)
	field.add_theme_stylebox_override("focus", focused)
	field.add_theme_color_override("font_color", COL_TEXT)
	field.add_theme_color_override("font_placeholder_color", COL_TEXT_DIM)
	field.add_theme_color_override("caret_color", COL_CYAN)
	field.add_theme_color_override("selection_color", Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.30))
	field.add_theme_color_override("font_selected_color", COL_TEXT)
	field.add_theme_color_override("clear_button_color", COL_TEXT_DIM)
	field.add_theme_color_override("clear_button_color_pressed", COL_CYAN)
	field.add_theme_color_override("font_uneditable_color", COL_TEXT_DIM)
	field.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.65))


static func style_option_button(button: OptionButton) -> void:
	var normal := make_panel_style(Color(0.08, 0.11, 0.18, 0.98), COL_BORDER, 8, 1, 12, 8)
	var hovered := make_panel_style(Color(0.12, 0.17, 0.27, 1.0), COL_CYAN, 8, 1, 12, 8)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hovered)
	button.add_theme_stylebox_override("pressed", hovered)
	button.add_theme_stylebox_override("focus", hovered)
	button.add_theme_color_override("font_color", COL_TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", COL_TEXT_DIM)
	button.focus_mode = Control.FOCUS_ALL
	var popup := button.get_popup()
	var popup_bg := Color(0.045, 0.065, 0.11, 0.99)
	var popup_hover_bg := Color(0.11, 0.18, 0.27, 1.0)
	popup.add_theme_stylebox_override(
		"panel", make_panel_style(popup_bg, COL_BORDER, 8, 1, 8, 6)
	)
	popup.add_theme_stylebox_override(
		"hover", make_panel_style(popup_hover_bg, COL_CYAN, 6, 1, 8, 5)
	)
	popup.add_theme_color_override("font_color", COL_TEXT)
	popup.add_theme_color_override("font_hover_color", Color.WHITE)


static func style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.04, 0.07, 0.12, 1.0)
	track.set_corner_radius_all(5)
	track.content_margin_top = 4.0
	track.content_margin_bottom = 4.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = COL_CYAN
	fill.set_corner_radius_all(5)
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	slider.add_theme_icon_override("grabber", _make_slider_grabber())
	slider.add_theme_icon_override("grabber_highlight", _make_slider_grabber(COL_GOLD))
	slider.focus_mode = Control.FOCUS_ALL


static func _make_slider_grabber(rim: Color = COL_CYAN) -> Texture2D:
	var image := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	for y in range(24):
		for x in range(24):
			var distance := Vector2(float(x) - 11.5, float(y) - 11.5).length()
			if distance <= 10.0:
				image.set_pixel(x, y, rim if distance > 7.5 else Color.WHITE)
	return ImageTexture.create_from_image(image)


static func style_check_button(button: CheckButton) -> void:
	button.add_theme_color_override("font_color", COL_TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", COL_CYAN)
	button.add_theme_color_override("font_focus_color", COL_TEXT)
	button.add_theme_color_override("font_disabled_color", COL_TEXT_DIM)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.focus_mode = Control.FOCUS_ALL


static func animate_menu_in(control: Control, duration: float = 0.30) -> void:
	if control == null or not is_instance_valid(control):
		return
	var target_alpha := control.modulate.a
	var target_scale := control.scale
	var viewport_size := control.get_viewport_rect().size
	var can_scale := (
		control.size.x > 0.0
		and control.size.y > 0.0
		and control.size.x < viewport_size.x * 0.92
		and control.size.y < viewport_size.y * 0.92
	)
	if can_scale:
		control.pivot_offset = control.size * 0.5
		control.scale = target_scale * 0.965
	control.modulate.a = 0.0
	var tween := control.create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.set_parallel(true)
	tween.tween_property(control, "modulate:a", target_alpha, duration)
	if can_scale:
		tween.tween_property(control, "scale", target_scale, duration)


static func fit_panel_to_viewport(panel: Control, target: Vector2, margin: float = 28.0) -> void:
	var viewport := panel.get_viewport()
	if viewport == null:
		return
	var fit := func() -> void:
		if not is_instance_valid(panel):
			return
		var available := panel.get_viewport_rect().size - Vector2(margin, margin)
		panel.custom_minimum_size = Vector2(
			minf(target.x, maxf(220.0, available.x)),
			minf(target.y, maxf(180.0, available.y))
		)
	fit.call()
	if not viewport.size_changed.is_connected(fit):
		viewport.size_changed.connect(fit)
	panel.tree_exited.connect(func():
		if is_instance_valid(viewport) and viewport.size_changed.is_connected(fit):
			viewport.size_changed.disconnect(fit)
	)


static func make_progress_bar(value: float, max_val: float, fill_col: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = max_val
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.07, 0.12, 0.95)
	bg.set_corner_radius_all(5)

	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(5)

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar


static func _on_btn_hover() -> void:
	AudioManager.play_sfx("ui_hover", -8.0, 1.0)


static func _on_btn_click() -> void:
	AudioManager.play_sfx("ui_click", -5.0, 1.0)
