class_name Ranks
extends RefCounted
## Les rangs d'architecte : la progression d'une expédition à l'autre, façon roguelike.
##
## - Au tout début, on n'a que les tours de base, sans élément (Arbalète, Baliste, Mortier,
##   Carabine), quelques cartes simples et un deck de START_DECK cartes.
## - L'expérience d'architecte, c'est le score : chaque point de score gagné en expédition
##   (ennemis tués, niveaux réussis, primes sans vie perdue, voir Run.level_score) compte,
##   toutes expéditions confondues. Une belle expédition fait monter plus vite.
## - Chaque rang débloque UNE chose, dans l'ordre de TABLE : on alterne une tour spéciale,
##   une place de plus dans le deck (jusqu'à MAX_DECK), un joker spécial, une relique spéciale
##   et une nouvelle carte.
## - Chaque rang coûte un peu plus d'expérience que le précédent (voir xp_cost).
##
## Ce qui n'est pas dans TABLE est disponible dès le départ.
## Les jokers et reliques débloqués ne sont proposés que si le deck a les bonnes étiquettes
## (voir Cards.needs_met) : une relique de Givre n'apparaît pas sans Givre dans le deck.

const COST_UNIT := 1000        # expérience (score) d'un « palier »
const FIRST_COST := 2          # paliers pour les premiers rangs (rangs 1 à 3)
const COST_EVERY := 3          # le coût d'un rang monte d'un palier tous les 3 rangs
const START_DECK := 10         # taille du deck au départ
const MAX_DECK := 15           # taille du deck une fois toutes les places débloquées

## kind : "tower" (carte de tour), "deck" (+1 place dans le deck), "joker", "relic", "card".
## Le rang n est TABLE[n - 1].
const TABLE := [
	{"kind": "tower", "id": "givre"},
	{"kind": "deck"},
	{"kind": "joker", "id": "echo"},
	{"kind": "relic", "id": "longue_vue"},
	{"kind": "card", "id": "glu"},
	{"kind": "tower", "id": "alambic"},
	{"kind": "deck"},
	{"kind": "joker", "id": "sablier"},
	{"kind": "relic", "id": "ambre"},
	{"kind": "card", "id": "aiguiser"},
	{"kind": "tower", "id": "fournaise"},
	{"kind": "deck"},
	{"kind": "joker", "id": "ecrin"},
	{"kind": "relic", "id": "sceau"},
	{"kind": "card", "id": "lenteur"},
	{"kind": "tower", "id": "bobine"},
	{"kind": "deck"},
	{"kind": "joker", "id": "architecte"},
	{"kind": "relic", "id": "lance"},
	{"kind": "card", "id": "fragilite"},
	{"kind": "tower", "id": "totem"},
	{"kind": "deck"},
	{"kind": "joker", "id": "meute"},
	{"kind": "relic", "id": "sablier_quartz"},
	{"kind": "joker", "id": "pacte"},
	{"kind": "relic", "id": "oeil_faucon"},
	{"kind": "joker", "id": "dernier_carre"},
	{"kind": "relic", "id": "couronne"},
	{"kind": "joker", "id": "plans"},
	{"kind": "relic", "id": "cristal"},
	{"kind": "joker", "id": "ermite"},
	{"kind": "relic", "id": "coeur"},
]

const KIND_NAMES := {"tower": "Tour", "deck": "Deck", "joker": "Joker", "relic": "Relique", "card": "Carte"}
const KIND_COLORS := {
	"tower": Color("6fa8dc"), "deck": Color("ffe066"), "joker": Color("e58fd0"),
	"relic": Color("f0a030"), "card": Color("8fdc6a"),
}


static func max_rank() -> int:
	return TABLE.size()


## Expérience pour passer du rang n - 1 au rang n (n commence à 1).
static func xp_cost(n: int) -> int:
	return COST_UNIT * (FIRST_COST + floori((n - 1) / float(COST_EVERY)))


## Expérience totale pour atteindre le rang n.
static func xp_for_rank(n: int) -> int:
	var total := 0
	for k in range(1, n + 1):
		total += xp_cost(k)
	return total


static func rank_for_xp(xp: int) -> int:
	var n := 0
	while n < max_rank() and xp >= xp_for_rank(n + 1):
		n += 1
	return n


## Rang qui débloque cet élément (0 : disponible dès le départ). kind : "tower" et "card"
## sont tous deux des cartes du deck.
static func unlock_rank(kind: String, id: String) -> int:
	for i in TABLE.size():
		var e: Dictionary = TABLE[i]
		if e.get("id", "") != id:
			continue
		if e["kind"] == kind or (kind in ["tower", "card"] and e["kind"] in ["tower", "card"]):
			return i + 1
	return 0


## Taille du deck au rang donné.
static func deck_size(rank: int) -> int:
	var n := START_DECK
	for i in mini(rank, TABLE.size()):
		if TABLE[i]["kind"] == "deck":
			n += 1
	return mini(n, MAX_DECK)


## Ce que débloque le rang n, en clair (ex. « Tour Givre »).
static func entry_name(n: int) -> String:
	var kind: String = TABLE[n - 1]["kind"]
	if kind == "deck":
		return entry_title(n)
	return KIND_NAMES[kind] + " " + entry_title(n)


## Le nom seul (ex. « Givre », « Deck de 11 cartes »).
static func entry_title(n: int) -> String:
	var e: Dictionary = TABLE[n - 1]
	match e["kind"]:
		"tower":
			return TowerTypes.get_type(Cards.get_card(e["id"])["tower"])["name"]
		"deck":
			return "Deck de %d cartes" % deck_size(n)
		"joker":
			return Jokers.get_joker(e["id"])["name"]
		"relic":
			return Relics.get_relic(e["id"])["name"]
		"card":
			return Cards.get_card(e["id"])["name"]
	return ""


## Une phrase sur ce que débloque le rang n.
static func entry_desc(n: int) -> String:
	var e: Dictionary = TABLE[n - 1]
	match e["kind"]:
		"tower":
			return "Nouvelle carte de tour à mettre dans ton deck. " + TowerTypes.get_type(Cards.get_card(e["id"])["tower"])["desc"] + "."
		"deck":
			return "Une place de plus dans ton deck (%d cartes au lieu de %d)." % [deck_size(n), deck_size(n - 1)]
		"joker":
			var j := Jokers.get_joker(e["id"])
			return "%s : peut être proposé dans les récompenses. %s" % [Jokers.RARITY_NAMES[j["rarity"]], Jokers.short_desc(e["id"])]
		"relic":
			var r := Relics.get_relic(e["id"])
			return "%s : peut être trouvée dans les récompenses. %s" % [Relics.RARITY_NAMES[r["rarity"]], Relics.describe_short(e["id"])]
		"card":
			return "Nouvelle carte à mettre dans ton deck. " + Cards.describe(e["id"], 0)
	return ""


## Couleur d'affichage du rang n (celle de la tour, de la rareté, etc.).
static func entry_color(n: int) -> Color:
	var e: Dictionary = TABLE[n - 1]
	match e["kind"]:
		"tower", "card":
			return Cards.color_of(e["id"])
		"joker":
			return Jokers.color_of(e["id"])
		"relic":
			return Relics.RARITY_COLORS[Relics.get_relic(e["id"])["rarity"]]
	return KIND_COLORS[e["kind"]]
