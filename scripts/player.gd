extends CharacterBody3D
## Joueur : déplacement platformer 3D + tir à la 3e personne (caméra par-dessus l'épaule).
## Convention : "l'avant" du modèle est l'axe -Z. Le noeud racine ne doit pas être tourné.

signal health_changed(current: int, maximum: int)
signal died
signal respawned

const BULLET_MASK := 1 | 4  # le tir touche : calque 1 (monde) + calque 3 (ennemis)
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
## Multiplicateur de vitesse verticale quand on relâche le saut (saut variable).
@export_range(0.0, 1.0) var jump_cut := 0.5
@export var max_fall_speed := 40.0
## En dessous de cette hauteur, le joueur est ramené au dernier checkpoint.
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
## Ta photo (carrée de préférence) : affichée sur les 6 faces du cube-personnage.
@export var photo: Texture2D
## Optionnel : un Material à ta façon pour le cube (remplace "photo").
@export var photo_material: Material

var health := 100
var respawn_position := Vector3.ZERO

var _coyote_timer := 0.0
var _jump_buffer_timer := 0.0
var _air_jumps_left := 0
var _fire_cooldown := 0.0
var _aim_timer := 0.0
var _invuln_timer := 0.0
var _dead := false

@onready var model: Node3D = $Model
@onready var muzzle: Marker3D = $Model/Muzzle
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var character = $Model/Character  # cube-personnage (blocky_character.gd)


func _ready() -> void:
	health = max_health
	respawn_position = global_position
	_air_jumps_left = max_air_jumps
	spring_arm.rotation.x = deg_to_rad(-15.0)
	if photo != null:
		character.photo = photo
	if photo_material != null:
		character.photo_material = photo_material
	health_changed.emit(health, max_health)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_rotate_camera(-event.relative.x * mouse_sensitivity, -event.relative.y * mouse_sensitivity)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# Si la souris a été libérée (alt-tab...), un clic la recapture.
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
	move_and_slide()
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	character.animate(delta, ground_speed, is_on_floor(), _aim_timer > 0.0, spring_arm.rotation.x)


# --------------------------------------------------------------------------
# Caméra
# --------------------------------------------------------------------------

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


# --------------------------------------------------------------------------
# Mouvement
# --------------------------------------------------------------------------

func _get_move_direction() -> Vector3:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# Le déplacement est relatif à l'orientation (yaw) de la caméra.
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
			# Saut normal (ou saut "coyote" juste après avoir quitté un bord).
			velocity.y = jump_velocity
			_coyote_timer = 0.0
			_jump_buffer_timer = 0.0
		elif _air_jumps_left > 0:
			# Double saut.
			velocity.y = air_jump_velocity
			_air_jumps_left -= 1
			_jump_buffer_timer = 0.0
			Game.spawn_burst(global_position + Vector3(0, 0.1, 0), Color(0.6, 0.9, 1.0), 0.35, 0.25)

	# Saut variable : relâcher la touche coupe la montée.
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


# --------------------------------------------------------------------------
# Tir
# --------------------------------------------------------------------------

func _handle_shooting() -> void:
	if Input.is_action_pressed("shoot") and _fire_cooldown <= 0.0 \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_shoot()


func _shoot() -> void:
	if bullet_scene == null:
		return
	if _aim_timer <= 0.0:
		# Début d'une rafale : on tourne le modèle vers la visée immédiatement.
		model.rotation.y = camera_pivot.global_rotation.y
	_fire_cooldown = 1.0 / fire_rate
	_aim_timer = 0.5

	var target := _get_aim_point()
	var origin := muzzle.global_position
	var dir := (target - origin).normalized()

	var bullet = bullet_scene.instantiate()
	get_tree().current_scene.add_child(bullet)
	bullet.launch(origin, dir, bullet_damage, BULLET_MASK, bullet_speed, BULLET_COLOR)


## Point visé par le viseur (centre de l'écran) : on lance un rayon depuis la caméra.
func _get_aim_point() -> Vector3:
	var screen_center := get_viewport().get_visible_rect().size * 0.5
	var ray_origin := camera.project_ray_origin(screen_center)
	var ray_dir := camera.project_ray_normal(screen_center)
	# Le rayon démarre au niveau du joueur : on ignore ce qui se trouve entre la caméra et lui.
	var start := ray_origin + ray_dir * ray_origin.distance_to(camera_pivot.global_position)
	var end := ray_origin + ray_dir * aim_distance
	var query := PhysicsRayQueryParameters3D.create(start, end, BULLET_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return end
	return hit["position"]


# --------------------------------------------------------------------------
# Vie / mort / checkpoints
# --------------------------------------------------------------------------

func take_damage(amount: int, _source: Node = null) -> void:
	if _dead or _invuln_timer > 0.0:
		return
	_invuln_timer = invulnerability_time
	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)
	if health == 0:
		_die()


func set_checkpoint(pos: Vector3) -> void:
	respawn_position = pos


func respawn(full_heal: bool = true) -> void:
	_dead = false
	model.visible = true
	global_position = respawn_position
	velocity = Vector3.ZERO
	_invuln_timer = 1.0
	if full_heal:
		health = max_health
	set_physics_process(true)
	health_changed.emit(health, max_health)
	respawned.emit()


func _die() -> void:
	_dead = true
	velocity = Vector3.ZERO
	set_physics_process(false)
	model.visible = false
	Game.spawn_burst(global_position + Vector3(0.0, 0.7, 0.0), Color(0.3, 0.6, 1.0), 1.0, 0.4)
	died.emit()
	await get_tree().create_timer(1.6).timeout
	respawn(true)


func _fall_respawn() -> void:
	# Une chute coûte un peu de vie mais ne tue jamais.
	health = maxi(health - fall_penalty, 1)
	respawn(false)
