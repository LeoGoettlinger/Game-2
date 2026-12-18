class_name TrackBuilder
extends Node3D
## Procedural 3D Circuit World Builder.
## Generates road ribbon, curbs, shoulders, guardrails, start gantry with countdown lights,
## corner chevron signage, speed boost pads, biome lighting, ocean/mountains, and .glb scenery.

const SHOULDER_EXTRA: float = 2.6
const CURB_WIDTH: float = 1.15
const CURB_HEIGHT: float = 0.08
const BARRIER_HEIGHT: float = 1.15

var spline: TrackSpline
var track_data: Dictionary = {}
var weather_mode: String = "clear"
var mirror_mode: bool = false
var boost_pad_distances: Array[float] = []
var start_light_materials: Array[StandardMaterial3D] = []
var _boost_pad_mat: StandardMaterial3D = null
var _lava_mat: StandardMaterial3D = null
var _ocean_mat: StandardMaterial3D = null
var _weather_anchor: Node3D = null
var _anim_time: float = 0.0


func _process(delta: float) -> void:
	_anim_time += delta
	if _boost_pad_mat != null:
		_boost_pad_mat.emission_energy_multiplier = 1.65 + 0.65 * sin(_anim_time * 5.2)
	if _lava_mat != null:
		_lava_mat.emission_energy_multiplier = 1.45 + 0.35 * sin(_anim_time * 2.1)
	if _ocean_mat != null:
		_ocean_mat.uv1_offset = Vector3(_anim_time * 0.008, _anim_time * 0.004, 0.0)


func update_weather_anchor(world_pos: Vector3) -> void:
	if _weather_anchor != null and is_instance_valid(_weather_anchor):
		_weather_anchor.global_position = world_pos


func build_track(data: Dictionary, weather: String = "clear", mirror: bool = false) -> TrackSpline:
	track_data = data
	weather_mode = weather
	mirror_mode = mirror
	boost_pad_distances.clear()
	start_light_materials.clear()
	_boost_pad_mat = null
	_lava_mat = null
	_ocean_mat = null
	_weather_anchor = null

	for child in get_children():
		child.queue_free()

	spline = TrackSpline.new()
	spline.build_from_control_points(data.get("control_points", []), 4.5, mirror)

	_build_environment()
	_build_sky_features()
	_build_world_ground()
	_build_road_mesh()
	_build_start_finish_strip()
	_build_curbs_mesh()
	_build_shoulders_and_supports()
	_build_barriers_mesh()
	_build_guardrail_details()
	_build_start_gantry()
	_build_boost_pads()
	_build_corner_chevrons()
	_build_biome_scenery()
	_build_weather_particles()

	return spline


func set_countdown_lights(red_count: int, green_go: bool) -> void:
	for i in range(start_light_materials.size()):
		var mat := start_light_materials[i]
		if green_go:
			mat.albedo_color = Color(0.15, 1.0, 0.35)
			mat.emission = Color(0.15, 1.0, 0.35)
			mat.emission_energy_multiplier = 3.2
		elif i < red_count:
			mat.albedo_color = Color(1.0, 0.12, 0.14)
			mat.emission = Color(1.0, 0.12, 0.14)
			mat.emission_energy_multiplier = 3.0
		else:
			mat.albedo_color = Color(0.16, 0.16, 0.20)
			mat.emission = Color(0.02, 0.02, 0.02)
			mat.emission_energy_multiplier = 0.1


func _build_environment() -> void:
	var env_cfg: Dictionary = track_data.get("environment", {})

	var world_env := WorldEnvironment.new()
	world_env.name = "TrackEnvironment"
	var env := Environment.new()

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	var top_col: Color = Color(str(env_cfg.get("sky_top", "#244890")))
	var hor_col: Color = Color(str(env_cfg.get("sky_horizon", "#ff9955")))
	var fog_col: Color = Color(str(env_cfg.get("fog_color", "#ccaa88")))
	var fog_den: float = float(env_cfg.get("fog_density", 0.0005))
	var sun_nrg: float = float(env_cfg.get("sun_energy", 1.35))

	match weather_mode:
		"rain":
			top_col = top_col.lerp(Color(0.09, 0.13, 0.21), 0.72)
			hor_col = hor_col.lerp(Color(0.24, 0.30, 0.40), 0.72)
			fog_col = fog_col.lerp(Color(0.26, 0.32, 0.42), 0.75)
			fog_den = maxf(fog_den, 0.0022)
			sun_nrg *= 0.58
		"snow":
			top_col = top_col.lerp(Color(0.42, 0.52, 0.66), 0.65)
			hor_col = hor_col.lerp(Color(0.78, 0.85, 0.94), 0.75)
			fog_col = Color(0.80, 0.86, 0.94)
			fog_den = maxf(fog_den, 0.0028)
			sun_nrg *= 0.75
		"fog":
			top_col = top_col.lerp(Color(0.32, 0.36, 0.44), 0.7)
			hor_col = hor_col.lerp(Color(0.58, 0.62, 0.68), 0.78)
			fog_col = fog_col.lerp(Color(0.62, 0.66, 0.72), 0.72)
			fog_den = 0.0064
			sun_nrg *= 0.52

	sky_mat.sky_top_color = top_col
	sky_mat.sky_horizon_color = hor_col
	sky_mat.ground_horizon_color = Color(str(env_cfg.get("ground_horizon", "#557799")))
	sky_mat.ground_bottom_color = Color(str(env_cfg.get("ground_bottom", "#223344")))
	sky_mat.sky_curve = 0.22
	sky_mat.sun_angle_max = 16.0
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.ambient_light_color = Color(str(env_cfg.get("ambient_color", "#7788aa")))
	env.ambient_light_energy = float(env_cfg.get("ambient_energy", 0.7))
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# A restrained bloom lifts emissive signage and boost pads, while contrast keeps
	# road markings readable in both bright daylight and neon/night circuits.
	env.glow_enabled = true
	env.glow_intensity = 0.52 if weather_mode == "clear" else 0.68
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.35
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.04
	env.fog_enabled = true
	env.fog_light_color = fog_col
	env.fog_density = fog_den

	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(str(env_cfg.get("sun_color", "#fff2dd")))
	sun.light_energy = sun_nrg
	sun.shadow_enabled = true
	sun.shadow_bias = 0.08
	sun.directional_shadow_max_distance = 180.0
	sun.rotation_degrees = Vector3(
		float(env_cfg.get("sun_pitch", -32.0)),
		float(env_cfg.get("sun_yaw", 60.0)),
		0.0
	)
	add_child(sun)


