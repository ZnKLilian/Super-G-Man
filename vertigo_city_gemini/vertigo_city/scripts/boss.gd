extends AnimatableBody3D

signal died
signal phase_changed(phase: int)

const ENEMY_BULLET_MASK := 1 | 2
const LASER_SCRIPT := preload("res://scripts/boss_laser.gd")
const ZONE_SCRIPT := preload("res://scripts/boss_zone.gd")
const PHASE_TINTS := [Color(1.0, 1.0, 1.0), Color(1.0, 0.72, 0.72), Color(1.0, 0.45, 0.45)]
const HIT_COLOR := Color(2.0, 0.55, 0.55)
const INVULN_COLOR := Color(0.55, 0.85, 1.6)
const CHARGE_COLOR := Color(2.0, 1.3, 0.45)
const ATTACKS := {
	1: ["laser", "zones"],
	2: ["laser_fan", "zones", "ring", "summon"],
	3: ["laser_cross", "laser_sweep", "zones", "ring", "summon"],
}

@export_group("Apparence")
@export var boss_name := "LE BOSS"
@export var photo: Texture2D
@export var photo_material: Material
@export var flyer_photo: Texture2D
@export var height := 6.5
@export var width := 5.0
@export var keep_photo_aspect := true

@export_group("Combat")
@export var max_health := 1500
@export_range(0.0, 1.0) var phase2_at := 0.66
@export_range(0.0, 1.0) var phase3_at := 0.33
@export var laser_telegraph := 3.0
@export var laser_damage := 30
@export var zone_delay := 2.4
@export var zone_damage := 25
@export var bullet_damage := 8
@export var attack_pause := Vector3(2.8, 2.0, 1.4)

@export_group("Déplacement")
@export var arena_radius := 8.0
@export var move_speeds := Vector3(2.5, 3.5, 5.0)

@export_group("Invocation")
@export var bullet_scene: PackedScene
@export var flyer_scene: PackedScene
@export var max_flyers := 3

@export_group("Audio")
@export var use_default_sounds := true
@export var audio_volume_db := 2.0
@export var audio_max_distance := 95.0
@export var idle_loop := true
@export var idle_interval := Vector2(5.0, 10.0)
@export var sound_idle: Array[AudioStream] = []
@export var sound_charge: Array[AudioStream] = []
@export var sound_shoot: Array[AudioStream] = []
@export var sound_summon: Array[AudioStream] = []
@export var sound_phase: Array[AudioStream] = []
@export var sound_invuln: Array[AudioStream] = []
@export var sound_hurt: Array[AudioStream] = []
@export var sound_death: Array[AudioStream] = []

var health := 0
var phase := 1

var _dead := false
var _invulnerable := false
var _can_move := true
var _player: Node3D
var _origin := Vector3.ZERO
var _move_target := Vector3.ZERO
var _velocity := Vector3.ZERO
var _move_timer := 0.0
var _time := 0.0
var _last_attack := ""
var _tint := Color.WHITE
var _mat: StandardMaterial3D

var _charge_progress := 0.0
var _hit_flash := 0.0
var _invuln_flash := 0.0
var _hit_shake := 0.0
var _hurt_sfx_cd := 0.0
var _invuln_sfx_cd := 0.0
var _charge_tween: Tween
var _audio: EntityAudio

var _ui: CanvasLayer
var _ui_root: Control
var _bar: ProgressBar
var _trail_bar: ProgressBar
var _phase_badge: Label
var _phase_label: Label
var _trail_value := 0.0

@onready var visual: MeshInstance3D = $Visual
@onready var shape_node: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	health = max_health
	_trail_value = float(max_health)
	_origin = global_position
	_move_target = _origin
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_build_visual()
	_setup_audio()
	_fight_loop()


