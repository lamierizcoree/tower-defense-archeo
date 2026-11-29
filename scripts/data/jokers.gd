class_name Jokers
extends RefCounted
## Les jokers : chacun change une règle du jeu. On en garde 5 au maximum.
## Comme les reliques, ils ont 4 raretés : commun, non commun, rare, légendaire.
## Les légendaires sont très forts, souvent avec une contrepartie.

const MAX_HELD := 5

const RARITIES := ["commun", "non_commun", "rare", "legendaire"]
const RARITY_NAMES := {"commun": "Commun", "non_commun": "Peu commun", "rare": "Rare", "legendaire": "Légendaire"}
## Chances de tirer chaque rareté pour une carte joker (sur 100).
const WEIGHTS := {"commun": 55, "non_commun": 30, "rare": 12, "legendaire": 3}
## Chances quand la stat Chance est au maximum (10 points).
const MAX_LUCK_WEIGHTS := {"commun": 25, "non_commun": 50, "rare": 20, "legendaire": 5}

## Réglages des jokers à effet chiffré (pour équilibrer facilement).
const BUTIN_GOLD := 0.3          # Butin de fouille : +30 % d'or pendant les vagues
const MEUTE_PER_TOWER := 0.1     # Esprit de meute : +10 % de cadence par autre tour du même type
const MEUTE_MAX := 0.5           # ... plafonné à +50 %
const MAUDIT_GOLD := 2.0         # Trésor maudit : or gagné x2
const MAUDIT_HP := 1.25          # ... mais ennemis +25 % de PV
const ARCHITECTE_WALLS := 10    # Architecte fou : 10 murs de plus au début de chaque niveau...
const ARCHITECTE_TOWER := 1.5    # ... mais cartes de tour +50 %
const BRIQUES_WALLS := 1         # Briques creuses : 1 mur de plus gagné après chaque vague
const MOELLONS_WALLS := 3        # Tas de moellons : 3 murs de plus au début de chaque niveau
## Légendaires « à pacte » : un gros revirement contre une contrainte définitive (toute l'expédition).
const DERNIER_CARRE_LIVES := 3     # Dernier carré : les vies tombent à 3 et ne remontent plus...
const DERNIER_CARRE_DAMAGE := 1.5  # ... mais toutes les tours font +50 % de dégâts
const PLANS_DRAW := 1              # Plans du maître : 1 carte de moins piochée après chaque vague
const SEALED_TREASURE := 30        # joker gagné alors que les jokers sont scellés : revendu en trésor
## Jokers des nouvelles tours.
const BRAISES_BURN := 2.0          # Braises ardentes : brûlure de la Fournaise x2
const SURTENSION_TARGETS := 1      # Surtension : la Bobine frappe 1 ennemi de plus (6 au plus)
## Jokers duo d'éléments (voir ELEMENT_DUOS).
const CONDUCTION_DAMAGE := 1.5     # Conduction (Glace + Électrique) : éclairs +50 % contre les ralentis ou gelés
const VENIN_POISON := 2.0          # Sang corrompu (Glace + Poison) : poison x2 sur les ralentis
const SUBLIMATION_DAMAGE := 1.6    # Sublimation (Feu + Glace) : boules de feu +60 % (dégâts et brûlure) contre les ralentis ou gelés
const MIASME_DOT := 1.5            # Miasme ardent (Feu + Poison) : brûlure et poison +50 % sur un ennemi qui a les deux
const PLASMA_BURN := [4.0, 2.0]    # Plasma (Feu + Électrique) : les éclairs brûlent (dégâts/s, durée)
const ELECTROLYSE_DAMAGE := 1.5    # Électrolyse (Poison + Électrique) : éclairs +50 % contre les empoisonnés...
const ELECTROLYSE_EXTEND := 1.0    # ... et chaque éclair prolonge leur poison de 1 s...
const ELECTROLYSE_MAX := 6.0       # ... sans dépasser 6 s
## Jokers qui scellent la main : plus aucun joker ne peut être ajouté, retiré ou échangé.
const SEALING := ["pacte", "ermite"]