func _build_world_ground() -> void:
	var env_cfg: Dictionary = track_data.get("environment", {})
	var center := Vector3(
		(spline.bounds_min.x + spline.bounds_max.x) * 0.5,
		-3.2,
		(spline.bounds_min.y + spline.bounds_max.y) * 0.5
	)

	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(2400.0, 2400.0)
	var ground_mat := StandardMaterial3D.new()
	var g_tex := _load_tex(str(track_data.get("ground_texture", "res://assets/textures/ground_coastal.png")))
	if g_tex != null:
		ground_mat.albedo_texture = g_tex
		ground_mat.uv1_scale = Vector3(48.0, 48.0, 1.0)
	ground_mat.roughness = 0.92
	ground_mat.normal_enabled = true
	ground_mat.normal_texture = _load_tex("res://assets/textures/ground_normal.png")
	ground_mat.normal_scale = 0.34
	ground_mat.roughness_texture = _load_tex("res://assets/textures/ground_roughness.png")
	ground_mesh.material = ground_mat

	var ground_mi := MeshInstance3D.new()
	ground_mi.name = "WorldGround"
	ground_mi.mesh = ground_mesh
	ground_mi.position = center
	add_child(ground_mi)

	# Stylized ocean or glowing molten lava sea
	if bool(env_cfg.get("has_ocean", false)):
		var ocean_mesh := PlaneMesh.new()
		ocean_mesh.size = Vector2(3600.0, 3600.0)
		var ocean_mat := StandardMaterial3D.new()
		var o_col: Color = Color(str(env_cfg.get("ocean_color", "#0e7fa8")))
		ocean_mat.albedo_color = o_col
		if bool(env_cfg.get("ocean_emissive", false)):
			ocean_mat.emission_enabled = true
			ocean_mat.emission = o_col
			ocean_mat.emission_energy_multiplier = 1.55
			ocean_mat.roughness = 0.35
			_lava_mat = ocean_mat
		else:
			ocean_mat.metallic = 0.24
			ocean_mat.roughness = 0.20
			ocean_mat.clearcoat_enabled = true
			ocean_mat.clearcoat = 0.36
			ocean_mat.normal_enabled = true
			ocean_mat.normal_texture = _load_tex("res://assets/textures/water_normal.png")
			ocean_mat.normal_scale = 0.18
			ocean_mat.uv1_scale = Vector3(18.0, 18.0, 1.0)
			_ocean_mat = ocean_mat
		ocean_mesh.material = ocean_mat

		var ocean_mi := MeshInstance3D.new()
		ocean_mi.name = "OceanPlane"
		ocean_mi.mesh = ocean_mesh
		var ocean_x: float = center.x if bool(env_cfg.get("ocean_emissive", false)) else (center.x + (-560.0 if mirror_mode else 560.0))
		ocean_mi.position = Vector3(ocean_x, float(env_cfg.get("ocean_level", -7.5)), center.z)
		add_child(ocean_mi)

	# Distant stylized horizon mountain peaks for Alpine & Coastal & Canyon
	var biome := str(track_data.get("biome", "coastal"))
	if biome != "neon":
		_build_horizon_peaks(center, biome, env_cfg)


