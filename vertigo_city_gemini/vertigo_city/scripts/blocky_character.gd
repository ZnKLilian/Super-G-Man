@tool
extends Node3D
## Personnage "cube avec bras et pieds" (joueur ET ennemis).
## Le cube porte ta photo sur ses 6 faces. Tout est généré par code : change les propriétés
## dans l'inspecteur et la prévisualisation se met à jour dans l'éditeur.
## Convention : le visage (face avant) regarde -Z, l'origine du noeud est entre les pieds.

@export_group("Apparence")
## Ta photo (carrée de préférence). Elle apparaît en entier sur chacune des 6 faces du cube.
@export var photo: Texture2D:
	set(value):
		photo = value
		_rebuild_if_ready()
		update_configuration_warnings()
## Optionnel : un Material de ton choix pour le cube (remplace "Photo").
## Les UV sont déjà corrects : un StandardMaterial3D avec ta photo en Albedo Texture suffit.
@export var photo_material: Material:
	set(value):
		photo_material = value
		_rebuild_if_ready()
		update_configuration_warnings()
## Couleur du visage par défaut tant qu'aucune photo n'est définie.
@export var body_color := Color(0.25, 0.55, 0.95):
	set(value):
		body_color = value
		_rebuild_if_ready()
## Couleur des bras et des pieds.
@export var limb_color := Color(0.12, 0.12, 0.16):
	set(value):
		limb_color = value
		_rebuild_if_ready()
## Affiche une arme dans la main droite.
@export var show_weapon := true:
	set(value):
		show_weapon = value
		_rebuild_if_ready()

@export_group("Proportions")
## Arête du cube en mètres. Les bras et les pieds s'adaptent.
@export_range(0.4, 3.0, 0.05) var body_size := 1.0:
	set(value):
		body_size = value
		_rebuild_if_ready()

var _rig: Node3D
var _body: MeshInstance3D
var _foot_l: MeshInstance3D
var _foot_r: MeshInstance3D
var _arm_l: Node3D
var _arm_r: Node3D
var _foot_base_l := Vector3.ZERO
var _foot_base_r := Vector3.ZERO
var _body_base_y := 0.0
var _walk_phase := 0.0
var _time := 0.0


func _ready() -> void:
	_build()


func _rebuild_if_ready() -> void:
	if is_node_ready():
		_build()


## Triangle jaune dans l'éditeur si on édite la scène de base (partagée par TOUS les personnages).
func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if Engine.is_editor_hint() and owner == null and (photo != null or photo_material != null):
		warnings.append("Ne mets pas la photo ici : cette scène est partagée par le joueur ET les ennemis, et la photo réglée ici est ignorée en jeu. Mets-la dans la propriété Photo du noeud Player, Gunner, Flyer ou Boss.")
	return warnings


# --------------------------------------------------------------------------
# API utilisée par le joueur et les ennemis
# --------------------------------------------------------------------------

## À appeler à chaque frame physique.
## ground_speed : vitesse horizontale (m/s) ; aiming : bras droit pointé vers l'avant ;
## aim_pitch : angle de visée en radians (positif = vers le haut).
func animate(delta: float, ground_speed: float, on_floor: bool, aiming: bool, aim_pitch: float = 0.0) -> void:
	if _rig == null:
		return
	var s := body_size
	var k := 1.0 - exp(-18.0 * delta)
	var move := clampf(ground_speed / 7.0, 0.0, 1.5) if on_floor else 0.0
	_time += delta
	if move > 0.05:
		_walk_phase += delta * ground_speed * 1.6

	# Pieds : balancement + levée du pied ; recroquevillés en l'air.
	var stride := 0.28 * s * move
	var lift := 0.16 * s * move
	var foot_l_target := _foot_base_l + Vector3(0.0, maxf(0.0, cos(_walk_phase)) * lift, -sin(_walk_phase) * stride)
	var foot_r_target := _foot_base_r + Vector3(0.0, maxf(0.0, -cos(_walk_phase)) * lift, sin(_walk_phase) * stride)
	if not on_floor:
		foot_l_target.y += 0.12 * s
		foot_r_target.y += 0.12 * s
	_foot_l.position = _foot_l.position.lerp(foot_l_target, k)
	_foot_r.position = _foot_r.position.lerp(foot_r_target, k)

	# Bras : rotation.x positive = le bras se lève vers l'avant.
	var swing := 0.9 * move
	var arm_l_target := -sin(_walk_phase) * swing
	var arm_r_target := sin(_walk_phase) * swing
	if show_weapon:
		arm_r_target = 0.45 + sin(_walk_phase) * 0.25 * move
	if not on_floor:
		arm_l_target = 2.3
		if not aiming:
			arm_r_target = 2.0
	if aiming:
		arm_r_target = PI * 0.5 + aim_pitch
	_arm_l.rotation.x = lerpf(_arm_l.rotation.x, arm_l_target, k)
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, arm_r_target, k)

	# Cube : respiration à l'arrêt, petits rebonds en marchant.
	var bob := sin(_time * 2.2) * 0.012 * s * (1.0 - clampf(move, 0.0, 1.0))
	bob += absf(sin(_walk_phase)) * 0.05 * s * move
	_body.position.y = _body_base_y + bob


