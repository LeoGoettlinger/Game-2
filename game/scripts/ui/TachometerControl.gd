class_name TachometerControl
extends Control
## Custom Vector Motorsport Tachometer, Digital Speedometer, Gear Badge, and Nitro Arc.

var speed_value: float = 0.0
var speed_unit: String = "KM/H"
var rpm_norm: float = 0.2
var gear_text: String = "1"
var nitro_ratio: float = 0.5
var nitro_active: bool = false
var drift_tier: int = 0


func update_telemetry(
	p_speed: float,
	p_unit: String,
	p_rpm: float,
	p_gear: int,
	p_nitro_ratio: float,
	p_nitro_active: bool,
	p_drift_tier: int
) -> void:
	speed_value = p_speed
	speed_unit = p_unit
	rpm_norm = clampf(p_rpm, 0.0, 1.05)
	gear_text = "R" if p_gear == 0 else str(p_gear)
	nitro_ratio = clampf(p_nitro_ratio, 0.0, 1.0)
	nitro_active = p_nitro_active
	drift_tier = p_drift_tier
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var cx := size.x * 0.5
	var cy := size.y * 0.54
	var center := Vector2(cx, cy)
	var radius := minf(size.x, size.y) * 0.44
	var pal := SaveManager.get_hud_palette()

	# Dark dial backing
	draw_circle(center, radius + 8.0, Color(0.05, 0.07, 0.13, 0.84))
	draw_arc(center, radius + 8.0, 0.0, TAU, 48, Color(0.28, 0.36, 0.52, 0.72), 2.0, true)

	# Segmented RPM arc from 135 deg to 405 deg (270 deg sweep)
	var start_a := deg_to_rad(135.0)
	var sweep := deg_to_rad(270.0)
	var segs := 28
	var lit_segs := int(round(clampf(rpm_norm, 0.0, 1.0) * float(segs)))

	for i in range(segs):
		var a0 := start_a + sweep * (float(i) / float(segs))
		var a1 := start_a + sweep * ((float(i) + 0.74) / float(segs))
		var frac := float(i) / float(segs)
		var col := Color(0.18, 0.22, 0.30, 0.65)
		if i < lit_segs:
			if frac > 0.80:
				col = pal["danger"]
			elif frac > 0.58:
				col = Color(1.0, 0.72, 0.14)
			else:
				col = pal["nitro"]
		draw_arc(center, radius - 6.0, a0, a1, 4, col, 11.0, true)

	# Nitro Fuel Gauge Bar (sleek outer bottom arc or bottom horizontal bar)
	var nitro_w := size.x * 0.82
	var nitro_h := 11.0
	var nitro_x := (size.x - nitro_w) * 0.5
	var nitro_y := size.y - 16.0
	draw_rect(Rect2(nitro_x, nitro_y, nitro_w, nitro_h), Color(0.07, 0.10, 0.18, 0.95), true)
	var n_col: Color = Color(0.45, 0.96, 1.0) if nitro_active else pal["nitro"]
	draw_rect(Rect2(nitro_x, nitro_y, nitro_w * nitro_ratio, nitro_h), n_col, true)
	draw_rect(Rect2(nitro_x, nitro_y, nitro_w, nitro_h), Color(0.4, 0.55, 0.72, 0.6), false, 1.5)

	# Big Digital Speed Readout
	var spd_str := str(int(round(speed_value)))
	var spd_size := 44
	var spd_w := font.get_string_size(spd_str, HORIZONTAL_ALIGNMENT_CENTER, -1, spd_size).x
	draw_string(font, Vector2(cx - spd_w * 0.5, cy + 6.0), spd_str, HORIZONTAL_ALIGNMENT_LEFT, -1, spd_size, Color.WHITE)

	# Units label
	var u_size := 13
	var u_w := font.get_string_size(speed_unit, HORIZONTAL_ALIGNMENT_CENTER, -1, u_size).x
	draw_string(font, Vector2(cx - u_w * 0.5, cy + 25.0), speed_unit, HORIZONTAL_ALIGNMENT_LEFT, -1, u_size, Color(0.72, 0.80, 0.92))

	# Gear pill badge
	var pill := Rect2(cx - 22.0, cy + 33.0, 44.0, 26.0)
	var g_col: Color = pal["accent"] if gear_text != "R" else Color(1.0, 0.6, 0.1)
	draw_rect(pill, g_col, true)
	var gw := font.get_string_size(gear_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 19).x
	draw_string(font, Vector2(cx - gw * 0.5, cy + 52.0), gear_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color.WHITE)

	# Drift Tier glow ring accent
	if drift_tier > 0:
		var d_col: Color = pal["drift1"] if drift_tier == 1 else (pal["drift2"] if drift_tier == 2 else pal["drift3"])
		draw_arc(center, radius + 11.0, 0.0, TAU, 48, d_col, 3.5, true)