func _setup_audio() -> void:
	_audio = get_node_or_null("EntityAudio") as EntityAudio
	if _audio == null:
		_audio = EntityAudio.new()
		_audio.name = "EntityAudio"
		add_child(_audio)
	_audio.spatial = true
	_audio.volume_db = audio_volume_db
	_audio.max_distance = audio_max_distance
	_audio.unit_size = 14.0
	_audio.idle_loop = idle_loop
	_audio.idle_volume_db = -10.0
	_audio.idle_interval = idle_interval
	_audio.setup({
		&"idle": EntityAudio.resolve_streams(sound_idle, "res://assets/audio/boss/idle.wav", use_default_sounds),
		&"charge": EntityAudio.resolve_streams(sound_charge, "res://assets/audio/boss/charge.wav", use_default_sounds),
		&"shoot": EntityAudio.resolve_streams(sound_shoot, "res://assets/audio/boss/shoot.wav", use_default_sounds),
		&"summon": EntityAudio.resolve_streams(sound_summon, "res://assets/audio/boss/summon.wav", use_default_sounds),
		&"phase": EntityAudio.resolve_streams(sound_phase, "res://assets/audio/boss/phase.wav", use_default_sounds),
		&"invuln": EntityAudio.resolve_streams(sound_invuln, "res://assets/audio/boss/invuln.wav", use_default_sounds),
		&"hurt": EntityAudio.resolve_streams(sound_hurt, "res://assets/audio/boss/hurt.wav", use_default_sounds),
		&"death": EntityAudio.resolve_streams(sound_death, "res://assets/audio/boss/death.wav", use_default_sounds),
	})


func _physics_process(delta: float) -> void:
	_time += delta
	_hurt_sfx_cd = maxf(_hurt_sfx_cd - delta, 0.0)
	_invuln_sfx_cd = maxf(_invuln_sfx_cd - delta, 0.0)
	_update_ui_trail(delta)

	if _dead:
		visual.position.x = sin(_time * 55.0) * 0.25
		visual.position.z = cos(_time * 47.0) * 0.15
		return

	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if not is_instance_valid(_player):
			return

	var to_player := _player.global_position - global_position
	rotation.y = lerp_angle(rotation.y, atan2(to_player.x, to_player.z), 1.0 - exp(-10.0 * delta))

	if _can_move:
		_move(delta)
	else:
		_velocity = _velocity.lerp(Vector3.ZERO, 1.0 - exp(-8.0 * delta))

	var local_vel_x := global_basis.x.dot(_velocity)
	var target_tilt := clampf(-local_vel_x * 0.025, -0.14, 0.14)
	visual.rotation.z = lerpf(visual.rotation.z, target_tilt, 1.0 - exp(-8.0 * delta))

	_hit_flash = maxf(_hit_flash - delta * 6.5, 0.0)
	_invuln_flash = maxf(_invuln_flash - delta * 5.0, 0.0)
	_hit_shake = maxf(_hit_shake - delta * 7.0, 0.0)

	var bob := sin(_time * (1.8 + 0.35 * (phase - 1))) * 0.14
	var shake_x := (sin(_time * 70.0) * 0.18 * _hit_shake) if _hit_shake > 0.0 else 0.0
	visual.position = Vector3(shake_x, height * 0.5 + bob, 0.0)

	var squash := 1.0 + _hit_shake * 0.04
	visual.scale = Vector3(squash, 1.0 / squash, 1.0)

	if _mat != null:
		var color := _tint.lerp(CHARGE_COLOR, _charge_progress)
		if _invulnerable:
			var pulse := 0.35 + 0.25 * sin(_time * 14.0)
			color = color.lerp(INVULN_COLOR, pulse)
		if _invuln_flash > 0.0:
			color = color.lerp(INVULN_COLOR, _invuln_flash)
		if _hit_flash > 0.0:
			color = color.lerp(HIT_COLOR, _hit_flash)
		_mat.albedo_color = color


func _is_active() -> bool:
	return not _dead and is_inside_tree() and is_instance_valid(_player)


func take_damage(amount: int, _source: Node = null) -> void:
	if _dead:
		return
	if _invulnerable:
		_invuln_flash = 1.0
		if _invuln_sfx_cd <= 0.0:
			_audio.play(&"invuln")
			_invuln_sfx_cd = 0.16
		return
	health = maxi(health - amount, 0)
	if _bar != null:
		_bar.value = health
	_hit_flash = 1.0
	_hit_shake = 1.0
	if health == 0:
		_die()
	elif _hurt_sfx_cd <= 0.0:
		_audio.play(&"hurt", false, -3.0)
		_hurt_sfx_cd = 0.09


