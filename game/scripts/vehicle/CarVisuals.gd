class_name CarVisuals
extends Node3D
## 3D Vehicle Visual Rig:
## Loads handcrafted .glb chassis + 4 steering/spinning wheels, swaps paint liveries,
## drives suspension pitch/roll, brake lights, headlights, drift smoke, tiered sparks,
## nitro exhaust flames, and pooled road tire skidmarks.

var chassis_pivot: Node3D
var car_model: Node3D
var wheel_pivots: Array[Node3D] = [] # [FL, FR, RL, RR]
var wheel_meshes: Array[Node3D] = []

var _taillight_mat: StandardMaterial3D
var _smoke_left: CPUParticles3D
var _smoke_right: CPUParticles3D
var _sparks_emitter: CPUParticles3D
var _flame_left: CPUParticles3D
var _flame_right: CPUParticles3D
var _spray_left: CPUParticles3D
var _spray_right: CPUParticles3D
var _confetti_burst: CPUParticles3D
var _headlight_spot: SpotLight3D
var _shadow_quad: MeshInstance3D
var _underglow_quad: MeshInstance3D
var _nameplate: Label3D
var _backfire_timer: float = 0.0
var _showroom_rev: bool = false
var _wet_weather: bool = false

# Pooled road skidmark quads (attached to world/parent scene)
var _skid_container: Node3D
var _skid_pool: Array[MeshInstance3D] = []
var _skid_cursor: int = 0
var _skid_timer: float = 0.0
var _is_ghost: bool = false


func setup(car_data: Dictionary, livery_index: int = 0, is_ghost: bool = false, is_night: bool = false) -> void:
	_is_ghost = is_ghost
	for child in get_children():
		child.queue_free()
	wheel_pivots.clear()
	wheel_meshes.clear()
	_taillight_mat = null

	chassis_pivot = Node3D.new()
	chassis_pivot.name = "ChassisPivot"
	add_child(chassis_pivot)

	var model_path := str(car_data.get("model", "res://assets/models/car_solaris_gt.glb"))
	if ResourceLoader.exists(model_path):
		var scene := load(model_path) as PackedScene
		if scene != null:
			car_model = scene.instantiate() as Node3D
			chassis_pivot.add_child(car_model)
			if is_ghost:
				_apply_ghost_material(car_model)
			else:
				var liv := DataManager.get_car_livery(str(car_data.get("id", "solaris_gt")), livery_index)
				_apply_livery(car_model, Color(str(liv.get("primary", "#dc1f29"))), Color(str(liv.get("accent", "#ffffff"))))

	# Instantiate 4 separate steering/spinning 3D racing wheels
	var wheel_scene: PackedScene = null
	if ResourceLoader.exists("res://assets/models/wheel_sport.glb"):
		wheel_scene = load("res://assets/models/wheel_sport.glb") as PackedScene

	var w_positions: Array = car_data.get("wheel_positions", [
		[-0.92, 0.34, -1.32],
		[0.92, 0.34, -1.32],
		[-0.94, 0.34, 1.30],
		[0.94, 0.34, 1.30],
	])
	for i in range(4):
		var pivot := Node3D.new()
		pivot.name = "WheelPivot_%d" % i
		var wp: Array = w_positions[i]
		pivot.position = Vector3(float(wp[0]), float(wp[1]), float(wp[2]))
		add_child(pivot)
		wheel_pivots.append(pivot)

		var w_spin := Node3D.new()
		w_spin.name = "WheelSpin_%d" % i
		pivot.add_child(w_spin)
		if wheel_scene != null:
			var wm := wheel_scene.instantiate() as Node3D
			if i == 0 or i == 2:
				wm.rotation.y = PI
			if is_ghost:
				_apply_ghost_material(wm)
			w_spin.add_child(wm)
		wheel_meshes.append(w_spin)

	if not is_ghost:
		_setup_contact_shadow(is_night)
		_setup_particles()
		if is_night:
			_headlight_spot = SpotLight3D.new()
			_headlight_spot.light_color = Color(1.0, 0.96, 0.86)
			_headlight_spot.light_energy = 6.2
			_headlight_spot.spot_range = 82.0
			_headlight_spot.spot_angle = 46.0
			_headlight_spot.position = Vector3(0.0, 0.65, -2.0)
			chassis_pivot.add_child(_headlight_spot)


func _setup_contact_shadow(is_night: bool) -> void:
	var sh_mat := StandardMaterial3D.new()
	if ResourceLoader.exists("res://assets/textures/car_shadow.png"):
		sh_mat.albedo_texture = load("res://assets/textures/car_shadow.png") as Texture2D
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh_mat.albedo_color = Color(0.04, 0.05, 0.09, 0.85)
	sh_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sh_mat.render_priority = -1

	var sh_mesh := PlaneMesh.new()
	sh_mesh.size = Vector2(2.65, 5.10)
	sh_mesh.material = sh_mat

	_shadow_quad = MeshInstance3D.new()
	_shadow_quad.name = "ContactShadow"
	_shadow_quad.mesh = sh_mesh
	_shadow_quad.position = Vector3(0.0, 0.045, 0.02)
	add_child(_shadow_quad)

	if is_night:
		var ug_mat := StandardMaterial3D.new()
		if ResourceLoader.exists("res://assets/textures/car_shadow.png"):
			ug_mat.albedo_texture = load("res://assets/textures/car_shadow.png") as Texture2D
		ug_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ug_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		ug_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ug_mat.albedo_color = Color(0.0, 0.82, 1.0, 0.34)
		ug_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

		var ug_mesh := PlaneMesh.new()
		ug_mesh.size = Vector2(2.95, 5.35)
		ug_mesh.material = ug_mat

		_underglow_quad = MeshInstance3D.new()
		_underglow_quad.name = "NeonUnderglow"
		_underglow_quad.mesh = ug_mesh
		_underglow_quad.position = Vector3(0.0, 0.055, 0.0)
		add_child(_underglow_quad)


func setup_nameplate(label_text: String, is_human_online: bool = false) -> void:
	if _nameplate != null and is_instance_valid(_nameplate):
		_nameplate.queue_free()
	_nameplate = Label3D.new()
	_nameplate.name = "Nameplate"
	_nameplate.text = label_text
	_nameplate.position = Vector3(0.0, 2.25, 0.0)
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.no_depth_test = false
	_nameplate.fixed_size = false
	_nameplate.pixel_size = 0.0085
	_nameplate.font_size = 38 if is_human_online else 30
	_nameplate.outline_size = 10
	_nameplate.modulate = Color(0.15, 0.95, 1.0, 0.96) if is_human_online else Color(0.92, 0.94, 0.98, 0.80)
	_nameplate.outline_modulate = Color(0.04, 0.06, 0.11, 0.95)
	add_child(_nameplate)


func trigger_backfire() -> void:
	_backfire_timer = 0.14


func set_showroom_rev(active: bool) -> void:
	_showroom_rev = active
	if _flame_left != null:
		_flame_left.emitting = active
	if _flame_right != null:
		_flame_right.emitting = active


func setup_skidmark_pool(world_parent: Node3D) -> void:
	if _is_ghost or world_parent == null:
		return
	_skid_container = Node3D.new()
	_skid_container.name = "SkidMarks"
	world_parent.add_child(_skid_container)

	var mat := StandardMaterial3D.new()
	if ResourceLoader.exists("res://assets/textures/skidmark.png"):
		mat.albedo_texture = load("res://assets/textures/skidmark.png")
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.08, 0.08, 0.10, 0.65)
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var quad := PlaneMesh.new()
	quad.size = Vector2(0.36, 1.35)
	quad.material = mat

	_skid_pool.clear()
	for i in range(64):
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.visible = false
		_skid_container.add_child(mi)
		_skid_pool.append(mi)


func update_from_physics(phys: CarPhysics, dt: float) -> void:
	if chassis_pivot == null:
		return

	# Suspension body pitch, roll & subtle cinematic drift flair
	var drift_visual_yaw := clampf(-phys.slip_angle * 0.22, -0.18, 0.18) if phys.is_drifting else 0.0
	chassis_pivot.rotation = Vector3(phys.body_pitch, drift_visual_yaw, phys.body_roll)

	# Spin all 4 wheels & steer front 2 wheels
	for i in range(mini(4, wheel_pivots.size())):
		if i < 2:
			wheel_pivots[i].rotation.y = -phys.steer_angle
		wheel_meshes[i].rotation.x = -phys.wheel_spin

	if _is_ghost:
		return

	# Brake light emission boost
	if _taillight_mat != null:
		_taillight_mat.emission_energy_multiplier = 4.2 if phys.is_braking else 1.2

	# Drift smoke & off-road dust
	var emit_smoke := (phys.is_drifting and phys.speed_mps > 12.0) or (phys.is_offroad and phys.speed_mps > 14.0)
	if _smoke_left != null:
		_smoke_left.emitting = emit_smoke
		_smoke_right.emitting = emit_smoke

	# Tiered Drift Sparks (Cyan -> Amber -> Magenta)
	if _sparks_emitter != null:
		var emit_sparks := phys.is_drifting and phys.drift_tier >= 1
		_sparks_emitter.emitting = emit_sparks
		if emit_sparks:
			var pal := SaveManager.get_hud_palette()
			match phys.drift_tier:
				1:
					_sparks_emitter.color = pal["drift1"]
				2:
					_sparks_emitter.color = pal["drift2"]
				_:
					_sparks_emitter.color = pal["drift3"]

	# Nitro, Mini-Turbo & Gear-Shift Backfire Exhaust Flames
	if _backfire_timer > 0.0:
		_backfire_timer = maxf(0.0, _backfire_timer - dt)
	var emit_flame := phys.nitro_active or phys.mini_turbo_timer > 0.0 or _backfire_timer > 0.0 or _showroom_rev
	if _flame_left != null:
		_flame_left.emitting = emit_flame
		_flame_right.emitting = emit_flame

	# Wet / Snowy Tire Spray Mist at racing speed
	var emit_spray: bool = _wet_weather and phys.speed_mps > 18.0
	if _spray_left != null:
		_spray_left.emitting = emit_spray
		_spray_right.emitting = emit_spray

	# Drop road skidmarks while drifting
	if phys.is_drifting and phys.speed_mps > 14.0 and not _skid_pool.is_empty():
		_skid_timer += dt
		if _skid_timer >= 0.045:
			_skid_timer = 0.0
			_stamp_skidmarks(phys)


func _stamp_skidmarks(phys: CarPhysics) -> void:
	var xf := global_transform
	var up := phys.surface_up.normalized()
	for idx in [2, 3]:
		if idx >= wheel_pivots.size():
			continue
		var wp := xf * wheel_pivots[idx].position
		wp -= up * 0.29
		var mi := _skid_pool[_skid_cursor]
		_skid_cursor = (_skid_cursor + 1) % _skid_pool.size()
		mi.visible = true
		mi.global_transform = Transform3D(xf.basis, wp)


func _setup_particles() -> void:
	var smoke_tex: Texture2D = load("res://assets/textures/particle_smoke.png") as Texture2D if ResourceLoader.exists("res://assets/textures/particle_smoke.png") else null
	var spark_tex: Texture2D = load("res://assets/textures/particle_spark.png") as Texture2D if ResourceLoader.exists("res://assets/textures/particle_spark.png") else null
	var flame_tex: Texture2D = load("res://assets/textures/particle_flame.png") as Texture2D if ResourceLoader.exists("res://assets/textures/particle_flame.png") else null

	_smoke_left = _make_particle_emitter(smoke_tex, Color(0.86, 0.88, 0.92, 0.58), 0.72, 18, 0.45, Vector3(0, 0.4, 2.2), 2.5, false)
	_smoke_left.position = Vector3(-0.88, 0.14, 1.45)
	chassis_pivot.add_child(_smoke_left)

	_smoke_right = _make_particle_emitter(smoke_tex, Color(0.86, 0.88, 0.92, 0.58), 0.72, 18, 0.45, Vector3(0, 0.4, 2.2), 2.5, false)
	_smoke_right.position = Vector3(0.88, 0.14, 1.45)
	chassis_pivot.add_child(_smoke_right)

	_sparks_emitter = _make_particle_emitter(spark_tex, Color(0.0, 0.92, 1.0, 1.0), 0.42, 26, 0.30, Vector3(0, 1.4, 4.5), 5.5, true)
	_sparks_emitter.position = Vector3(0.0, 0.22, 1.85)
	_sparks_emitter.spread = 38.0
	chassis_pivot.add_child(_sparks_emitter)

	_flame_left = _make_particle_emitter(flame_tex, Color(0.25, 0.88, 1.0, 0.95), 0.52, 22, 0.16, Vector3(0, 0.0, 5.5), 5.0, true)
	_flame_left.position = Vector3(-0.42, 0.27, 2.28)
	chassis_pivot.add_child(_flame_left)

	_flame_right = _make_particle_emitter(flame_tex, Color(0.25, 0.88, 1.0, 0.95), 0.52, 22, 0.16, Vector3(0, 0.0, 5.5), 5.0, true)
	_flame_right.position = Vector3(0.42, 0.27, 2.28)
	chassis_pivot.add_child(_flame_right)

	# Wet/Snowy rear tire spray emitters
	_spray_left = _make_particle_emitter(smoke_tex, Color(0.76, 0.88, 1.0, 0.44), 0.65, 16, 0.36, Vector3(-0.15, 0.7, 3.2), 4.0, false)
	_spray_left.position = Vector3(-0.90, 0.18, 1.55)
	chassis_pivot.add_child(_spray_left)

	_spray_right = _make_particle_emitter(smoke_tex, Color(0.76, 0.88, 1.0, 0.44), 0.65, 16, 0.36, Vector3(0.15, 0.7, 3.2), 4.0, false)
	_spray_right.position = Vector3(0.90, 0.18, 1.55)
	chassis_pivot.add_child(_spray_right)

	# Victory Finish-Line Confetti Fountain
	var conf_tex: Texture2D = load("res://assets/textures/particle_confetti.png") as Texture2D if ResourceLoader.exists("res://assets/textures/particle_confetti.png") else null
	_confetti_burst = CPUParticles3D.new()
	_confetti_burst.position = Vector3(0.0, 1.4, 0.0)
	_confetti_burst.emitting = false
	_confetti_burst.one_shot = true
	_confetti_burst.explosiveness = 0.85
	_confetti_burst.amount = 70
	_confetti_burst.lifetime = 2.6
	_confetti_burst.local_coords = false
	_confetti_burst.direction = Vector3(0.0, 1.0, 0.0)
	_confetti_burst.spread = 58.0
	_confetti_burst.initial_velocity_min = 7.0
	_confetti_burst.initial_velocity_max = 14.5
	_confetti_burst.gravity = Vector3(0.0, -7.5, 0.0)
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.82, 0.15))
	grad.add_point(0.33, Color(0.15, 0.92, 1.0))
	grad.add_point(0.66, Color(1.0, 0.25, 0.58))
	grad.set_color(grad.get_point_count() - 1, Color(0.35, 1.0, 0.48))
	_confetti_burst.color_initial_ramp = grad
	var cqm := QuadMesh.new()
	cqm.size = Vector2(0.26, 0.16)
	var cmat := StandardMaterial3D.new()
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	cmat.vertex_color_use_as_albedo = true
	if conf_tex != null:
		cmat.albedo_texture = conf_tex
	cqm.material = cmat
	_confetti_burst.mesh = cqm
	chassis_pivot.add_child(_confetti_burst)


