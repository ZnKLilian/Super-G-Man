class_name EntityAudio
extends Node3D

@export var spatial := true
@export var bus := &"SFX"
@export var volume_db := 0.0
@export_range(0.0, 0.3) var pitch_jitter := 0.08
@export var max_distance := 45.0
@export var unit_size := 8.0
@export var idle_loop := false
@export var idle_volume_db := -6.0
@export var idle_interval := Vector2(4.0, 9.0)

var _pools: Dictionary = {}
var _idle_player: Node
var _idle_timer: Timer
var _idle_active := false
var _idle_pitch := 1.0


static func resolve_streams(custom: Array[AudioStream], default_path: String, use_defaults: bool) -> Array[AudioStream]:
	var out: Array[AudioStream] = []
	for s in custom:
		if s != null:
			out.append(s)
	if out.is_empty() and use_defaults and default_path != "" and ResourceLoader.exists(default_path):
		var loaded := load(default_path)
		if loaded is AudioStream:
			out.append(loaded)
	return out


func setup(pools: Dictionary) -> void:
	_pools = pools
	start_idle()


func play(key: StringName, detach := false, vol_offset_db := 0.0, pitch_mult := 1.0) -> void:
	if not is_inside_tree() or not _pools.has(key):
		return
	var pool: Array = _pools[key]
	if pool.is_empty():
		return
	var stream: AudioStream = pool.pick_random()
	if stream == null:
		return
	var p := _create_player(volume_db + vol_offset_db)
	p.stream = stream
	var jitter := randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter) if pitch_jitter > 0.0 else 1.0
	p.pitch_scale = maxf(pitch_mult * jitter, 0.1)
	if detach and get_tree().current_scene != null:
		get_tree().current_scene.add_child(p)
		if p is AudioStreamPlayer3D:
			p.global_position = global_position
	else:
		add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func start_idle() -> void:
	var idle_pool: Array = _pools.get(&"idle", [])
	if idle_pool.is_empty():
		return
	_idle_active = true
	if _idle_player == null:
		_idle_player = _create_player(volume_db + idle_volume_db)
		add_child(_idle_player)
		if idle_loop:
			_idle_player.finished.connect(_on_idle_finished)
	if idle_loop:
		if not _idle_player.playing:
			_play_idle_now()
	else:
		if _idle_timer == null:
			_idle_timer = Timer.new()
			_idle_timer.one_shot = true
			_idle_timer.timeout.connect(_on_idle_timer)
			add_child(_idle_timer)
		_schedule_idle()


func stop_idle() -> void:
	_idle_active = false
	if _idle_timer != null:
		_idle_timer.stop()
	if _idle_player != null and _idle_player.playing:
		_idle_player.stop()


func set_idle_pitch(pitch: float) -> void:
	_idle_pitch = maxf(pitch, 0.1)
	if _idle_player != null and idle_loop:
		_idle_player.pitch_scale = _idle_pitch


func _create_player(vol_db: float) -> Node:
	var target_bus := bus if AudioServer.get_bus_index(bus) != -1 else &"Master"
	if spatial:
		var p3d := AudioStreamPlayer3D.new()
		p3d.volume_db = vol_db
		p3d.bus = target_bus
		p3d.max_distance = max_distance
		p3d.unit_size = unit_size
		return p3d
	var p2d := AudioStreamPlayer.new()
	p2d.volume_db = vol_db
	p2d.bus = target_bus
	return p2d


func _play_idle_now() -> void:
	var idle_pool: Array = _pools.get(&"idle", [])
	if not _idle_active or idle_pool.is_empty():
		return
	var stream: AudioStream = idle_pool.pick_random()
	if stream == null:
		return
	if idle_loop and idle_pool.size() == 1:
		stream = _make_looping(stream)
	_idle_player.stream = stream
	if idle_loop:
		_idle_player.pitch_scale = _idle_pitch
	elif pitch_jitter > 0.0:
		_idle_player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	_idle_player.play()


func _make_looping(stream: AudioStream) -> AudioStream:
	if stream is AudioStreamWAV:
		var wav := stream.duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		if wav.mix_rate > 0 and wav.get_length() > 0.0:
			wav.loop_end = int(round(wav.get_length() * float(wav.mix_rate)))
		return wav
	if stream is AudioStreamOggVorbis:
		var ogg := stream.duplicate() as AudioStreamOggVorbis
		ogg.loop = true
		return ogg
	if stream is AudioStreamMP3:
		var mp3 := stream.duplicate() as AudioStreamMP3
		mp3.loop = true
		return mp3
	return stream


func _on_idle_finished() -> void:
	if idle_loop and _idle_active:
		_play_idle_now()


func _on_idle_timer() -> void:
	if not _idle_active:
		return
	_play_idle_now()
	_schedule_idle()


func _schedule_idle() -> void:
	var lo := minf(idle_interval.x, idle_interval.y)
	var hi := maxf(idle_interval.x, idle_interval.y)
	_idle_timer.start(randf_range(maxf(lo, 0.2), maxf(hi, 0.5)))
