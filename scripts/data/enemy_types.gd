class_name EnemyTypes
extends RefCounted
## Les types d'ennemis. hp et speed sont les valeurs de base, avant la difficulté du niveau.
## damage = vies perdues si l'ennemi atteint le campement. score = points gagnés en le tuant.
## ability = capacité spéciale, affichée dans le détail des vagues, le bestiaire du carnet et la fiche
## de première rencontre (voir bestiary.gd). lore = quelques mots sur la créature.
## gold = or gagné en le tuant (3 si absent).
## splits / split_count = type et nombre d'ennemis libérés à sa mort.
## flies = vole tout droit vers le campement par-dessus les murs (le Mortier ne peut pas le toucher).
## heal = part des PV max rendue chaque seconde aux ennemis proches (heal_range en pixels).
## sabotage = [portée, durée, délai] : bloque la tour la plus proche pendant "durée" secondes.
## phase2 = le boss change de comportement sous la moitié de ses PV.
## snuffs = souffle les torches qu'il frôle (tombeau ancien, voir lighting.gd).

const DATA := {
	"eclaireur": {
		"lore": "Petite momie envoyée en avant-garde. Seule, elle ne fait peur à personne. Le problème, c'est qu'elle ne vient jamais seule.",
		"name": "éclaireur", "plural": "éclaireurs", "shape": "circle",
		"hp": 30.0, "speed": 70.0, "radius": 13.0, "color": Color("c94a3d"),
		"damage": 1, "score": 5,
		"ability": "Aucune capacité spéciale.",
	},
	"rapide": {
		"lore": "Lézard des sables nerveux, réveillé par le bruit des pioches. Il file entre les murs avant qu'on ait fini de viser.",
		"name": "rapide", "plural": "rapides", "shape": "triangle",
		"hp": 18.0, "speed": 115.0, "radius": 11.0, "color": Color("e07b39"),
		"damage": 1, "score": 5,
		"ability": "Très rapide mais fragile.",
	},
	"colosse": {
		"lore": "Golem d'argile qui gardait l'entrée des ruines. Lent et lourd, il encaisse ce qui ferait tomber dix momies.",
		"name": "colosse", "plural": "colosses", "shape": "square",
		"hp": 110.0, "speed": 45.0, "radius": 17.0, "color": Color("7a3b2e"),
		"damage": 2, "score": 15,
		"ability": "Très résistant. Coûte 2 vies s'il s'échappe.",
	},
	"fouisseur": {
		"lore": "Tique géante des profondeurs. Pour elle, un mur n'est qu'un plafond de plus à creuser.",
		"name": "fouisseur", "plural": "fouisseurs", "shape": "digger",
		"hp": 35.0, "speed": 60.0, "radius": 13.0, "color": Color("9c6b3a"),
		"damage": 1, "score": 10, "digs": true,
		"ability": "Creuse sous les murs et prend toujours le chemin le plus court, sauf sous les murs scellés.",
	},
	"jarre": {
		"lore": "Vase canope monté sur pattes, couvercle à tête de chacal. Mieux vaut savoir ce qu'il contient avant de le briser.",
		"name": "jarre", "plural": "jarres", "shape": "jar",
		"hp": 70.0, "speed": 55.0, "radius": 15.0, "color": Color("b5653a"),
		"damage": 1, "score": 12, "splits": "larve", "split_count": 3,
		"ability": "Assez résistante. En se brisant, libère 3 larves très rapides.",
	},
	"larve": {
		"lore": "Ce qui grouillait au fond de la jarre. Minuscule, affamée et très pressée.",
		"name": "larve", "plural": "larves", "shape": "larva",
		"hp": 8.0, "speed": 150.0, "radius": 8.0, "color": Color("e8d36a"),
		"damage": 1, "score": 2, "gold": 1,
		"ability": "Sort d'une jarre brisée. Très rapide mais très fragile.",
	},
	"ibis": {
		"lore": "Oiseau sacré encore emmailloté de bandelettes. Les labyrinthes ne l'intéressent pas : il vise droit sur le campement.",
		"name": "ibis", "plural": "ibis", "shape": "bird",
		"hp": 26.0, "speed": 58.0, "radius": 12.0, "color": Color("d8cfb8"),
		"damage": 1, "score": 8, "flies": true,
		"ability": "Oiseau momifié. Vole tout droit vers le campement par-dessus les murs. Le Mortier ne peut pas le toucher.",
	},
	"embaumeur": {
		"lore": "Prêtre des morts qui recoud ses alliés en chemin. Il n'ose pas toucher aux plaies empoisonnées.",
		"name": "embaumeur", "plural": "embaumeurs", "shape": "healer",
		"hp": 50.0, "speed": 50.0, "radius": 14.0, "color": Color("5aa7a0"),
		"damage": 1, "score": 14, "gold": 4, "heal": 0.06, "heal_range": 85.0,
		"ability": "Soigne les ennemis proches de 6 % de leurs PV par seconde. Ne soigne pas les ennemis empoisonnés.",
	},
	"pilleur": {
		"lore": "Pilleur de tombes rival, jaloux de l'expédition. Il glisse du sable dans les mécanismes des tours.",
		"name": "pilleur", "plural": "pilleurs", "shape": "saboteur",
		"hp": 40.0, "speed": 72.0, "radius": 12.0, "color": Color("6b5b8c"),
		"damage": 1, "score": 12, "gold": 4, "sabotage": [80.0, 2.5, 5.0],
		"ability": "Toutes les 5 secondes, sabote la tour la plus proche : elle ne tire plus pendant 2,5 secondes.",
	},
	"chauve_souris": {
		"lore": "Colonie réveillée par la lumière des archéologues. Elle déteste les torches et le fait savoir.",
		"name": "chauve-souris", "plural": "chauves-souris", "shape": "bird",
		"hp": 22.0, "speed": 80.0, "radius": 11.0, "color": Color("4a3a5c"),
		"damage": 1, "score": 8, "flies": true, "snuffs": true,
		"ability": "Vole tout droit vers la sortie par-dessus les murs et souffle les torches qu'elle frôle (5 s). Le Mortier ne peut pas la toucher.",
	},
	"scarabee": {
		"lore": "Seigneur des ruines ensablées, gardien du premier trésor. Sa carapace de jade a résisté à des siècles de tempêtes.",
		"name": "Scarabée-Roi", "plural": "Scarabée-Roi", "shape": "boss",
		"hp": 900.0, "speed": 34.0, "radius": 24.0, "color": Color("2f7d68"),
		"damage": 5, "score": 300, "boss": true,
		"phase2": {"speed_x": 1.35, "summon": "rapide", "count": 4, "freeze": 0.0,
			"text": "Le Scarabée-Roi enrage et appelle sa nuée !"},
		"ability": "Boss en deux phases : sous la moitié de ses PV, il accélère et appelle 4 rapides. Résiste à moitié aux ralentissements. Coûte 5 vies s'il s'échappe.",
	},
	"colosse_gele": {
		"lore": "Géant prisonnier du glacier depuis des siècles. Chaque fissure de sa glace libère un froid mordant.",
		"name": "Colosse gelé", "plural": "Colosse gelé", "shape": "boss",
		"hp": 1100.0, "speed": 30.0, "radius": 26.0, "color": Color("4f86b5"),
		"damage": 5, "score": 400, "boss": true,
		"phase2": {"speed_x": 1.2, "summon": "colosse", "count": 2, "freeze": 4.0, "freeze_range": 170.0,
			"text": "Le Colosse gelé se fissure : une onde de froid gèle tes tours !"},
		"ability": "Boss en deux phases : sous la moitié de ses PV, il gèle les tours proches 4 s et libère 2 colosses. Résiste à moitié aux ralentissements. Coûte 5 vies s'il s'échappe.",
	},
	"roi_momie": {
		"lore": "Souverain endormi de la nécropole. Il n'a pas du tout apprécié qu'on ouvre son caveau.",
		"name": "Roi-Momie", "plural": "Roi-Momie", "shape": "boss",
		"hp": 1300.0, "speed": 30.0, "radius": 25.0, "color": Color("c9b58a"),
		"damage": 5, "score": 500, "boss": true,
		"phase2": {"speed_x": 1.25, "summon": "embaumeur", "count": 2, "freeze": 0.0,
			"snuff": 8.0, "snuff_range": 260.0,
			"text": "Le Roi-Momie hurle : un vent glacé souffle les torches !"},
		"ability": "Boss en deux phases : sous la moitié de ses PV, il souffle les torches proches pendant 8 s et appelle 2 embaumeurs. Résiste à moitié aux ralentissements. Coûte 5 vies s'il s'échappe.",
	},
}


