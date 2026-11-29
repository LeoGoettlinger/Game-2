class_name TrackSpline
extends RefCounted
## Closed-loop Catmull-Rom 3D Track Spline with uniform arc-length LUT,
## banking, signed curvature, fast surface projection, and 2D minimap outline.

var samples: Array[Dictionary] = []
var total_length: float = 1.0
var bounds_min: Vector2 = Vector2.ZERO
var bounds_max: Vector2 = Vector2.ZERO


func build_from_control_points(control_points: Array, target_step_meters: float = 4.5, mirror: bool = false) -> void:
	samples.clear()
	var n := control_points.size()
	if n < 4:
		push_error("TrackSpline: Need at least 4 control points.")
		return

	var x_sign: float = -1.0 if mirror else 1.0

	# Step 1: High-density raw Catmull-Rom evaluation
	var raw_pts: Array[Vector3] = []
	var raw_widths: Array[float] = []
	var raw_banks: Array[float] = []
	var sub_steps := 28

	for i in range(n):
		var p0 := _cp_vec3(control_points[posmod(i - 1, n)])
		var p1 := _cp_vec3(control_points[i])
		var p2 := _cp_vec3(control_points[(i + 1) % n])
		var p3 := _cp_vec3(control_points[(i + 2) % n])
		if mirror:
			p0.x = -p0.x
			p1.x = -p1.x
			p2.x = -p2.x
			p3.x = -p3.x

		var w1 := float(control_points[i][3])
		var w2 := float(control_points[(i + 1) % n][3])
		var b1 := float(control_points[i][4]) * x_sign
		var b2 := float(control_points[(i + 1) % n][4]) * x_sign

		for s in range(sub_steps):
			var t := float(s) / float(sub_steps)
			raw_pts.append(_catmull_rom(p0, p1, p2, p3, t))
			raw_widths.append(lerpf(w1, w2, t))
			raw_banks.append(lerpf(b1, b2, t))

	# Step 2: Cumulative arc length table
	var m := raw_pts.size()
	var cum_len: Array[float] = []
	cum_len.resize(m + 1)
	cum_len[0] = 0.0
	for i in range(m):
		var nxt := (i + 1) % m
		cum_len[i + 1] = cum_len[i] + raw_pts[i].distance_to(raw_pts[nxt])
	total_length = maxf(1.0, cum_len[m])

	# Step 3: Uniform arc-length resampling
	var num_samples := maxi(120, int(round(total_length / maxf(2.0, target_step_meters))))
	var step_len := total_length / float(num_samples)

	var raw_cursor := 0
	var resampled_pos: Array[Vector3] = []
	var resampled_w: Array[float] = []
	var resampled_b: Array[float] = []
	var resampled_d: Array[float] = []

	for k in range(num_samples):
		var dist := float(k) * step_len
		while raw_cursor < m - 1 and cum_len[raw_cursor + 1] < dist:
			raw_cursor += 1
		var d0 := cum_len[raw_cursor]
		var d1 := cum_len[raw_cursor + 1]
		var alpha := clampf((dist - d0) / maxf(0.0001, d1 - d0), 0.0, 1.0)
		var nxt := (raw_cursor + 1) % m
		resampled_pos.append(raw_pts[raw_cursor].lerp(raw_pts[nxt], alpha))
		resampled_w.append(lerpf(raw_widths[raw_cursor], raw_widths[nxt], alpha))
		resampled_b.append(lerpf(raw_banks[raw_cursor], raw_banks[nxt], alpha))
		resampled_d.append(dist)

	# Step 4: Build orthonormal banked road frames & signed horizontal curvature
	bounds_min = Vector2(INF, INF)
	bounds_max = Vector2(-INF, -INF)

	for k in range(num_samples):
		var prev_p := resampled_pos[posmod(k - 1, num_samples)]
		var curr_p := resampled_pos[k]
		var next_p := resampled_pos[(k + 1) % num_samples]

		var fwd := (next_p - prev_p).normalized()
		if fwd.length_squared() < 0.0001:
			fwd = Vector3.FORWARD

		var flat_right := fwd.cross(Vector3.UP).normalized()
		if flat_right.length_squared() < 0.0001:
			flat_right = Vector3.RIGHT
		var flat_up := flat_right.cross(fwd).normalized()

		var bank_rad := deg_to_rad(resampled_b[k])
		var right := (flat_right * cos(bank_rad) + flat_up * sin(bank_rad)).normalized()
		var up := right.cross(fwd).normalized()
		if up.y < 0.0:
			up = -up

		# Signed horizontal curvature: positive = right turn, negative = left turn
		var v_in := Vector2(curr_p.x - prev_p.x, curr_p.z - prev_p.z).normalized()
		var v_out := Vector2(next_p.x - curr_p.x, next_p.z - curr_p.z).normalized()
		var cross_2d := v_in.x * v_out.y - v_in.y * v_out.x
		var dot_2d := clampf(v_in.dot(v_out), -1.0, 1.0)
		var turn_angle := atan2(cross_2d, dot_2d)
		var curvature := turn_angle / maxf(0.1, step_len)

		bounds_min.x = minf(bounds_min.x, curr_p.x)
		bounds_min.y = minf(bounds_min.y, curr_p.z)
		bounds_max.x = maxf(bounds_max.x, curr_p.x)
		bounds_max.y = maxf(bounds_max.y, curr_p.z)

		samples.append({
			"index": k,
			"distance": resampled_d[k],
			"pos": curr_p,
			"forward": fwd,
			"right": right,
			"up": up,
			"width": resampled_w[k],
			"half_width": resampled_w[k] * 0.5,
			"bank_deg": resampled_b[k],
			"curvature": curvature,
		})