func _die() -> void:
	_dead = true
	_can_move = false
	_charge_progress = 0.0
	_audio.stop_idle()
	_audio.play(&"death", true, 2.0)
	died.emit()
	shape_node.set_deferred("disabled", true)

	for hazard in get_tree().get_nodes_in_group("boss_hazard"):
		if is_instance_valid(hazard):
			hazard.queue_free()
	for flyer in get_tree().get_nodes_in_group("flyer"):
		if is_instance_valid(flyer) and flyer.has_method("take_damage"):
			flyer.take_damage(9999)

	_show_phase_message("VAINCU !")
	var fade_tween := create_tween()
	fade_tween.set_parallel(true)
	fade_tween.tween_property(visual, "scale", Vector3(0.05, 0.05, 0.05), 2.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	if _ui_root != null:
		fade_tween.tween_property(_ui_root, "modulate:a", 0.0, 2.0)

	for i in 16:
		if not is_inside_tree():
			return
		var p := to_global(Vector3(randf_range(-width * 0.4, width * 0.4), randf_range(0.5, height), 0.0))
		Game.spawn_burst(p, Color(1.0, randf_range(0.4, 0.9), 0.2), randf_range(0.7, 1.5), 0.45)
		await _wait(0.14)

	if is_instance_valid(_ui):
		_ui.queue_free()
	if is_inside_tree():
		queue_free()


func _fight_loop() -> void:
	await _wait(1.6)
	if not _is_active():
		return
	_build_ui()
	await _wait(0.9)
	while _is_active():
		while phase < _phase_for_health() and _is_active():
			await _enter_phase(phase + 1)
		if not _is_active():
			return
		await _run_attack(_pick_attack())
		if not _is_active():
			return
		await _wait(attack_pause[phase - 1])


func _phase_for_health() -> int:
	var ratio := float(health) / float(max_health)
	if ratio <= phase3_at:
		return 3
	if ratio <= phase2_at:
		return 2
	return 1


func _enter_phase(new_phase: int) -> void:
	phase = new_phase
	_invulnerable = true
	_can_move = false
	_charge_progress = 0.0
	_audio.set_idle_pitch(1.0 + 0.09 * float(phase - 1))
	_audio.play(&"phase", false, 1.0)
	phase_changed.emit(phase)
	_update_phase_badge()
	_show_phase_message("PHASE %d" % phase)
	_tint = PHASE_TINTS[phase - 1]
	Game.spawn_burst(global_position + Vector3(0.0, height * 0.5, 0.0), Color(1.0, 0.4, 0.2), 2.8, 0.65)
	await _wait(2.0)
	if not _is_active():
		return
	_invulnerable = false
	_can_move = true
	_spawn_flyers(1 if phase == 2 else 2)


func _pick_attack() -> String:
	var pool: Array = ATTACKS[phase].duplicate()
	pool.erase(_last_attack)
	if get_tree().get_nodes_in_group("flyer").size() >= max_flyers:
		pool.erase("summon")
	if pool.is_empty():
		pool = ATTACKS[phase].duplicate()
	var attack: String = pool.pick_random()
	_last_attack = attack
	return attack


func _run_attack(attack: String) -> void:
	var telegraph := laser_telegraph if phase < 3 else maxf(laser_telegraph - 0.5, 1.5)
	match attack:
		"laser":
			await _attack_laser([0.0], telegraph)
		"laser_fan":
			await _attack_laser([-22.0, 0.0, 22.0], telegraph)
		"laser_cross":
			await _attack_laser([0.0, 90.0, 180.0, 270.0], telegraph, true)
		"laser_sweep":
			await _attack_laser([0.0], telegraph, true, 90.0)
		"zones":
			var count := 2 if phase == 1 else (3 if phase == 2 else 5)
			await _attack_zones(count, zone_delay, 3.6)
		"ring":
			await _attack_ring(10 if phase == 2 else 14, 11.5, 2 if phase == 3 else 1)
		"summon":
			_spawn_flyers(1 if phase == 2 else 2)
			await _wait(1.8)


func _attack_laser(offsets: Array, telegraph: float, flatten: bool = false, sweep_deg: float = 0.0) -> void:
	if not _is_active():
		return
	var origin := global_position + Vector3(0.0, height * 0.65, 0.0)
	var target := _player.global_position + Vector3(0.0, 0.9, 0.0)
	if flatten:
		origin = global_position + Vector3(0.0, 1.0, 0.0)
		target.y = origin.y
	var base_dir := (target - origin).normalized()
	var sweep_sign := 1.0 if randf() < 0.5 else -1.0
	var active := 2.2 if sweep_deg != 0.0 else 0.7

	for offset in offsets:
		var angle := deg_to_rad(offset - sweep_deg * 0.5 * sweep_sign)
		var laser = LASER_SCRIPT.new()
		laser.damage = laser_damage
		laser.telegraph_time = telegraph
		laser.active_time = active
		laser.sweep_deg = sweep_deg * sweep_sign
		get_tree().current_scene.add_child(laser)
		laser.fire(origin, base_dir.rotated(Vector3.UP, angle))

	_audio.play(&"charge")
	_charge_flash(telegraph)
	await _wait(telegraph + active + 0.45)


func _attack_zones(count: int, delay: float, radius: float) -> void:
	var max_zone_dist := maxf(arena_radius * 2.5, 18.0)
	for i in count:
		if not _is_active():
			return
		var ground_pos := Vector3.ZERO
		var placed := false
		for attempt in 6:
			var pos := _player.global_position
			if i > 0 or attempt > 0:
				var angle := randf() * TAU
				pos += Vector3(cos(angle), 0.0, sin(angle)) * randf_range(2.8, 7.5)
			var flat_offset := Vector2(pos.x - _origin.x, pos.z - _origin.z)
			if flat_offset.length() > max_zone_dist:
				flat_offset = flat_offset.normalized() * max_zone_dist
				pos.x = _origin.x + flat_offset.x
				pos.z = _origin.z + flat_offset.y
			var hit := _ground_hit(pos)
			if not hit.is_empty():
				ground_pos = hit["position"]
				placed = true
				break
		if not placed:
			ground_pos = Vector3(_player.global_position.x, _origin.y, _player.global_position.z)
		var zone = ZONE_SCRIPT.new()
		zone.damage = zone_damage
		zone.delay = delay
		zone.radius = radius
		get_tree().current_scene.add_child(zone)
		zone.start(ground_pos)
		_audio.play(&"shoot", false, -3.0, 0.85)
		await _wait(0.45)
	await _wait(delay + 0.55)


func _attack_ring(count: int, speed: float, waves: int = 1) -> void:
	_audio.play(&"charge", false, -2.0, 1.25)
	_charge_flash(0.75)
	await _wait(0.75)
	if not _is_active() or bullet_scene == null:
		return
	var start_angle := randf() * TAU
	for w in waves:
		if not _is_active():
			return
		_audio.play(&"shoot")
		var center := global_position + Vector3(0.0, 1.2, 0.0)
		var wave_offset := (TAU / float(count)) * 0.5 * float(w)
		for i in count:
			var a := start_angle + wave_offset + TAU * float(i) / float(count)
			var dir := Vector3(cos(a), 0.0, sin(a))
			var bullet = bullet_scene.instantiate()
			get_tree().current_scene.add_child(bullet)
			bullet.launch(center + dir * 1.5, dir, bullet_damage, ENEMY_BULLET_MASK, speed, Color(1.0, 0.5, 0.1))
		if w < waves - 1:
			await _wait(0.55)
	await _wait(0.55)


func _spawn_flyers(count: int) -> void:
	if not _is_active() or flyer_scene == null:
		return
	var spawned := false
	for i in count:
		if get_tree().get_nodes_in_group("flyer").size() >= max_flyers:
			break
		var flyer = flyer_scene.instantiate()
		flyer.photo = flyer_photo
		flyer.detection_range = 80.0
		get_tree().current_scene.add_child(flyer)
		var a := randf() * TAU
		var pos := _origin + Vector3(cos(a), 0.0, sin(a)) * randf_range(5.0, arena_radius) + Vector3(0.0, 5.0, 0.0)
		flyer.global_position = pos
		flyer.set_anchor(pos)
		Game.spawn_burst(pos + Vector3(0.0, 0.7, 0.0), Color(0.8, 0.4, 1.0), 1.0, 0.4)
		spawned = true
	if spawned:
		_audio.play(&"summon")


func _ground_hit(pos: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 3.0, 0.0), pos + Vector3(0.0, -20.0, 0.0), 1)
	return get_world_3d().direct_space_state.intersect_ray(query)