static func get_type(id: String) -> Dictionary:
	return DATA[id]


## Ordre du bestiaire : les ennemis courants, ceux qui arrivent au fil des niveaux, puis les boss.
const ORDER := ["eclaireur", "rapide", "colosse", "fouisseur", "jarre", "larve", "ibis", "embaumeur",
	"pilleur", "chauve_souris", "scarabee", "colosse_gele", "roi_momie"]


## Nom avec une majuscule (« Éclaireur », « Scarabée-Roi »).
static func title(id: String) -> String:
	var n: String = DATA[id]["name"]
	return n.left(1).to_upper() + n.substr(1)


## A-t-il une vraie capacité spéciale (l'éclaireur n'en a pas) ?
static func has_special(id: String) -> bool:
	return not String(DATA[id]["ability"]).begins_with("Aucune")


## Biomes où on peut le croiser (identifiants de Biomes.LIST).
static func biomes_of(id: String) -> Array:
	var d: Dictionary = DATA[id]
	var out := []
	for b in Biomes.LIST:
		if d.get("boss", false):
			if b["boss"] == id:
				out.append(b["id"])
		elif d.get("digs", false):
			if b.get("diggers", false):
				out.append(b["id"])
		elif d.get("snuffs", false):
			if b.get("bats", false):
				out.append(b["id"])
		else:
			out.append(b["id"])
	return out
