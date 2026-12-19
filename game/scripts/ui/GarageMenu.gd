class_name GarageMenu
extends Node3D
## 3D Rotating Showroom Garage: Inspect the full vehicle roster on a lit turntable pedestal,
## compare real vehicle stat bars, switch paint liveries live, and unlock cars with Career Credits.

var _turntable: Node3D
var _car_visuals: CarVisuals
var _cars: Array[Dictionary] = []
var _current_idx: int = 0
var _dragging: bool = false
var _manual_yaw: float = 0.45

# UI references
var _credits_lbl: Label
var _car_name_lbl: Label
var _car_class_lbl: Label
var _car_desc_lbl: Label
var _stats_vbox: VBoxContainer
var _livery_hbox: HBoxContainer
var _upgrades_vbox: VBoxContainer
var _action_btn: Button
var _rev_btn: Button
var _status_lbl: Label
var _rev_timer: float = 0.0
var _rev_player: AudioStreamPlayer


func _ready() -> void:
	_cars = DataManager.get_all_cars()
	var sel_id := SaveManager.get_selected_car()
	for i in range(_cars.size()):
		if str(_cars[i]["id"]) == sel_id:
			_current_idx = i
			break

	_build_3d_showroom()
	_build_ui_overlay()
	_show_car(_current_idx)
	AudioManager.play_music("res://assets/audio/music/music_menu.wav")


func _build_3d_showroom() -> void:
	# Sleek dark moody showroom environment
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.06, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.65, 0.85)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.72
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.05
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.08
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	world_env.environment = env
	add_child(world_env)

	var showroom_probe := ReflectionProbe3D.new()
	showroom_probe.name = "ShowroomReflectionProbe"
	showroom_probe.size = Vector3(20.0, 10.0, 18.0)
	showroom_probe.update_mode = ReflectionProbe3D.UPDATE_ALWAYS
	showroom_probe.intensity = 0.72
	showroom_probe.position = Vector3(0.0, 3.5, 0.0)
	add_child(showroom_probe)

	# Key + Rim Lights
	var key_light := DirectionalLight3D.new()
	key_light.light_color = Color(1.0, 0.96, 0.90)
	key_light.light_energy = 1.65
	key_light.shadow_enabled = true
	key_light.directional_shadow_max_distance = 45.0
	key_light.rotation_degrees = Vector3(-42.0, 38.0, 0.0)
	add_child(key_light)

	var rim_light := OmniLight3D.new()
	rim_light.light_color = Color(0.0, 0.85, 1.0)
	rim_light.light_energy = 4.0
	rim_light.omni_range = 16.0
	rim_light.position = Vector3(-4.5, 3.2, -4.0)
	add_child(rim_light)

	var warm_fill := OmniLight3D.new()
	warm_fill.light_color = Color(1.0, 0.35, 0.45)
	warm_fill.light_energy = 2.8
	warm_fill.omni_range = 14.0
	warm_fill.position = Vector3(5.0, 2.4, 3.5)
	add_child(warm_fill)

	# Showroom Floor
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(40.0, 40.0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.06, 0.08, 0.13)
	floor_mat.metallic = 0.38
	floor_mat.roughness = 0.32
	floor_mat.normal_enabled = true
	floor_mat.normal_texture = load("res://assets/textures/ground_normal.png") as Texture2D
	floor_mat.normal_scale = 0.08
	floor_mat.roughness_texture = load("res://assets/textures/ground_roughness.png") as Texture2D
	floor_mat.uv1_scale = Vector3(14.0, 14.0, 1.0)
	floor_mat.clearcoat_enabled = true
	floor_mat.clearcoat = 0.28
	floor_mesh.material = floor_mat
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = floor_mesh
	floor_mi.position = Vector3(0.0, -0.22, 0.0)
	add_child(floor_mi)
	_build_showroom_backdrop()

	# Glowing Metallic Turntable Pedestal
	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	add_child(_turntable)

	var ped := CylinderMesh.new()
	ped.top_radius = 3.2
	ped.bottom_radius = 3.5
	ped.height = 0.22
	var ped_mat := StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.14, 0.16, 0.24)
	ped_mat.metallic = 0.72
	ped_mat.roughness = 0.22
	ped.material = ped_mat
	var ped_mi := MeshInstance3D.new()
	ped_mi.mesh = ped
	ped_mi.position = Vector3(0.0, -0.11, 0.0)
	_turntable.add_child(ped_mi)

	var ring := TorusMesh.new()
	ring.inner_radius = 3.22
	ring.outer_radius = 3.36
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.0, 0.90, 1.0)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.0, 0.90, 1.0)
	ring_mat.emission_energy_multiplier = 2.2
	ring.material = ring_mat
	var ring_mi := MeshInstance3D.new()
	ring_mi.mesh = ring
	ring_mi.position = Vector3(0.0, 0.01, 0.0)
	_turntable.add_child(ring_mi)

	_car_visuals = CarVisuals.new()
	_turntable.add_child(_car_visuals)

	# Showroom Camera framed slightly left so Right Info Panel never obscures car
	var cam := Camera3D.new()
	cam.fov = 44.0
	cam.position = Vector3(2.4, 2.05, 6.2)
	add_child(cam)
	cam.look_at(Vector3(1.1, 0.70, 0.0), Vector3.UP)
	cam.current = true


