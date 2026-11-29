class_name MinimapControl
extends Control
## Real-Time Vector 2D Circuit Minimap showing track layout, Start/Finish line, and live racer blips.

var _outline_norm: PackedVector2Array = PackedVector2Array()
var _bounds_min: Vector2 = Vector2.ZERO
var _bounds_span: float = 1.0
var _bounds_center: Vector2 = Vector2.ZERO
var _racers: Array = []


func set_track_and_racers(spline: TrackSpline, racers_list: Array) -> void:
	_racers = racers_list
	_outline_norm.clear()
	if spline == null:
		return

	_bounds_min = spline.bounds_min
	var bmax := spline.bounds_max
	_bounds_center = (_bounds_min + bmax) * 0.5
	_bounds_span = maxf(maxf(bmax.x - _bounds_min.x, bmax.y - _bounds_min.y), 10.0)

	var raw := spline.get_2d_outline(3)
	for p in raw:
		_outline_norm.append(_to_norm(p))
	queue_redraw()


func _to_norm(xz: Vector2) -> Vector2:
	return Vector2(
		0.5 + ((xz.x - _bounds_center.x) / _bounds_span) * 0.80,
		0.5 + ((xz.y - _bounds_center.y) / _bounds_span) * 0.80
	)


func _process(_dt: float) -> void:
	if visible and _outline_norm.size() > 2:
		queue_redraw()


func _draw() -> void:
	if _outline_norm.size() < 3:
		return

	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.05, 0.07, 0.13, 0.72), true)
	draw_rect(rect, Color(0.28, 0.38, 0.56, 0.70), false, 2.0)

	var pts := PackedVector2Array()
	for npt in _outline_norm:
		pts.append(Vector2(npt.x * size.x, npt.y * size.y))
	pts.append(pts[0])

	# Track dark outline + bright inner line
	draw_polyline(pts, Color(0.04, 0.05, 0.09, 0.95), 9.0, true)
	draw_polyline(pts, Color(0.75, 0.84, 0.96, 0.88), 4.5, true)

	# Start/Finish marker dot
	draw_circle(pts[0], 5.5, Color.WHITE)
	draw_circle(pts[0], 3.2, Color(0.95, 0.2, 0.3))

	var pal := SaveManager.get_hud_palette()
	var player_pos := Vector2.ZERO
	var has_player := false

	for car in _racers:
		if car == null or car.physics == null:
			continue
		var wp: Vector3 = car.physics.world_pos
		var np := _to_norm(Vector2(wp.x, wp.z))
		var sp := Vector2(np.x * size.x, np.y * size.y)
		if car.is_player:
			player_pos = sp
			has_player = true
		else:
			draw_circle(sp, 5.2, Color(0.05, 0.07, 0.12))
			draw_circle(sp, 3.8, pal["ai_dot"])

	if has_player:
		draw_circle(player_pos, 8.0, Color.WHITE)
		draw_circle(player_pos, 5.8, pal["player_dot"])