## needs : étiquettes que le deck doit contenir pour que le joker soit proposé (voir fits_deck).
##   Chaque élément est une étiquette, ou une liste d'étiquettes dont une seule suffit.
const DATA := {
	# --- Communs ---
	"macon": {"name": "Maçon", "rarity": "commun", "family": "batisseurs",
		"desc": "Chaque mur ou rocher collé à une tour lui donne +12 de portée."},
	"pillard": {"name": "Pillard", "rarity": "commun", "family": "marchands",
		"desc": "Chaque ennemi qui s'échappe vous rapporte 6 or."},
	"briques": {"name": "Briques creuses", "rarity": "commun", "family": "batisseurs",
		"desc": "+1 mur gagné après chaque vague (4 au lieu de 3)."},
	"moellons": {"name": "Tas de moellons", "rarity": "commun", "family": "batisseurs",
		"desc": "3 murs de plus dans la réserve au début de chaque niveau (8 au lieu de 5)."},
	"prime": {"name": "Prime de chasse", "rarity": "commun", "family": "marchands",
		"desc": "+2 or pour chaque ennemi tué."},
	"fondations": {"name": "Fondations", "rarity": "commun", "family": "batisseurs",
		"desc": "Les cartes de tour coûtent 25 % moins cher."},
	"rempart": {"name": "Rempart", "rarity": "commun", "family": "strateges",
		"desc": "+2 vies au début de chaque niveau."},
	# --- Non communs ---
	"butin": {"name": "Butin de fouille", "rarity": "non_commun", "family": "marchands",
		"desc": "+30 % d'or gagné pendant les vagues (ennemis tués et bonus de fin de vague)."},
	"cul_de_sac": {"name": "Cul-de-sac", "rarity": "non_commun", "family": "batisseurs",
		"desc": "Une tour bloquée sur 3 côtés ou plus inflige double dégâts."},
	"detour": {"name": "Long détour", "rarity": "non_commun", "family": "marchands",
		"desc": "Au début de chaque vague, +1 or toutes les 3 cases du chemin."},
	"givre_eternel": {"name": "Givre éternel", "rarity": "non_commun", "family": "alchimistes", "towers": ["givre"], "needs": ["givre"],
		"desc": "Les ralentissements durent deux fois plus longtemps et sont plus forts."},
	"artilleur": {"name": "Artilleur", "rarity": "non_commun", "family": "alchimistes", "towers": ["mortier"], "needs": ["mortier"],
		"desc": "Les explosions du Mortier sont 50 % plus larges."},
	"ancetres": {"name": "Totems ancestraux", "rarity": "non_commun", "family": "strateges", "towers": ["totem"], "needs": ["totem"],
		"desc": "Les bonus de plusieurs Totems se cumulent."},
	"braises": {"name": "Braises ardentes", "rarity": "non_commun", "family": "alchimistes", "towers": ["fournaise"], "needs": ["feu"],
		"desc": "La brûlure des boules de feu de la Fournaise est deux fois plus forte."},
	# --- Jokers duo d'éléments : un par paire d'éléments (voir ELEMENT_DUOS) ---
	# Proposés seulement si le deck contient les deux éléments.
	"sublimation": {"name": "Sublimation", "rarity": "non_commun", "family": "alchimistes", "elements": ["feu", "gel"],
		"towers": ["fournaise", "givre"], "needs": ["feu", "gel"],
		"desc": "Les boules de feu de la Fournaise font +60 % de dégâts et de brûlure aux ennemis ralentis ou gelés."},
	"conduction": {"name": "Conduction", "rarity": "non_commun", "family": "alchimistes", "elements": ["gel", "electrique"],
		"towers": ["bobine", "givre"], "needs": ["gel", "electrique"],
		"desc": "Les éclairs de la Bobine font +50 % de dégâts aux ennemis ralentis ou gelés."},
	"venin": {"name": "Sang corrompu", "rarity": "non_commun", "family": "alchimistes", "elements": ["gel", "poison"],
		"towers": ["alambic", "givre"], "needs": ["gel", "poison"],
		"desc": "Le poison fait double dégâts aux ennemis ralentis."},
	"miasme": {"name": "Miasme ardent", "rarity": "non_commun", "family": "alchimistes", "elements": ["feu", "poison"],
		"towers": ["fournaise", "alambic"], "needs": ["feu", "poison"],
		"desc": "Un ennemi à la fois en feu et empoisonné subit +50 % de dégâts de brûlure et de poison."},
	"plasma": {"name": "Plasma", "rarity": "non_commun", "family": "alchimistes", "elements": ["feu", "electrique"],
		"towers": ["bobine", "fournaise"], "needs": ["feu", "electrique"],
		"desc": "Les éclairs de la Bobine mettent le feu : 4 dégâts/s de brûlure pendant 2 s."},
	"electrolyse": {"name": "Électrolyse", "rarity": "non_commun", "family": "alchimistes", "elements": ["poison", "electrique"],
		"towers": ["bobine", "alambic"], "needs": ["poison", "electrique"],
		"desc": "Les éclairs de la Bobine font +50 % de dégâts aux empoisonnés et prolongent leur poison de 1 s (6 s au plus)."},
	# --- Rares ---
	"echo": {"name": "Écho", "rarity": "rare", "family": "strateges", "towers": ["arbalete", "baliste"],
		"needs": [["arbalete", "baliste"]],
		"desc": "Les tirs d'Arbalète et de Baliste rebondissent sur un 2e ennemi (60 %). Pas sur les salves de l'Arbalète jumelle."},
	"fiole": {"name": "Fiole instable", "rarity": "rare", "family": "alchimistes", "towers": ["alambic"], "needs": ["alambic"],
		"desc": "Un ennemi empoisonné qui meurt explose et blesse ses voisins."},
	"sablier": {"name": "Sablier ancien", "rarity": "rare", "family": "alchimistes",
		"desc": "Pendant la première vague de chaque niveau, les ennemis sont 30 % plus lents."},
	"ecrin": {"name": "Écrin double", "rarity": "rare", "family": "strateges",
		"desc": "Chaque tour peut porter 2 reliques au lieu d'une (toujours une seule légendaire)."},
	"surtension": {"name": "Surtension", "rarity": "rare", "family": "strateges", "towers": ["bobine"], "needs": ["electrique"],
		"desc": "La Bobine frappe 1 ennemi de plus (6 au maximum)."},
	# --- Légendaires ---
	"meute": {"name": "Esprit de meute", "rarity": "legendaire", "family": "strateges",
		"desc": "Chaque tour gagne +10 % de cadence par autre tour du même type posée (max +50 %)."},
	"maudit": {"name": "Trésor maudit", "rarity": "legendaire", "family": "marchands",
		"desc": "Tout l'or gagné pendant les vagues est doublé, mais les ennemis ont 25 % de PV en plus."},
	"architecte": {"name": "Architecte fou", "rarity": "legendaire", "family": "batisseurs",
		"desc": "10 murs de plus au début de chaque niveau, mais les cartes de tour coûtent 50 % plus cher."},
	# --- Légendaires à pacte : un revirement définitif, jusqu'à la fin de l'expédition ---
	"pacte": {"name": "Pacte d'airain", "rarity": "legendaire", "family": "marchands", "pact": true,
		"short": "Reliques indestructibles, mais jokers scellés jusqu'à la fin de l'expédition.",
		"desc": "Tes reliques, actuelles et futures, deviennent indestructibles : elles reviennent dans ton sac après chaque niveau et aucun événement ne peut te les prendre. En échange, tes jokers sont scellés jusqu'à la fin de l'expédition (plus aucun ajout, retrait ni échange)."},
	"dernier_carre": {"name": "Dernier carré", "rarity": "legendaire", "family": "strateges", "pact": true,
		"short": "Tours +50 % de dégâts, mais vies à 3 et elles ne remontent plus jamais.",
		"desc": "Toutes les tours font +50 % de dégâts. En échange, tes vies tombent à 3 et ne pourront plus jamais remonter."},
	"plans": {"name": "Plans du maître", "rarity": "legendaire", "family": "batisseurs", "pact": true,
		"short": "Deck au niveau max, mais l'atelier n'améliore plus rien et 1 carte de moins par vague.",
		"desc": "Toutes les cartes de ton deck passent tout de suite au niveau maximum (★★), même les futures. En échange, l'atelier n'améliore plus rien et tu pioches 1 carte de moins après chaque vague."},
	"ermite": {"name": "L'Ermite", "rarity": "legendaire", "family": "alchimistes", "pact": true,
		"short": "Les 4 clans au palier 3, mais tes autres jokers partent et ta main est scellée.",
		"desc": "Compte comme 3 jokers de chaque clan : les 4 synergies de palier 3 sont actives. En échange, tous tes autres jokers partent et ta main est scellée : plus jamais d'autre joker."},
}

