class_name Cards
extends RefCounted
## Les cartes du deck. On ne pose plus les tours avec un budget libre : chaque niveau,
## on pioche une main dans son deck et on joue des cartes en payant leur prix en or.
##
## - Deck de 10 à 15 cartes (la taille monte avec le rang d'architecte, voir data/ranks.gd),
##   construit au camp de base parmi les cartes débloquées.
## - Main de départ : DRAW_START cartes, avec au moins une carte de tour.
##   Puis DRAW_PER_WAVE cartes de plus après chaque vague. Main limitée à HAND_MAX.
## - Pioche vide : la défausse est remélangée et forme une nouvelle pioche.
## - Les murs ne sont pas des cartes : une réserve de BASE_WALLS murs au début de chaque niveau,
##   puis WALLS_PER_WAVE murs de plus après chaque vague (jokers Tas de moellons, Briques creuses
##   et Architecte fou). Un mur se retire et se repose à volonté, sans coût ; une tour posée
##   sur un mur est définitive (ni revente, ni retrait du mur dessous).
## - Chaque carte s'améliore 2 fois au plus (MAX_LEVEL), pour toute l'expédition :
##   une amélioration après chaque victoire, et d'autres en sacrifiant une relique.
##
## Types de cartes :
##   tower  : pose une tour sur un mur ("tower" = identifiant dans tower_types.gd)
##   trap   : piège posé sur une case libre ; les ennemis qui passent dessus le déclenchent
##   curse  : malus pour les ennemis pendant quelques vagues
##   boost  : bonus pour les tours pendant quelques vagues
##   light  : torche posée sur un mur, qui éclaire autour d'elle (tombeau ancien, voir data/tomb.gd)
## Pour les tours, le prix est celui de la tour (tower_types.gd).
##
## Étiquettes (tags) : chaque carte en a (voir tags_of). Les cartes de tour reprennent celles
## de leur tour. Les jokers et les reliques qui demandent des étiquettes ("needs") ne sont
## proposés que si le deck de l'expédition en contient (voir deck_tags et needs_met).

const DRAW_START := 5
const DRAW_PER_WAVE := 3
const HAND_MAX := 9
const BASE_WALLS := 5
const WALLS_PER_WAVE := 3
const MAX_LEVEL := 2
const MAX_COPIES := 6
const TOWER_DISCOUNT := 0.7      # carte de tour améliorée 1 fois : 30 % moins chère
const RELIC_ENGRAVE := 1         # amélioration gagnée en sacrifiant une relique

const KINDS := {
	"tower": {"name": "Tour", "color": Color("6fa8dc")},
	"trap": {"name": "Piège", "color": Color("e07b5a")},
	"curse": {"name": "Malus ennemis", "color": Color("b07fd6")},
	"boost": {"name": "Bonus tours", "color": Color("8fdc6a")},
	"light": {"name": "Lumière", "color": Color("ffb347")},
}

## Ordre d'affichage. Les cartes se débloquent avec le rang d'architecte (voir data/ranks.gd).
## Pour les cartes à durée, "waves" donne le nombre de vagues par niveau d'amélioration (0, 1, 2).
## camp = false : la carte ne se prend pas au camp (les torches arrivent avec le tombeau).
const DATA := {
	"arbalete": {"name": "Arbalète", "kind": "tower", "tower": "arbalete"},
	"baliste": {"name": "Baliste", "kind": "tower", "tower": "baliste"},
	"mortier": {"name": "Mortier", "kind": "tower", "tower": "mortier"},
	"givre": {"name": "Givre", "kind": "tower", "tower": "givre"},
	"alambic": {"name": "Alambic", "kind": "tower", "tower": "alambic"},
	"totem": {"name": "Totem", "kind": "tower", "tower": "totem"},
	"carabine": {"name": "Carabine", "kind": "tower", "tower": "carabine"},
	"fournaise": {"name": "Fournaise", "kind": "tower", "tower": "fournaise"},
	"bobine": {"name": "Bobine", "kind": "tower", "tower": "bobine"},
	"pointes": {"name": "Fosse à pieux", "short": "Pieux", "kind": "trap", "cost": 8,
		"damage": [30.0, 40.0, 50.0], "waves": [1, 2, 3], "tags": ["piege"]},
	"lampe": {"name": "Huile de lampe", "short": "Huile", "kind": "boost", "cost": 10,
		"rate": 0.25, "waves": [1, 2, 3], "tags": ["bonus"]},
	"glu": {"name": "Résine collante", "short": "Résine", "kind": "trap", "cost": 6,
		"slow": 0.5, "slow_time": [2.0, 2.5, 3.0], "waves": [1, 2, 3], "tags": ["piege", "ralentit"]},
	"aiguiser": {"name": "Pierre à aiguiser", "short": "Aiguiser", "kind": "boost", "cost": 10,
		"damage": 0.25, "waves": [1, 2, 3], "tags": ["bonus"]},
	"lenteur": {"name": "Bandelettes lourdes", "short": "Bandelettes", "kind": "curse", "cost": 10,
		"speed": 0.8, "waves": [1, 2, 3], "tags": ["malus", "ralentit"]},
	"fragilite": {"name": "Malédiction des os", "short": "Os maudits", "kind": "curse", "cost": 12,
		"vulnerable": 0.2, "waves": [1, 2, 3], "tags": ["malus"]},
	"torche": {"name": "Torche", "kind": "light", "cost": 4, "camp": false,
		"radius": [2.5, 3.0, 3.5], "tags": ["lumiere"]},
}

