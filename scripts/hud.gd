extends CanvasLayer
## HUD : barre de vie, titre du niveau, flash de dégâts, messages et menu pause.
## process_mode = Always (réglé dans la scène) pour continuer à fonctionner pendant la pause.

@onready var health_bar: ProgressBar = %HealthBar
@onready var title_label: Label = %TitleLabel
@onready var message_label: Label = %MessageLabel
@onready var damage_flash: ColorRect = %DamageFlash
@onready var pause_menu: Control = %PauseMenu
@onready var resume_button: Button = %ResumeButton
@onready var restart_button: Button = %RestartButton
@onready var main_menu_button: Button = %MainMenuButton

var _last_health := -1


func _ready() -> void:
	pause_menu.hide()
	message_label.hide()
	resume_button.pressed.connect(_set_paused.bind(false))
	restart_button.pressed.connect(Game.restart_level)
	main_menu_button.pressed.connect(Game.go_to_menu)

	# Le HUD est un enfant du niveau : on lit son titre et on écoute sa fin.
	var level = get_parent()
	if "level_title" in level:
		title_label.text = level.level_title
	if level.has_signal("completed"):
		level.completed.connect(_on_level_completed)

	# Différé : tous les noeuds du niveau sont prêts quand on se branche sur le joueur.
	_bind_player.call_deferred()


func _bind_player() -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return
	player.health_changed.connect(_on_health_changed)
	player.died.connect(_on_player_died)
	player.respawned.connect(message_label.hide)
	_on_health_changed(player.health, player.max_health)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()


func _set_paused(value: bool) -> void:
	get_tree().paused = value
	pause_menu.visible = value
	Game.set_mouse_captured(not value)
	if value:
		resume_button.grab_focus()


func _on_health_changed(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	if _last_health >= 0 and current < _last_health:
		damage_flash.color.a = 0.35
		create_tween().tween_property(damage_flash, "color:a", 0.0, 0.35)
	_last_health = current


func _on_player_died() -> void:
	message_label.text = "ÉLIMINÉ"
	message_label.show()


func _on_level_completed() -> void:
	message_label.text = "NIVEAU TERMINÉ !"
	message_label.show()
