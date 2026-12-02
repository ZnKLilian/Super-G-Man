extends Control
## Menu principal.

@onready var play_button: Button = %PlayButton
@onready var quit_button: Button = %QuitButton
@onready var cinematics_check: CheckButton = %CinematicsCheck
@onready var message_label: Label = %MessageLabel


func _ready() -> void:
	Game.set_mouse_captured(false)
	play_button.pressed.connect(Game.start_game)
	quit_button.pressed.connect(get_tree().quit)

	cinematics_check.button_pressed = Game.play_cinematics
	cinematics_check.toggled.connect(func(on: bool) -> void: Game.play_cinematics = on)

	message_label.text = Game.menu_message
	message_label.visible = Game.menu_message != ""
	Game.menu_message = ""

	play_button.grab_focus()
