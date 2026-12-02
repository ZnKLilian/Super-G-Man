extends Node3D
## Script commun à tous les niveaux (à mettre sur le noeud racine du niveau).
## Le niveau doit contenir : un noeud "Goal" (scène goal.tscn), un joueur (groupe "player")
## et un HUD. Optionnel : un noeud "IntroCinematic" (intro_cinematic.gd) joué au démarrage.
## Pour un niveau de boss, remplace l'objectif par la mort du boss en appelant
## complete_level() toi-même.

signal completed

@export var level_title := "Niveau"
## Délai avant de passer au niveau suivant une fois l'objectif atteint.
@export var next_level_delay := 2.5

var _finished := false

@onready var goal = $Goal
@onready var intro = get_node_or_null("IntroCinematic")


func _ready() -> void:
	Game.set_mouse_captured(true)
	goal.reached.connect(complete_level)
	if Game.should_play_intro() and intro != null:
		_play_intro()


func complete_level() -> void:
	if _finished:
		return
	_finished = true
	completed.emit()
	await get_tree().create_timer(next_level_delay).timeout
	Game.next_level()


## Cinématique d'intro : le jeu est en pause (joueur, ennemis, projectiles) et le HUD est caché.
func _play_intro() -> void:
	var hud = get_node_or_null("HUD")
	if hud:
		hud.hide()
	get_tree().paused = true
	intro.play()
	await intro.finished
	get_tree().paused = false
	if hud:
		hud.show()