func _build_horizon_peaks(center: Vector3, biome: String, env_cfg: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(biome) + 99
	var peak_col := Color(str(env_cfg.get("rock_color", "#7b8494")))
	var snow_caps := (biome == "alpine")

	var peak_mat := StandardMaterial3D.new()
	peak_mat.albedo_color = peak_col
	peak_mat.roughness = 0.9

	var snow_mat := StandardMaterial3D.new()
	snow_mat.albedo_color = Color(0.93, 0.96, 1.0)
	snow_mat.roughness = 0.6

	var count := 22
	for i in range(count):
		var ang := TAU * float(i) / float(count) + rng.randf_range(-0.08, 0.08)
		# Keep ocean view open on eastern (+X) side of Coastal Sunset
		if biome == "coastal" and cos(ang) > 0.25:
			continue
		var dist := rng.randf_range(560.0, 820.0)
		var h := rng.randf_range(95.0, 215.0) if biome == "alpine" else rng.randf_range(60.0, 140.0)
		var rad := rng.randf_range(75.0, 145.0)
		var pos := Vector3(center.x + cos(ang) * dist, -12.0 + h * 0.5, center.z + sin(ang) * dist)

		var cone := CylinderMesh.new()
		cone.top_radius = 18.0 if biome == "canyon" else 2.0
		cone.bottom_radius = rad
		cone.height = h
		cone.radial_segments = 6 if biome == "canyon" else 5
		cone.material = peak_mat

		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.position = pos
		mi.rotation.y = rng.randf_range(0.0, TAU)
		add_child(mi)

		if snow_caps:
			var cap := CylinderMesh.new()
			cap.top_radius = 1.6
			cap.bottom_radius = rad * 0.42
			cap.height = h * 0.42
			cap.radial_segments = 5
			cap.material = snow_mat
			var cap_mi := MeshInstance3D.new()
			cap_mi.mesh = cap
			cap_mi.position = Vector3(pos.x, pos.y + h * 0.30, pos.z)
			cap_mi.rotation.y = mi.rotation.y
			add_child(cap_mi)


func _build_road_mesh() -> void:
	var n := spline.get_sample_count()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var v_scale := 1.0 / 12.0
	for i in range(n):
		var s0 := spline.samples[i]
		var s1 := spline.samples[(i + 1) % n]
		var d0 := float(s0["distance"])
		var d1 := spline.total_length if i == n - 1 else float(s1["distance"])
		var v0 := d0 * v_scale
		var v1 := d1 * v_scale

		var p0: Vector3 = s0["pos"]
		var r0: Vector3 = s0["right"]
		var u0: Vector3 = s0["up"]
		var hw0 := float(s0["half_width"])

		var p1: Vector3 = s1["pos"]
		var r1: Vector3 = s1["right"]
		var u1: Vector3 = s1["up"]
		var hw1 := float(s1["half_width"])

		var l0 := p0 - r0 * hw0
		var ri0 := p0 + r0 * hw0
		var l1 := p1 - r1 * hw1
		var ri1 := p1 + r1 * hw1

		_add_quad_st(st, l0, ri0, ri1, l1, u0, u1, Vector2(0.0, v0), Vector2(1.0, v0), Vector2(1.0, v1), Vector2(0.0, v1))

	var road_mat := StandardMaterial3D.new()
	var tex := _load_tex(str(track_data.get("asphalt_texture", "res://assets/textures/asphalt_day.png")))
	if tex != null:
		road_mat.albedo_texture = tex
	var is_night := bool(track_data.get("environment", {}).get("is_night", false))
	road_mat.clearcoat_enabled = true
	road_mat.normal_enabled = true
	road_mat.normal_texture = _load_tex("res://assets/textures/asphalt_normal.png")
	road_mat.normal_scale = 0.24
	road_mat.roughness_texture = _load_tex("res://assets/textures/asphalt_roughness.png")
	if weather_mode == "rain":
		road_mat.roughness = 0.12
		road_mat.metallic = 0.28
		road_mat.clearcoat = 0.72
		road_mat.clearcoat_roughness = 0.08
		road_mat.albedo_color = Color(0.84, 0.88, 0.95)
	elif weather_mode == "snow":
		road_mat.roughness = 0.34
		road_mat.metallic = 0.08
		road_mat.clearcoat = 0.12
		road_mat.clearcoat_roughness = 0.40
		road_mat.albedo_color = Color(0.90, 0.94, 1.0)
	else:
		road_mat.roughness = 0.24 if is_night else 0.66
		road_mat.metallic = 0.22 if is_night else 0.04
		road_mat.clearcoat = 0.28 if is_night else 0.10
		road_mat.clearcoat_roughness = 0.18 if is_night else 0.34
	st.set_material(road_mat)

	var mi := MeshInstance3D.new()
	mi.name = "RoadMesh"
	mi.mesh = st.commit()
	add_child(mi)


func _build_start_finish_strip() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var f0 := spline.sample_at_distance(spline.total_length - 4.0)
	var f1 := spline.sample_at_distance(4.0)
	var hw0 := float(f0["half_width"])
	var hw1 := float(f1["half_width"])
	var u0: Vector3 = f0["up"]
	var u1: Vector3 = f1["up"]
	var lift := 0.03
	var l0: Vector3 = f0["pos"] - (f0["right"] as Vector3) * hw0 + u0 * lift
	var ri0: Vector3 = f0["pos"] + (f0["right"] as Vector3) * hw0 + u0 * lift
	var l1: Vector3 = f1["pos"] - (f1["right"] as Vector3) * hw1 + u1 * lift
	var ri1: Vector3 = f1["pos"] + (f1["right"] as Vector3) * hw1 + u1 * lift
	_add_quad_st(st, l0, ri0, ri1, l1, u0, u1, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _load_tex("res://assets/textures/asphalt_start.png")
	mat.roughness = 0.65
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "StartFinishStrip"
	mi.mesh = st.commit()
	add_child(mi)


func _build_curbs_mesh() -> void:
	var n := spline.get_sample_count()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_scale := 1.0 / 6.0

	for side: float in [-1.0, 1.0]:
		for i in range(n):
			var s0 := spline.samples[i]
			var s1 := spline.samples[(i + 1) % n]
			var d0 := float(s0["distance"])
			var d1 := spline.total_length if i == n - 1 else float(s1["distance"])
			var v0 := d0 * v_scale
			var v1 := d1 * v_scale

			var p0: Vector3 = s0["pos"]
			var r0: Vector3 = s0["right"]
			var u0: Vector3 = s0["up"]
			var hw0 := float(s0["half_width"])

			var p1: Vector3 = s1["pos"]
			var r1: Vector3 = s1["right"]
			var u1: Vector3 = s1["up"]
			var hw1 := float(s1["half_width"])

			var in0: Vector3 = p0 + r0 * (side * (hw0 - 0.10)) + u0 * 0.02
			var out0: Vector3 = p0 + r0 * (side * (hw0 + CURB_WIDTH)) + u0 * CURB_HEIGHT
			var in1: Vector3 = p1 + r1 * (side * (hw1 - 0.10)) + u1 * 0.02
			var out1: Vector3 = p1 + r1 * (side * (hw1 + CURB_WIDTH)) + u1 * CURB_HEIGHT

			if side > 0.0:
				_add_quad_st(st, in0, out0, out1, in1, u0, u1, Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))
			else:
				_add_quad_st(st, out0, in0, in1, out1, u0, u1, Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))

	var curb_mat := StandardMaterial3D.new()
	curb_mat.albedo_texture = _load_tex(str(track_data.get("curb_texture", "res://assets/textures/curb_red_white.png")))
	curb_mat.roughness = 0.55
	if bool(track_data.get("environment", {}).get("is_night", false)):
		curb_mat.emission_enabled = true
		curb_mat.emission_texture = curb_mat.albedo_texture
		curb_mat.emission_energy_multiplier = 0.85
	st.set_material(curb_mat)

	var mi := MeshInstance3D.new()
	mi.name = "CurbsMesh"
	mi.mesh = st.commit()
	add_child(mi)


