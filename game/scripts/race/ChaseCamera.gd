class_name ChaseCamera
extends Camera3D
## Dynamic Multi-Mode Arcade Racing Camera with Drift Swing, Speed/Nitro FOV, Look-Back, and Impact Shake.

enum CamMode { CHASE, HOOD, HIGH }

const MODE_KEYS: Array[String] = ["hud_cam_chase", "hud_cam_hood", "hud_cam_high"]

var target_car: CarController
var mode: CamMode = CamMode.CHASE
var _current_pos: Vector3 = Vector3.ZERO
var _current_look: Vector3 = Vector3.ZERO
var _initialized: bool = false
var _shake_trauma: float = 0.0
var _rng := RandomNumberGenerator.new()
var cinematic_finish: bool = false
var _cinematic_angle: float = 0.0
var spectating_mode: bool = false


func _ready() -> void:
	_rng.randomize()
	fov = 68.0
	far = 2200.0
	near = 0.2
	EventBus.car_collision.connect(_on_car_collision)
	EventBus.drift_boost_triggered.connect(_on_drift_boost)


func set_target(car: CarController) -> void:
	target_car = car
	_initialized = false
	if target_car != null:
		snap_to_target()


func cycle_mode() -> void:
	mode = ((int(mode) + 1) % 3) as CamMode
	EventBus.camera_mode_changed.emit(int(mode), MODE_KEYS[int(mode)])
	AudioManager.play_sfx("ui_hover", -4.0, 1.1)


func snap_to_target() -> void:
	if target_car == null:
		return
	var phys := target_car.physics
	var car_fwd := Vector3(-sin(phys.heading_yaw), 0.0, -cos(phys.heading_yaw))
	var up := Vector3.UP
	_current_pos = phys.world_pos - car_fwd * 7.8 + up * 3.0
	_current_look = phys.world_pos + car_fwd * 10.0 + up * 1.1
	global_position = _current_pos
	look_at(_current_look, up)
	_initialized = true


func add_shake(amount: float) -> void:
	_shake_trauma = minf(1.0, _shake_trauma + amount)


func start_cinematic_finish() -> void:
	cinematic_finish = true
	_cinematic_angle = 0.55


func set_spectate_target(car: CarController) -> void:
	if car == null:
		return
	spectating_mode = true
	cinematic_finish = false
	target_car = car
	EventBus.spectate_target_changed.emit(car.display_name)


func _physics_process(dt: float) -> void:
	if target_car == null:
		return

	if not spectating_mode and not cinematic_finish and Input.is_action_just_pressed("camera_switch") and not get_tree().paused:
		cycle_mode()

	var phys := target_car.physics
	var car_fwd := Vector3(-sin(phys.heading_yaw), 0.0, -cos(phys.heading_yaw))
	var car_right := Vector3(cos(phys.heading_yaw), 0.0, -sin(phys.heading_yaw))
	var up := phys.surface_up.lerp(Vector3.UP, 0.65).normalized()
	var look_back := (not cinematic_finish) and Input.is_action_pressed("look_back")

	var speed_ratio := clampf(phys.speed_mps / maxf(1.0, phys.top_speed), 0.0, 1.35)
	var boosting := phys.nitro_active or phys.mini_turbo_timer > 0.0
	var desired_pos: Vector3
	var desired_look: Vector3
	var pos_smooth := 11.0
	var look_smooth := 15.0
	var target_fov := 68.0 + speed_ratio * 11.0 + (7.5 if boosting else 0.0)

	if cinematic_finish:
		_cinematic_angle += dt * 0.72
		var orbit_r: float = 6.2
		var offset: Vector3 = Vector3(sin(_cinematic_angle) * orbit_r, 2.35, cos(_cinematic_angle) * orbit_r)
		desired_pos = phys.world_pos + offset
		desired_look = phys.world_pos + Vector3(0.0, 0.95, 0.0)
		pos_smooth = 5.5
		look_smooth = 10.0
		target_fov = 62.0
	elif look_back:
		desired_pos = phys.world_pos + car_fwd * 7.4 + up * 2.8
		desired_look = phys.world_pos - car_fwd * 16.0 + up * 1.0
		pos_smooth = 25.0
		look_smooth = 25.0
	else:
		match mode:
			CamMode.CHASE:
				var dist_back := lerpf(6.8, 8.2, clampf(speed_ratio, 0.0, 1.0)) + (0.65 if boosting else 0.0)
				var height := lerpf(2.65, 2.95, clampf(speed_ratio, 0.0, 1.0))
				var drift_swing := clampf(phys.slip_angle * 2.1, -1.65, 1.65)
				desired_pos = phys.world_pos - car_fwd * dist_back + up * height + car_right * drift_swing
				desired_look = phys.world_pos + car_fwd * 13.0 + up * 1.25 - car_right * (drift_swing * 0.25)
			CamMode.HOOD:
				desired_pos = phys.world_pos + up * 1.34 - car_fwd * 0.12
				desired_look = phys.world_pos + car_fwd * 28.0 + up * 1.10
				pos_smooth = 45.0
				look_smooth = 38.0
				target_fov += 6.0
			CamMode.HIGH:
				desired_pos = phys.world_pos - car_fwd * 11.4 + up * 5.8
				desired_look = phys.world_pos + car_fwd * 15.0 + up * 0.8
				pos_smooth = 9.0
				look_smooth = 13.0
				target_fov = 64.0 + speed_ratio * 8.0 + (5.0 if boosting else 0.0)

	if not _initialized:
		_current_pos = desired_pos
		_current_look = desired_look
		_initialized = true
	else:
		_current_pos = _current_pos.lerp(desired_pos, clampf(pos_smooth * dt, 0.0, 1.0))
		_current_look = _current_look.lerp(desired_look, clampf(look_smooth * dt, 0.0, 1.0))

	# Smooth impact / boost camera shake
	var shake_off := Vector3.ZERO
	if _shake_trauma > 0.005:
		var mag := _shake_trauma * _shake_trauma * 0.42
		shake_off = Vector3(
			_rng.randf_range(-mag, mag),
			_rng.randf_range(-mag, mag),
			0.0
		)
		_shake_trauma = maxf(0.0, _shake_trauma - dt * 2.8)

	global_position = _current_pos + shake_off
	if global_position.distance_squared_to(_current_look) > 0.01:
		look_at(_current_look, up)
	fov = lerpf(fov, clampf(target_fov, 60.0, 96.0), clampf(dt * 7.5, 0.0, 1.0))


func _on_car_collision(racer_id: String, intensity: float, _pos: Vector3) -> void:
	if target_car != null and racer_id == target_car.racer_id:
		add_shake(clampf(intensity * 0.75, 0.15, 0.85))


func _on_drift_boost(tier: int, _pts: int) -> void:
	add_shake(0.16 + float(tier) * 0.06)
