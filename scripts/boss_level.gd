extends "res://scripts/level_base.gd"
## Niveau de boss : se termine à la mort du boss (pas d'objectif à atteindre).
## Hérite de level_base.gd (cinématique d'intro, titre, fin de niveau...).

@onready var boss = $Boss


func _ready() -> void:
	super()
	# Le noeud Goal exigé par level_base.gd reste en place mais inactif.
	goal.visible = false
	goal.set_deferred("monitoring", false)
	boss.died.connect(_on_boss_died)


func _on_boss_died() -> void:
	await get_tree().create_timer(2.5, false).timeout
	complete_level()