func _build_shoulders_and_supports() -> void:
	var n := spline.get_sample_count()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skirt_w := 20.0
	var skirt_drop := 5.5
	var v_scale := 1.0 / 16.0

	for side: float in [-1.0, 1.0]:
		for i in range(n):
			var s0 := spline.samples[i]
			var s1 := spline.samples[(i + 1) % n]
			var d0 := float(s0["distance"])
			var d1 := spline.total_length if i == n - 1 else float(s1["distance"])
			var v0 := d0 * v_scale
			var v1 := d1 * v_scale

			var p0: Vector3 = s0["pos"]
			var r0: Vector3 = s0["right"]
			var u0: Vector3 = s0["up"]
			var hw0 := float(s0["half_width"]) + CURB_WIDTH

			var p1: Vector3 = s1["pos"]
			var r1: Vector3 = s1["right"]
			var u1: Vector3 = s1["up"]
			var hw1 := float(s1["half_width"]) + CURB_WIDTH

			var in0: Vector3 = p0 + r0 * (side * hw0) - u0 * 0.04
			var mid0: Vector3 = p0 + r0 * (side * (hw0 + SHOULDER_EXTRA)) - u0 * 0.12
			var far0: Vector3 = p0 + r0 * (side * (hw0 + SHOULDER_EXTRA + skirt_w)) - Vector3.UP * skirt_drop

			var in1: Vector3 = p1 + r1 * (side * hw1) - u1 * 0.04
			var mid1: Vector3 = p1 + r1 * (side * (hw1 + SHOULDER_EXTRA)) - u1 * 0.12
			var far1: Vector3 = p1 + r1 * (side * (hw1 + SHOULDER_EXTRA + skirt_w)) - Vector3.UP * skirt_drop

			if side > 0.0:
				_add_quad_st(st, in0, mid0, mid1, in1, u0, u1, Vector2(0, v0), Vector2(0.25, v0), Vector2(0.25, v1), Vector2(0, v1))
				_add_quad_st(st, mid0, far0, far1, mid1, u0, u1, Vector2(0.25, v0), Vector2(1.0, v0), Vector2(1.0, v1), Vector2(0.25, v1))
			else:
				_add_quad_st(st, mid0, in0, in1, mid1, u0, u1, Vector2(0, v0), Vector2(0.25, v0), Vector2(0.25, v1), Vector2(0, v1))
				_add_quad_st(st, far0, mid0, mid1, far1, u0, u1, Vector2(0.25, v0), Vector2(1.0, v0), Vector2(1.0, v1), Vector2(0.25, v1))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _load_tex(str(track_data.get("ground_texture", "res://assets/textures/ground_coastal.png")))
	mat.roughness = 0.9
	mat.normal_enabled = true
	mat.normal_texture = _load_tex("res://assets/textures/ground_normal.png")
	mat.normal_scale = 0.34
	mat.roughness_texture = _load_tex("res://assets/textures/ground_roughness.png")
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "ShouldersMesh"
	mi.mesh = st.commit()
	add_child(mi)

	# Concrete bridge support pillars where road sits well above ground plane
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.28, 0.30, 0.36)
	pillar_mat.roughness = 0.85
	for i in range(0, n, 10):
		var s := spline.samples[i]
		var sp: Vector3 = s["pos"]
		if sp.y > 4.5:
			var h := sp.y + 4.5
			var pm := BoxMesh.new()
			pm.size = Vector3(float(s["width"]) * 0.65, h, 2.8)
			pm.material = pillar_mat
			var pmi := MeshInstance3D.new()
			pmi.mesh = pm
			pmi.position = Vector3(sp.x, sp.y - h * 0.5 - 0.35, sp.z)
			add_child(pmi)
			pmi.look_at(pmi.position + Vector3((s["forward"] as Vector3).x, 0.0, (s["forward"] as Vector3).z), Vector3.UP)


func _build_barriers_mesh() -> void:
	var n := spline.get_sample_count()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var env_cfg: Dictionary = track_data.get("environment", {})
	var is_night := bool(env_cfg.get("is_night", false))

	for side: float in [-1.0, 1.0]:
		for i in range(n):
			var s0 := spline.samples[i]
			var s1 := spline.samples[(i + 1) % n]
			var p0: Vector3 = s0["pos"]
			var r0: Vector3 = s0["right"]
			var u0: Vector3 = s0["up"]
			var off0 := float(s0["half_width"]) + CURB_WIDTH + SHOULDER_EXTRA - 0.15

			var p1: Vector3 = s1["pos"]
			var r1: Vector3 = s1["right"]
			var u1: Vector3 = s1["up"]
			var off1 := float(s1["half_width"]) + CURB_WIDTH + SHOULDER_EXTRA - 0.15

			var b0: Vector3 = p0 + r0 * (side * off0)
			var t0: Vector3 = b0 + u0 * BARRIER_HEIGHT
			var b1: Vector3 = p1 + r1 * (side * off1)
			var t1: Vector3 = b1 + u1 * BARRIER_HEIGHT
			var inward_n0: Vector3 = -r0 * side
			var inward_n1: Vector3 = -r1 * side

			# Inner facing wall + top rail cap
			if side > 0.0:
				_add_quad_st(st, b0, t0, t1, b1, inward_n0, inward_n1, Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0))
				_add_quad_st(st, t0, t0 + r0 * 0.35, t1 + r1 * 0.35, t1, u0, u1, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
			else:
				_add_quad_st(st, t0, b0, b1, t1, inward_n0, inward_n1, Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0))
				_add_quad_st(st, t0 - r0 * 0.35, t0, t1, t1 - r1 * 0.35, u0, u1, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))

	var b_mat := StandardMaterial3D.new()
	b_mat.albedo_color = Color(str(env_cfg.get("barrier_color", "#eef2f8")))
	b_mat.roughness = 0.45
	b_mat.metallic = 0.25
	b_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if is_night:
		b_mat.emission_enabled = true
		b_mat.emission = Color(0.0, 0.72, 1.0)
		b_mat.emission_energy_multiplier = 0.55
	st.set_material(b_mat)

	var mi := MeshInstance3D.new()
	mi.name = "BarriersMesh"
	mi.mesh = st.commit()
	add_child(mi)