## Deck de départ (10 cartes) : seulement des cartes disponibles dès le rang 0.
const BASE_DECK := {
	"arbalete": 3, "baliste": 2, "mortier": 2, "carabine": 1, "pointes": 1, "lampe": 1,
}
## Places en plus du deck de départ (deck de 11 à 15 cartes) : les tours spéciales débloquées,
## dans cet ordre, puis des Arbalètes.
const EXTRA_DECK := ["givre", "alambic", "fournaise", "bobine", "totem"]


## Deck de départ pour une taille de deck donnée, avec les cartes débloquées au rang donné.
static func default_deck(size: int, rank: int) -> Dictionary:
	var counts := BASE_DECK.duplicate()
	var extra := size - base_total()
	for id in EXTRA_DECK:
		if extra > 0 and is_unlocked(id, rank):
			counts[id] = int(counts.get(id, 0)) + 1
			extra -= 1
	counts["arbalete"] += maxi(0, extra)
	return counts


static func base_total() -> int:
	var n := 0
	for id in BASE_DECK:
		n += BASE_DECK[id]
	return n


static func get_card(id: String) -> Dictionary:
	return DATA[id]


## Nom court, pour la main pendant le niveau.
static func short_name(id: String) -> String:
	return DATA[id].get("short", DATA[id]["name"])


## Cartes que l'on peut mettre dans son deck au camp.
static func camp_ids() -> Array:
	return DATA.keys().filter(func(id): return DATA[id].get("camp", true))


## Étiquettes d'une carte. Une carte de tour a celles de sa tour (avec son identifiant et "tour").
static func tags_of(id: String) -> Array:
	var c: Dictionary = DATA[id]
	var tags := [id, c["kind"]]
	if c["kind"] == "tower":
		tags.append_array(TowerTypes.tags_of(c["tower"]))
	tags.append_array(c.get("tags", []))
	return tags


## Toutes les étiquettes d'un deck (liste de {"id", "lvl"}), en dictionnaire étiquette -> nombre de cartes.
static func deck_tags(deck: Array) -> Dictionary:
	var tags := {}
	for card in deck:
		for t in tags_of(card["id"]):
			tags[t] = int(tags.get(t, 0)) + 1
	return tags


## Vrai si les étiquettes demandées sont toutes là. needs : liste d'étiquettes, ou de listes
## d'étiquettes dont une seule suffit. deck_tags vide (hors expédition) : toujours vrai.
static func needs_met(needs: Array, deck_tags: Dictionary) -> bool:
	if deck_tags.is_empty():
		return true
	for need in needs:
		var options: Array = need if need is Array else [need]
		var ok := false
		for t in options:
			if deck_tags.has(t):
				ok = true
		if not ok:
			return false
	return true


## Noms lisibles des étiquettes demandées (pour les infobulles), ex. "Poison et Ralentit".
static func needs_text(needs: Array) -> String:
	var parts := []
	for need in needs:
		var options: Array = need if need is Array else [need]
		parts.append(" ou ".join(options.map(func(t): return tag_name(t))))
	return " et ".join(parts)


const TAG_NAMES := {
	"tir": "Tir", "monocible": "Monocible", "multicible": "Multicible", "explosion": "Explosion",
	"zone": "Zone", "gel": "Glace", "ralentit": "Ralentit", "poison": "Poison", "soutien": "Soutien",
	"anti_air": "Anti-volants", "feu": "Feu", "ligne": "Ligne droite", "electrique": "Électrique",
	"piege": "Piège", "bonus": "Bonus", "malus": "Malus", "lumiere": "Lumière",
}


static func tag_name(t: String) -> String:
	if TAG_NAMES.has(t):
		return TAG_NAMES[t]
	if TowerTypes.DATA.has(t):
		return TowerTypes.DATA[t]["name"]
	return t.capitalize()


