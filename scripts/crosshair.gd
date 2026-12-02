extends Control
## Viseur dessiné par code. Place ce Control au centre de l'écran (ancres 0.5 / 0.5).

@export var color := Color(1, 1, 1, 0.9)
@export var gap := 5.0
@export var length := 9.0
@export var thickness := 2.0


func _draw() -> void:
	for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(dir * gap, dir * (gap + length), color, thickness)
	draw_circle(Vector2.ZERO, 1.5, color)