func _build_guardrail_details() -> void:
	var n := spline.get_sample_count()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_scale := 1.0 / 14.0

	for side: float in [-1.0, 1.0]:
		for i in range(n):
			var s0 := spline.samples[i]
			var s1 := spline.samples[(i + 1) % n]
			var d0 := float(s0["distance"])
			var d1 := spline.total_length if i == n - 1 else float(s1["distance"])
			var p0: Vector3 = s0["pos"]
			var p1: Vector3 = s1["pos"]
			var r0: Vector3 = s0["right"]
			var r1: Vector3 = s1["right"]
			var u0: Vector3 = s0["up"]
			var u1: Vector3 = s1["up"]
			var off0 := float(s0["half_width"]) + CURB_WIDTH + SHOULDER_EXTRA - 0.22
			var off1 := float(s1["half_width"]) + CURB_WIDTH + SHOULDER_EXTRA - 0.22
			var inward0 := -r0 * side
			var inward1 := -r1 * side

			for rail_height: float in [0.42, 0.82]:
				var base0 := p0 + r0 * (side * off0) + inward0 * 0.045 + u0 * rail_height
				var base1 := p1 + r1 * (side * off1) + inward1 * 0.045 + u1 * rail_height
				var top0 := base0 + u0 * 0.075
				var top1 := base1 + u1 * 0.075
				_add_quad_st(
					st,
					base0,
					top0,
					top1,
					base1,
					inward0,
					inward1,
					Vector2(0.0, d0 * v_scale),
					Vector2(0.0, d0 * v_scale + 0.1),
					Vector2(1.0, d1 * v_scale + 0.1),
					Vector2(1.0, d1 * v_scale)
				)

	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.48, 0.54, 0.62)
	rail_mat.metallic = 0.76
	rail_mat.roughness = 0.32
	rail_mat.clearcoat_enabled = true
	rail_mat.clearcoat = 0.18
	if bool(track_data.get("environment", {}).get("is_night", false)):
		rail_mat.emission_enabled = true
		rail_mat.emission = Color(0.08, 0.18, 0.26)
		rail_mat.emission_energy_multiplier = 0.35
	st.set_material(rail_mat)

	var mi := MeshInstance3D.new()
	mi.name = "GuardrailTrim"
	mi.mesh = st.commit()
	add_child(mi)


func _build_start_gantry() -> void:
	var f := spline.sample_at_distance(0.0)
	var root := Node3D.new()
	root.name = "StartGantry"
	root.transform = _frame_transform(f)
	add_child(root)

	var span := float(f["width"]) + 5.2
	var height := 7.8

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.14, 0.16, 0.22)
	steel_mat.metallic = 0.6
	steel_mat.roughness = 0.38

	for side: float in [-1.0, 1.0]:
		var pillar := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(1.1, height, 1.2)
		pm.material = steel_mat
		pillar.mesh = pm
		pillar.position = Vector3(side * (span * 0.5), height * 0.5, 0.0)
		root.add_child(pillar)

	# Banner beam across top
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(span + 1.2, 2.2, 0.9)
	var banner_mat := StandardMaterial3D.new()
	banner_mat.albedo_texture = _load_tex("res://assets/textures/start_banner.png")
	banner_mat.roughness = 0.4
	banner_mat.emission_enabled = true
	banner_mat.emission_texture = banner_mat.albedo_texture
	banner_mat.emission_energy_multiplier = 0.35
	bm.material = banner_mat
	beam.mesh = bm
	beam.position = Vector3(0.0, height - 0.6, 0.0)
	root.add_child(beam)

	# 5 Motorsport Countdown Light Pods suspended beneath banner
	var housing := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(6.2, 0.95, 0.55)
	hm.material = steel_mat
	housing.mesh = hm
	housing.position = Vector3(0.0, height - 2.15, 0.2)
	root.add_child(housing)

	for i in range(5):
		var lamp_mat := StandardMaterial3D.new()
		lamp_mat.albedo_color = Color(0.16, 0.16, 0.20)
		lamp_mat.emission_enabled = true
		lamp_mat.emission = Color(0.02, 0.02, 0.02)
		lamp_mat.emission_energy_multiplier = 0.1
		start_light_materials.append(lamp_mat)

		var sphere := SphereMesh.new()
		sphere.radius = 0.30
		sphere.height = 0.60
		sphere.material = lamp_mat

		var lmi := MeshInstance3D.new()
		lmi.mesh = sphere
		lmi.position = Vector3((float(i) - 2.0) * 1.15, height - 2.15, 0.45)
		root.add_child(lmi)


func _build_boost_pads() -> void:
	var pads: Array = track_data.get("boost_pads", [])
	_boost_pad_mat = StandardMaterial3D.new()
	var tex := _load_tex("res://assets/textures/boost_pad.png")
	_boost_pad_mat.albedo_texture = tex
	_boost_pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_boost_pad_mat.emission_enabled = true
	_boost_pad_mat.emission_texture = tex
	_boost_pad_mat.emission_energy_multiplier = 1.9
	_boost_pad_mat.roughness = 0.2

	for frac in pads:
		var dist := float(frac) * spline.total_length
		boost_pad_distances.append(dist)
		var f := spline.sample_at_distance(dist)
		var pm := PlaneMesh.new()
		pm.size = Vector2(4.2, 11.0)
		pm.material = _boost_pad_mat
		var mi := MeshInstance3D.new()
		mi.name = "BoostPad"
		mi.mesh = pm
		mi.transform = _frame_transform(f)
		mi.position += (f["up"] as Vector3) * 0.06
		add_child(mi)