## --- Synergies -------------------------------------------------------------
## Chaque joker appartient à un clan. Avoir 2 puis 3 jokers d'un même clan
## donne un bonus en plus. Certaines paires précises de jokers (DUOS, appelées « Paire » à
## l'écran pour ne pas les confondre avec les jokers duo d'éléments) ont un effet à part.
const FAMILY_STEPS := [2, 3]
const FAMILIES := {
	"batisseurs": {"name": "Bâtisseurs", "symbol": "■", "color": Color("d9a066"),
		"bonus": {2: "Toutes les tours ont +10 % de portée.",
			3: "Chaque mur ou rocher collé à une tour lui donne +6 % de dégâts."}},
	"marchands": {"name": "Marchands", "symbol": "$", "color": Color("ffd54a"),
		"bonus": {2: "+15 or au début de chaque niveau.",
			3: "Les trois quarts de l'or restant deviennent du trésor (au lieu de la moitié)."}},
	"alchimistes": {"name": "Alchimistes", "symbol": "⚗", "color": Color("8fdc6a"),
		"bonus": {2: "Les effets spéciaux (poison, ralentissement, explosions) sont 20 % plus forts.",
			3: "Un ennemi à la fois ralenti et empoisonné subit +25 % de dégâts."}},
	"strateges": {"name": "Stratèges", "symbol": "♜", "color": Color("8ab8ff"),
		"bonus": {2: "Toutes les tours tirent 10 % plus vite.",
			3: "Un niveau terminé sans aucune fuite rapporte +2 vies."}},
}
const BATISSEURS_RANGE := 0.1
const BATISSEURS_WALL_DAMAGE := 0.06
const MARCHANDS_GOLD := 15
const MARCHANDS_TREASURE := 0.75
const ALCHIMISTES_EFFECT := 0.2
const ALCHIMISTES_DAMAGE := 0.25
const STRATEGES_RATE := 0.1
const STRATEGES_LIVES := 2

