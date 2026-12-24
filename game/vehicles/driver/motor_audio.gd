extends Node

const MAX_SPEED := 35.5
const ENGINE_LOOP: AudioStreamWAV = preload("res://assets/audio/engine_loop_0.wav")
const AUDIO_DIR := "res://assets/audio/"

var _engine: AudioStreamPlayer
var _engine_load_player: AudioStreamPlayer
var _skid: AudioStreamPlayer
var _spin: AudioStreamPlayer
var _boost: AudioStreamPlayer
var _impact: AudioStreamPlayer
var _glass: AudioStreamPlayer
var _metal: AudioStreamPlayer
var _water: AudioStreamPlayer2D
var _slosh: AudioStreamPlayer2D
var _washer: AudioStreamPlayer
var _rpm := 900.0
var _speed := 0.0
var _scrub := 0.0
var _load := 0.0
var _surface := "gravel"
var _braking := false
var _boosting := false
var _was_water := false
var _washer_active := false
var _last_event := 0
var _last_pebble := 0
var _last_landing := 0
var _mirror_mask := 0
var _max_air_height := 0.0
var _clank_delay := -1.0
var _water_in_door := 0.0
var _slosh_delay := 0.0
var _shift_cooldown := 0.0
var _shift_cut := 0.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_engine = _player(_loop(ENGINE_LOOP), -18.0)
	_engine_load_player = _player(_recording("engine_under_load.wav"), -80.0)
	_skid = _player(_loop(_recording("tire_skid.wav")), -80.0)
	_spin = _player(_loop(_recording("tire_skid.wav")), -80.0)
	_boost = _player(_recording("turbo_bov.wav"), -80.0)
	_impact = _player(_recording("crash_impact.wav"), -10.0)
	_glass = _player(_recording("glass_break.wav"), -19.0)
	_metal = _player(_recording("metal_clank.wav"), -20.0)
	_water = _side_player(_recording("tire_water_splash.wav"), -14.0)
	_slosh = _side_player(_recording("tire_water_splash.wav"), -38.0)
	_washer = _player(_recording("tire_water_splash.wav"), -38.0)
	_engine.play()
	if _skid.stream: _skid.play()
	if _spin.stream: _spin.play()


func set_state(s: Dictionary) -> void:
	if _engine == null:
		return
	var speed := float(s.get("speed", 0.0))
	_speed = maxf(speed, 0.0) if is_finite(speed) else 0.0
	var old_rpm := _rpm
	_rpm = clampf(float(s.get("rpm", 900.0)), 700.0, 7800.0)
	_scrub = clampf(float(s.get("scrub", 0.0)), 0.0, 1.0)
	_surface = str(s.get("surface", "gravel"))
	_braking = bool(s.get("brake", false)) or bool(s.get("handbrake", false))
	_load = clampf((_rpm - 900.0) / 5200.0, 0.0, 1.0)
	if _braking or float(s.get("recovery", 0.0)) > 0.0:
		_load *= 0.68
	# RPM falls sharply on an upshift; suppress repeats while the pitch settles.
	if old_rpm - _rpm > 550.0 and _speed > 5.0 and not _braking and _shift_cooldown <= 0.0:
		_shift_cut = 0.14
		_play(_boost, -21.0, 1.0)
		_shift_cooldown = 0.6

	var event_serial := int(s.get("event_serial", 0))
	var event_name := str(s.get("event", ""))
	if event_serial != _last_event and event_name in ["tree_crash", "offroad"]:
		_play(_impact, -9.0 if event_name == "tree_crash" else -16.0, 0.92 if event_name == "tree_crash" else 1.12)
	_last_event = event_serial

	var pebble := int(s.get("pebble_seq", 0))
	if pebble != _last_pebble:
		_play(_glass, -25.0, 1.45)
	_last_pebble = pebble
	var mirror := int(s.get("mirror_mask", 0))
	if (mirror & ~_mirror_mask) != 0:
		_play(_glass, -16.0, 1.12)
		_play(_metal, -19.0, 1.2)
	_mirror_mask = mirror

	_max_air_height = maxf(_max_air_height, float(s.get("air_height", 0.0)))
	var landing := int(s.get("landing_seq", 0))
	if landing != _last_landing:
		_play(_impact, -18.0, 1.12)
		if _max_air_height >= 0.24:
			_clank_delay = 0.23
		_max_air_height = 0.0
	_last_landing = landing

	var water_now := _surface == "water"
	if water_now and _speed > 6.0 and not _was_water:
		_play_side(_water, int(s.get("splash_side", 0)), lerpf(-23.0, -12.0, clampf(_speed / MAX_SPEED, 0.0, 1.0)), 0.88)
		_water_in_door = 12.0
		_slosh_delay = 1.5
	_was_water = water_now
	var washer_on := float(s.get("washer_spray", 0.0)) > 0.0
	if washer_on and not _washer_active:
		_play(_washer, -40.0, 0.8)
	_washer_active = washer_on
	var boosting := float(s.get("boost", 0.0)) > 0.0
	if boosting and not _boosting:
		_play(_boost, -18.0, 1.0)
		_play(_engine_load_player, -20.0, 1.0)
	_boosting = boosting


func _process(delta: float) -> void:
	_engine.pitch_scale = lerpf(_engine.pitch_scale, clampf(_rpm / 2600.0, 0.34, 3.0), 1.0 - exp(-5.5 * delta))
	_shift_cut = maxf(_shift_cut - delta, 0.0)
	var engine_target := lerpf(-18.0, -7.0, _load) - (6.0 if _shift_cut > 0.0 else 0.0)
	_engine.volume_db = move_toward(_engine.volume_db, engine_target, (90.0 if _shift_cut > 0.0 else 22.0) * delta)
	var speed_factor := smoothstep(2.0, 18.0, _speed)
	var skid_factor := smoothstep(0.12, 0.7, _scrub) * speed_factor
	var surface_gain := -7.0 if _surface == "water" else (-4.0 if _surface == "mud" else 0.0)
	var skid_target := lerpf(-65.0, -20.0 + surface_gain, skid_factor)
	_skid.volume_db = lerpf(_skid.volume_db, skid_target, 1.0 - exp(-9.0 * delta))
	_skid.pitch_scale = lerpf(0.82, 1.08, speed_factor)
	# High revs at low speed imply wheelspin; keep it quieter than an actual drift.
	var spin_factor := _load * (1.0 - smoothstep(2.0, 12.0, _speed)) if not _braking else 0.0
	_spin.volume_db = lerpf(_spin.volume_db, lerpf(-70.0, -29.0, spin_factor), 1.0 - exp(-5.0 * delta))
	_spin.pitch_scale = 0.72 + _load * 0.3
	_shift_cooldown = maxf(_shift_cooldown - delta, 0.0)
	if _clank_delay >= 0.0:
		_clank_delay -= delta
		if _clank_delay < 0.0:
			_play(_metal, -17.0, 0.9)
	if _water_in_door > 0.0:
		_water_in_door = maxf(_water_in_door - delta, 0.0)
		_slosh_delay -= delta
		if _slosh_delay <= 0.0 and not _was_water and _speed > 3.0:
			_play_side(_slosh, 0, -42.0 + 4.0 * _water_in_door / 12.0, 0.8)
			_slosh_delay = 2.6


func _recording(file_name: String) -> AudioStreamWAV:
	var path := AUDIO_DIR + file_name
	return load(path) as AudioStreamWAV if ResourceLoader.exists(path) else null


func _loop(source: AudioStreamWAV) -> AudioStreamWAV:
	if source == null:
		return null
	var stream := source.duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	return stream


func _player(stream: AudioStream, gain: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = gain
	add_child(player)
	return player


func _side_player(stream: AudioStream, gain: float) -> AudioStreamPlayer2D:
	var player := AudioStreamPlayer2D.new()
	player.stream = stream
	player.volume_db = gain
	player.max_distance = 3000.0
	add_child(player)
	return player


func _play(player: AudioStreamPlayer, gain: float, pitch: float) -> void:
	if player.stream == null:
		return
	player.volume_db = gain
	player.pitch_scale = pitch
	player.play()


func _play_side(player: AudioStreamPlayer2D, side: int, gain: float, pitch: float) -> void:
	if player.stream == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	player.position = viewport_size * 0.5 + Vector2(clampi(side, -1, 1) * viewport_size.x * 0.35, 0.0)
	player.volume_db = gain
	player.pitch_scale = pitch
	player.play()