## Petit "coup" visuel (dégâts reçus).
func pulse(amount: float = 1.2, duration: float = 0.12) -> void:
	scale = Vector3.ONE * amount
	create_tween().tween_property(self, "scale", Vector3.ONE, duration)


# --------------------------------------------------------------------------
# Construction du modèle
# --------------------------------------------------------------------------

func _build() -> void:
	if _rig != null:
		remove_child(_rig)
		_rig.queue_free()
	_rig = Node3D.new()
	_rig.name = "Rig"  # pas d'owner : n'est pas sauvegardé dans les scènes
	add_child(_rig)

	var s := body_size
	var foot := Vector3(0.30, 0.25, 0.45) * s
	var arm := Vector3(0.20, 0.70, 0.20) * s
	var body_bottom := 0.30 * s
	_body_base_y = body_bottom + s * 0.5

	var limb_mat := StandardMaterial3D.new()
	limb_mat.albedo_color = limb_color
	limb_mat.roughness = 0.9

	# Cube (porte la photo).
	_body = MeshInstance3D.new()
	_body.mesh = _make_photo_cube(s)
	_body.material_override = _make_body_material()
	_body.position = Vector3(0.0, _body_base_y, 0.0)
	_rig.add_child(_body)

	# Pieds.
	_foot_base_l = Vector3(-0.25 * s, foot.y * 0.5, -0.03 * s)
	_foot_base_r = Vector3(0.25 * s, foot.y * 0.5, -0.03 * s)
	_foot_l = _make_box(foot, limb_mat)
	_foot_r = _make_box(foot, limb_mat)
	_foot_l.position = _foot_base_l
	_foot_r.position = _foot_base_r
	_rig.add_child(_foot_l)
	_rig.add_child(_foot_r)

	# Bras (pivot à l'épaule : on tourne le pivot, le bras pend dessous).
	var shoulder_y := body_bottom + s * 0.8
	var arm_x := s * 0.5 + arm.x * 0.5 + 0.02 * s
	_arm_l = _make_arm(arm, limb_mat, Vector3(-arm_x, shoulder_y, 0.0), false)
	_arm_r = _make_arm(arm, limb_mat, Vector3(arm_x, shoulder_y, 0.0), show_weapon)
	_rig.add_child(_arm_l)
	_rig.add_child(_arm_r)
	if show_weapon:
		_arm_r.rotation.x = 0.45


func _make_arm(size: Vector3, mat: Material, shoulder: Vector3, with_weapon: bool) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = shoulder
	var mesh := _make_box(size, mat)
	mesh.position = Vector3(0.0, -size.y * 0.5, 0.0)
	pivot.add_child(mesh)
	if with_weapon:
		var gun_mat := StandardMaterial3D.new()
		gun_mat.albedo_color = Color(0.1, 0.1, 0.12)
		var s := body_size
		var gun := _make_box(Vector3(0.12, 0.55, 0.14) * s, gun_mat)
		gun.position = Vector3(0.0, -size.y - 0.175 * s, 0.0)
		pivot.add_child(gun)
	return pivot


func _make_box(size: Vector3, mat: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = box
	instance.material_override = mat
	return instance


func _make_body_material() -> Material:
	if photo_material != null:
		return photo_material
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.85
	if photo != null:
		mat.albedo_texture = photo
	else:
		mat.albedo_texture = _make_placeholder_face()
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return mat


## Visage par défaut (deux yeux + une bouche) tant qu'il n'y a pas de photo.
func _make_placeholder_face() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(body_color)
	var dark := body_color.darkened(0.75)
	img.fill_rect(Rect2i(14, 18, 10, 14), dark)
	img.fill_rect(Rect2i(40, 18, 10, 14), dark)
	img.fill_rect(Rect2i(18, 44, 28, 6), dark)
	return ImageTexture.create_from_image(img)


## Cube dont CHAQUE face a des UV 0..1 : la photo s'affiche en entier et à l'endroit partout.
func _make_photo_cube(edge: float) -> ArrayMesh:
	var h := edge * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# [normale sortante, direction "haut" de l'image sur cette face]
	var faces := [
		[Vector3.BACK, Vector3.UP],
		[Vector3.FORWARD, Vector3.UP],  # face avant = visage
		[Vector3.RIGHT, Vector3.UP],
		[Vector3.LEFT, Vector3.UP],
		[Vector3.UP, Vector3.FORWARD],
		[Vector3.DOWN, Vector3.BACK],
	]
	for face in faces:
		var n: Vector3 = face[0]
		var up: Vector3 = face[1]
		var right := up.cross(n)
		var c := n * h
		var bl := c - right * h - up * h
		var br := c + right * h - up * h
		var tr := c + right * h + up * h
		var tl := c - right * h + up * h
		# Godot : faces avant = sens horaire vu de l'extérieur.
		_add_triangle(st, n, [bl, tl, tr], [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)])
		_add_triangle(st, n, [bl, tr, br], [Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)])
	return st.commit()


func _add_triangle(st: SurfaceTool, normal: Vector3, verts: Array, uvs: Array) -> void:
	for i in 3:
		st.set_normal(normal)
		st.set_uv(uvs[i])
		st.add_vertex(verts[i])
