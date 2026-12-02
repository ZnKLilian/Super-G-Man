extends Node3D
## Laser À RETARDEMENT du boss.
## 1) Pendant "telegraph_time" secondes : une ligne rouge fine qui s'épaissit et clignote de plus
##    en plus vite (le joueur a ce temps pour s'écarter ou sauter par-dessus).
## 2) Puis le tir : un rayon épais qui blesse (une seule fois) tout ce qui le touche.
## Créé par code depuis boss.gd (voir _attack_laser).

var damage := 30
var beam_width := 1.4
var length := 70.0
var telegraph_time := 3.0
var active_time := 0.7
## Rotation totale du rayon pendant le tir, en degrés (0 = rayon fixe, sinon "balayage").
var sweep_deg := 0.0

var _t := 0.0
var _started := false
var _hit_done := false
var _mesh: MeshInstance3D
var _mat: StandardMaterial3D
var _player: Node3D


## À appeler APRÈS add_child(). La direction est figée : le laser ne suit pas le joueur.
func fire(origin: Vector3, direction: Vector3) -> void:
	add_to_group("boss_hazard")
	global_position = origin
	var up := Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT
	look_at(origin + direction, up)
	_player = get_tree().get_first_node_in_group("player") as Node3D

	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.albedo_color = Color(1.0, 0.1, 0.1, 0.25)

	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_mesh = MeshInstance3D.new()
	_mesh.mesh = box
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	# Le rayon part de l'origine et s'étend vers -Z (l'avant du noeud).
	_mesh.position = Vector3(0.0, 0.0, -length * 0.5)
	_mesh.scale = Vector3(0.08, 0.08, length)
	_started = true


func _physics_process(delta: float) -> void:
	if not _started:
		return
	_t += delta

	if _t < telegraph_time:
		# Avertissement : de plus en plus épais, brillant et rapide.
		var k := _t / telegraph_time
		var w := lerpf(0.08, 0.4, k * k)
		_mesh.scale = Vector3(w, w, length)
		var blink := 0.5 + 0.5 * sin(_t * lerpf(6.0, 28.0, k))
		_mat.albedo_color = Color(1.0, 0.1 + 0.35 * blink, 0.1, lerpf(0.25, 0.85, k))
	elif _t < telegraph_time + active_time:
		# Tir.
		_mesh.scale = Vector3(beam_width, beam_width, length)
		_mat.albedo_color = Color(1.0, 0.95, 0.8, 0.95)
		if sweep_deg != 0.0:
			global_rotate(Vector3.UP, deg_to_rad(sweep_deg) * delta / active_time)
		_check_hit()
	else:
		# Disparition rapide.
		var f := (_t - telegraph_time - active_time) / 0.25
		var w := beam_width * maxf(0.0, 1.0 - f)
		_mesh.scale = Vector3(w, w, length)
		if f >= 1.0:
			queue_free()


func _check_hit() -> void:
	if _hit_done or _player == null:
		return
	var a := global_position
	var b := a + (-global_transform.basis.z) * length
	var p := _player.global_position + Vector3(0.0, 0.7, 0.0)  # centre du joueur
	var closest := Geometry3D.get_closest_point_to_segment(p, a, b)
	if p.distance_to(closest) < beam_width * 0.5 + 0.45:
		_hit_done = true
		_player.take_damage(damage)