func set_weather(weather: String) -> void:
	_wet_weather = (weather == "rain" or weather == "snow")


func trigger_victory_confetti() -> void:
	if _confetti_burst != null:
		_confetti_burst.restart()
		_confetti_burst.emitting = true


func _make_particle_emitter(
	tex: Texture2D,
	col: Color,
	quad_size: float,
	amount: int,
	lifetime: float,
	dir: Vector3,
	vel: float,
	additive: bool
) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.direction = dir.normalized()
	p.spread = 22.0
	p.initial_velocity_min = vel * 0.7
	p.initial_velocity_max = vel * 1.25
	p.gravity = Vector3(0.0, 1.2 if not additive else -1.5, 0.0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.45
	p.color = col

	var qm := QuadMesh.new()
	qm.size = Vector2(quad_size, quad_size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if tex != null:
		mat.albedo_texture = tex
	qm.material = mat
	p.mesh = qm
	return p


func _load_material_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _apply_livery(node: Node, primary: Color, accent: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var nm := mi.name
		if nm.begins_with("PaintBody"):
			var pm := StandardMaterial3D.new()
			pm.albedo_color = primary
			pm.metallic = 0.68
			pm.roughness = 0.24
			pm.clearcoat_enabled = true
			pm.clearcoat = 0.48
			pm.clearcoat_roughness = 0.16
			var paint_normal := _load_material_texture("res://assets/textures/car_paint_normal.png")
			if paint_normal != null:
				pm.normal_enabled = true
				pm.normal_texture = paint_normal
				pm.normal_scale = 0.18
			pm.roughness_texture = _load_material_texture("res://assets/textures/car_paint_roughness.png")
			mi.material_override = pm
		elif nm.begins_with("PaintAccent"):
			var am := StandardMaterial3D.new()
			am.albedo_color = accent
			am.metallic = 0.36
			am.roughness = 0.28
			am.clearcoat_enabled = true
			am.clearcoat = 0.24
			var accent_normal := _load_material_texture(
				"res://assets/textures/car_paint_normal.png"
			)
			if accent_normal != null:
				am.normal_enabled = true
				am.normal_texture = accent_normal
				am.normal_scale = 0.12
			am.roughness_texture = _load_material_texture(
				"res://assets/textures/car_paint_roughness.png"
			)
			mi.material_override = am
		elif nm.begins_with("Taillight"):
			_taillight_mat = StandardMaterial3D.new()
			_taillight_mat.albedo_color = Color(0.95, 0.08, 0.10)
			_taillight_mat.emission_enabled = true
			_taillight_mat.emission = Color(1.0, 0.10, 0.10)
			_taillight_mat.emission_energy_multiplier = 1.2
			mi.material_override = _taillight_mat
	for c in node.get_children():
		_apply_livery(c, primary, accent)


func _apply_ghost_material(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.18, 0.90, 1.0, 0.38)
		gm.emission_enabled = true
		gm.emission = Color(0.10, 0.85, 1.0)
		gm.emission_energy_multiplier = 1.1
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.roughness = 0.2
		mi.material_override = gm
	for c in node.get_children():
		_apply_ghost_material(c)
