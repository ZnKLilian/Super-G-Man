extends CharacterBody3D

signal died

const ENEMY_BULLET_MASK := 1 | 2
const BULLET_COLOR := Color(0.85, 0.35, 1.0)

@export_group("Apparence")
@export var photo: Texture2D
@export var photo_material: Material

@export_group("Combat")
@export var max_health := 30
@export var detection_range := 35.0
@export var fire_interval := 1.8
@export var bullet_damage := 7
@export var bullet_speed := 22.0
@export var accuracy_spread := 0.05
@export var bullet_scene: PackedScene

@export_group("Déplacement")
@export var patrol_speed := 3.0
@export var chase_speed := 7.0
@export var acceleration := 12.0
@export var patrol_radius := 6.0
@export var preferred_distance := 9.0
@export var hover_height := 3.0
@export var orbit_speed := 0.7
@export var lose_player_time := 3.0

@export_group("Audio")
@export var use_default_sounds := true
@export var audio_volume_db := -1.0
@export var audio_max_distance := 45.0
@export var idle_loop := true
@export var idle_interval := Vector2(3.0, 6.0)
@export var sound_idle: Array[AudioStream] = []
@export var sound_alert: Array[AudioStream] = []
@export var sound_shoot: Array[AudioStream] = []
@export var sound_hurt: Array[AudioStream] = []
@export var sound_death: Array[AudioStream] = []

var health := 0

var _player: Node3D
var _anchor := Vector3.ZERO
var _waypoint := Vector3.ZERO
var _waypoint_timer := 0.0
var _chasing := false
var _lost_timer := 0.0
var _orbit_angle := 0.0
var _orbit_dir := 1.0
var _cooldown := 0.0
var _alert_cooldown := 0.0
var _time := 0.0
var _dead := false
var _audio: EntityAudio

@onready var pivot: Node3D = $Pivot
@onready var character = $Pivot/Character
@onready var muzzle: Marker3D = $Pivot/Muzzle
@onready var propeller: Node3D = $Pivot/Propeller


func _ready() -> void:
	health = max_health
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_anchor = global_position
	_waypoint = _anchor
	_cooldown = randf_range(0.8, fire_interval)
	_orbit_angle = randf() * TAU
	_orbit_dir = 1.0 if randf() < 0.5 else -1.0
	if character.photo != photo:
		character.photo = photo
	if character.photo_material != photo_material:
		character.photo_material = photo_material
	_setup_audio()


func _setup_audio() -> void:
	_audio = get_node_or_null("EntityAudio") as EntityAudio
	if _audio == null:
		_audio = EntityAudio.new()
		_audio.name = "EntityAudio"
		add_child(_audio)
	_audio.spatial = true
	_audio.volume_db = audio_volume_db
	_audio.max_distance = audio_max_distance
	_audio.idle_loop = idle_loop
	_audio.idle_volume_db = -9.0
	_audio.idle_interval = idle_interval
	_audio.setup({
		&"idle": EntityAudio.resolve_streams(sound_idle, "res://assets/audio/flyer/idle.wav", use_default_sounds),
		&"alert": EntityAudio.resolve_streams(sound_alert, "res://assets/audio/flyer/alert.wav", use_default_sounds),
		&"shoot": EntityAudio.resolve_streams(sound_shoot, "res://assets/audio/flyer/shoot.wav", use_default_sounds),
		&"hurt": EntityAudio.resolve_streams(sound_hurt, "res://assets/audio/flyer/hurt.wav", use_default_sounds),
		&"death": EntityAudio.resolve_streams(sound_death, "res://assets/audio/flyer/death.wav", use_default_sounds),
	})


func set_anchor(pos: Vector3) -> void:
	_anchor = pos
	_waypoint = pos


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_time += delta
	_cooldown -= delta
	_alert_cooldown = maxf(_alert_cooldown - delta, 0.0)
	propeller.rotation.y += (34.0 if _chasing else 26.0) * delta

	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D

	var eye := global_position + Vector3(0.0, 1.0, 0.0)
	var target := Vector3.ZERO
	var sees := false
	if is_instance_valid(_player):
		target = _player.global_position + Vector3(0.0, 0.8, 0.0)
		sees = eye.distance_to(target) <= detection_range and _can_see(eye, target)

	if sees:
		if not _chasing and _alert_cooldown <= 0.0:
			_audio.play(&"alert", false, -2.0)
			_alert_cooldown = 5.0
		_chasing = true
		_lost_timer = 0.0
	elif _chasing:
		_lost_timer += delta
		if _lost_timer > lose_player_time:
			_chasing = false

	_audio.set_idle_pitch(1.18 if _chasing else 1.0)

	var desired := Vector3.ZERO
	var face_dir := Vector3.ZERO
	if _chasing and is_instance_valid(_player):
		_orbit_angle += orbit_speed * _orbit_dir * delta
		var ring := Vector3(cos(_orbit_angle), 0.0, sin(_orbit_angle)) * preferred_distance
		var goal := _player.global_position + ring + Vector3(0.0, hover_height + sin(_time * 2.0) * 0.4, 0.0)
		desired = _toward(goal, chase_speed)
		face_dir = target - eye
	else:
		_waypoint_timer -= delta
		if global_position.distance_to(_waypoint) < 0.8 or _waypoint_timer <= 0.0:
			_waypoint = _anchor + Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 0.5), randf_range(-1.0, 1.0)) * patrol_radius
			_waypoint_timer = randf_range(2.5, 5.0)
		desired = _toward(_waypoint, patrol_speed)
		face_dir = desired

	velocity = velocity.move_toward(desired, acceleration * delta)
	move_and_slide()

	if Vector2(face_dir.x, face_dir.z).length() > 0.1:
		var yaw := atan2(-face_dir.x, -face_dir.z)
		pivot.rotation.y = lerp_angle(pivot.rotation.y, yaw, 1.0 - exp(-8.0 * delta))

	var pitch := 0.0
	if sees:
		var to_target := target - eye
		pitch = atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
		var flat := Vector3(to_target.x, 0.0, to_target.z).normalized()
		var facing := -pivot.global_transform.basis.z
		if _cooldown <= 0.0 and facing.dot(flat) > 0.92:
			_cooldown = fire_interval
			_shoot(target)

	character.animate(delta, 0.0, false, sees, pitch)


func take_damage(amount: int, _source: Node = null) -> void:
	if _dead:
		return
	health -= amount
	character.pulse()
	if health <= 0:
		_dead = true
		_audio.stop_idle()
		_audio.play(&"death", true)
		Game.spawn_burst(global_position + Vector3(0.0, 0.7, 0.0), Color(0.8, 0.4, 1.0), 1.0, 0.35)
		died.emit()
		queue_free()
	else:
		_audio.play(&"hurt")


func _toward(goal: Vector3, speed: float) -> Vector3:
	return ((goal - global_position) * 2.0).limit_length(speed)


func _can_see(from: Vector3, target: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, target, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit["collider"] == _player


func _shoot(target: Vector3) -> void:
	if bullet_scene == null:
		return
	_audio.play(&"shoot")
	var dir := (target - muzzle.global_position).normalized()
	dir += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * accuracy_spread

	var bullet = bullet_scene.instantiate()
	get_tree().current_scene.add_child(bullet)
	bullet.launch(muzzle.global_position, dir, bullet_damage, ENEMY_BULLET_MASK, bullet_speed, BULLET_COLOR)
