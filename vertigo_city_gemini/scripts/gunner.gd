extends StaticBody3D
## Ennemi "tireur" : un cube-personnage immobile qui se tourne vers le joueur quand il le voit,
## lève le bras et tire des projectiles (lents, donc esquivables).

const ENEMY_BULLET_MASK := 1 | 2  # touche : calque 1 (monde) + calque 2 (joueur)
const BULLET_COLOR := Color(1.0, 0.25, 0.2)

@export_group("Apparence")
## La photo de ton ami (carrée de préférence).
@export var photo: Texture2D
## Optionnel : un Material à ta façon pour le cube (remplace "photo").
@export var photo_material: Material
## Direction du regard au repos, en degrés (180 = vers +Z, la rue ; -90 = vers +X ; 90 = vers -X).
@export var idle_yaw_deg := 180.0

@export_group("Combat")
@export var max_health := 40
@export var detection_range := 30.0
@export var fire_interval := 1.3
@export var bullet_damage := 8
@export var bullet_speed := 28.0
## Imprécision du tir (0 = parfait).
@export var accuracy_spread := 0.04
@export var turn_speed := 5.0
@export var bullet_scene: PackedScene

var health := 0

var _player: Node3D
var _cooldown := 0.0
var _dead := false

@onready var pivot: Node3D = $Pivot
@onready var character = $Pivot/Character
@onready var muzzle: Marker3D = $Pivot/Muzzle


func _ready() -> void:
	health = max_health
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_cooldown = randf_range(0.5, fire_interval)
	pivot.rotation.y = deg_to_rad(idle_yaw_deg)
	if photo != null:
		character.photo = photo
	if photo_material != null:
		character.photo_material = photo_material


func _physics_process(delta: float) -> void:
	if _dead:
		return
	var pitch := 0.0
	var aiming := false

	if _player != null:
		var eye := pivot.global_position + Vector3(0.0, 1.0, 0.0)
		var target := _player.global_position + Vector3(0.0, 0.8, 0.0)
		var to_target := target - eye
		if to_target.length() <= detection_range and _can_see(eye, target):
			aiming = true
			pitch = atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
			_turn_toward(to_target, delta)
			_cooldown -= delta
			var flat := Vector3(to_target.x, 0.0, to_target.z).normalized()
			var facing := -pivot.global_transform.basis.z
			if _cooldown <= 0.0 and facing.dot(flat) > 0.97:
				_cooldown = fire_interval
				_shoot(target)

	character.animate(delta, 0.0, true, aiming, pitch)


func take_damage(amount: int, _source: Node = null) -> void:
	if _dead:
		return
	health -= amount
	character.pulse()
	if health <= 0:
		_dead = true
		Game.spawn_burst(pivot.global_position + Vector3(0.0, 0.7, 0.0), Color(1.0, 0.5, 0.1), 1.2, 0.4)
		queue_free()


## Vrai si aucun obstacle n'est entre l'ennemi et le joueur.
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
	var dir := (target - muzzle.global_position).normalized()
	dir += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * accuracy_spread

	var bullet = bullet_scene.instantiate()
	get_tree().current_scene.add_child(bullet)
	bullet.launch(muzzle.global_position, dir, bullet_damage, ENEMY_BULLET_MASK, bullet_speed, BULLET_COLOR)
