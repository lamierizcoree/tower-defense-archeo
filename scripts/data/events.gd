class_name Events
extends RefCounted
## Les événements de la carte : une petite histoire et 2 ou 3 choix.
## Effets possibles d'un choix :
##   lives (vies gagnées ou perdues), treasure (trésor gagné ou dépensé),
##   relic (rareté minimale d'une relique gagnée), joker (rareté d'un joker gagné),
##   chance + success + fail : effet tiré au hasard (chance = probabilité de réussite),
##   outcomes : liste d'effets possibles, un seul est tiré au hasard (champ « weight », 1 par défaut),
##   lose_relics : reliques perdues au hasard (un nombre, ou "all" pour toutes),
##   treasure_per_relic : trésor gagné pour chaque relique perdue,
##   lose_joker : jokers perdus au hasard,
##   upgrade_joker : un joker au hasard est remplacé par un joker d'une rareté au-dessus,
##   reroll_relics : chaque relique devient une autre (rareté au-dessus, en dessous ou la même).
## « needs » sur un événement : "relics" ou "jokers", il n'apparaît que si le joueur en a.
## « desc » explique au joueur ce qui peut arriver, « text » raconte le résultat.

const DATA := {
	"sarcophage": {
		"name": "Le sarcophage scellé",
		"text": "Au fond d'une chambre funéraire, un sarcophage couvert de mises en garde. Quelque chose gratte à l'intérieur.",
		"choices": [
			{"label": "L'ouvrir", "desc": "50 % : une relique rare. Sinon : -4 vies.",
				"chance": 0.5, "success": {"relic": "rare", "text": "Un trésor oublié, et rien d'autre !"},
				"fail": {"lives": -4, "text": "Ce qui grattait était bien réveillé..."}},
			{"label": "Le laisser tranquille", "desc": "Rien ne se passe.", "text": "Sage décision. Probablement."},
		],
	},
	"inscription": {
		"name": "L'inscription murale",
		"text": "Une fresque couverte de symboles inconnus. Les déchiffrer pourrait révéler un secret... ou une malédiction.",
		"choices": [
			{"label": "La déchiffrer", "desc": "-3 vies, un joker peu commun.", "lives": -3, "joker": "non_commun",
				"text": "Tes yeux brûlent, mais le secret est à toi."},
			{"label": "La recopier pour le musée", "desc": "+30 trésor.", "treasure": 30, "text": "Le musée paiera bien."},
		],
	},
	"puits": {
		"name": "Le puits des souhaits",
		"text": "Un puits très ancien. On dit qu'il exauce les vœux des voyageurs généreux.",
		"choices": [
			{"label": "Jeter une pièce", "desc": "-10 trésor, +5 vies.", "treasure": -10, "lives": 5,
				"text": "Une douce chaleur t'envahit."},
			{"label": "Descendre au fond", "desc": "-2 vies, une relique.", "lives": -2, "relic": "commun",
				"text": "Une chute douloureuse, mais quelque chose brillait au fond."},
			{"label": "Passer son chemin", "desc": "Rien ne se passe.", "text": "Le puits reste silencieux."},
		],
	},
	"idole": {
		"name": "L'idole dorée",
		"text": "Une idole en or massif repose sur un piédestal. Le sol autour a l'air... piégé.",
		"choices": [
			{"label": "La prendre et courir", "desc": "+60 trésor, -3 vies.", "treasure": 60, "lives": -3,
				"text": "Le plafond s'effondre derrière toi. Tu t'en sors de justesse."},
			{"label": "L'échanger contre un sac de sable", "desc": "60 % : +60 trésor. Sinon : -5 vies.",
				"chance": 0.6, "success": {"treasure": 60, "text": "Le piège ne s'est pas déclenché !"},
				"fail": {"lives": -5, "text": "Le sac était trop léger. Le piège se déclenche."}},
			{"label": "La laisser", "desc": "Rien ne se passe.", "text": "Certaines choses doivent rester où elles sont."},
		],
	},
	"caravane": {
		"name": "Le marchand blessé",
		"text": "Un marchand ambulant gît près de sa charrette renversée. Il te supplie de l'aider.",
		"choices": [
			{"label": "Le soigner", "desc": "-2 vies, +45 trésor.", "lives": -2, "treasure": 45,
				"text": "Il te récompense généreusement avant de repartir."},
			{"label": "Ramasser ses caisses", "desc": "+15 trésor.", "treasure": 15, "text": "Il te remercie d'une petite bourse."},
		],
	},
	"carte": {
		"name": "La carte au trésor",
		"text": "Dans la poche d'un explorateur disparu, une carte marquée d'une croix rouge.",
		"choices": [
			{"label": "Suivre la carte", "desc": "70 % : +50 trésor. Sinon : -3 vies.",
				"chance": 0.7, "success": {"treasure": 50, "text": "La croix ne mentait pas !"},
				"fail": {"lives": -3, "text": "La croix marquait un nid de scorpions."}},
			{"label": "La vendre", "desc": "+20 trésor.", "treasure": 20, "text": "Un collectionneur te l'achète sans poser de questions."},
		],
	},
	# --- Les événements qui peuvent faire perdre des reliques ou des jokers ---
	"collectionneur": {
		"name": "Le collectionneur masqué",
		"needs": "relics",
		"text": "Un homme au masque d'or barre le chemin. « Vos reliques. Toutes. Je paie bien... et je n'aime pas qu'on me dise non. »",
		"choices": [
			{"label": "Tout lui vendre", "desc": "Perds toutes tes reliques : +25 trésor chacune et un joker rare.",
				"lose_relics": "all", "treasure_per_relic": 25, "joker": "rare",
				"text": "Il compte les pièces une à une, puis te glisse une carte de visite très étrange."},
			{"label": "Refuser poliment", "desc": "50 % : il s'en va. Sinon : il te vole un joker au hasard.",
				"chance": 0.5, "success": {"text": "Il hausse les épaules et disparaît dans la poussière."},
				"fail": {"lose_joker": 1, "text": "Le lendemain matin, quelqu'un manque à l'appel au campement..."}},
		],
	},
	"coffre_maudit": {
		"name": "Le coffre du roi oublié",
		"text": "Un coffre incrusté de joyaux, gravé d'une seule phrase : « Celui qui m'ouvre perdra ce qu'il a déterré. »",
		"choices": [
			{"label": "L'ouvrir quand même", "desc": "Une relique légendaire. 60 % : toutes tes autres tombent en poussière.",
				"chance": 0.4, "success": {"relic": "legendaire", "text": "La malédiction n'était qu'une menace. Le trésor est à toi !"},
				"fail": {"lose_relics": "all", "relic": "legendaire",
					"text": "Un vent glacé traverse ton sac. Tes reliques s'effritent... sauf celle du coffre."}},
			{"label": "Le laisser fermé", "desc": "Rien ne se passe.", "text": "Certaines phrases sont à prendre au pied de la lettre."},
		],
	},
	"lampe": {
		"name": "La lampe du djinn",
		"needs": "jokers",
		"text": "Tu frottes à peine une vieille lampe qu'une fumée bleue en sort en ricanant. « Un vœu, mortel. Mais je prends toujours quelque chose en échange. »",
		"choices": [
			{"label": "Échanger un joker", "desc": "Un joker au hasard est remplacé par un joker plus rare.", "upgrade_joker": true,
				"text": "« Marché conclu. » Quelqu'un d'autre se tient maintenant à sa place."},
			{"label": "Demander la fortune", "desc": "+70 trésor, mais il prend une relique au hasard.", "treasure": 70, "lose_relics": 1,
				"text": "Une pluie d'or tombe du ciel. Ton sac est un peu plus léger."},
			{"label": "Refermer la lampe", "desc": "70 % : rien. Sinon : le djinn vexé prend un joker.",
				"chance": 0.7, "success": {"text": "La lampe tremble encore un peu, puis plus rien."},
				"fail": {"lose_joker": 1, "text": "« Personne ne me referme au nez ! » Un joker disparaît dans la fumée."}},
		],
	},
	"deserteur": {
		"name": "L'assistant déserteur",
		"needs": "jokers",
		"text": "En pleine nuit, l'un de tes assistants fait ses bagages en douce. Il emporte ses carnets... et tout ce qu'il sait faire.",
		"choices": [
			{"label": "Le rattraper", "desc": "-3 vies, tu gardes tout.", "lives": -3,
				"text": "Une course dans les dunes en pleine nuit. Il revient, penaud."},
			{"label": "Lui offrir une prime", "desc": "-35 trésor, tu gardes tout.", "treasure": -35,
				"text": "Il défait son sac en souriant. Tout le monde a un prix."},
			{"label": "Le laisser partir", "desc": "Perds un joker au hasard, +20 trésor.", "lose_joker": 1, "treasure": 20,
				"text": "Il laisse son matériel derrière lui. Tu le revends."},
		],
	},
	"miroir": {
		"name": "Le miroir des sables",
		"needs": "relics",
		"text": "Un miroir de bronze poli. Ton reflet porte d'autres reliques que les tiennes... et il te sourit.",
		"choices": [
			{"label": "Toucher le miroir", "desc": "Chaque relique devient une autre, plus ou moins rare.", "reroll_relics": true,
				"text": "Ton reflet et toi échangez vos sacs. Il a l'air ravi. Toi, tu verras."},
			{"label": "Briser le miroir", "desc": "-2 vies, +40 trésor.", "lives": -2, "treasure": 40,
				"text": "Sept ans de malheur, mais le bronze se revend bien."},
			{"label": "Passer son chemin", "desc": "Rien ne se passe.", "text": "Ton reflet te regarde partir."},
		],
	},
	"coffret": {
		"name": "Le coffret à musique",
		"text": "Un petit coffret joue une mélodie que personne ne connaît. Le couvercle tremble, comme si quelque chose voulait sortir.",
		"choices": [
			{"label": "L'ouvrir", "desc": "??? Personne ne sait ce qui t'attend.", "outcomes": [
				{"relic": "rare", "text": "Une relique repose sur un coussin de velours."},
				{"joker": "non_commun", "text": "Un petit personnage sort en dansant et rejoint ton équipe."},
				{"treasure": 50, "text": "Le double fond est rempli de pièces anciennes."},
				{"lose_joker": 1, "text": "La mélodie hypnotise l'un des tiens, qui part en sifflotant vers l'horizon."},
				{"lose_relics": "all", "text": "Le coffret aspire tout ce qui brille autour de lui. Tes reliques avec."},
				{"lives": -4, "text": "Ce n'était pas une boîte à musique. C'était une cage."},
			]},
			{"label": "L'emporter fermé", "desc": "+20 trésor : un antiquaire en voudra.", "treasure": 20,
				"text": "La mélodie s'arrête dès que tu fermes ton sac."},
		],
	},
}


static func get_event(id: String) -> Dictionary:
	return DATA[id]


## Tire un événement au hasard. Ceux qui demandent des reliques ou des jokers
## ne sortent que si le joueur en a (has_relics, has_jokers).
static func random_id(rng: RandomNumberGenerator, has_relics := true, has_jokers := true) -> String:
	var ids := []
	for id in DATA:
		var needs: String = DATA[id].get("needs", "")
		if (needs == "relics" and not has_relics) or (needs == "jokers" and not has_jokers):
			continue
		ids.append(id)
	return ids[rng.randi_range(0, ids.size() - 1)]