static func kind_of(id: String) -> String:
	return DATA[id]["kind"]


static func color_of(id: String) -> Color:
	if kind_of(id) == "tower":
		return TowerTypes.get_type(DATA[id]["tower"])["color"]
	return KINDS[kind_of(id)]["color"]


## Prix de base en or (sans les jokers).
static func base_cost(id: String, lvl: int) -> int:
	var c: Dictionary = DATA[id]
	if c["kind"] == "tower":
		var cost: float = TowerTypes.get_type(c["tower"])["cost"]
		if lvl >= 1:
			cost *= TOWER_DISCOUNT
		return int(ceil(cost))
	return int(c["cost"])


## Nombre de vagues que dure l'effet (pièges, malus, bonus).
static func waves_of(id: String, lvl: int) -> int:
	return int(DATA[id].get("waves", [0, 0, 0])[lvl])


## Ce que fait la carte, au niveau d'amélioration donné.
static func describe(id: String, lvl: int) -> String:
	var c: Dictionary = DATA[id]
	var w := waves_of(id, lvl)
	var dur := "%d vague%s" % [w, "s" if w > 1 else ""]
	match c["kind"]:
		"tower":
			var t := TowerTypes.get_type(c["tower"])
			var s: String = "Pose une tour %s sur un mur. %s." % [t["name"], t["desc"]]
			if lvl >= 1:
				s += " 30 % moins chère."
			if lvl >= 2:
				s += " Arrive au niveau 2."
			return s
		"trap":
			if id == "pointes":
				return "Piège sur une case libre : %d dégâts à chaque ennemi qui passe. Dure %s." % [c["damage"][lvl], dur]
			return "Piège sur une case libre : ralentit de %d %% pendant %s s. Dure %s." % [roundi((1.0 - c["slow"]) * 100), _num(c["slow_time"][lvl]), dur]
		"curse":
			if c.has("speed"):
				return "Ennemis %d %% plus lents pendant %s." % [roundi((1.0 - c["speed"]) * 100), dur]
			return "Ennemis : +%d %% de dégâts subis pendant %s." % [roundi(c["vulnerable"] * 100), dur]
		"boost":
			if c.has("rate"):
				return "Tours +%d %% de cadence pendant %s." % [roundi(c["rate"] * 100), dur]
			return "Tours +%d %% de dégâts pendant %s." % [roundi(c["damage"] * 100), dur]
		"light":
			return "Torche sur un mur sans tour : éclaire à %s cases autour d'elle tout le niveau. Les tours ne visent que dans la lumière." % _num(c["radius"][lvl])
	return ""


## Ce que change la prochaine amélioration ("" si la carte est au maximum).
static func upgrade_text(id: String, lvl: int) -> String:
	if lvl >= MAX_LEVEL:
		return ""
	var c: Dictionary = DATA[id]
	match c["kind"]:
		"tower":
			return "30 % moins chère" if lvl == 0 else "La tour arrive au niveau 2"
		"light":
			return "Éclaire à %s cases au lieu de %s" % [_num(c["radius"][lvl + 1]), _num(c["radius"][lvl])]
		"trap":
			var s := "Dure %d vagues" % waves_of(id, lvl + 1)
			if id == "pointes":
				s += ", %d dégâts" % c["damage"][lvl + 1]
			else:
				s += ", ralentit %s s" % _num(c["slow_time"][lvl + 1])
			return s
	return "Dure %d vagues au lieu de %d" % [waves_of(id, lvl + 1), waves_of(id, lvl)]


static func _num(x: float) -> String:
	if absf(x - roundf(x)) < 0.05:
		return str(roundi(x))
	return ("%.1f" % x).replace(".", ",")


static func is_unlocked(id: String, rank: int) -> bool:
	return rank >= Ranks.unlock_rank("card", id)


## Rang d'architecte qui débloque la carte (0 : dès le départ).
static func unlock_rank(id: String) -> int:
	return Ranks.unlock_rank("card", id)


## Pourquoi ce deck n'est pas jouable ("" s'il est bon).
static func deck_problem(counts: Dictionary, size: int) -> String:
	var total := 0
	var towers := 0
	for id in counts:
		var n: int = counts[id]
		total += n
		if kind_of(id) == "tower":
			towers += n
	if total != size:
		return "Le deck doit contenir %d cartes (%d pour l'instant)." % [size, total]
	if towers == 0:
		return "Il faut au moins une carte de tour."
	return ""


## Liste de cartes ({"id", "lvl"}) à partir d'un nombre d'exemplaires par carte.
static func build(counts: Dictionary) -> Array:
	var deck := []
	for id in DATA:
		for i in int(counts.get(id, 0)):
			deck.append({"id": id, "lvl": 0})
	return deck
