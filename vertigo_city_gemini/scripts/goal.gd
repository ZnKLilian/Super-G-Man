extends Area3D
## Zone d'arrivée d'un niveau. Émet "reached" quand le joueur entre dedans.

signal reached


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		reached.emit()