func _build_sky_features() -> void:
	var env_cfg: Dictionary = track_data.get("environment", {})
	var is_night: bool = bool(env_cfg.get("is_night", false))
	var biome: String = str(track_data.get("biome", "coastal"))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(track_data.get("id", "sky"))) + 909

	if is_night:
		# Starfield points high in the midnight dome
		var star_mat := StandardMaterial3D.new()
		star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		star_mat.albedo_color = Color(0.85, 0.92, 1.0)
		var star_mesh := BoxMesh.new()
		star_mesh.size = Vector3(2.8, 2.8, 2.8)
		star_mesh.material = star_mat
		for _i in range(70):
			var ang: float = rng.randf_range(0.0, TAU)
			var elev: float = rng.randf_range(0.18, 0.95)
			var r: float = 920.0
			var sm := MeshInstance3D.new()
			sm.mesh = star_mesh
			sm.position = Vector3(cos(ang) * cos(elev) * r, sin(elev) * r + 40.0, sin(ang) * cos(elev) * r)
			add_child(sm)
	else:
		# Glowing Sun Disk in the directional sun azimuth
		var sun_col: Color = Color(str(env_cfg.get("sun_color", "#ffd4a3")))
		var sun_mat := StandardMaterial3D.new()
		sun_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sun_mat.albedo_color = sun_col.lerp(Color.WHITE, 0.45)
		var sun_m := SphereMesh.new()
		sun_m.radius = 48.0 if biome == "coastal" else 34.0
		sun_m.height = sun_m.radius * 2.0
		sun_m.material = sun_mat
		var sun_inst := MeshInstance3D.new()
		sun_inst.name = "SunDisk"
		sun_inst.mesh = sun_m
		var sun_rot: Array = env_cfg.get("sun_rotation_deg", [-28, 40, 0])
		var pitch_rad: float = deg_to_rad(absf(float(sun_rot[0])))
		var yaw_rad: float = deg_to_rad(float(sun_rot[1]))
		var sun_dist: float = 960.0
		sun_inst.position = Vector3(
			sin(yaw_rad) * cos(pitch_rad) * sun_dist,
			sin(pitch_rad) * sun_dist + 45.0,
			cos(yaw_rad) * cos(pitch_rad) * sun_dist
		)
		add_child(sun_inst)

		# Stylized drifting high-altitude clouds
		var cloud_mat := StandardMaterial3D.new()
		cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cloud_mat.albedo_color = Color(1.0, 0.94, 0.88, 0.72) if biome == "coastal" else Color(0.96, 0.97, 1.0, 0.78)
		cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		for _c in range(22):
			var c_ang: float = rng.randf_range(0.0, TAU)
			var c_rad: float = rng.randf_range(340.0, 820.0)
			var c_y: float = rng.randf_range(135.0, 230.0)
			var cluster := Node3D.new()
			cluster.position = Vector3(cos(c_ang) * c_rad, c_y, sin(c_ang) * c_rad)
			cluster.rotation.y = rng.randf_range(0.0, TAU)
			for p_idx in range(3):
				var bm := BoxMesh.new()
				bm.size = Vector3(rng.randf_range(34.0, 68.0), rng.randf_range(8.0, 15.0), rng.randf_range(20.0, 36.0))
				bm.material = cloud_mat
				var cmi := MeshInstance3D.new()
				cmi.mesh = bm
				cmi.position = Vector3((float(p_idx) - 1.0) * 24.0, rng.randf_range(-3.0, 4.0), rng.randf_range(-8.0, 8.0))
				cluster.add_child(cmi)
			add_child(cluster)


func _build_corner_chevrons() -> void:
	# Automatically places high-contrast chevron arrow signs along the outside of sharp turns!
	var chev_mat := StandardMaterial3D.new()
	var tex := _load_tex(str(track_data.get("chevron_texture", "res://assets/textures/chevron_sign.png")))
	chev_mat.albedo_texture = tex
	chev_mat.emission_enabled = true
	chev_mat.emission_texture = tex
	chev_mat.emission_energy_multiplier = 0.75
	chev_mat.roughness = 0.35

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.22, 0.24, 0.30)

	var n := spline.get_sample_count()
	var cooldown := 0
	for i in range(n):
		if cooldown > 0:
			cooldown -= 1
			continue
		var s := spline.samples[i]
		var curv := float(s["curvature"])
		if absf(curv) < 0.014:
			continue

		# Outside of turn: if turning right (curv > 0), outside is left (-1)
		var outside_side := -1.0 if curv > 0.0 else 1.0
		var pos: Vector3 = s["pos"]
		var right: Vector3 = s["right"]
		var up: Vector3 = s["up"]
		var fwd: Vector3 = s["forward"]
		var offset := float(s["half_width"]) + CURB_WIDTH + SHOULDER_EXTRA + 0.8

		var sign_root := Node3D.new()
		sign_root.position = pos + right * (outside_side * offset)
		var facing := (-fwd + (-right * outside_side) * 0.35).normalized()
		add_child(sign_root)
		sign_root.look_at(sign_root.position + facing, up)

		var board := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.4, 1.5, 0.16)
		bm.material = chev_mat
		board.mesh = bm
		board.position = Vector3(0.0, 2.2, 0.0)
		# Flip X if pointing left so chevron arrows always point into the turn!
		if curv < 0.0:
			board.scale.x = -1.0
		sign_root.add_child(board)

		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.22, 2.0, 0.22)
		pm.material = post_mat
		post.mesh = pm
		post.position = Vector3(0.0, 0.9, 0.0)
		sign_root.add_child(post)

		cooldown = 5


