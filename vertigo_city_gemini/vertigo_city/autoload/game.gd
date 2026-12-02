extends Node
## Autoload "Game" : changement de scène (avec fondu), progression des niveaux,
## configuration des entrées clavier / souris / manette et petits effets partagés.

const MAIN_MENU := "res://scenes/main_menu.tscn"

## Liste ordonnée des niveaux. Ajoute ici level_02, level_03... et le boss à la fin.
const LEVELS: Array[String] = [
	"res://scenes/levels/level_01.tscn"
	,"res://scenes/levels/level_02.tscn"
	,"res://scenes/levels/level_03.tscn"
]

var level_index := 0
## Message affiché une seule fois dans le menu principal (ex : fin de démo).
var menu_message := ""
## Case "Cinématiques d'intro" du menu principal.
var play_cinematics := true

var _skip_next_intro := false

var _fade_rect: ColorRect
var _transitioning := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	_setup_fade()


# --------------------------------------------------------------------------
# Scènes / niveaux
# --------------------------------------------------------------------------

func start_game() -> void:
	level_index = 0
	change_scene(LEVELS[0])


func restart_level() -> void:
	_skip_next_intro = true  # pas de cinématique quand on recommence
	change_scene(LEVELS[level_index])


## Appelée par chaque niveau au chargement : doit-on jouer la cinématique d'intro ?
func should_play_intro() -> bool:
	var play := play_cinematics and not _skip_next_intro
	_skip_next_intro = false
	return play


func next_level() -> void:
	level_index += 1
	if level_index >= LEVELS.size():
		level_index = 0
		menu_message = "Bravo, fin de la démo !"
		go_to_menu()
	else:
		change_scene(LEVELS[level_index])


func go_to_menu() -> void:
	change_scene(MAIN_MENU)


func change_scene(path: String) -> void:
	if _transitioning:
		return
	_transitioning = true
	get_tree().paused = false

	var tween := create_tween()
	tween.tween_property(_fade_rect, "color:a", 1.0, 0.25)
	await tween.finished

	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame

	tween = create_tween()
	tween.tween_property(_fade_rect, "color:a", 0.0, 0.25)
	await tween.finished
	_transitioning = false


func set_mouse_captured(captured: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


# --------------------------------------------------------------------------
# Effet visuel partagé : petite sphère lumineuse qui rétrécit (impacts, explosions...)
# --------------------------------------------------------------------------

func spawn_burst(pos: Vector3, color: Color = Color(1.0, 0.8, 0.3), radius: float = 0.25, duration: float = 0.2) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	sphere.material = mat

	var instance := MeshInstance3D.new()
	instance.mesh = sphere
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(instance)
	instance.global_position = pos

	var tween := instance.create_tween()
	tween.tween_property(instance, "scale", Vector3.ZERO, duration)
	tween.tween_callback(instance.queue_free)


# --------------------------------------------------------------------------
# Fondu entre les scènes
# --------------------------------------------------------------------------

func _setup_fade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade_rect)
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# --------------------------------------------------------------------------
# Entrées : créées par code (touches PHYSIQUES => ZQSD sur AZERTY, WASD sur QWERTY).
# Si une action existe déjà dans Projet > Paramètres > Map des entrées, elle est conservée.
# --------------------------------------------------------------------------

func _setup_input() -> void:
	_add_action(&"move_forward", [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_add_action(&"move_back", [_key(KEY_S), _key(KEY_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_add_action(&"move_left", [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_add_action(&"move_right", [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_add_action(&"look_left", [_axis(JOY_AXIS_RIGHT_X, -1.0)])
	_add_action(&"look_right", [_axis(JOY_AXIS_RIGHT_X, 1.0)])
	_add_action(&"look_up", [_axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_add_action(&"look_down", [_axis(JOY_AXIS_RIGHT_Y, 1.0)])
	_add_action(&"jump", [_key(KEY_SPACE), _button(JOY_BUTTON_A)])
	_add_action(&"sprint", [_key(KEY_SHIFT), _button(JOY_BUTTON_LEFT_STICK)])
	_add_action(&"shoot", [
		_mouse(MOUSE_BUTTON_LEFT),
		_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0),
		_button(JOY_BUTTON_RIGHT_SHOULDER),
	])
	_add_action(&"pause", [_key(KEY_ESCAPE), _button(JOY_BUTTON_START)])


func _add_action(action: StringName, events: Array, deadzone: float = 0.2) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, deadzone)
	for event in events:
		InputMap.action_add_event(action, event)


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	return event


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	return event


func _button(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	return event


func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event
