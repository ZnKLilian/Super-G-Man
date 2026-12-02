extends Area3D
## Checkpoint : quand le joueur le touche, il y réapparaîtra après une chute ou une mort.
## Place le noeud à la surface de la plateforme (le balise s'élève au-dessus).

const IDLE_COLOR := Color(0.3, 0.6, 1.0)
const ACTIVE_COLOR := Color(0.3, 1.0, 0.45)

var _activated := false

@onready var beacon: CSGCylinder3D = $Beacon


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_set_color(IDLE_COLOR)


func _on_body_entered(body: Node3D) -> void:
	if _activated or not body.is_in_group("player"):
		return
	_activated = true
	body.set_checkpoint(global_position + Vector3(0.0, 0.3, 0.0))
	_set_color(ACTIVE_COLOR)
	Game.spawn_burst(global_position + Vector3.UP, ACTIVE_COLOR, 0.8, 0.4)


func _set_color(color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	beacon.material = mat
