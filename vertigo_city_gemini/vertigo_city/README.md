# Vertigo City : base de projet Godot 4

Platformer / TPS à la 3e personne : on grimpe une tour par l'extérieur, étage après étage, jusqu'au boss du sommet.

**Version requise : Godot 4.3 ou plus récent** (testé uniquement par analyse statique, voir plus bas).

## Lancer le projet
1. Godot > *Importer* > sélectionne `project.godot`.
2. Attends la fin de l'import initial, puis **F5**.

## Commandes
| Action | Clavier / souris | Manette |
|---|---|---|
| Se déplacer | ZQSD (AZERTY) / WASD (QWERTY) ou flèches | Stick gauche |
| Caméra / viser | Souris | Stick droit |
| Sauter / double saut | Espace | A |
| Sprint | Maj | Clic stick gauche |
| Tirer | Clic gauche | Gâchette droite |
| Pause | Échap | Start |

Les touches sont mappées par position physique : ZQSD fonctionne sur AZERTY sans rien changer.
Les actions sont créées dans `autoload/game.gd`. Si tu définis la même action dans *Projet > Paramètres > Map des entrées*, ta version est conservée.

## Structure
```
autoload/game.gd        Singleton : changement de scène (fondu), liste des niveaux, entrées, effets
scripts/player.gd       Mouvement (coyote time, buffer, saut variable, double saut), caméra, tir
scripts/bullet.gd       Projectile (joueur et ennemis), collision par raycast
scripts/gunner.gd       Ennemi : cube-personnage qui repère le joueur, se tourne, lève le bras, tire
scripts/blocky_character.gd  Le modèle "cube + bras + pieds" (+ animations) du joueur et des ennemis
scripts/intro_cinematic.gd   Cinématique d'intro d'un niveau (plans, sous-titres, bandes noires)
scripts/cinematic_shot.gd    Un "plan" de cinématique (Marker3D à placer dans l'éditeur)
scripts/level_base.gd   Script racine d'un niveau (objectif atteint -> niveau suivant)
scripts/hud.gd          Barre de vie, flash de dégâts, pause
scenes/main_menu.tscn   Menu principal
scenes/levels/level_01  Niveau 1 : place + façade, 20 plateformes, 6 ennemis, 2 checkpoints, 1 cinématique
scenes/player|enemies|props|weapons|ui|characters   Scènes réutilisables
assets/photos/          Mets ici les photos de tes amis
```

## Calques de collision
1 = `world`, 2 = `player`, 3 = `enemy`.
Les balles du joueur touchent 1 + 3, celles des ennemis touchent 1 + 2.

## Mettre la photo de tes amis sur les personnages
Le joueur et les ennemis sont des **cubes avec bras et pieds**. La photo s'affiche en entier et à l'endroit sur les 6 faces du cube (le visage est la face avant).
1. Copie la photo dans `assets/photos/` (jpg/png, **carrée de préférence**, sinon elle sera étirée).
2. Dans l'éditeur, sélectionne le noeud :
   - **joueur** : ouvre `scenes/player/player.tscn`, sélectionne `Player` ;
   - **un ennemi** : dans `level_01.tscn`, sélectionne `Gunner_1`, `Gunner_2`... (une photo par ennemi) ou ouvre `scenes/enemies/gunner.tscn` pour changer le modèle de base.
3. Dans l'inspecteur, groupe **Apparence**, glisse la photo dans **Photo**.

Tu préfères un vrai Material ? Crée un `StandardMaterial3D`, mets ta photo dans *Albedo > Texture*, puis glisse-le dans **Photo Material** (il remplace "Photo"). Les UV sont déjà corrects, aucun réglage de tiling n'est nécessaire.
Sans photo, le personnage a un visage par défaut (couleur réglable avec `Body Color` dans la scène du personnage).
Taille, couleur des membres, arme : propriétés de `scenes/characters/blocky_character.tscn` (la prévisualisation se met à jour dans l'éditeur).

## Cinématique d'intro
Chaque niveau peut avoir un noeud **`IntroCinematic`** (script `intro_cinematic.gd`) : elle se joue au chargement, le jeu est en pause et le HUD caché. N'importe quelle touche la passe. Elle est ignorée quand on recommence le niveau, et désactivable avec la case "Cinématiques d'intro" du menu.

Pour en créer une dans un autre niveau :
1. Ajoute un `Node3D` nommé exactement `IntroCinematic` à la racine du niveau, avec le script `scripts/intro_cinematic.gd`.
2. Ajoute dessous des `Marker3D` avec le script `scripts/cinematic_shot.gd` : un par **plan**. Ils sont joués dans l'ordre de l'arbre.
3. Pour chaque plan, déplace le Marker3D dans la vue 3D (c'est le point de départ de la caméra) et règle :
   - `Duration` : durée en secondes ;
   - `Travel` : déplacement de la caméra pendant le plan, en coordonnées monde (ex : `(0, 10, 0)` monte de 10 m) ;
   - `Look Target Path` : le noeud à regarder (un `Marker3D` posé sur ce que tu veux montrer, le `Player`, le `Goal`...) + `Look Offset` ;
   - `Caption` : le sous-titre ; `Fov Start / Fov End` : zoom.
4. Après le dernier plan, la caméra rejoint en douceur celle du joueur. Le nom du niveau (`Level Title`) s'affiche au début.

## Ajouter un niveau
1. Duplique `level_01.tscn` (ou crée un niveau avec `level_base.gd` sur la racine, un noeud `Goal`, un `Player` et un `HUD`).
2. Ajoute son chemin dans `Game.LEVELS` (`autoload/game.gd`).
3. Le dernier élément de la liste sera ton niveau de boss.

## Équilibrage du saut (à tester en jeu)
Hauteur d'un saut simple ≈ 1,7 m, portée ≈ 5 m. Le niveau 1 a été généré pour qu'**aucun passage ne demande le double saut** (vérifié par calcul, voir `jump_velocity` / `gravity` dans `player.gd`). Tu peux donc durcir les niveaux suivants.

## Idées pour la suite
- **Boss** : scène `boss.tscn` avec phases (réutilise `bullet.tscn` + une machine à états), arène au sommet, `level_base.complete_level()` appelé à sa mort.
- Plateformes mobiles / qui s'effondrent, rebond sur les murs, accroche de rebord (cœur du gameplay "vertical").
- Munitions, pickups de santé, autres ennemis (drones volants, snipers).
- Remplacer les `CSGBox3D` (greybox) par de vrais meshes, ajouter sons et animations.
