class_name Biomes
extends RefCounted
## Les biomes de l'expédition, dans l'ordre où on les traverse.
## Chaque biome change le terrain, les ennemis et le rythme des tours.

## Le campement des archéologues : ce que les ennemis veulent atteindre, dans tous les biomes.
const CAMP_NAME := "Campement de l'expédition"
const CAMP_DESC := "Les archéologues y trient leurs trouvailles et cherchent le trésor ancien.\nChaque ennemi qui l'atteint te coûte des vies."

const LIST := [
	{
		"id": "desert",
		"name": "Désert",
		"subtitle": "Les ruines ensablées",
		"spawn_name": "Terriers",
		"spawn_desc": "En creusant, l'expédition a percé d'anciens terriers.\nCe qui dormait sous le sable en sort par ici.",
		"intro": "Ça gratte au fond des terriers",
		"boss": "scarabee",
		"rules": [
			"Des dunes recouvrent des cases entre les vagues.",
			"Une vague sur deux, une tempête de sable réduit la portée de 25 %.",
			"Ennemis rapides, et les fouisseurs creusent sous les murs.",
		],
		"enemy_speed": 1.15,
		"tower_cadence": 1.0,
		"fast_share": 0.35,
		"diggers": true,
		"colors": {
			"background": Color("2b2420"),
			"tile_a": Color("e0c38c"),
			"tile_b": Color("d8b981"),
			"rock": Color("b59a72"),
			"rock_edge": Color("6e5a40"),
		},
	},
	{
		"id": "glace",
		"name": "Glace",
		"subtitle": "Le glacier des oubliés",
		"spawn_name": "Grotte de glace",
		"spawn_desc": "Une faille s'est ouverte dans le glacier.\nCe que la glace gardait prisonnier s'en échappe.",
		"intro": "La grotte de glace gronde",
		"boss": "colosse_gele",
		"rules": [
			"Les ennemis glissent sur la glace : vitesse doublée sur les cases gelées.",
			"Le froid engourdit les tours : cadence de tir -15 %.",
			"Plus de colosses, moins de rapides.",
		],
		"enemy_speed": 1.0,
		"tower_cadence": 0.85,
		"fast_share": 0.15,
		"diggers": false,
		"colors": {
			"background": Color("1c2430"),
			"tile_a": Color("e6eef5"),
			"tile_b": Color("dce6ef"),
			"rock": Color("7c8a99"),
			"rock_edge": Color("4b5866"),
		},
	},
	{
		"id": "tombeau",
		"name": "Tombeau ancien",
		"subtitle": "La nécropole",
		"spawn_name": "Caveau ouvert",
		"spawn_desc": "Les archéologues ont descellé un caveau.\nCe qui y reposait remonte vers la lumière.",
		"intro": "Il fait noir : pose des torches, les tours ne visent que dans la lumière",
		"boss": "roi_momie",
		"rules": [
			"Il fait noir : les tours ne visent que les ennemis dans la lumière.",
			"Pose des torches sur les murs (3 cartes Torche rejoignent ton deck). Braseros et feu du camp éclairent déjà.",
			"Les chauves-souris soufflent les torches qu'elles frôlent pendant 5 s.",
		],
		"enemy_speed": 1.0,
		"tower_cadence": 1.0,
		"fast_share": 0.2,
		"diggers": false,
		"dark": true,      # voir lighting.gd et data/tomb.gd
		"bats": true,
		"colors": {
			"background": Color("120f14"),
			"tile_a": Color("8a7559"),
			"tile_b": Color("806c51"),
			"rock": Color("9b8a70"),
			"rock_edge": Color("4a3f31"),
		},
	},
]


static func count() -> int:
	return LIST.size()


static func get_biome(index: int) -> Dictionary:
	return LIST[index]