func _build_showroom_backdrop() -> void:
	# Layered metallic wall panels and emissive light bars make the car read clearly
	# against the dark showroom without filling the view with distracting scenery.
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.035, 0.045, 0.075)
	wall_mat.metallic = 0.58
	wall_mat.roughness = 0.36
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3(32.0, 11.0, 0.45)
	wall_mesh.material = wall_mat
	var wall := MeshInstance3D.new()
	wall.name = "ShowroomFeatureWall"
	wall.mesh = wall_mesh
	wall.position = Vector3(0.0, 4.8, -8.5)
	add_child(wall)

	var panel_mat := StandardMaterial3D.new()
	panel_mat.albedo_color = Color(0.075, 0.09, 0.14)
	panel_mat.metallic = 0.72
	panel_mat.roughness = 0.28
	for i in range(7):
		var panel_mesh := BoxMesh.new()
		panel_mesh.size = Vector3(3.4, 7.8, 0.08)
		panel_mesh.material = panel_mat
		var panel := MeshInstance3D.new()
		panel.mesh = panel_mesh
		panel.position = Vector3(-12.0 + float(i) * 4.0, 4.8, -8.20)
		add_child(panel)

	var cyan_mat := _make_showroom_emission(Color(0.0, 0.82, 1.0), 2.0)
	var rose_mat := _make_showroom_emission(Color(1.0, 0.22, 0.48), 1.45)
	for i in range(6):
		var strip_mesh := BoxMesh.new()
		strip_mesh.size = Vector3(0.055, 7.4, 0.10)
		strip_mesh.material = cyan_mat if i % 2 == 0 else rose_mat
		var strip := MeshInstance3D.new()
		strip.mesh = strip_mesh
		strip.position = Vector3(-10.0 + float(i) * 4.0, 4.8, -8.08)
		add_child(strip)

	# Subtle floor inlays frame the rotating platform like a studio display bay.
	for radius in [5.2, 6.0]:
		var inlay := TorusMesh.new()
		inlay.inner_radius = float(radius) - 0.018
		inlay.outer_radius = float(radius) + 0.018
		var inlay_mat := _make_showroom_emission(Color(0.0, 0.62, 0.82), 0.72)
		inlay.material = inlay_mat
		var inlay_mi := MeshInstance3D.new()
		inlay_mi.mesh = inlay
		inlay_mi.position = Vector3(0.0, -0.19, 0.0)
		add_child(inlay_mi)

	var ceiling_bar := MeshInstance3D.new()
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(15.0, 0.12, 0.28)
	bar_mesh.material = _make_showroom_emission(Color(0.52, 0.82, 1.0), 1.15)
	ceiling_bar.mesh = bar_mesh
	ceiling_bar.position = Vector3(0.0, 9.0, -2.4)
	add_child(ceiling_bar)


