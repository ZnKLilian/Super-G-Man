extends Node3D
## Cinématique d'introduction d'un niveau (à placer comme enfant de la racine du niveau).
##
## Contenu : des enfants "plans" (cinematic_shot.gd) joués dans l'ordre, puis un fondu
## enchaîné vers la caméra du joueur. Bandes noires, sous-titres et titre du niveau inclus.
## Le jeu est mis en pause pendant la cinématique (géré par level_base.gd).
## N'importe quelle touche / clic / bouton de manette la passe.

signal finished

@export var skippable := true
@export var show_level_title := true
## Durée du fondu final vers la caméra du joueur.
@export var blend_duration := 0.9
@export var bar_height := 80.0

enum Phase { IDLE, SHOTS, BLEND, DONE }

var _phase := Phase.IDLE
var _shots: Array = []
var _index := 0
var _elapsed := 0.0
var _clock := 0.0
var _player
var _camera: Camera3D
var _blend_from := Transform3D.IDENTITY
var _blend_fov_from := 70.0

var _ui: CanvasLayer
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _caption: Label
var _title: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Lance la cinématique. Le signal "finished" est émis à la fin (ou si on la passe).
func play() -> void:
	_shots.clear()
	for child in get_children():
		if child is Marker3D and "duration" in child:
			_shots.append(child)
	_player = get_tree().get_first_node_in_group("player")
	if _shots.is_empty() or _player == null:
		finished.emit.call_deferred()
		return

	_build_ui()
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.make_current()
	_clock = 0.0
	_phase = Phase.SHOTS
	_start_shot(0)


func _process(delta: float) -> void:
	_clock += delta
	match _phase:
		Phase.SHOTS:
			_process_shots(delta)
		Phase.BLEND:
			_process_blend(delta)


func _input(event: InputEvent) -> void:
	if not skippable or _phase == Phase.IDLE or _phase == Phase.DONE or _clock < 0.4:
		return
	var pressed := false
	if event is InputEventKey:
		pressed = event.pressed and not event.echo
	elif event is InputEventMouseButton or event is InputEventJoypadButton:
		pressed = event.pressed
	if pressed:
		get_viewport().set_input_as_handled()  # évite que Échap ouvre aussi le menu pause
		_finish()


# --------------------------------------------------------------------------
# Plans
# --------------------------------------------------------------------------

func _start_shot(index: int) -> void:
	_index = index
	_elapsed = 0.0
	var shot = _shots[index]
	_caption.text = shot.caption
	_caption.modulate.a = 0.0
	_apply_shot(shot, 0.0)


func _process_shots(delta: float) -> void:
	_elapsed += delta
	var shot = _shots[_index]
	var duration := maxf(shot.duration, 0.1)
	_apply_shot(shot, clampf(_elapsed / duration, 0.0, 1.0))

	# Sous-titre : fondu entrant / sortant.
	_caption.modulate.a = clampf(minf(_elapsed, duration - _elapsed) / 0.4, 0.0, 1.0)
	# Titre du niveau pendant les premières secondes.
	_title.modulate.a = clampf(minf(_clock, 2.8 - _clock) / 0.5, 0.0, 1.0)

	if _elapsed >= duration:
		if _index + 1 >= _shots.size():
			_begin_blend()
		else:
			_start_shot(_index + 1)


func _apply_shot(shot, t: float) -> void:
	var e := t * t * (3.0 - 2.0 * t)  # démarrage et arrivée en douceur
	var start: Vector3 = shot.global_position
	var cam_pos := start.lerp(start + shot.travel, e)
	var cam_basis: Basis = shot.global_transform.basis.orthonormalized()
	_camera.global_transform = Transform3D(cam_basis, cam_pos)

	if not shot.look_target_path.is_empty():
		var target = shot.get_node_or_null(shot.look_target_path)
		if target is Node3D:
			var direction: Vector3 = target.global_position + shot.look_offset - cam_pos
			if direction.length() > 0.01 and absf(direction.normalized().y) < 0.999:
				_camera.look_at(cam_pos + direction)
	_camera.fov = lerpf(shot.fov_start, shot.fov_end, e)


# --------------------------------------------------------------------------
# Fondu vers la caméra du joueur
# --------------------------------------------------------------------------

func _begin_blend() -> void:
	_phase = Phase.BLEND
	_elapsed = 0.0
	_blend_from = _camera.global_transform
	_blend_fov_from = _camera.fov
	_caption.text = ""
	_slide_bars(false)


func _process_blend(delta: float) -> void:
	_elapsed += delta
	var t := clampf(_elapsed / maxf(blend_duration, 0.05), 0.0, 1.0)
	var e := t * t * (3.0 - 2.0 * t)
	var target := _gameplay_camera_transform()
	var q := _blend_from.basis.get_rotation_quaternion().slerp(target.basis.get_rotation_quaternion(), e)
	_camera.global_transform = Transform3D(Basis(q), _blend_from.origin.lerp(target.origin, e))
	_camera.fov = lerpf(_blend_fov_from, _player.camera.fov, e)
	if t >= 1.0:
		_finish()


## Position où la caméra du joueur sera une fois le jeu relancé (son SpringArm ne se met à
## jour qu'en physique, donc on la calcule à la main).
func _gameplay_camera_transform() -> Transform3D:
	var arm: SpringArm3D = _player.spring_arm
	var t := arm.global_transform
	return Transform3D(t.basis.orthonormalized(), t * Vector3(0.0, 0.0, arm.spring_length))


func _finish() -> void:
	if _phase == Phase.DONE:
		return
	_phase = Phase.DONE
	_camera.global_transform = _gameplay_camera_transform()
	_camera.fov = _player.camera.fov
	finished.emit()
	# On garde la caméra de cinématique 2 frames le temps que le SpringArm se place.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if is_instance_valid(_player):
		_player.camera.make_current()
	_ui.queue_free()
	_camera.queue_free()


# --------------------------------------------------------------------------
# Interface (bandes noires, sous-titres, titre) : construite par code
# --------------------------------------------------------------------------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 40
	add_child(_ui)

	_bar_top = _make_bar(Control.PRESET_TOP_WIDE)
	_bar_bottom = _make_bar(Control.PRESET_BOTTOM_WIDE)
	_slide_bars(true)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 64)
	_title.add_theme_constant_override("outline_size", 12)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	var level = get_parent()
	if show_level_title and "level_title" in level:
		_title.text = level.level_title
	_title.modulate.a = 0.0
	_ui.add_child(_title)
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_caption = Label.new()
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.add_theme_font_size_override("font_size", 26)
	_caption.modulate.a = 0.0
	_ui.add_child(_caption)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_caption.offset_top = -bar_height
	_caption.offset_left = 60.0
	_caption.offset_right = -60.0

	if skippable:
		var hint := Label.new()
		hint.text = "Appuie sur une touche pour passer"
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hint.add_theme_font_size_override("font_size", 14)
		hint.modulate = Color(1, 1, 1, 0.55)
		_ui.add_child(hint)
		hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		hint.offset_bottom = bar_height
		hint.offset_right = -24.0


func _make_bar(preset: Control.LayoutPreset) -> ColorRect:
	var bar := ColorRect.new()
	bar.color = Color.BLACK
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(bar)
	bar.set_anchors_and_offsets_preset(preset)
	return bar


func _slide_bars(show_bars: bool) -> void:
	var h := bar_height if show_bars else 0.0
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	tween.tween_property(_bar_top, "offset_bottom", h, 0.6)
	tween.tween_property(_bar_bottom, "offset_top", -h, 0.6)