func _move(delta: float) -> void:
	_move_timer -= delta
	var flat := _move_target - global_position
	flat.y = 0.0
	if flat.length() < 0.9 or _move_timer <= 0.0:
		_pick_move_target()
		return
	var desired := flat.normalized() * move_speeds[phase - 1]
	_velocity = _velocity.lerp(desired, 1.0 - exp(-5.0 * delta))
	global_position += _velocity * delta


func _pick_move_target() -> void:
	for i in 10:
		var angle := randf() * TAU
		var candidate := _origin + Vector3(cos(angle), 0.0, sin(angle)) * randf_range(2.0, arena_radius)
		if candidate.distance_to(_player.global_position) > 6.5 and candidate.distance_to(global_position) > 2.5:
			_move_target = candidate
			break
	_move_timer = randf_range(2.6, 5.2)


func _build_visual() -> void:
	var w := width
	if keep_photo_aspect and photo != null and photo.get_height() > 0:
		w = height * float(photo.get_width()) / float(photo.get_height())

	var quad := QuadMesh.new()
	quad.size = Vector2(w, height)
	visual.mesh = quad
	visual.position = Vector3(0.0, height * 0.5, 0.0)

	if photo_material != null:
		visual.material_override = photo_material
	else:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_mat.alpha_scissor_threshold = 0.5
		if photo != null:
			_mat.albedo_texture = photo
		else:
			_mat.albedo_texture = _make_placeholder()
			_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		visual.material_override = _mat

	var box := BoxShape3D.new()
	box.size = Vector3(w * 0.85, height, 0.6)
	shape_node.shape = box
	shape_node.position = Vector3(0.0, height * 0.5, 0.0)