func _make_showroom_emission(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func _build_ui_overlay() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	# Top Bar
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 28
	top.offset_right = -28
	top.offset_top = 18
	top.offset_bottom = 68
	root.add_child(top)

	var back_btn := Button.new()
	back_btn.text = "< " + Localization.t("btn_back")
	UITheme.style_button(back_btn, false, UITheme.COL_BORDER)
	back_btn.pressed.connect(func(): GameState.goto_main_menu())
	top.add_child(back_btn)

	var title := Label.new()
	title.text = "   " + Localization.t("garage_title")
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)

	_credits_lbl = Label.new()
	_credits_lbl.add_theme_font_size_override("font_size", 20)
	_credits_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD)
	top.add_child(_credits_lbl)

	# Bottom-Left Prev / Next Car Switcher
	var available_size := root.get_viewport_rect().size
	var nav_row := HBoxContainer.new()
	nav_row.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	nav_row.offset_left = 24
	nav_row.offset_right = minf(446.0, maxf(340.0, available_size.x * 0.46))
	nav_row.offset_top = -84
	nav_row.offset_bottom = -28
	nav_row.add_theme_constant_override("separation", 16)
	root.add_child(nav_row)

	var prev_btn := Button.new()
	prev_btn.text = "◀  PREV"
	prev_btn.custom_minimum_size = Vector2(150, 48)
	UITheme.style_button(prev_btn, false, UITheme.COL_CYAN)
	prev_btn.pressed.connect(func(): _show_car(posmod(_current_idx - 1, _cars.size())))
	nav_row.add_child(prev_btn)

	var next_btn := Button.new()
	next_btn.text = "NEXT  ▶"
	next_btn.custom_minimum_size = Vector2(150, 48)
	UITheme.style_button(next_btn, false, UITheme.COL_CYAN)
	next_btn.pressed.connect(func(): _show_car(posmod(_current_idx + 1, _cars.size())))
	nav_row.add_child(next_btn)

	# Right Info & Customization Panel (Scrollable so Stats + Liveries + 4x3 Upgrades fit 720p & 4K cleanly!)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	var panel_width := minf(465.0, maxf(340.0, available_size.x * 0.37))
	var panel_height := minf(600.0, maxf(320.0, available_size.y - 100.0))
	panel.offset_left = -panel_width
	panel.offset_right = -24.0
	panel.offset_top = -panel_height * 0.5
	panel.offset_bottom = panel_height * 0.5
	panel.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_BG_PANEL, UITheme.COL_CYAN, 14, 2, 20, 16))
	root.add_child(panel)
	UITheme.animate_menu_in(panel, 0.30)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)

	_car_class_lbl = Label.new()
	_car_class_lbl.add_theme_font_size_override("font_size", 14)
	_car_class_lbl.add_theme_color_override("font_color", UITheme.COL_CYAN)
	vb.add_child(_car_class_lbl)

	_car_name_lbl = Label.new()
	_car_name_lbl.add_theme_font_size_override("font_size", 32)
	_car_name_lbl.add_theme_color_override("font_color", Color.WHITE)
	vb.add_child(_car_name_lbl)

	_car_desc_lbl = Label.new()
	_car_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_car_desc_lbl.add_theme_font_size_override("font_size", 14)
	_car_desc_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_DIM)
	vb.add_child(_car_desc_lbl)

	_stats_vbox = VBoxContainer.new()
	_stats_vbox.add_theme_constant_override("separation", 6)
	vb.add_child(_stats_vbox)

	var liv_title := Label.new()
	liv_title.text = Localization.t("garage_livery")
	liv_title.add_theme_font_size_override("font_size", 14)
	liv_title.add_theme_color_override("font_color", UITheme.COL_CYAN)
	vb.add_child(liv_title)

	_livery_hbox = HBoxContainer.new()
	_livery_hbox.add_theme_constant_override("separation", 10)
	vb.add_child(_livery_hbox)

	var upg_title := Label.new()
	upg_title.text = Localization.t("garage_tuning_title")
	upg_title.add_theme_font_size_override("font_size", 14)
	upg_title.add_theme_color_override("font_color", UITheme.COL_GOLD)
	vb.add_child(upg_title)

	_upgrades_vbox = VBoxContainer.new()
	_upgrades_vbox.add_theme_constant_override("separation", 5)
	vb.add_child(_upgrades_vbox)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.add_theme_color_override("font_color", UITheme.COL_ACCENT)
	vb.add_child(_status_lbl)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 10)
	vb.add_child(act_row)

	_rev_btn = Button.new()
	_rev_btn.text = "🔥 " + Localization.t("garage_rev_engine")
	_rev_btn.custom_minimum_size = Vector2(150, 50)
	_rev_btn.add_theme_font_size_override("font_size", 15)
	UITheme.style_button(_rev_btn, false, UITheme.COL_GOLD)
	_rev_btn.pressed.connect(_on_rev_engine)
	act_row.add_child(_rev_btn)

	_action_btn = Button.new()
	_action_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_btn.custom_minimum_size = Vector2(0, 50)
	_action_btn.add_theme_font_size_override("font_size", 19)
	_action_btn.pressed.connect(_on_action_pressed)
	act_row.add_child(_action_btn)

	_rev_player = AudioStreamPlayer.new()
	_rev_player.bus = "Engine"
	if ResourceLoader.exists("res://assets/audio/sfx/engine_loop.wav"):
		_rev_player.stream = load("res://assets/audio/sfx/engine_loop.wav") as AudioStream
	add_child(_rev_player)


