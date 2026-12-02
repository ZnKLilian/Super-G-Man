extends MultiMeshInstance3D
## Génère une grille de fenêtres (un seul MultiMesh = très léger) pour habiller une façade.
## La grille est dans le plan XY, tournée vers +Z, et part du noeud vers le haut.

@export var columns := 10
@export var rows := 21
@export var spacing := Vector2(3.4, 3.6)
@export var window_size := Vector3(1.8, 2.2, 0.2)
@export var dark_color := Color(0.12, 0.17, 0.26)
@export var lit_color := Color(1.0, 0.85, 0.5)
@export_range(0.0, 1.0) var lit_chance := 0.2
@export var random_seed := 7


func _ready() -> void:
	var box := BoxMesh.new()
	box.size = window_size
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.35
	box.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	mm.instance_count = columns * rows

	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	for row in rows:
		for col in columns:
			var index := row * columns + col
			var x := (col - (columns - 1) * 0.5) * spacing.x
			var y := row * spacing.y
			mm.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3(x, y, 0.0)))
			mm.set_instance_color(index, lit_color if rng.randf() < lit_chance else dark_color)
	multimesh = mm
