extends Node3D
## Projectile générique (joueur ET ennemis). Avance en ligne droite et teste les collisions
## avec un rayon à chaque frame (pas de "tunneling" même à grande vitesse).

@export var lifetime := 3.0

var direction := Vector3.FORWARD
var speed := 60.0
var damage := 10
var hit_mask := 1
var _age := 0.0

@onready var mesh: MeshInstance3D = $Mesh


## À appeler APRÈS add_child().
func launch(from: Vector3, dir: Vector3, dmg: int, mask: int, spd: float, color: Color) -> void:
	direction = dir.normalized()
	damage = dmg
	hit_mask = mask
	speed = spd
	global_position = from
	var up := Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT
	look_at(from + direction, up)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mesh.material_override = mat


func _physics_process(delta: float) -> void:
	var from := global_position
	var to := from + direction * speed * delta

	var query := PhysicsRayQueryParameters3D.create(from, to, hit_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var collider: Object = hit["collider"]
		if collider and collider.has_method("take_damage"):
			collider.take_damage(damage)
		Game.spawn_burst(hit["position"], Color(1.0, 0.7, 0.2), 0.15, 0.15)
		queue_free()
		return

	global_position = to
	_age += delta
	if _age >= lifetime:
		queue_free()
