extends StaticBody3D

const ENEMY_BULLET_MASK := 1 | 2
const BULLET_COLOR := Color(1.0, 0.25, 0.2)

@export_group("Apparence")
@export var photo: Texture2D
@export var photo_material: Material
@export var idle_yaw_deg := 180.0

@export_group("Combat")
@export var max_health := 40
@export var detection_range := 30.0
@export var fire_interval := 1.3
@export var bullet_damage := 8
@export var bullet_speed := 28.0
@export var accuracy_spread := 0.04
@export var turn_speed := 5.0
@export var bullet_scene: PackedScene

@export_group("Audio")
@export var use_default_sounds := true
@export var audio_volume_db := 0.0
@export var audio_max_distance := 42.0
@export var idle_loop := false
@export var idle_interval := Vector2(4.5, 10.0)
@export var sound_idle: Array[AudioStream] = []
@export var sound_alert: Array[AudioStream] = []
@export var sound_shoot: Array[AudioStream] = []
@export var sound_hurt: Array[AudioStream] = []
@export var sound_death: Array[AudioStream] = []

var health := 0

var _player: Node3D
var _cooldown := 0.0
var _alert_cooldown := 0.0
var _was_aiming := false
var _dead := false
var _audio: EntityAudio

@onready var pivot: Node3D = $Pivot
@onready var character = $Pivot/Character
@onready var muzzle: Marker3D = $Pivot/Muzzle


func _ready() -> void:
	health = max_health
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_cooldown = randf_range(0.5, fire_interval)
	pivot.rotation.y = deg_to_rad(idle_yaw_deg)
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
	_audio.idle_volume_db = -8.0
	_audio.idle_interval = idle_interval
	_audio.setup({
		&"idle": EntityAudio.resolve_streams(sound_idle, "res://assets/audio/gunner/idle.wav", use_default_sounds),
		&"alert": EntityAudio.resolve_streams(sound_alert, "res://assets/audio/gunner/alert.wav", use_default_sounds),
		&"shoot": EntityAudio.resolve_streams(sound_shoot, "res://assets/audio/gunner/shoot.wav", use_default_sounds),
		&"hurt": EntityAudio.resolve_streams(sound_hurt, "res://assets/audio/gunner/hurt.wav", use_default_sounds),
		&"death": EntityAudio.resolve_streams(sound_death, "res://assets/audio/gunner/death.wav", use_default_sounds),
	})


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_alert_cooldown = maxf(_alert_cooldown - delta, 0.0)
	var pitch := 0.0
	var aiming := false

	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D

	if is_instance_valid(_player):
		var eye := pivot.global_position + Vector3(0.0, 1.0, 0.0)
		var target := _player.global_position + Vector3(0.0, 0.8, 0.0)
		var to_target := target - eye
		if to_target.length() <= detection_range and _can_see(eye, target):
			aiming = true
			if not _was_aiming and _alert_cooldown <= 0.0:
				_audio.play(&"alert", false, -2.0)
				_alert_cooldown = 5.0
			pitch = atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
			_turn_toward(to_target, delta)
			_cooldown -= delta
			var flat := Vector3(to_target.x, 0.0, to_target.z).normalized()
			var facing := -pivot.global_transform.basis.z
			if _cooldown <= 0.0 and facing.dot(flat) > 0.97:
				_cooldown = fire_interval
				_shoot(target)

	_was_aiming = aiming
	character.animate(delta, 0.0, true, aiming, pitch)


func take_damage(amount: int, _source: Node = null) -> void:
	if _dead:
		return
	health -= amount
	character.pulse()
	if health <= 0:
		_dead = true
		_audio.stop_idle()
		_audio.play(&"death", true)
		Game.spawn_burst(pivot.global_position + Vector3(0.0, 0.7, 0.0), Color(1.0, 0.5, 0.1), 1.2, 0.4)
		queue_free()
	else:
		_audio.play(&"hurt")


func _can_see(from: Vector3, target: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, target, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit["collider"] == _player


func _turn_toward(to_target: Vector3, delta: float) -> void:
	var yaw := atan2(-to_target.x, -to_target.z)
	var t := 1.0 - exp(-turn_speed * delta)
	var rot := pivot.global_rotation
	rot.y = lerp_angle(rot.y, yaw, t)
	pivot.global_rotation = rot


func _shoot(target: Vector3) -> void:
	if bullet_scene == null:
		return
	_audio.play(&"shoot")
	var dir := (target - muzzle.global_position).normalized()
	dir += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * accuracy_spread

	var bullet = bullet_scene.instantiate()
	get_tree().current_scene.add_child(bullet)
	bullet.launch(muzzle.global_position, dir, bullet_damage, ENEMY_BULLET_MASK, bullet_speed, BULLET_COLOR)
