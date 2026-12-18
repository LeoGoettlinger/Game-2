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
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		sb.anti_aliasing = true
		sb.anti_aliasing_size = 1.0

	normal.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	normal.shadow_size = 4
	normal.shadow_offset = Vector2(0.0, 2.0)
	hover.shadow_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.22)
	hover.shadow_size = 8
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
	if not btn.has_meta("ui_hover_fx"):
		btn.set_meta("ui_hover_fx", true)
		btn.mouse_entered.connect(func(): _animate_button(btn, true))
		btn.mouse_exited.connect(func(): _animate_button(btn, false))
		btn.focus_entered.connect(func(): _animate_button(btn, true))
		btn.focus_exited.connect(func(): _animate_button(btn, false))


static func _animate_button(btn: Button, hovered: bool) -> void:
	if not is_instance_valid(btn):
		return
	var target := Color(1.08, 1.08, 1.08, 1.0) if hovered and not btn.disabled else Color.WHITE
	var tween := btn.create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(btn, "modulate", target, 0.12)


static func animate_menu_in(control: Control, duration: float = 0.24) -> void:
	if control == null or not is_instance_valid(control):
		return
	var target_alpha := control.modulate.a
	control.modulate.a = 0.0
	var tween := control.create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "modulate:a", target_alpha, duration)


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