func _make_placeholder() -> Texture2D:
	var img := Image.create(96, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.35, 0.1, 0.45))
	var dark := Color(0.08, 0.02, 0.12)
	img.fill_rect(Rect2i(14, 30, 24, 20), Color(1.0, 0.9, 0.2))
	img.fill_rect(Rect2i(58, 30, 24, 20), Color(1.0, 0.9, 0.2))
	img.fill_rect(Rect2i(22, 38, 10, 12), dark)
	img.fill_rect(Rect2i(64, 38, 10, 12), dark)
	img.fill_rect(Rect2i(10, 22, 32, 6), dark)
	img.fill_rect(Rect2i(54, 22, 32, 6), dark)
	img.fill_rect(Rect2i(18, 80, 60, 24), dark)
	for i in 5:
		img.fill_rect(Rect2i(22 + i * 12, 80, 6, 8), Color.WHITE)
	return ImageTexture.create_from_image(img)


func _charge_flash(duration: float) -> void:
	if _charge_tween != null and _charge_tween.is_valid():
		_charge_tween.kill()
	_charge_tween = create_tween()
	_charge_tween.tween_property(self, "_charge_progress", 1.0, duration).set_trans(Tween.TRANS_QUAD)
	_charge_tween.tween_property(self, "_charge_progress", 0.0, 0.25)


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 20
	add_child(_ui)

	_ui_root = Control.new()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.modulate.a = 0.0
	_ui.add_child(_ui_root)

	var name_label := Label.new()
	name_label.text = boss_name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 24)
	name_label.add_theme_constant_override("outline_size", 6)
	name_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_ui_root.add_child(name_label)
	name_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	name_label.offset_left = -320.0
	name_label.offset_right = 320.0
	name_label.offset_top = 48.0
	name_label.offset_bottom = 80.0

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.06, 0.1, 0.85)
	bg.border_color = Color(0.9, 0.75, 0.4, 0.7)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(4)

	var trail_fill := StyleBoxFlat.new()
	trail_fill.bg_color = Color(1.0, 0.78, 0.3, 0.9)
	trail_fill.set_corner_radius_all(3)

	_trail_bar = ProgressBar.new()
	_trail_bar.max_value = max_health
	_trail_bar.value = health
	_trail_bar.show_percentage = false
	_trail_bar.add_theme_stylebox_override("background", bg)
	_trail_bar.add_theme_stylebox_override("fill", trail_fill)
	_ui_root.add_child(_trail_bar)
	_trail_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_trail_bar.offset_left = -320.0
	_trail_bar.offset_right = 320.0
	_trail_bar.offset_top = 84.0
	_trail_bar.offset_bottom = 108.0

	var empty_bg := StyleBoxEmpty.new()
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.86, 0.14, 0.2)
	fill.set_corner_radius_all(3)

	_bar = ProgressBar.new()
	_bar.max_value = max_health
	_bar.value = health
	_bar.show_percentage = false
	_bar.add_theme_stylebox_override("background", empty_bg)
	_bar.add_theme_stylebox_override("fill", fill)
	_ui_root.add_child(_bar)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_bar.offset_left = -318.0
	_bar.offset_right = 318.0
	_bar.offset_top = 86.0
	_bar.offset_bottom = 106.0

	for ratio in [phase2_at, phase3_at]:
		var tick := ColorRect.new()
		tick.color = Color(1.0, 1.0, 1.0, 0.85)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bar.add_child(tick)
		tick.anchor_left = ratio
		tick.anchor_right = ratio
		tick.anchor_top = 0.0
		tick.anchor_bottom = 1.0
		tick.offset_left = -1.0
		tick.offset_right = 1.0
		tick.offset_top = 0.0
		tick.offset_bottom = 0.0

	_phase_badge = Label.new()
	_phase_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_phase_badge.add_theme_font_size_override("font_size", 14)
	_phase_badge.add_theme_constant_override("outline_size", 4)
	_phase_badge.add_theme_color_override("font_outline_color", Color.BLACK)
	_ui_root.add_child(_phase_badge)
	_phase_badge.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_phase_badge.offset_left = 180.0
	_phase_badge.offset_right = 320.0
	_phase_badge.offset_top = 112.0
	_phase_badge.offset_bottom = 134.0
	_update_phase_badge()

	_phase_label = Label.new()
	_phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_phase_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_phase_label.add_theme_font_size_override("font_size", 64)
	_phase_label.add_theme_constant_override("outline_size", 12)
	_phase_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_phase_label.modulate.a = 0.0
	_ui.add_child(_phase_label)
	_phase_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_phase_label.offset_left = -400.0
	_phase_label.offset_right = 400.0
	_phase_label.offset_top = -160.0
	_phase_label.offset_bottom = -80.0

	create_tween().tween_property(_ui_root, "modulate:a", 1.0, 0.5)


func _update_ui_trail(delta: float) -> void:
	if _trail_bar == null:
		return
	var target := float(health)
	if _trail_value > target:
		_trail_value = move_toward(_trail_value, target, maxf((_trail_value - target) * 3.5, 45.0) * delta)
	else:
		_trail_value = target
	_trail_bar.value = _trail_value


func _update_phase_badge() -> void:
	if _phase_badge != null:
		_phase_badge.text = "PHASE %d / 3" % phase


func _show_phase_message(text: String) -> void:
	if _phase_label == null:
		return
	_phase_label.text = text
	_phase_label.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(1.3)
	tween.tween_property(_phase_label, "modulate:a", 0.0, 0.6)


func _wait(seconds: float) -> void:
	if not is_inside_tree():
		return
	await get_tree().create_timer(seconds, false).timeout
