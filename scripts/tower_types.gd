class_name TowerTypes
extends RefCounted
## Les tours du jeu et leurs réglages. Pour équilibrer, il suffit de changer ces chiffres.
##
## Champs possibles :
##   name, cost, range (pixels), color, key (touche du clavier), desc
##   attack : "single" (un ennemi), "splash" (zone autour de la cible),
##            "aura" (tous les ennemis à portée), "poison", "support" (n'attaque pas),
##            "fireball" (boule de feu en ligne droite qui traverse tout, Fournaise),
##            "zap" (éclair sur plusieurs ennemis à la fois, Bobine)
##   tags : étiquettes de la tour (son identifiant et "tour" sont ajoutés tout seuls). Les jokers
##     et les reliques qui demandent une étiquette ne sont proposés que si le deck en contient une
##     (voir Cards.tags_of et Jokers.fits_deck).
##   damage, delay (secondes entre deux tirs)
##   splash_radius, min_range (mortier)
##   slow (vitesse multipliée par ce nombre), slow_time (givre)
##   poison_dps, poison_time (alambic)
##   buff (bonus de cadence donné aux tours voisines, totem)
##   anti_air (vise d'abord les ennemis volants), air_damage (dégâts multipliés contre eux)
##   burn [dégâts/s, durée] (Fournaise), ball_radius (largeur de la boule de feu)
##   targets (nombre de cibles de la Bobine), slowed_x (dégâts multipliés contre les ralentis/gelés)
##   specs : les deux spécialisations proposées au niveau 3 (voies "a" et "b").
##     Clés possibles : rate_x, damage_x, range_x, radius_x, poison_x, buff_x (multiplicateurs),
##     strongest (vise l'ennemi qui a le plus de PV), harpoon [ralentissement, durée],
##     pierce (traverse), fire [dégâts/s, durée], deep_slow (ralentissement), cloud (rayon),
##     acid (dégâts subis en plus par les empoisonnés), rage (bonus de dégâts aux voisines),
##     burn_x (brûlure), ball_x (largeur de la boule), targets_add (cibles en plus, Bobine),
##     slowed_x (remplace le bonus contre les ralentis).

## Niveau 2 : bonus sur les dégâts et les effets, et sur la portée.
const TIER2_POWER := 1.3
const TIER2_RANGE := 1.1
## Prix des améliorations, en part du prix de la tour.
const TIER2_COST := 0.6
const TIER3_COST := 1.0

## Éveil (niveau 4, forme finale) : prix en or, en part du prix de la tour. Il faut en plus
## dépenser un glyphe d'éveil la première fois pour chaque type de tour : ce premier éveil fixe
## la forme de ce type pour tout le reste de l'expédition (voir Run.awakened).
const AWAKEN_COST := 1.5

const ORDER := ["arbalete", "baliste", "mortier", "givre", "alambic", "totem", "carabine", "fournaise", "bobine"]

## Éléments : une tour à effet spécial en a un (la première de ses étiquettes qui est un élément).
## On ne peut pas poser plus de ELEMENT_MAX tours d'un même élément à la fois sur la carte,
## toutes tours de cet élément confondues. Les tours sans élément (Arbalète, Baliste, Mortier,
## Carabine, Totem) n'ont pas de limite. Les jokers duo marchent sur une paire d'éléments.
const ELEMENTS := ["feu", "gel", "poison", "electrique"]
const ELEMENT_MAX := 2

## Nombre de cibles maximum de la Bobine, tous bonus compris.
const ZAP_MAX_TARGETS := 6

const DATA := {
	"arbalete": {
		"name": "Arbalète", "key": KEY_2, "cost": 15, "range": 150.0,
		"attack": "single", "damage": 12.0, "delay": 0.6, "tags": ["tir", "monocible"],
		"color": Color("3f7fd1"),
		"desc": "Tir rapide sur un seul ennemi, dégâts réguliers",
		"specs": {
			"a": {"name": "Rafale", "desc": "Cadence x1,8", "rate_x": 1.8},
			"b": {"name": "Tireur d'élite", "desc": "Dégâts x1,6, portée +40 %, vise le plus résistant",
				"damage_x": 1.6, "range_x": 1.4, "strongest": true},
		},
	},
	"baliste": {
		"name": "Baliste", "key": KEY_3, "cost": 30, "range": 230.0,
		"attack": "single", "damage": 45.0, "delay": 2.0, "tags": ["tir", "monocible"],
		"color": Color("5b5f66"),
		"desc": "Gros dégâts, grande portée, lente",
		"specs": {
			"a": {"name": "Harpon", "desc": "Dégâts x1,3, ralentit la cible de 50 % pendant 1,5 s",
				"damage_x": 1.3, "harpoon": [0.5, 1.5]},
			"b": {"name": "Perce-rangs", "desc": "Le carreau traverse tous les ennemis sur sa trajectoire", "pierce": true},
		},
	},
	"mortier": {
		"name": "Mortier", "key": KEY_4, "cost": 35, "range": 200.0, "min_range": 60.0,
		"attack": "splash", "damage": 16.0, "delay": 1.8, "splash_radius": 60.0, "tags": ["explosion", "zone"],
		"color": Color("d9822b"),
		"desc": "Dégâts de zone, ne tire pas de près",
		"specs": {
			"a": {"name": "Obus incendiaires", "desc": "L'explosion brûle : 6 dégâts/s pendant 3 s", "fire": [6.0, 3.0]},
			"b": {"name": "Grand calibre", "desc": "Dégâts x1,5, explosion 50 % plus large, cadence x0,8",
				"damage_x": 1.5, "radius_x": 1.5, "rate_x": 0.8},
		},
	},
	"givre": {
		"name": "Givre", "key": KEY_5, "cost": 20, "range": 110.0,
		"attack": "aura", "damage": 2.0, "delay": 0.5, "slow": 0.5, "slow_time": 1.2, "tags": ["gel", "ralentit", "zone"],
		"color": Color("7fd6e8"),
		"desc": "Ralentit tout ce qui est à portée",
		"specs": {
			"a": {"name": "Blizzard", "desc": "Portée x1,4", "range_x": 1.4},
			"b": {"name": "Gel profond", "desc": "Ralentit de 70 % et dégâts x3", "deep_slow": 0.3, "damage_x": 3.0},
		},
	},
	"alambic": {
		"name": "Alambic", "key": KEY_6, "cost": 25, "range": 140.0,
		"attack": "poison", "damage": 0.0, "delay": 1.0, "poison_dps": 8.0, "poison_time": 4.0, "tags": ["poison"],
		"color": Color("6aa84f"),
		"desc": "Empoisonne, vise les ennemis sains",
		"specs": {
			"a": {"name": "Nuage toxique", "desc": "Empoisonne aussi les ennemis autour de la cible", "cloud": 55.0},
			"b": {"name": "Acide", "desc": "Poison x1,5 ; les empoisonnés subissent +20 % de dégâts",
				"poison_x": 1.5, "acid": 0.2},
		},
	},
	"totem": {
		"name": "Totem", "key": KEY_7, "cost": 30, "range": 110.0,
		"attack": "support", "buff": 0.3, "tags": ["soutien"],
		"color": Color("b8860b"),
		"desc": "Tours voisines +30 % de cadence",
		"specs": {
			"a": {"name": "Tambours de guerre", "desc": "Bonus de cadence x1,7", "buff_x": 1.7},
			"b": {"name": "Totem de rage", "desc": "Tours à portée : +25 % de dégâts en plus", "rage": 0.25},
		},
	},
	"carabine": {
		"name": "Carabine", "key": KEY_8, "cost": 40, "range": 380.0,
		"attack": "single", "damage": 110.0, "delay": 4.0, "anti_air": true, "air_damage": 1.5,
		"tags": ["tir", "monocible", "anti_air"],
		"color": Color("c0603c"),
		"desc": "Tir de précision très lointain, très lent ; vise d'abord les volants",
		"specs": {
			"a": {"name": "Visée stable", "desc": "Cadence x1,6", "rate_x": 1.6},
			"b": {"name": "Gros gibier", "desc": "Dégâts x1,6, vise le plus résistant (volants d'abord)",
				"damage_x": 1.6, "strongest": true},
		},
	},
	"fournaise": {
		"name": "Fournaise", "key": KEY_9, "cost": 30, "range": 170.0,
		"attack": "fireball", "damage": 16.0, "delay": 1.8, "burn": [4.0, 2.0], "ball_radius": 20.0,
		"tags": ["feu", "ligne", "zone"],
		"color": Color("e0531f"),
		"desc": "Boule de feu en ligne droite : traverse et brûle tout sur son passage",
		"specs": {
			"a": {"name": "Brasier", "desc": "La brûlure est 2,5 fois plus forte", "burn_x": 2.5},
			"b": {"name": "Comète", "desc": "Dégâts x1,4, boule 60 % plus large", "damage_x": 1.4, "ball_x": 1.6},
		},
	},
	"bobine": {
		"name": "Bobine", "key": KEY_0, "cost": 25, "range": 135.0,
		"attack": "zap", "damage": 6.0, "delay": 1.1, "targets": 3, "slowed_x": 1.3,
		"tags": ["electrique", "multicible"],
		"color": Color("8a7dff"),
		"desc": "Éclair sur 3 ennemis à la fois ; +30 % contre les ennemis ralentis ou gelés",
		"specs": {
			"a": {"name": "Arc multiple", "desc": "+1 cible (4 ennemis à la fois)", "targets_add": 1},
			"b": {"name": "Supraconducteur", "desc": "Dégâts x2 contre les ennemis ralentis ou gelés (au lieu de +30 %)",
				"slowed_x": 2.0},
		},
	},
}


## Formes éveillées (niveau 4) : deux choix par tour, débloqués avec un glyphe d'éveil
## (lâché par les élites et les boss). Mêmes clés que les spécialisations, plus :
##   multishot (nombre de cibles), multi_damage (part des dégâts de chaque tir d'une salve),
##   targets (Bobine : nombre de cibles fixé), freeze_stun (Bobine : étourdit les ralentis), execute (achève sous cette part de PV, sauf boss),
##   stun (secondes d'arrêt), chain [rebonds, part des dégâts], hits_air (le mortier touche
##   les volants), freeze [toutes les X s, durée du gel], brittle (dégâts subis en plus près
##   du Givre), plague (voisins contaminés quand un empoisonné meurt), global_range.
const AWAKEN := {
	"arbalete": {
		"a": {"name": "Arbalète jumelle", "desc": "2 carreaux sur 2 ennemis (70 % des dégâts chacun), cadence x1,4",
			"multishot": 2, "multi_damage": 0.7, "rate_x": 1.4},
		"b": {"name": "Œil d'Horus", "desc": "Dégâts x2 ; achève net les ennemis sous 20 % de PV (sauf boss)",
			"damage_x": 2.0, "execute": 0.2},
	},
	"baliste": {
		"a": {"name": "Baliste du Colosse", "desc": "Dégâts x2,5 ; chaque carreau étourdit la cible 0,7 s",
			"damage_x": 2.5, "stun": 0.7},
		"b": {"name": "Lance-foudre", "desc": "Le carreau rebondit sur 4 ennemis proches (80 % des dégâts)",
			"chain": [4, 0.8]},
	},
	"mortier": {
		"a": {"name": "Bombarde du Sphinx", "desc": "Tire 3 obus à la fois, sur 3 cibles", "multishot": 3},
		"b": {"name": "Pluie de météores", "desc": "Dégâts x2,5, explosion +40 %, touche aussi les volants",
			"damage_x": 2.5, "radius_x": 1.4, "hits_air": true},
	},
	"givre": {
		"a": {"name": "Cœur de l'hiver", "desc": "Gèle net les ennemis à portée pendant 1 s, toutes les 4 s",
			"freeze": [4.0, 1.0]},
		"b": {"name": "Givre mordant", "desc": "Les ennemis à portée subissent +35 % de dégâts de toutes les tours",
			"brittle": 0.35},
	},
	"alambic": {
		"a": {"name": "Peste ancienne", "desc": "Poison x2 ; un empoisonné qui meurt contamine 3 voisins",
			"poison_x": 2.0, "plague": 3},
		"b": {"name": "Élixir de dissolution", "desc": "Poison x3 ; les empoisonnés subissent +40 % de dégâts",
			"poison_x": 3.0, "acid": 0.4},
	},
	"totem": {
		"a": {"name": "Idole du Soleil", "desc": "Bonus de cadence x2,2 et portée x1,5", "buff_x": 2.2, "range_x": 1.5},
		"b": {"name": "Idole des ancêtres", "desc": "Tours à portée : +60 % de dégâts", "rage": 0.6},
	},
	"carabine": {
		"a": {"name": "Fusil du Pharaon", "desc": "Dégâts x1,5 ; la balle traverse tout sur sa trajectoire",
			"damage_x": 1.5, "pierce": true},
		"b": {"name": "Œil du faucon", "desc": "Portée sur toute la carte, cadence x1,8",
			"global_range": true, "rate_x": 1.8},
	},
	"fournaise": {
		"a": {"name": "Soleil de Râ", "desc": "Lance 3 boules de feu en éventail", "fan": 3},
		"b": {"name": "Gueule du volcan", "desc": "Dégâts x2, brûlure x2, la boule traverse toute la carte",
			"damage_x": 2.0, "burn_x": 2.0, "endless": true},
	},
	"bobine": {
		"a": {"name": "Couronne d'orage", "desc": "Frappe 6 ennemis à la fois, dégâts x1,2", "targets": 6, "damage_x": 1.2},
		"b": {"name": "Foudre glacée", "desc": "Dégâts x3 contre les ralentis ou gelés, qu'elle étourdit 0,3 s",
			"slowed_x": 3.0, "freeze_stun": 0.3},
	},
}


static func get_type(id: String) -> Dictionary:
	return DATA[id]


## Étiquettes d'une tour : son identifiant, "tour", puis celles de DATA.
## Élément d'une tour ("feu", "gel", "poison", "electrique"), ou "" si elle n'en a pas.
static func element_of(id: String) -> String:
	for t in DATA[id].get("tags", []):
		if t in ELEMENTS:
			return t
	return ""


static func tags_of(id: String) -> Array:
	var tags := [id, "tour"]
	tags.append_array(DATA[id].get("tags", []))
	return tags
