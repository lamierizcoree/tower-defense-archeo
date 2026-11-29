class_name Tomb
extends RefCounted
## Le tombeau ancien : le 3e biome. Il fait noir, et les tours ne visent que les ennemis
## qui marchent dans la lumière (braseros du tombeau, torches posées, feu du campement).
## La lumière est gérée par lighting.gd ; ici on garde les réglages et les plans.
##
## Légende des plans, en plus de celle de levels.gd :
##   B  brasero (bloque comme un rocher, éclaire autour de lui pendant tout le niveau)

## Rayons de lumière, en cases (distance entre les centres des cases).
const BRAZIER_RADIUS := 2.0
const CAMP_RADIUS := 1.5         # le feu du campement, sur la sortie
## Cartes Torche ajoutées au deck en entrant dans le tombeau (elles ne se prennent pas au camp).
const DECK_TORCHES := 3
## Chauve-souris : éteint les torches à moins de SNUFF_RANGE cases de son passage.
const BAT_SNUFF_RANGE := 0.9
const BAT_SNUFF_TIME := 5.0

const LAYOUTS := {
	"t1": {"name": "L'antichambre", "rows": [
		"....................",
		"....................",
		"...##.........##....",
		"........B...........",
		"......#.....#.......",
		"S..................G",
		"......#.....#.......",
		"...........B........",
		"...##.........##....",
		"....................",
		"....................",
		"....................",
	]},
	"t2": {"name": "La galerie des sarcophages", "rows": [
		"S...................",
		"....................",
		"..##..##..##..##....",
		"....................",
		"..........B.........",
		"..##..##..##..##....",
		"....................",
		"....B...............",
		"..##..##..##..##....",
		"....................",
		"....................",
		"...................G",
	]},
	"t3": {"name": "Le puits des âmes", "rows": [
		"....................",
		"S...................",
		"....................",
		"......B......B......",
		"........####........",
		"........####.......G",
		"........####........",
		"......B......B......",
		"....................",
		"....................",
		"S...................",
		"....................",
	]},
	"t4": {"name": "Les couloirs scellés", "rows": [
		"S...................",
		"....................",
		"###########.....B...",
		"....................",
		"......##############",
		"....................",
		"..B.................",
		"##############......",
		"....................",
		"........B...........",
		"....................",
		"...................G",
	]},
	"t5": {"name": "La salle des offrandes", "rows": [
		"S..................S",
		"....................",
		"....#..........#....",
		"....#....B.....#....",
		"....................",
		"........#..#........",
		"........#..#........",
		"....................",
		"....#..........#....",
		"....#..........#....",
		"....................",
		".........G..........",
	]},
	"t_boss": {"name": "La chambre du Roi-Momie", "rows": [
		"S..................S",
		"....................",
		"...#....B..B....#...",
		"...#............#...",
		"...#....####....#...",
		"........#..#........",
		"........#..#........",
		"...#............#...",
		"...#....B..B....#...",
		"...#............#...",
		"....................",
		".........G..........",
	]},
}

const POOL := ["t1", "t2", "t3", "t4", "t5"]
const BOSS_LAYOUT := "t_boss"
