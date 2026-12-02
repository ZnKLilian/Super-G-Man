extends CharacterBody3D

signal health_changed(current: int, maximum: int)
signal died
signal respawned

const BULLET_MASK := 1 | 4
const BULLET_COLOR := Color(1.0, 0.9, 0.35)

@export_group("Mouvement")
@export var move_speed := 7.0
@export var sprint_multiplier := 1.5
@export var acceleration := 45.0
@export var air_acceleration := 20.0
@export var friction := 50.0
@export var turn_speed := 12.0

@export_group("Saut")
@export var gravity := 24.0
@export var jump_velocity := 9.0
@export var air_jump_velocity := 8.0
@export var max_air_jumps := 1
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.12
@export_range(0.0, 1.0) var jump_cut := 0.5
@export var max_fall_speed := 40.0
@export var kill_height := -15.0
@export var fall_penalty := 15

@export_group("Combat")
@export var max_health := 100
@export var fire_rate := 7.0
@export var bullet_damage := 10
@export var bullet_speed := 80.0
@export var aim_distance := 200.0
@export var invulnerability_time := 0.25
@export var bullet_scene: PackedScene

@export_group("Caméra")
@export var mouse_sensitivity := 0.0022
@export var stick_sensitivity := 3.0
@export_range(-89.0, 0.0) var pitch_min_deg := -70.0
@export_range(0.0, 89.0) var pitch_max_deg := 45.0

@export_group("Apparence")
@export var photo: Texture2D
@export var photo_material: Material

@export_group("Audio")
@export var use_default_sounds := true
@export var audio_volume_db := -2.0
@export var idle_interval := Vector2(7.0, 14.0)
@export var sound_idle: Array[AudioStream] = []
@export var sound_shoot: Array[AudioStream] = []
@export var sound_jump: Array[AudioStream] = []
@export var sound_double_jump: Array[AudioStream] = []
@export var sound_step: Array[AudioStream] = []
@export var sound_land: Array[AudioStream] = []
@export var sound_hurt: Array[AudioStream] = []
@export var sound_death: Array[AudioStream] = []
@export var sound_fall: Array[AudioStream] = []
@export var sound_checkpoint: Array[AudioStream] = []

var health := 100
var respawn_position := Vector3.ZERO

var _coyote_timer := 0.0
var _jump_buffer_timer := 0.0
var _air_jumps_left := 0
var _fire_cooldown := 0.0
var _aim_timer := 0.0
var _invuln_timer := 0.0
var _step_timer := 0.0
var _was_on_floor := true
var _dead := false
var _audio: EntityAudio

@onready var model: Node3D = $Model
@onready var muzzle: Marker3D = $Model/Muzzle
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var character = $Model/Character


func _ready() -> void:
	health = max_health
	respawn_position = global_position
	_air_jumps_left = max_air_jumps
	spring_arm.rotation.x = deg_to_rad(-15.0)
	if character.photo != photo:
		character.photo = photo
	if character.photo_material != photo_material:
		character.photo_material = photo_material
	_setup_audio()
	health_changed.emit(health, max_health)