func _show_car(index: int) -> void:
	if _cars.is_empty():
		return
	_current_idx = index
	var car := _cars[_current_idx]
	var cid := str(car["id"])
	var liv_idx := SaveManager.get_car_livery_index(cid)

	_car_visuals.setup(car, liv_idx, false, false)

	_credits_lbl.text = "%s: %d CR" % [Localization.t("credits_label"), SaveManager.get_credits()]
	_car_class_lbl.text = Localization.t(str(car.get("class_key", "class_gt")))
	_car_name_lbl.text = str(car.get("name", cid))
	_car_desc_lbl.text = Localization.t(str(car.get("desc_key", "")))
	_status_lbl.text = ""

	# Rebuild Stat Bars (reflects live performance upgrades!)
	for c in _stats_vbox.get_children():
		c.queue_free()
	var eff_car: Dictionary = SaveManager.get_effective_car_data(cid, false)
	var stats: Dictionary = eff_car.get("stats", car.get("stats", {}))
	var stat_defs := [
		["speed", "stat_speed", Color("#f43f5e")],
		["acceleration", "stat_accel", Color("#fb923c")],
		["handling", "stat_handling", Color("#22c55e")],
		["drift", "stat_drift", Color("#a855f7")],
		["nitro", "stat_nitro", Color("#00e5ff")],
	]
	for sd in stat_defs:
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		var top_r := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = Localization.t(str(sd[1]))
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", UITheme.COL_TEXT)
		top_r.add_child(lbl)

		var val := float(stats.get(str(sd[0]), 70))
		var v_lbl := Label.new()
		v_lbl.text = str(int(val))
		v_lbl.add_theme_font_size_override("font_size", 12)
		v_lbl.add_theme_color_override("font_color", sd[2] as Color)
		top_r.add_child(v_lbl)
		row.add_child(top_r)
		row.add_child(UITheme.make_progress_bar(val, 100.0, sd[2] as Color))
		_stats_vbox.add_child(row)

	# Rebuild Paint Livery Swatches
	for c in _livery_hbox.get_children():
		c.queue_free()
	var liveries: Array = car.get("liveries", [])
	for li in range(liveries.size()):
		var l_dict: Dictionary = liveries[li]
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(44, 34)
		sw.tooltip_text = str(l_dict.get("name", ""))
		var col := Color(str(l_dict.get("primary", "#ffffff")))
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.border_color = Color.WHITE if li == liv_idx else Color(0.25, 0.30, 0.42)
		sb.set_border_width_all(3 if li == liv_idx else 1)
		sb.set_corner_radius_all(6)
		sw.add_theme_stylebox_override("normal", sb)
		sw.add_theme_stylebox_override("hover", sb)
		sw.add_theme_stylebox_override("pressed", sb)
		var cap_li: int = li
		sw.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -5.0, 1.1)
			SaveManager.set_car_livery_index(cid, cap_li)
			_show_car(_current_idx)
		)
		_livery_hbox.add_child(sw)

	# Action Button (Unlock / Select / Equipped)
	var unlocked := SaveManager.is_car_unlocked(cid)
	var equipped := SaveManager.get_selected_car() == cid
	var price := int(car.get("price", 0))

	# Rebuild 4x3 Performance Tuning Upgrades
	if _upgrades_vbox != null:
		for c in _upgrades_vbox.get_children():
			c.queue_free()
		var upg_defs := [
			["engine", "upg_engine", Color("#f43f5e")],
			["turbo", "upg_turbo", Color("#fb923c")],
			["handling", "upg_handling", Color("#22c55e")],
			["drift", "upg_drift", Color("#a855f7")],
		]
		for ud in upg_defs:
			var ukey: String = str(ud[0])
			var ulvl: int = SaveManager.get_upgrade_level(cid, ukey)
			var ucost: int = SaveManager.get_upgrade_cost(ulvl)
			var urow := HBoxContainer.new()
			urow.add_theme_constant_override("separation", 8)
			var ulbl := Label.new()
			var pips: String = "★".repeat(ulvl) + "☆".repeat(SaveManager.UPGRADE_MAX_LEVEL - ulvl)
			ulbl.text = "%s  %s" % [Localization.t(str(ud[1])), pips]
			ulbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ulbl.add_theme_font_size_override("font_size", 13)
			ulbl.add_theme_color_override("font_color", ud[2] as Color)
			urow.add_child(ulbl)

			var ubtn := Button.new()
			ubtn.custom_minimum_size = Vector2(126, 30)
			ubtn.add_theme_font_size_override("font_size", 12)
			if not unlocked:
				ubtn.text = Localization.t("garage_locked_short")
				ubtn.disabled = true
				UITheme.style_button(ubtn, false, UITheme.COL_BORDER)
			elif ulvl >= SaveManager.UPGRADE_MAX_LEVEL:
				ubtn.text = Localization.t("upg_max")
				ubtn.disabled = true
				UITheme.style_button(ubtn, false, UITheme.COL_GREEN)
			else:
				ubtn.text = "+1  •  %d CR" % ucost
				UITheme.style_button(ubtn, SaveManager.get_credits() >= ucost, UITheme.COL_GOLD)
				var cap_ukey: String = ukey
				ubtn.pressed.connect(func():
					if SaveManager.purchase_upgrade(cid, cap_ukey):
						AudioManager.play_sfx("ui_unlock", -2.0, 1.15)
						_show_car(_current_idx)
					else:
						_status_lbl.text = Localization.t("garage_not_enough")
				)
			urow.add_child(ubtn)
			_upgrades_vbox.add_child(urow)

	if not unlocked:
		_action_btn.text = "%s — %d CR" % [Localization.t("btn_unlock"), price]
		_action_btn.disabled = false
		UITheme.style_button(_action_btn, true, UITheme.COL_GOLD)
	elif equipped:
		_action_btn.text = Localization.t("btn_selected")
		_action_btn.disabled = true
		UITheme.style_button(_action_btn, false, UITheme.COL_CYAN)
	else:
		_action_btn.text = Localization.t("btn_select")
		_action_btn.disabled = false
		UITheme.style_button(_action_btn, true, UITheme.COL_ACCENT)


