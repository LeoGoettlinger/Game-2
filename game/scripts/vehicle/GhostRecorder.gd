class_name GhostRecorder
extends RefCounted
## Records player lap transform snapshots and smoothly plays back saved Time Trial Ghost Cars.

const SAMPLE_INTERVAL: float = 0.10
const MAX_SAMPLES: int = 3600 # Up to 6 minutes per lap

var _recording_samples: Array = []
var _record_accum: float = 0.0

var playback_samples: Array = []
var playback_interval: float = SAMPLE_INTERVAL
var playback_car_id: String = "solaris_gt"
var playback_lap_time: float = 0.0


func begin_lap_recording() -> void:
	_recording_samples.clear()
	_record_accum = SAMPLE_INTERVAL # Capture sample at t=0 immediately


func record_step(dt: float, phys: CarPhysics) -> void:
	_record_accum += dt
	if _record_accum < SAMPLE_INTERVAL or _recording_samples.size() >= MAX_SAMPLES:
		return
	_record_accum -= SAMPLE_INTERVAL
	_recording_samples.append([
		snappedf(phys.world_pos.x, 0.01),
		snappedf(phys.world_pos.y, 0.01),
		snappedf(phys.world_pos.z, 0.01),
		snappedf(phys.heading_yaw, 0.002),
		snappedf(phys.body_pitch, 0.002),
		snappedf(phys.body_roll, 0.002),
	])


func build_payload(car_id: String, lap_time: float) -> Dictionary:
	return {
		"car_id": car_id,
		"lap_time": snappedf(lap_time, 0.001),
		"sample_interval": SAMPLE_INTERVAL,
		"samples": _recording_samples.duplicate(true),
	}


func load_playback(payload: Dictionary) -> bool:
	playback_samples = payload.get("samples", [])
	playback_interval = maxf(0.02, float(payload.get("sample_interval", SAMPLE_INTERVAL)))
	playback_car_id = str(payload.get("car_id", "solaris_gt"))
	playback_lap_time = float(payload.get("lap_time", 0.0))
	return playback_samples.size() >= 2


func has_playback() -> bool:
	return playback_samples.size() >= 2


func sample_playback_transform(lap_elapsed: float) -> Transform3D:
	if playback_samples.size() < 2:
		return Transform3D.IDENTITY
	var f_idx := clampf(lap_elapsed / playback_interval, 0.0, float(playback_samples.size() - 1))
	var i0 := int(floor(f_idx))
	var i1 := mini(i0 + 1, playback_samples.size() - 1)
	var t := f_idx - float(i0)
	var a: Array = playback_samples[i0]
	var b: Array = playback_samples[i1]

	var p0 := Vector3(float(a[0]), float(a[1]), float(a[2]))
	var p1 := Vector3(float(b[0]), float(b[1]), float(b[2]))
	var pos := p0.lerp(p1, t)
	var yaw := lerp_angle(float(a[3]), float(b[3]), t)
	var pitch := lerpf(float(a[4]), float(b[4]), t)
	var roll := lerpf(float(a[5]), float(b[5]), t)

	var basis := Basis.from_euler(Vector3(pitch, yaw, roll))
	return Transform3D(basis, pos)