func _build_biome_scenery() -> void:
	var biome := str(track_data.get("biome", "coastal"))
	var env_cfg: Dictionary = track_data.get("environment", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(track_data.get("id", "track"))) + 1337

	# Grandstands on Start/Finish straight
	var gs_scene := _load_model("res://assets/models/prop_grandstand.glb")
	if gs_scene != null:
		for dist_off: float in [-28.0, 12.0]:
			var f := spline.sample_at_distance(fposmod(dist_off, spline.total_length))
			for side: float in [-1.0, 1.0]:
				var pos: Vector3 = f["pos"] + (f["right"] as Vector3) * (side * (float(f["half_width"]) + 11.5))
				var gs := gs_scene.instantiate() as Node3D
				gs.position = pos
				add_child(gs)
				var look_target: Vector3 = f["pos"]
				look_target.y = pos.y
				gs.look_at(look_target, Vector3.UP)
				gs.rotate_y(PI)

	# Load biome prop scenes
	var palm := _load_model("res://assets/models/prop_palm_tree.glb")
	var pine := _load_model("res://assets/models/prop_pine_tree.glb")
	var cactus := _load_model("res://assets/models/prop_cactus.glb")
	var rock := _load_model("res://assets/models/prop_rock_mesa.glb")
	var villa := _load_model("res://assets/models/prop_villa.glb")
	var chalet := _load_model("res://assets/models/prop_chalet.glb")
	var tower := _load_model("res://assets/models/prop_skyscraper.glb")
	var arch := _load_model("res://assets/models/prop_neon_arch.glb")
	var lamp := _load_model("res://assets/models/prop_streetlamp.glb")
	var boat := _load_model("res://assets/models/prop_sailboat.glb")
	var sakura_tree := _load_model("res://assets/models/prop_sakura_tree.glb")
	var torii := _load_model("res://assets/models/prop_torii_gate.glb")
	var lighthouse := _load_model("res://assets/models/prop_lighthouse.glb")
	var volcano_spire := _load_model("res://assets/models/prop_volcano_spire.glb")
	var lava_arch := _load_model("res://assets/models/prop_lava_arch.glb")

	var rock_color := Color(str(env_cfg.get("rock_color", "#8a7a6a")))
	var n := spline.get_sample_count()

	# Neon Metro & Volcano Caldera Overhead Highway Arches
	if biome == "neon":
		if arch != null:
			for i in range(18, n - 12, 34):
				var f := spline.samples[i]
				var a_inst := arch.instantiate() as Node3D
				a_inst.transform = _frame_transform(f)
				var sx := (float(f["width"]) + 5.0) / 19.0
				a_inst.scale = Vector3(sx, 1.0, 1.0)
				add_child(a_inst)
		if lamp != null:
			for i in range(6, n, 10):
				var f := spline.samples[i]
				for side: float in [-1.0, 1.0]:
					var l_inst := lamp.instantiate() as Node3D
					var p: Vector3 = f["pos"] + (f["right"] as Vector3) * (side * (float(f["half_width"]) + 4.4))
					l_inst.position = p
					add_child(l_inst)
					l_inst.look_at(p + (f["forward"] as Vector3), Vector3.UP)
					if side > 0.0:
						l_inst.rotate_y(PI)
	elif biome == "volcano" and lava_arch != null:
		for i in range(22, n - 14, 42):
			var f := spline.samples[i]
			var la_inst := lava_arch.instantiate() as Node3D
			la_inst.transform = _frame_transform(f)
			var sx := (float(f["width"]) + 6.0) / 22.0
			la_inst.scale = Vector3(sx, 1.05, 1.05)
			add_child(la_inst)

	# Trackside biome props along spline (always verified outside road clearance!)
	var step := 6 if biome != "neon" else 8
	for i in range(10, n - 8, step):
		var s := spline.samples[i]
		var sp: Vector3 = s["pos"]
		var sr: Vector3 = s["right"]
		var hw := float(s["half_width"])

		for side: float in [-1.0, 1.0]:
			var extra_dist := rng.randf_range(7.5, 28.0)
			var world_p: Vector3 = sp + sr * (side * (hw + extra_dist))
			world_p.y = sp.y - rng.randf_range(0.4, 2.2)

			# Guarantee ZERO intrusion onto any other track segment
			if spline.get_min_distance_to_centerline_xz(Vector2(world_p.x, world_p.z)) < hw + 6.8:
				continue

			var roll := rng.randf()
			var chosen: PackedScene = null
			var prop_scale := rng.randf_range(0.85, 1.35)
			var is_rock := false

			match biome:
				"coastal":
					if roll < 0.52:
						chosen = palm
					elif roll < 0.78:
						chosen = rock
						is_rock = true
						prop_scale = rng.randf_range(1.1, 2.2)
					elif extra_dist > 14.0:
						chosen = villa
						prop_scale = rng.randf_range(1.0, 1.45)
				"alpine":
					if roll < 0.64:
						chosen = pine
						prop_scale = rng.randf_range(0.95, 1.65)
					elif roll < 0.85:
						chosen = rock
						is_rock = true
						prop_scale = rng.randf_range(1.2, 2.4)
					elif extra_dist > 14.0:
						chosen = chalet
						prop_scale = rng.randf_range(1.0, 1.35)
				"canyon":
					if roll < 0.45:
						chosen = cactus
						prop_scale = rng.randf_range(0.9, 1.5)
					else:
						chosen = rock
						is_rock = true
						prop_scale = rng.randf_range(1.5, 3.8)
				"neon":
					if extra_dist > 13.0 and roll < 0.85:
						chosen = tower
						prop_scale = rng.randf_range(0.9, 1.9)
						world_p.y = -4.0
				"sakura":
					if roll < 0.62:
						chosen = sakura_tree
						prop_scale = rng.randf_range(0.95, 1.55)
					elif roll < 0.78 and extra_dist > 11.0:
						chosen = torii
						prop_scale = rng.randf_range(0.9, 1.25)
					elif roll < 0.88 and extra_dist > 17.0:
						chosen = lighthouse
						prop_scale = rng.randf_range(0.85, 1.15)
					else:
						chosen = rock
						is_rock = true
						prop_scale = rng.randf_range(1.0, 1.9)
				"volcano":
					if roll < 0.74:
						chosen = volcano_spire
						prop_scale = rng.randf_range(0.9, 1.85)
					else:
						chosen = rock
						is_rock = true
						prop_scale = rng.randf_range(1.4, 2.8)

			if chosen != null:
				var inst := chosen.instantiate() as Node3D
				inst.position = world_p
				inst.rotation.y = rng.randf_range(0.0, TAU)
				if chosen == tower:
					inst.scale = Vector3(prop_scale, rng.randf_range(0.8, 2.2), prop_scale)
				else:
					inst.scale = Vector3.ONE * prop_scale
				if is_rock:
					_tint_meshes(inst, rock_color)
				add_child(inst)

	# Coastal & Sakura sailboats and iconic water Torii gates out on the bay
	if (biome == "coastal" or biome == "sakura") and boat != null:
		var ocean_y := float(env_cfg.get("ocean_level", -7.5))
		var ocean_dir: float = -1.0 if mirror_mode else 1.0
		for b_idx in range(10):
			var bx := (spline.bounds_min.x - rng.randf_range(80.0, 300.0)) if mirror_mode else (spline.bounds_max.x + rng.randf_range(80.0, 300.0))
			var bz := rng.randf_range(spline.bounds_min.y - 120.0, spline.bounds_max.y + 120.0)
			if biome == "sakura" and b_idx < 3 and torii != null:
				var wt := torii.instantiate() as Node3D
				wt.position = Vector3(bx - ocean_dir * 35.0, ocean_y - 0.5, bz)
				wt.rotation.y = rng.randf_range(0.0, TAU)
				wt.scale = Vector3.ONE * rng.randf_range(1.6, 2.3)
				add_child(wt)
			else:
				var b_inst := boat.instantiate() as Node3D
				b_inst.position = Vector3(bx, ocean_y, bz)
				b_inst.rotation.y = rng.randf_range(0.0, TAU)
				b_inst.scale = Vector3.ONE * rng.randf_range(1.2, 1.9)
				add_child(b_inst)


