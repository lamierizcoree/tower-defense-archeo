class_name Fossils
extends RefCounted
## Les reliques fossiles et le sanctuaire.
##
## Battre le boss d'un monde rapporte la relique fossile de ce monde. Juste après, l'expédition
## traverse le sanctuaire : une salle à 3 autels. Il faut y poser le fossile sur un autel libre
## (c'est obligatoire). Chaque autel réveille une malédiction différente, qui renforce les ennemis
## de tous les mondes suivants, et accorde en échange une contrepartie au joueur jusqu'à la fin
## de l'expédition. Un autel ne porte qu'un fossile : avec 3 mondes, les 3 malédictions finissent
## toutes actives pour le monde du boss final.
##
## Le choix se fait donc sur l'ordre : la première malédiction posée dure le plus longtemps.
## Les malédictions ne sont pas des bonus de stats : ce sont des règles qui changent la façon
## de jouer (murs, placement des tours, ennemis qui se relèvent...).
##
## Chaque expédition tire 3 autels parmi les 6 de ALTARS. Tant qu'une malédiction n'a jamais été
## déclenchée (fossile posé sur son autel, toutes expéditions confondues), son autel affiche « ??? » :
## on ne connaît que sa contrepartie. Voir Profile.curses_seen.
## Chaque fossile « résonne » avec deux autels : posé dessus, la contrepartie est plus forte.
##
## Monde du boss final (pas encore créé) : il suffira de l'ajouter à la fin de Biomes.LIST, sans
## entrée dans FOSSILS. Le sanctuaire apparaît après chaque boss qui n'est pas celui du dernier
## monde (voir Run.needs_sanctuary), donc le 3e fossile y sera posé tout seul avant le monde final.

const SLOTS := 3

## Un fossile par monde (clé = id du biome, voir biomes.gd). « altars » : autels où il résonne.
const FOSSILS := {
	"desert": {"name": "Élytre fossile", "from": "Scarabée-Roi", "altars": ["sol_instable", "effritement"],
		"desc": "Une aile de scarabée changée en pierre. Elle bourdonne encore.",
		"color": Color("e0b45a")},
	"glace": {"name": "Cœur de givre fossile", "from": "Colosse gelé", "altars": ["carapace", "jalousie"],
		"desc": "Il bat une fois par minute, très lentement.",
		"color": Color("8fd0f0")},
	"tombeau": {"name": "Bandelette pétrifiée", "from": "Roi-Momie", "altars": ["revenants", "tribut"],
		"desc": "Quand on la touche, on entend des pas dans le noir.",
		"color": Color("c8a0e8")},
}

## Réglages des malédictions.
const LINE_MAX := 3             # Sol instable : 3 murs alignés au plus
const CRUMBLE_EVERY := 15.0     # Murs friables : un mur s'effondre toutes les 15 s de vague
const SHIELD := 1               # Carapace de pierre : coups annulés (boss : SHIELD_BOSS)
const SHIELD_BOSS := 3
const REVENANT_SHARE := 0.25    # Revenants : 1 ennemi sur 4 se relève...
const REVENANT_HP := 0.5        # ... avec la moitié de ses PV
const TRIBUTE := 2              # Tribut : chaque tour posée coûte 2 or de plus que la précédente