func get_sample_count() -> int:
	return samples.size()


func sample_at_distance(dist: float) -> Dictionary:
	var n := samples.size()
	if n == 0:
		return {
			"index": 0,
			"distance": 0.0,
			"pos": Vector3.ZERO,
			"forward": Vector3.FORWARD,
			"right": Vector3.RIGHT,
			"up": Vector3.UP,
			"width": 16.0,
			"half_width": 8.0,
			"bank_deg": 0.0,
			"curvature": 0.0,
		}
	var wrapped := fposmod(dist, total_length)
	var f_idx := (wrapped / total_length) * float(n)
	var i0 := posmod(int(floorf(f_idx)), n)
	var i1 := (i0 + 1) % n
	var alpha: float = f_idx - floorf(f_idx)
	var s0 := samples[i0]
	var s1 := samples[i1]

	var fwd: Vector3 = (s0["forward"] as Vector3).lerp(s1["forward"] as Vector3, alpha).normalized()
	var right: Vector3 = (s0["right"] as Vector3).lerp(s1["right"] as Vector3, alpha).normalized()
	var up: Vector3 = right.cross(fwd).normalized()
	if up.y < 0.0:
		up = -up
	var w := lerpf(float(s0["width"]), float(s1["width"]), alpha)
	return {
		"index": i0,
		"distance": wrapped,
		"pos": (s0["pos"] as Vector3).lerp(s1["pos"] as Vector3, alpha),
		"forward": fwd,
		"right": right,
		"up": up,
		"width": w,
		"half_width": w * 0.5,
		"bank_deg": lerpf(float(s0["bank_deg"]), float(s1["bank_deg"]), alpha),
		"curvature": lerpf(float(s0["curvature"]), float(s1["curvature"]), alpha),
	}


func project_point(world_pos: Vector3, hint_index: int = -1) -> Dictionary:
	var n := samples.size()
	if n == 0:
		return {
			"index": 0,
			"distance": 0.0,
			"lateral": 0.0,
			"frame": sample_at_distance(0.0),
		}

	var best_idx := 0
	var best_dist_sq := INF

	if hint_index >= 0 and hint_index < n:
		var window := 22
		for offset in range(-window, window + 1):
			var idx := posmod(hint_index + offset, n)
			var sp: Vector3 = samples[idx]["pos"]
			var dx := world_pos.x - sp.x
			var dz := world_pos.z - sp.z
			var dsq := dx * dx + dz * dz
			if dsq < best_dist_sq:
				best_dist_sq = dsq
				best_idx = idx

	# Full search fallback if no hint or car moved far from hint
	if hint_index < 0 or best_dist_sq > 1400.0:
		best_dist_sq = INF
		for idx in range(n):
			var sp: Vector3 = samples[idx]["pos"]
			var dx := world_pos.x - sp.x
			var dz := world_pos.z - sp.z
			var dsq := dx * dx + dz * dz
			if dsq < best_dist_sq:
				best_dist_sq = dsq
				best_idx = idx

	var base_s := samples[best_idx]
	var base_pos: Vector3 = base_s["pos"]
	var base_fwd: Vector3 = base_s["forward"]
	var delta := world_pos - base_pos
	var along := delta.dot(base_fwd)
	var refined_dist := fposmod(float(base_s["distance"]) + along, total_length)
	var frame := sample_at_distance(refined_dist)
	var frame_pos: Vector3 = frame["pos"]
	var frame_right: Vector3 = frame["right"]
	var lateral := (world_pos - frame_pos).dot(frame_right)

	return {
		"index": int(frame["index"]),
		"distance": refined_dist,
		"lateral": lateral,
		"frame": frame,
	}


func get_min_distance_to_centerline_xz(xz: Vector2) -> float:
	var best_sq := INF
	for i in range(0, samples.size(), 2):
		var sp: Vector3 = samples[i]["pos"]
		var dx := xz.x - sp.x
		var dz := xz.y - sp.z
		var dsq := dx * dx + dz * dz
		if dsq < best_sq:
			best_sq = dsq
	return sqrt(best_sq)


func get_2d_outline(step: int = 3) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(0, samples.size(), maxi(1, step)):
		var sp: Vector3 = samples[i]["pos"]
		pts.append(Vector2(sp.x, sp.z))
	return pts


static func _cp_vec3(cp: Array) -> Vector3:
	return Vector3(float(cp[0]), float(cp[1]), float(cp[2]))


static func _catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)