func _build_weather_particles() -> void:
	_weather_anchor = Node3D.new()
	_weather_anchor.name = "WeatherParticlesAnchor"
	add_child(_weather_anchor)

	var biome: String = str(track_data.get("biome", "coastal"))

	# Weather emitter (Rain or Snow)
	if weather_mode == "rain":
		_weather_anchor.add_child(_make_ambient_emitter(
			"res://assets/textures/particle_rain.png",
			140,
			0.75,
			Vector3(36.0, 14.0, 36.0),
			Vector3(0.0, -34.0, 0.0),
			Vector3(0.0, 12.0, 0.0),
			Vector2(0.14, 1.1),
			Color(0.82, 0.92, 1.0, 0.72),
			false
		))
	elif weather_mode == "snow":
		_weather_anchor.add_child(_make_ambient_emitter(
			"res://assets/textures/particle_snow.png",
			120,
			2.6,
			Vector3(40.0, 16.0, 40.0),
			Vector3(1.5, -5.5, 1.0),
			Vector3(0.0, 11.0, 0.0),
			Vector2(0.28, 0.28),
			Color(0.95, 0.98, 1.0, 0.85),
			false
		))

	# Signature biome ambient particles (floating cherry blossoms on Sakura Harbor, rising embers on Volcano Caldera!)
	if biome == "sakura":
		_weather_anchor.add_child(_make_ambient_emitter(
			"res://assets/textures/particle_petal.png",
			85,
			3.4,
			Vector3(44.0, 12.0, 44.0),
			Vector3(2.4, -2.1, 1.2),
			Vector3(0.0, 8.0, 0.0),
			Vector2(0.32, 0.22),
			Color(1.0, 0.74, 0.88, 0.92),
			false
		))
	elif biome == "volcano":
		_weather_anchor.add_child(_make_ambient_emitter(
			"res://assets/textures/particle_spark.png",
			90,
			2.2,
			Vector3(44.0, 10.0, 44.0),
			Vector3(0.8, 4.2, -0.6),
			Vector3(0.0, 2.0, 0.0),
			Vector2(0.30, 0.30),
			Color(1.0, 0.52, 0.14, 0.95),
			true
		))


func _make_ambient_emitter(
	tex_path: String,
	amount: int,
	lifetime: float,
	box_extents: Vector3,
	grav: Vector3,
	offset: Vector3,
	quad_size: Vector2,
	col: Color,
	additive: bool
) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = offset
	p.amount = amount
	p.lifetime = lifetime
	p.preprocess = lifetime * 0.5
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box_extents
	p.gravity = grav
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 2.0
	p.direction = grav.normalized()
	p.spread = 18.0
	p.color = col

	var qm := QuadMesh.new()
	qm.size = quad_size
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = col
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var tex := _load_tex(tex_path)
	if tex != null:
		mat.albedo_texture = tex
	qm.material = mat
	p.mesh = qm
	return p


func _frame_transform(f: Dictionary) -> Transform3D:
	var pos: Vector3 = f["pos"]
	var fwd: Vector3 = f["forward"]
	var right: Vector3 = f["right"]
	var up: Vector3 = f["up"]
	var basis := Basis(right, up, -fwd).orthonormalized()
	return Transform3D(basis, pos)


func _add_quad_st(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	n0: Vector3,
	n1: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2
) -> void:
	# Godot 4 SurfaceTool uses CLOCKWISE front-face winding!
	# For p0=bottom-left, p1=bottom-right, p2=top-right, p3=top-left viewed from +normal:
	# CW triangles are (p0, p3, p2) and (p0, p2, p1).
	st.set_normal(n0); st.set_uv(uv0); st.add_vertex(p0)
	st.set_normal(n1); st.set_uv(uv3); st.add_vertex(p3)
	st.set_normal(n1); st.set_uv(uv2); st.add_vertex(p2)

	st.set_normal(n0); st.set_uv(uv0); st.add_vertex(p0)
	st.set_normal(n1); st.set_uv(uv2); st.add_vertex(p2)
	st.set_normal(n0); st.set_uv(uv1); st.add_vertex(p1)


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _load_model(path: String) -> PackedScene:
	if ResourceLoader.exists(path):
		return load(path) as PackedScene
	return null


func _tint_meshes(node: Node, col: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.88
		mi.material_override = m
	for c in node.get_children():
		_tint_meshes(c, col)