## Les autels. boon / boon_res = contrepartie (normale / en résonance), jusqu'à la fin de l'expédition.
const ALTARS := [
	{"id": "sol_instable", "short": "Sol instable : 3 murs alignés au plus", "name": "Autel du Sol instable", "color": Color("e0a060"),
		"curse_text": "Pas plus de 3 murs alignés (ligne, colonne ou diagonale)",
		"boon": 2, "boon_res": 3, "boon_text": "+%d murs dans la réserve au début de chaque niveau"},
	{"id": "effritement", "short": "Murs friables : un mur tombe toutes les 15 s", "name": "Autel des Murs friables", "color": Color("c09070"),
		"curse_text": "Pendant les vagues, un mur sans tour ni torche s'effondre toutes les 15 s (il revient dans la réserve)",
		"boon": 1, "boon_res": 2, "boon_text": "murs gagnés après chaque vague : +%d"},
	{"id": "carapace", "short": "Carapace : 1er coup ignoré", "name": "Autel de la Carapace", "color": Color("8fb8d8"),
		"curse_text": "Chaque ennemi ignore le premier coup qu'il reçoit (les boss, les 3 premiers)",
		"boon": 0.1, "boon_res": 0.15, "boon_text": "Tours et cartes +%d %% de dégâts"},
	{"id": "jalousie", "short": "Pierres jalouses : pas 2 tours identiques voisines", "name": "Autel des Pierres jalouses", "color": Color("7cc4a4"),
		"curse_text": "Deux tours du même type ne peuvent pas être voisines (diagonales comprises)",
		"boon": 0.1, "boon_res": 0.15, "boon_text": "Tours +%d %% de portée"},
	{"id": "revenants", "short": "Revenants : 1 ennemi sur 4 se relève", "name": "Autel des Revenants", "color": Color("a08cd8"),
		"curse_text": "1 ennemi sur 4 se relève une fois avec la moitié de ses PV (ni les boss, ni les jarres)",
		"boon": 1, "boon_res": 2, "boon_text": "+%d or par ennemi tué"},
	{"id": "tribut", "short": "Tribut : chaque tour coûte 2 or de plus", "name": "Autel du Tribut", "color": Color("e07a5f"),
		"curse_text": "Dans un niveau, chaque tour posée coûte 2 or de plus que la précédente",
		"boon": 15, "boon_res": 25, "boon_text": "+%d or au début de chaque niveau"},
]


static func get_fossil(biome_id: String) -> Dictionary:
	return FOSSILS.get(biome_id, {})


static func get_altar(id: String) -> Dictionary:
	for a in ALTARS:
		if a["id"] == id:
			return a
	return {}


## Le fossile posé sur cet autel est-il en résonance ?
static func resonates(altar_id: String, biome_id: String) -> bool:
	return altar_id in get_fossil(biome_id).get("altars", [])


## Valeur de la contrepartie d'un autel avec ce fossile.
static func boon_value(altar_id: String, biome_id: String):
	var a := get_altar(altar_id)
	return a["boon_res"] if resonates(altar_id, biome_id) else a["boon"]


## Texte de la contrepartie (avec le chiffre) pour cet autel et ce fossile.
static func boon_text(altar_id: String, biome_id: String) -> String:
	var a := get_altar(altar_id)
	var v = boon_value(altar_id, biome_id)
	return "Contrepartie : " + a["boon_text"] % (roundi(v * 100) if v is float else v)


## Tire les autels du sanctuaire d'une expédition.
static func draw_altars(rng: RandomNumberGenerator) -> Array[String]:
	var ids: Array = []
	for a in ALTARS:
		ids.append(a["id"])
	Levels._shuffle(rng, ids)
	var out: Array[String] = []
	out.assign(ids.slice(0, SLOTS))
	return out


## ----- Effets en jeu (rien pendant le tutoriel) -----

static func active(altar_id: String) -> bool:
	return not Run.tutorial and Run.sanctuary.has(altar_id)


static func _boon(altar_id: String, neutral):
	return boon_value(altar_id, Run.sanctuary[altar_id]) if active(altar_id) else neutral


static func start_walls() -> int:
	return _boon("sol_instable", 0)


static func wave_walls() -> int:
	return _boon("effritement", 0)


static func damage_mult() -> float:
	return 1.0 + _boon("carapace", 0.0)


static func range_mult() -> float:
	return 1.0 + _boon("jalousie", 0.0)


static func kill_gold() -> int:
	return _boon("revenants", 0)


static func start_gold() -> int:
	return _boon("tribut", 0)


## Les malédictions actives, pour les panneaux d'information.
static func curse_lines() -> Array[String]:
	var out: Array[String] = []
	for a in ALTARS:
		if active(a["id"]):
			out.append(a["short"])
	return out
