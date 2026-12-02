extends Marker3D
## Un PLAN de cinématique. Place ce Marker3D dans l'éditeur 3D : sa position est le point de
## départ de la caméra, et (s'il n'y a pas de cible) son orientation est la direction de la vue.
## Les plans sont joués dans l'ordre où ils apparaissent sous le noeud "IntroCinematic".

## Durée du plan en secondes.
@export var duration := 4.0
## Texte affiché en bas de l'écran pendant le plan (laisse vide pour ne rien afficher).
@export_multiline var caption := ""
## Déplacement de la caméra pendant le plan (en coordonnées MONDE, ex : (0, 10, 0) = monte de 10 m).
@export var travel := Vector3.ZERO
## Noeud que la caméra regarde pendant tout le plan (chemin relatif à ce noeud). Vide = vue fixe.
@export var look_target_path: NodePath
## Décalage ajouté à la cible (ex : (0, 1.4, 0) pour viser la poitrine du joueur).
@export var look_offset := Vector3.ZERO
@export_range(10.0, 120.0) var fov_start := 70.0
@export_range(10.0, 120.0) var fov_end := 70.0