const DUOS := {
	"forteresse": {"name": "Forteresse", "jokers": ["macon", "cul_de_sac"],
		"desc": "Une tour bloquée sur 3 côtés ou plus a aussi +25 % de portée."},
	"cryotoxine": {"name": "Cryotoxine", "jokers": ["venin", "givre_eternel"], "towers": ["alambic", "givre"],
		"desc": "Le poison ralentit aussi les ennemis de 15 %."},
	"poudre": {"name": "Poudre noire", "jokers": ["fiole", "artilleur"], "towers": ["alambic", "mortier"],
		"desc": "L'explosion de la Fiole est 50 % plus large et fait double dégâts."},
	"chasseur": {"name": "Chasseur de primes", "jokers": ["prime", "butin"],
		"desc": "Les élites et les boss rapportent +10 or."},
	"cartographe": {"name": "Cartographe", "jokers": ["detour", "sablier"],
		"desc": "Long détour donne +1 or toutes les 2 cases au lieu de 3."},
	"arsenal": {"name": "Arsenal", "jokers": ["echo", "meute"], "towers": ["arbalete", "baliste"],
		"desc": "Les rebonds d'Écho font 100 % des dégâts au lieu de 60 %."},
}
const FORTERESSE_RANGE := 1.25
const CRYOTOXINE_SLOW := 0.85
const CHASSEUR_GOLD := 10


static func family_of(id: String) -> String:
	return DATA[id]["family"]


static func family_count(held: Array, family: String) -> int:
	if "ermite" in held:
		return FAMILY_STEPS[-1]   # L'Ermite compte comme 3 jokers de chaque clan
	var n := 0
	for id in held:
		if DATA.has(id) and DATA[id]["family"] == family:
			n += 1
	return n


## Palier atteint par un clan (0, 2 ou 3).
static func family_level(held: Array, family: String) -> int:
	var n := family_count(held, family)
	var best := 0
	for step in FAMILY_STEPS:
		if n >= step:
			best = step
	return best


static func has_duo(held: Array, duo: String) -> bool:
	for id in DUOS[duo]["jokers"]:
		if not id in held:
			return false
	return true


## Le duo dont fait partie ce joker, ou "".
static func duo_of(id: String) -> String:
	for duo in DUOS:
		if id in DUOS[duo]["jokers"]:
			return duo
	return ""


## L'autre joker du duo de ce joker, ou "".
static func partner_of(id: String) -> String:
	var duo := duo_of(id)
	if duo == "":
		return ""
	for other in DUOS[duo]["jokers"]:
		if other != id:
			return other
	return ""


## Les synergies actives, en texte court (pour les écrans).
static func active_synergies(held: Array) -> Array[String]:
	var out: Array[String] = []
	for f in FAMILIES:
		var lvl := family_level(held, f)
		if lvl > 0:
			out.append("%s %s (%d)" % [FAMILIES[f]["symbol"], FAMILIES[f]["name"], lvl])
	for d in DUOS:
		if has_duo(held, d):
			out.append("Paire " + DUOS[d]["name"])
	return out


