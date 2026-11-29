class_name Tutorial
extends RefCounted
## Le tutoriel : un petit niveau guidé. Au tout premier lancement, il démarre tout seul avec la
## première expédition (on peut le passer) ; ensuite, il ne se relance que depuis le camp de base.
## On y apprend à poser des murs, à lire le chemin des ennemis, à jouer des cartes
## de tour, à poser une relique jetable, à lancer une vague, puis comment construire son deck.
##
## Chaque étape a un titre, un texte et une condition pour passer à la suivante :
##   "next"   : le joueur clique sur Suivant
##   sinon    : une condition vérifiée sur le niveau (voir done())
## L'expédition en cours, s'il y en a une, est mise de côté pendant le tutoriel (voir run_state.gd).

const LAYOUT := "d1"
const START_GOLD := 80
## Relique offerte pendant le tutoriel, pour apprendre à en poser une (jetable).
const RELIC := "silex"
const WAVES := [
	{"enemies": ["eclaireur", "eclaireur", "eclaireur", "eclaireur", "eclaireur", "eclaireur"], "hp_mult": 0.8},
	{"enemies": ["eclaireur", "eclaireur", "rapide", "eclaireur", "rapide", "eclaireur", "rapide", "eclaireur"], "hp_mult": 0.9},
]
## Main de départ, puis les cartes piochées après la 1re vague (dans l'ordre).
## Seulement des cartes du deck de départ : les tours spéciales se débloquent avec le rang d'architecte.
const HAND := ["arbalete", "baliste", "lampe", "arbalete", "mortier"]
const NEXT_DRAWS := ["pointes", "arbalete", "carabine"]
## Le reste du deck (pour qu'il fasse 10 cartes, comme le deck de départ).
const REST := ["baliste", "mortier"]

const STEPS := [
	{"title": "Bienvenue au chantier de fouilles !",
		"text": "Les ennemis sortent des terriers (à gauche) et marchent vers le campement de l'expédition (à droite). Chacun qui l'atteint te coûte des vies.\nLes petits points rouges montrent leur chemin.",
		"until": "next"},
	{"title": "1. Pose des murs",
		"text": "Tu as 5 murs (la case Murs, juste avant tes cartes). Clique sur des cases vides, près des points, pour poser au moins 3 murs.\nObserve les points : le chemin fait un détour.",
		"until": "walls"},
	{"title": "2. Le chemin des ennemis",
		"text": "Les ennemis prennent toujours le chemin le plus court. Plus le détour est long, plus ils restent sous le feu de tes tours.\nUn mur qui fermerait tout le passage est refusé : il reste toujours un chemin.\nClic droit sur un mur : il revient dans ta réserve.",
		"until": "next"},
	{"title": "3. Ta réserve de murs",
		"text": "Les murs sont gratuits : tu en as 5 au début du niveau, et 3 de plus après chaque vague. Retire et repose-les autant que tu veux.\nTes tours, elles, sont définitives : une fois posée sur un mur, une tour ne se retire plus. Choisis bien sa place !",
		"until": "next"},
	{"title": "4. Pose une tour",
		"text": "Tes actions viennent de ta main de cartes (sous la grille, ou à droite sur écran large). Chaque carte coûte de l'or.\nClique sur la carte Arbalète (elle s'encadre en jaune), puis clique sur un de tes murs : la tour se pose dessus.\nChoisis un mur collé au chemin. Le cercle bleu montre la portée.",
		"until": "tower"},
	{"title": "5. Une deuxième tour",
		"text": "Pose aussi la Baliste : elle tire lentement, mais ses gros carreaux font très mal et portent loin.\nSurvole une tour ou une carte pour voir ses chiffres.",
		"until": "two_towers"},
	{"title": "6. Une relique jetable",
		"text": "Tu as déterré une Pointe de silex (barre Reliques, sous tes cartes). Clique dessus, puis sur une de tes tours : +15 % de dégâts.\nAttention, une relique est jetable : une fois posée, elle reste sur la tour jusqu'à la fin du niveau, puis elle disparaît. Une seule relique par tour.\nGarde les meilleures pour te sortir d'un niveau difficile !",
		"until": "relic"},
	{"title": "7. Lance la vague",
		"text": "Clique sur Vague ▶ en haut à droite (ou Espace).\nAvant, tu peux survoler « Prochaine vague (i) » pour voir qui arrive.",
		"until": "wave"},
	{"title": "Regarde-les marcher",
		"text": "Les ennemis suivent les points. Si tu poses un mur pendant la vague, ils changent de chemin aussitôt.\nVitesse x2 accélère le jeu.",
		"until": "wave_over"},
	{"title": "8. De nouvelles cartes",
		"text": "Après chaque vague, tu pioches 3 cartes et tu gagnes 3 murs. Les cartes jouées vont dans la défausse ; quand la pioche est vide, la défausse est remélangée.\nTu as pioché une Fosse à pieux : choisis-la, puis clique sur une case du chemin.",
		"until": "trap"},
	{"title": "9. Améliorer une tour",
		"text": "Clique sur une tour posée pour ouvrir son menu : le niveau 2 la renforce, le niveau 3 donne une spécialisation. Ça se paie en or.\nQuand tu es prêt, lance la dernière vague.",
		"until": "level_over"},
	{"title": "Bravo, le chantier est sauvé !",
		"text": "Dernière chose : ton deck. Au camp de base, le bouton « Deck de cartes » permet de choisir tes 10 cartes :\n• au moins une carte de tour, 6 exemplaires au plus par carte ;\n• ton score fait monter ton rang d'architecte (prime si tu finis un niveau sans perdre de vie, encore plus en série) : chaque rang débloque une tour spéciale (Givre, Alambic…), une place de plus dans le deck (15 au plus), un joker, une relique ou une carte ;\n• après chaque victoire, l'atelier améliore une carte (2 fois au plus) pour toute l'expédition.\nUn bon deck a des tours variées et quelques effets pour les soutenir.",
		"until": "end"},
]


## Liste des cartes du tutoriel, dans l'ordre : main, puis pioche (la fin de la liste est piochée d'abord).
static func deck() -> Array:
	var list := []
	for id in HAND + REST:
		list.append({"id": id, "lvl": 0})
	var next := NEXT_DRAWS.duplicate()
	next.reverse()
	for id in next:
		list.append({"id": id, "lvl": 0})
	return list


static func waves() -> Array:
	return WAVES.duplicate(true)


## L'étape est-elle terminée ? lv = le niveau (level.gd), start = ce qui a été noté au début de l'étape.
static func done(step: int, lv: Node, start: Dictionary) -> bool:
	match STEPS[step]["until"]:
		"walls":
			return lv.walls.size() >= 3
		"tower":
			return lv.towers.size() >= 1
		"two_towers":
			return lv.towers.size() >= 2
		"relic":
			return lv.used_relics.size() >= 1 or lv.wave_running
		"wave":
			return lv.wave_running or lv.wave_index >= 0
		"wave_over":
			return not lv.wave_running and lv.wave_index >= 0
		"trap":
			return lv.traps.size() >= 1 or lv.wave_running
		"level_over":
			return lv.ended
	return false
