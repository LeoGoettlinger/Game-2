extends Node
## Centralized Audio Engine: Music Crossfading, Pooled SFX Playback, and Dynamic Vehicle Audio.

const SFX_PATHS: Dictionary = {
	"ui_hover": "res://assets/audio/sfx/ui_hover.wav",
	"ui_click": "res://assets/audio/sfx/ui_click.wav",
	"ui_unlock": "res://assets/audio/sfx/ui_unlock.wav",
	"countdown_beep": "res://assets/audio/sfx/countdown_beep.wav",
	"countdown_go": "res://assets/audio/sfx/countdown_go.wav",
	"lap_chime": "res://assets/audio/sfx/lap_chime.wav",
	"finish_fanfare": "res://assets/audio/sfx/finish_fanfare.wav",
	"drift_boost": "res://assets/audio/sfx/drift_boost.wav",
	"collision": "res://assets/audio/sfx/collision.wav",
}

const LOOP_PATHS: Dictionary = {
	"engine_low": "res://assets/audio/sfx/engine_loop.wav",
	"engine_high": "res://assets/audio/sfx/engine_high.wav",
	"tire_screech": "res://assets/audio/sfx/tire_screech.wav",
	"nitro_loop": "res://assets/audio/sfx/nitro_loop.wav",
}

var _sfx_cache: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0

var _music_player: AudioStreamPlayer
var _current_music_path: String = ""

# Continuous vehicle audio layers
var _engine_low: AudioStreamPlayer
var _engine_high: AudioStreamPlayer
var _screech_player: AudioStreamPlayer
var _nitro_player: AudioStreamPlayer
var _vehicle_audio_active: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Pre-allocate SFX voice pool (8 concurrent one-shots)
	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_sfx_pool.append(p)

	_music_player = AudioStreamPlayer.new()
	_music_player.bus = &"Music"
	add_child(_music_player)

	_engine_low = _create_loop_player(LOOP_PATHS["engine_low"], &"Engine")
	_engine_high = _create_loop_player(LOOP_PATHS["engine_high"], &"Engine")
	_screech_player = _create_loop_player(LOOP_PATHS["tire_screech"], &"SFX")
	_nitro_player = _create_loop_player(LOOP_PATHS["nitro_loop"], &"SFX")

	for key in SFX_PATHS.keys():
		var path: String = SFX_PATHS[key]
		if ResourceLoader.exists(path):
			_sfx_cache[key] = load(path)


func _create_loop_player(path: String, bus_name: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus_name
	p.volume_db = -60.0
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is AudioStreamWAV:
			var dup: AudioStreamWAV = res.duplicate()
			dup.loop_mode = AudioStreamWAV.LOOP_FORWARD
			dup.loop_begin = 0
			dup.loop_end = int(dup.get_length() * float(dup.mix_rate))
			p.stream = dup
		else:
			p.stream = res
	add_child(p)
	return p


func play_sfx(sfx_name: String, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not _sfx_cache.has(sfx_name):
		return
	var p := _sfx_pool[_pool_cursor]
	_pool_cursor = (_pool_cursor + 1) % _sfx_pool.size()
	p.stream = _sfx_cache[sfx_name]
	p.volume_db = volume_db
	p.pitch_scale = clampf(pitch_scale, 0.4, 2.5)
	p.play()


func play_music(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if path == _current_music_path and _music_player.playing:
		return
	if not ResourceLoader.exists(path):
		return
	var res := load(path)
	if res is AudioStreamWAV:
		var dup: AudioStreamWAV = res.duplicate()
		dup.loop_mode = AudioStreamWAV.LOOP_FORWARD
		dup.loop_begin = 0
		dup.loop_end = int(dup.get_length() * float(dup.mix_rate))
		_music_player.stream = dup
	else:
		_music_player.stream = res
	_current_music_path = path
	_music_player.volume_db = -4.0
	_music_player.play()


func stop_music() -> void:
	_music_player.stop()
	_current_music_path = ""


func start_vehicle_audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_vehicle_audio_active = true
	for p in [_engine_low, _engine_high, _screech_player, _nitro_player]:
		if p.stream != null and not p.playing:
			p.volume_db = -50.0
			p.play()


func stop_vehicle_audio() -> void:
	_vehicle_audio_active = false
	for p in [_engine_low, _engine_high, _screech_player, _nitro_player]:
		p.stop()


func update_vehicle_audio(
	rpm_norm: float,
	pitch_base: float,
	speed_norm: float,
	drift_intensity: float,
	nitro_active: bool,
	muted: bool = false
) -> void:
	if not _vehicle_audio_active or DisplayServer.get_name() == "headless":
		return
	if muted:
		_engine_low.volume_db = -60.0
		_engine_high.volume_db = -60.0
		_screech_player.volume_db = -60.0
		_nitro_player.volume_db = -60.0
		return

	var r := clampf(rpm_norm, 0.1, 1.05)
	_engine_low.pitch_scale = clampf((0.68 + r * 1.15) * pitch_base, 0.45, 2.4)
	_engine_low.volume_db = lerpf(-14.0, -5.0, clampf(r + speed_norm * 0.25, 0.0, 1.0))

	_engine_high.pitch_scale = clampf((0.72 + r * 1.35) * pitch_base, 0.55, 2.6)
	_engine_high.volume_db = lerpf(-34.0, -7.5, clampf((r - 0.35) / 0.65, 0.0, 1.0))

	if drift_intensity > 0.08:
		_screech_player.volume_db = lerpf(-28.0, -8.5, clampf(drift_intensity, 0.0, 1.0))
		_screech_player.pitch_scale = 0.90 + drift_intensity * 0.25
	else:
		_screech_player.volume_db = -60.0

	if nitro_active:
		_nitro_player.volume_db = -5.5
		_nitro_player.pitch_scale = 0.95 + speed_norm * 0.32
	else:
		_nitro_player.volume_db = -60.0