func _setup_audio() -> void:
	_audio = get_node_or_null("EntityAudio") as EntityAudio
	if _audio == null:
		_audio = EntityAudio.new()
		_audio.name = "EntityAudio"
		add_child(_audio)
	_audio.spatial = false
	_audio.volume_db = audio_volume_db
	_audio.idle_loop = false
	_audio.idle_volume_db = -10.0
	_audio.idle_interval = idle_interval
	_audio.setup({
		&"idle": EntityAudio.resolve_streams(sound_idle, "res://assets/audio/player/idle.wav", use_default_sounds),
		&"shoot": EntityAudio.resolve_streams(sound_shoot, "res://assets/audio/player/shoot.wav", use_default_sounds),
		&"jump": EntityAudio.resolve_streams(sound_jump, "res://assets/audio/player/jump.wav", use_default_sounds),
		&"double_jump": EntityAudio.resolve_streams(sound_double_jump, "res://assets/audio/player/double_jump.wav", use_default_sounds),
		&"step": EntityAudio.resolve_streams(sound_step, "res://assets/audio/player/step.wav", use_default_sounds),
		&"land": EntityAudio.resolve_streams(sound_land, "res://assets/audio/player/land.wav", use_default_sounds),
		&"hurt": EntityAudio.resolve_streams(sound_hurt, "res://assets/audio/player/hurt.wav", use_default_sounds),
		&"death": EntityAudio.resolve_streams(sound_death, "res://assets/audio/player/death.wav", use_default_sounds),
		&"fall": EntityAudio.resolve_streams(sound_fall, "res://assets/audio/player/fall.wav", use_default_sounds),
		&"checkpoint": EntityAudio.resolve_streams(sound_checkpoint, "res://assets/audio/player/checkpoint.wav", use_default_sounds),
	})


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_rotate_camera(-event.relative.x * mouse_sensitivity, -event.relative.y * mouse_sensitivity)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Game.set_mouse_captured(true)


func _physics_process(delta: float) -> void:
	if global_position.y < kill_height:
		_fall_respawn()
		return

	_fire_cooldown -= delta
	_aim_timer -= delta
	_invuln_timer -= delta

	_handle_camera_stick(delta)
	var direction := _get_move_direction()
	_apply_horizontal(direction, delta)
	_apply_vertical(delta)
	_handle_shooting()
	_update_model_rotation(direction, delta)

	var pre_vel_y := velocity.y
	move_and_slide()

	var on_floor := is_on_floor()
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	if not _was_on_floor and on_floor and pre_vel_y < -4.5:
		_audio.play(&"land", false, -4.0)
	_was_on_floor = on_floor

	if on_floor and ground_speed > 1.2:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_audio.play(&"step", false, -8.0)
			_step_timer = 0.27 if Input.is_action_pressed("sprint") else 0.39
	else:
		_step_timer = 0.1

	character.animate(delta, ground_speed, on_floor, _aim_timer > 0.0, spring_arm.rotation.x)


func _rotate_camera(yaw_delta: float, pitch_delta: float) -> void:
	camera_pivot.rotation.y += yaw_delta
	spring_arm.rotation.x = clampf(
		spring_arm.rotation.x + pitch_delta,
		deg_to_rad(pitch_min_deg),
		deg_to_rad(pitch_max_deg)
	)


func _handle_camera_stick(delta: float) -> void:
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look != Vector2.ZERO:
		_rotate_camera(-look.x * stick_sensitivity * delta, -look.y * stick_sensitivity * delta)


func _get_move_direction() -> Vector3:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var yaw_basis := Basis(Vector3.UP, camera_pivot.global_rotation.y)
	return yaw_basis * Vector3(input_dir.x, 0.0, input_dir.y)


func _apply_horizontal(direction: Vector3, delta: float) -> void:
	var on_floor := is_on_floor()
	var speed := move_speed
	if Input.is_action_pressed("sprint"):
		speed *= sprint_multiplier

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if direction != Vector3.ZERO:
		var accel := acceleration if on_floor else air_acceleration
		horizontal = horizontal.move_toward(direction * speed, accel * delta)
	else:
		var decel := friction if on_floor else air_acceleration * 0.25
		horizontal = horizontal.move_toward(Vector3.ZERO, decel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _apply_vertical(delta: float) -> void:
	if is_on_floor():
		_coyote_timer = coyote_time
		_air_jumps_left = max_air_jumps
	else:
		_coyote_timer -= delta
		velocity.y = maxf(velocity.y - gravity * delta, -max_fall_speed)

	if Input.is_action_just_pressed("jump"):
		_jump_buffer_timer = jump_buffer_time
	else:
		_jump_buffer_timer -= delta

	if _jump_buffer_timer > 0.0:
		if _coyote_timer > 0.0:
			velocity.y = jump_velocity
			_coyote_timer = 0.0
			_jump_buffer_timer = 0.0
			_audio.play(&"jump", false, -3.0)
		elif _air_jumps_left > 0:
			velocity.y = air_jump_velocity
			_air_jumps_left -= 1
			_jump_buffer_timer = 0.0
			_audio.play(&"double_jump", false, -2.0)
			Game.spawn_burst(global_position + Vector3(0, 0.1, 0), Color(0.6, 0.9, 1.0), 0.35, 0.25)

	if Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= jump_cut


func _update_model_rotation(direction: Vector3, delta: float) -> void:
	var aiming := _aim_timer > 0.0
	var target_yaw := model.rotation.y
	if aiming:
		target_yaw = camera_pivot.global_rotation.y
	elif direction.length() > 0.1:
		target_yaw = atan2(-direction.x, -direction.z)
	else:
		return
	var speed := turn_speed * (2.5 if aiming else 1.0)
	model.rotation.y = lerp_angle(model.rotation.y, target_yaw, 1.0 - exp(-speed * delta))


func _handle_shooting() -> void:
	if Input.is_action_pressed("shoot") and _fire_cooldown <= 0.0 			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_shoot()


func _shoot() -> void:
	if bullet_scene == null:
		return
	if _aim_timer <= 0.0:
		model.rotation.y = camera_pivot.global_rotation.y
	_fire_cooldown = 1.0 / fire_rate
	_aim_timer = 0.5
	_audio.play(&"shoot", false, -3.0)

	var target := _get_aim_point()
	var origin := muzzle.global_position
	var dir := (target - origin).normalized()

	var bullet = bullet_scene.instantiate()
	get_tree().current_scene.add_child(bullet)
	bullet.launch(origin, dir, bullet_damage, BULLET_MASK, bullet_speed, BULLET_COLOR)


func _get_aim_point() -> Vector3:
	var screen_center := get_viewport().get_visible_rect().size * 0.5
	var ray_origin := camera.project_ray_origin(screen_center)
	var ray_dir := camera.project_ray_normal(screen_center)
	var start := ray_origin + ray_dir * ray_origin.distance_to(camera_pivot.global_position)
	var end := ray_origin + ray_dir * aim_distance
	var query := PhysicsRayQueryParameters3D.create(start, end, BULLET_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return end
	return hit["position"]


func take_damage(amount: int, _source: Node = null) -> void:
	if _dead or _invuln_timer > 0.0:
		return
	_invuln_timer = invulnerability_time
	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)
	if health == 0:
		_die()
	else:
		_audio.play(&"hurt")


func set_checkpoint(pos: Vector3) -> void:
	if respawn_position != pos:
		respawn_position = pos
		if _audio != null:
			_audio.play(&"checkpoint")


func respawn(full_heal: bool = true) -> void:
	_dead = false
	model.visible = true
	global_position = respawn_position
	velocity = Vector3.ZERO
	_invuln_timer = 1.0
	_was_on_floor = true
	if full_heal:
		health = max_health
	set_physics_process(true)
	_audio.start_idle()
	health_changed.emit(health, max_health)
	respawned.emit()


func _die() -> void:
	_dead = true
	velocity = Vector3.ZERO
	set_physics_process(false)
	model.visible = false
	_audio.stop_idle()
	_audio.play(&"death")
	Game.spawn_burst(global_position + Vector3(0.0, 0.7, 0.0), Color(0.3, 0.6, 1.0), 1.0, 0.4)
	died.emit()
	await get_tree().create_timer(1.6, false).timeout
	if is_inside_tree():
		respawn(true)


func _fall_respawn() -> void:
	_audio.play(&"fall")
	health = maxi(health - fall_penalty, 1)
	respawn(false)