## Ce que prendre ce joker débloquerait avec la main actuelle (texte, ou "").
static func would_unlock(held: Array, id: String) -> String:
	if id in held:
		return ""
	if id == "ermite":
		return "les 4 clans au palier 3"
	var after := held.duplicate()
	after.append(id)
	var parts := []
	var f := family_of(id)
	var lvl := family_level(after, f)
	if lvl > family_level(held, f):
		parts.append("%s %s %d" % [FAMILIES[f]["symbol"], FAMILIES[f]["name"], lvl])
	var duo := duo_of(id)
	if duo != "" and has_duo(after, duo):
		parts.append("Paire " + DUOS[duo]["name"])
	return ", ".join(parts)


## Description complète d'un clan.
static func describe_family(family: String) -> String:
	var f: Dictionary = FAMILIES[family]
	return "%s — 2 : %s  3 : %s" % [f["name"], f["bonus"][2], f["bonus"][3]]


## Jokers duo d'éléments : paire d'éléments -> joker (dans l'ordre de TowerTypes.ELEMENTS).
const ELEMENT_DUOS := {
	"feu+gel": "sublimation", "feu+poison": "miasme", "feu+electrique": "plasma",
	"gel+poison": "venin", "gel+electrique": "conduction", "poison+electrique": "electrolyse",
}


## Les deux éléments d'un joker duo, ou [] pour un autre joker.
static func elements_of(id: String) -> Array:
	return DATA[id].get("elements", [])


## « Feu + Glace » : les éléments d'un joker duo, lisibles.
static func elements_text(id: String) -> String:
	return " + ".join(elements_of(id).map(func(t): return Cards.tag_name(t)))


## Tours concernées par un joker (pour afficher leur image), ou [].
static func towers_of(id: String) -> Array:
	return DATA[id].get("towers", [])


## Joker « à pacte » (légendaire à contrepartie définitive) ?
static func is_pact(id: String) -> bool:
	return DATA[id].get("pact", false)


## Description courte (une ligne) : la même que desc, sauf pour les jokers à pacte.
static func short_desc(id: String) -> String:
	return DATA[id].get("short", DATA[id]["desc"])


static func get_joker(id: String) -> Dictionary:
	return DATA[id]


static func rarity_of(id: String) -> String:
	return DATA[id]["rarity"]


## Couleur d'un joker : la même échelle que les reliques.
static func color_of(id: String) -> Color:
	return Relics.RARITY_COLORS[rarity_of(id)]


## Vrai si le deck (ses étiquettes, voir Cards.deck_tags) permet de profiter du joker.
## Sans étiquettes (hors expédition), tout joker convient.
## Joker débloqué par le rang d'architecte (voir data/ranks.gd) ?
static func is_unlocked(id: String) -> bool:
	return Profile.rank >= Ranks.unlock_rank("joker", id)


static func fits_deck(id: String, deck_tags: Dictionary) -> bool:
	return Cards.needs_met(DATA[id].get("needs", []), deck_tags)


## Tire 3 jokers différents que le joueur n'a pas encore.
## deck_tags : étiquettes du deck ; un joker qui en demande d'autres n'est pas proposé
## (pas de joker de Mortier sans Mortier dans le deck).
## rare_slots = nombre de cartes qui seront au moins rares si possible (élite : 1, boss : 2).
## luck = niveau de la stat Chance, de 0 à 1 (voir Relics.lucky_weights).
## Si plus aucun joker de la rareté tirée n'est disponible, on prend la rareté la plus proche.
static func draw_choices(rng: RandomNumberGenerator, held: Array, rare_slots: int, luck := 0.0, deck_tags := {}) -> Array[String]:
	var pools := {}
	for rar in RARITIES:
		pools[rar] = []
	for id in DATA:
		if not id in held and is_unlocked(id) and fits_deck(id, deck_tags):
			pools[DATA[id]["rarity"]].append(id)
	var weights := Relics.lucky_weights(WEIGHTS, luck, MAX_LUCK_WEIGHTS)
	var result: Array[String] = []
	for i in 3:
		var allowed: Array = RARITIES.slice(2) if i < rare_slots else RARITIES
		var index := RARITIES.find(Relics.roll_rarity(rng, weights, allowed))
		var pick := ""
		# on cherche dans la rareté tirée, puis on s'en éloigne petit à petit
		for d in RARITIES.size():
			for k in [index - d, index + d]:
				if pick == "" and k >= 0 and k < RARITIES.size() and not pools[RARITIES[k]].is_empty():
					var pool: Array = pools[RARITIES[k]]
					pick = pool[rng.randi_range(0, pool.size() - 1)]
					pool.erase(pick)
		if pick == "":
			break
		result.append(pick)
	return result