func _on_action_pressed() -> void:
	var car := _cars[_current_idx]
	var cid := str(car["id"])
	var price := int(car.get("price", 0))
	if not SaveManager.is_car_unlocked(cid):
		if SaveManager.unlock_car(cid, price):
			AudioManager.play_sfx("ui_unlock", -2.0, 1.0)
			SaveManager.set_selected_car(cid)
			_show_car(_current_idx)
		else:
			_status_lbl.text = Localization.t("garage_not_enough")
	else:
		SaveManager.set_selected_car(cid)
		_show_car(_current_idx)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_manual_yaw += mm.relative.x * 0.01
	elif event.is_action_pressed("pause"):
		GameState.goto_main_menu()


func _on_rev_engine() -> void:
	_rev_timer = 1.35
	var car := _cars[_current_idx]
	var base_pitch: float = float(car.get("engine_pitch_base", 0.95))
	AudioManager.play_sfx("nitro_burst", -8.0, base_pitch * 1.15)
	if _rev_player != null and _rev_player.stream != null:
		_rev_player.volume_db = -7.0
		_rev_player.pitch_scale = base_pitch * 0.95
		_rev_player.play()
	if _car_visuals != null:
		_car_visuals.set_showroom_rev(true)


func _process(dt: float) -> void:
	if _turntable != null:
		if not _dragging:
			_manual_yaw += dt * 0.45
		_turntable.rotation.y = _manual_yaw

	if _rev_timer > 0.0:
		_rev_timer -= dt
		var car := _cars[_current_idx]
		var base_pitch: float = float(car.get("engine_pitch_base", 0.95))
		var t_norm: float = clampf(1.0 - (_rev_timer / 1.35), 0.0, 1.0)
		var env_pitch: float = sin(t_norm * PI)
		if _rev_player != null and _rev_player.playing:
			_rev_player.pitch_scale = base_pitch * (0.95 + env_pitch * 1.15)
			_rev_player.volume_db = lerpf(-16.0, -4.0, env_pitch)
		if _car_visuals != null:
			_car_visuals.position.y = sin(t_norm * 45.0) * 0.012 * env_pitch
		if _rev_timer <= 0.0:
			if _rev_player != null:
				_rev_player.stop()
			if _car_visuals != null:
				_car_visuals.position.y = 0.0
				_car_visuals.set_showroom_rev(false)
