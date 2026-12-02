extends Node3D
## Zone d'impact À RETARDEMENT : un cercle rouge se remplit sur le sol pendant "delay" secondes,
## puis explose. Blesse le joueur s'il est encore dedans à ce moment-là.
## Créé par code depuis boss.gd (voir _spawn_zone).

var radius := 3.6
var delay := 2.4
var damage := 25

var _t := 0.0
var _started := false
var _exploded := false
var _player: Node3D
var _outline: MeshInstance3D
var _fill: MeshInstance3D
var _fill_mat: StandardMaterial3D


## À appeler APRÈS add_child(). "pos" = centre de la zone, au niveau du sol.
func start(pos: Vector3) -> void:
	add_to_group("boss_hazard")
	global_position = pos + Vector3(0.0, 0.05, 0.0)
	_player = get_tree().get_first_node_in_group("player") as Node3D

	var outline_mat := _make_material(Color(1.0, 0.15, 0.1, 0.3))
	_fill_mat = _make_material(Color(1.0, 0.2, 0.1, 0.4))
	_outline = _make_disc(outline_mat)
	_fill = _make_disc(_fill_mat)
	_outline.scale = Vector3(radius, 1.0, radius)
	_fill.scale = Vector3(0.01, 1.0, 0.01)
	_started = true


func _physics_process(delta: float) -> void:
	if not _started:
		return
	_t += delta

	if not _exploded:
		var k := clampf(_t / delay, 0.0, 1.0)
		_fill.scale = Vector3(maxf(radius * k, 0.01), 1.0, maxf(radius * k, 0.01))
		var blink := 0.5 + 0.5 * sin(_t * lerpf(5.0, 24.0, k))
		_fill_mat.albedo_color = Color(1.0, 0.2 + 0.3 * blink, 0.1, lerpf(0.35, 0.85, k))
		if _t >= delay:
			_explode()
	else:
		# Colonne de lumière qui s'éteint.
		var f := (_t - delay) / 0.3
		_fill_mat.albedo_color = Color(1.0, 0.9, 0.6, maxf(0.0, 0.9 * (1.0 - f)))
		if f >= 1.0:
			queue_free()


func _explode() -> void:
	_exploded = true
	_outline.visible = false
	_fill.scale = Vector3(radius, 60.0, radius)
	Game.spawn_burst(global_position + Vector3(0.0, 0.8, 0.0), Color(1.0, 0.55, 0.2), radius * 0.45, 0.35)
	if _player == null:
		return
	var offset := _player.global_position - global_position
	if Vector2(offset.x, offset.z).length() < radius + 0.3 and absf(offset.y) < 3.0:
		_player.take_damage(damage)


func _make_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	return mat


func _make_disc(mat: StandardMaterial3D) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 1.0
	cylinder.bottom_radius = 1.0
	cylinder.height = 0.04
	cylinder.radial_segments = 40
	cylinder.rings = 1
	var instance := MeshInstance3D.new()
	instance.mesh = cylinder
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance
