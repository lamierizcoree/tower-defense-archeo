extends Node
## L'expédition en cours (la « run ») : carte, vies, jokers et score.
## Ce script est chargé automatiquement au lancement sous le nom « Run » (voir project.godot),
## ce qui permet à tous les écrans d'y accéder.

const START_LIVES := 20

var rng := RandomNumberGenerator.new()
var started := false
var biome_index := 0
var map: Array = []                 # voir map_gen.gd
var current := Vector2i(-1, -1)     # (étage, index) du niveau en cours ; -1 = au départ de la carte
var visited: Array[Vector2i] = []   # niveaux déjà joués dans ce biome
## Les vies. Avec le joker Dernier carré, elles ne peuvent plus jamais remonter.
var lives := START_LIVES:
	set(value):
		if value > lives and has_joker("dernier_carre"):
			value = lives
		lives = value
var jokers: Array[String] = []
var relics: Array[String] = []     # inventaire de reliques (voir data/relics.gd)
var score := 0
var kills := 0
var levels_cleared := 0
var victory := false
var treasure := 0                   # trésor : la moitié de l'or restant à la fin de chaque niveau, dépensé chez le marchand
var mission := ""                   # mission de la fouille en cours (voir data/missions.gd)
var mission_ok := false
var difficulty := 0                 # niveau de difficulté de l'expédition (voir data/difficulty.gd)
var difficulty_unlocked_now := false  # cette expédition a débloqué un nouveau niveau
var score_bonus := 0                # score ajouté par la difficulté à la fin
var boss_killed := false            # le boss du niveau en cours a-t-il été tué ?
var perfect_streak := 0            # niveaux réussis d'affilée sans perdre de vie
var score_xp_given := 0             # part du score déjà donnée en expérience d'architecte
var last_level_score := {}          # détail du score du dernier niveau réussi (voir level_score)
var new_ranks: Array = []           # rangs d'architecte atteints au dernier niveau réussi (voir data/ranks.gd)
var run_ranks: Array = []           # tous les rangs atteints pendant cette expédition
var points_gained := 0               # points d'amélioration gagnés à la fin de l'expédition
var finished := false
var codex_return := "res://scenes/hub.tscn"   # écran où revenir en quittant le carnet
var codex_tab := 0                  # onglet ouvert à l'arrivée dans le carnet
var forge_free := false             # fusion offerte par le feu de camp
var deck: Array = []                # cartes de l'expédition : {"id", "lvl"} (voir data/cards.gd)
var glyphs := 0                     # glyphes d'éveil : lâchés par les élites et les boss
## Formes finales de l'expédition : type de tour -> forme choisie ("a" ou "b"). Le premier éveil
## d'un type coûte un glyphe et fixe sa forme pour tout le reste de l'expédition : toutes les
## tours de ce type qui s'éveillent ensuite prennent la même forme (une vraie spécialisation).
var awakened := {}
## Reliques fossiles (voir data/fossils.gd) : fossiles gagnés sur les boss et pas encore posés
## (id du biome d'origine), et autels du sanctuaire déjà occupés : id de l'autel -> id du biome.
var fossils: Array[String] = []
var sanctuary := {}
var altars: Array[String] = []      # les 3 autels du sanctuaire de cette expédition (tirés au départ)
var tutorial := false               # le tutoriel est en cours (voir data/tutorial.gd)
var tutorial_first_run := false     # tutoriel lancé tout seul par la toute première expédition
var _saved := {}                    # l'expédition mise de côté pendant le tutoriel
## Score (prime à l'efficacité) : chaque ennemi tué rapporte ses points (x3 pour un élite).
## À la fin d'un niveau réussi, à partir du score des ennemis tués dans le niveau :
##   + SCORE_LEVEL x numéro du monde (1, 2, 3)
##   - LIFE_LOST_PCT du score des ennemis par vie perdue (au plus tout ce score)
##   + PERFECT_PCT si aucune vie perdue, et STREAK_PCT de plus par niveau parfait d'affilée
##     juste avant celui-ci (série comptée jusqu'à STREAK_MAX). Une vie perdue remet la série à zéro.
## Les pourcentages suivent la taille des niveaux : la prime compte autant au désert qu'au tombeau.
## Le score donne l'expérience d'architecte (voir data/ranks.gd) au fil de l'expédition.
const SCORE_LEVEL := 100
const LIFE_LOST_PCT := 0.05
const PERFECT_PCT := 0.25
const STREAK_PCT := 0.10
const STREAK_MAX := 10
## Glyphes d'éveil : chance qu'un élite en lâche un (doublée au maximum de la stat Chance),
## et nombre lâché par un boss.
const GLYPH_ELITE_CHANCE := 0.05
const GLYPH_LUCK_MAX := 2.0
const GLYPH_BOSS := 1

const _SAVED_KEYS := ["perfect_streak", "score_xp_given", "glyphs", "awakened", "lives", "score", "kills", "deck", "jokers", "relics", "mission", "mission_ok",
	"difficulty", "biome_index", "boss_killed", "fossils", "sanctuary"]


func new_run() -> void:
	rng.randomize()
	started = true
	difficulty = Profile.difficulty
	difficulty_unlocked_now = false
	score_bonus = 0
	biome_index = 0
	jokers.clear()   # avant les vies : un Dernier carré de l'expédition d'avant ne doit plus compter
	lives = START_LIVES + Profile.bonus_lives()
	if Difficulty.has(difficulty, "vies"):
		lives = maxi(1, lives - Difficulty.LIVES_MALUS)
	relics.clear()
	deck = Cards.build(Profile.deck_counts())
	if Profile.starting_relic():
		relics.append(Relics.draw(rng, "commun", 0.0, relic_available))
	score = 0
	perfect_streak = 0
	score_xp_given = 0
	last_level_score = {}
	treasure = 0
	glyphs = 0
	awakened.clear()
	fossils.clear()
	sanctuary.clear()
	altars = Fossils.draw_altars(rng)
	kills = 0
	levels_cleared = 0
	victory = false
	finished = false
	new_ranks.clear()
	run_ranks.clear()
	_start_biome()


func _start_biome() -> void:
	map = MapGen.generate(rng, biome_index)
	current = Vector2i(-1, -1)
	visited.clear()
	if biome().get("dark", false):
		# Tombeau ancien : les archéologues sortent leurs torches
		for i in Tomb.DECK_TORCHES:
			deck.append({"id": "torche", "lvl": Cards.MAX_LEVEL if has_joker("plans") else 0})


## Lance le tutoriel. L'expédition en cours est mise de côté et revient à la fin.
## first_run : lancé tout seul au premier départ en expédition ; à la fin (ou si on le passe),
## l'expédition commence directement.
func start_tutorial(first_run := false) -> void:
	tutorial_first_run = first_run
	_saved = {}
	for k in _SAVED_KEYS:
		var v = get(k)
		_saved[k] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	tutorial = true
	jokers.clear()
	lives = 99
	score = 0
	relics.clear()
	glyphs = 0
	awakened.clear()
	fossils.clear()
	sanctuary.clear()
	mission = ""
	difficulty = 0
	biome_index = 0
	deck = Tutorial.deck()
	relics.append(Tutorial.RELIC)
	get_tree().change_scene_to_file("res://scenes/level.tscn")


## Fin du tutoriel : l'expédition mise de côté revient, puis on va à l'écran demandé.
func end_tutorial(scene: String) -> void:
	for k in _saved:
		if get(k) is Array:
			get(k).assign(_saved[k])
		else:
			set(k, _saved[k])
	_saved = {}
	tutorial = false
	Profile.mark_tutorial_done()
	if tutorial_first_run:
		tutorial_first_run = false
		if scene == "res://scenes/hub.tscn":
			# première expédition : on part directement sur la carte
			new_run()
			scene = "res://scenes/map.tscn"
	get_tree().change_scene_to_file(scene)


## Tout premier lancement : le tutoriel n'a jamais été vu et aucune expédition n'a été jouée.
func first_launch() -> bool:
	return not Profile.tutorial_done and Profile.runs == 0 and not started


## Chance qu'un élite lâche un glyphe : de 5 % (Chance à 0) à 10 % (Chance au maximum).
func glyph_elite_chance() -> float:
	return GLYPH_ELITE_CHANCE * lerpf(1.0, GLYPH_LUCK_MAX, Profile.luck())


func biome() -> Dictionary:
	return Biomes.get_biome(biome_index)


func has_joker(id: String) -> bool:
	return id in jokers


## Jokers scellés (Pacte d'airain, L'Ermite) : plus aucun ajout, retrait ni échange de joker.
func jokers_sealed() -> bool:
	for id in Jokers.SEALING:
		if id in jokers:
			return true
	return false


## Pacte d'airain : les reliques ne sont plus consommées et aucun événement ne peut les prendre.
func relics_indestructible() -> bool:
	return has_joker("pacte")


## Ajoute un joker (à la place du joker n° replace si replace >= 0) et applique son effet
## immédiat s'il en a un. Renvoie faux si les jokers sont scellés.
func add_joker(id: String, replace := -1) -> bool:
	if jokers_sealed() or (replace >= 0 and not can_remove_joker(replace)):
		return false
	if replace >= 0 and replace < jokers.size():
		jokers[replace] = id
	else:
		jokers.append(id)
	match id:
		"ermite":
			jokers.assign([id])   # tous les autres jokers partent
		"dernier_carre":
			lives = mini(lives, Jokers.DERNIER_CARRE_LIVES)
		"plans":
			for card in deck:
				card["lvl"] = Cards.MAX_LEVEL
	return true


## Un joker à pacte est définitif : on ne peut ni le retirer ni le remplacer, et une main
## scellée ne bouge plus du tout.
func can_remove_joker(index: int) -> bool:
	return index >= 0 and index < jokers.size() and not jokers_sealed() and not Jokers.is_pact(jokers[index])


## Les jokers qui peuvent partir (index dans jokers).
func removable_jokers() -> Array[int]:
	var out: Array[int] = []
	for i in jokers.size():
		if can_remove_joker(i):
			out.append(i)
	return out


## Retire le joker n° index. Renvoie faux s'il est définitif (pacte) ou si la main est scellée.
func remove_joker(index: int) -> bool:
	if not can_remove_joker(index):
		return false
	jokers.remove_at(index)
	return true


## Clan de jokers au palier voulu (2 ou 3) ?
func has_family(family: String, step: int) -> bool:
	return Jokers.family_count(jokers, family) >= step


func has_duo(duo: String) -> bool:
	return Jokers.has_duo(jokers, duo)


func current_node() -> Dictionary:
	return map[current.x][current.y]


## Les niveaux que le joueur peut choisir maintenant sur la carte.
func reachable() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if current.x < 0:
		for i in map[0].size():
			result.append(Vector2i(0, i))
	elif current.x + 1 < map.size():
		for j in current_node()["links"]:
			result.append(Vector2i(current.x + 1, j))
	return result


func enter_level(pos: Vector2i) -> void:
	current = pos
	visited.append(pos)
	boss_killed = false
	var type: String = current_node()["type"]
	match type:
		"shop":
			get_tree().change_scene_to_file("res://scenes/shop.tscn")
		"event":
			get_tree().change_scene_to_file("res://scenes/event.tscn")
		"camp":
			get_tree().change_scene_to_file("res://scenes/camp.tscn")
		_:
			mission = Missions.random_id(rng) if type == "fouille" else ""
			mission_ok = false
			get_tree().change_scene_to_file("res://scenes/level.tscn")


## Fin d'une étape sans combat (marchand, événement, camp) : retour à la carte.
func stop_done() -> void:
	get_tree().change_scene_to_file("res://scenes/map.tscn")


## Étiquettes du deck de l'expédition (voir Cards.deck_tags) : les jokers et reliques proposés
## doivent correspondre à ce que le joueur a dans son deck.
func deck_tags() -> Dictionary:
	return Cards.deck_tags(deck)


## Relique débloquée (rang d'architecte) et utile avec le deck de l'expédition.
func relic_available(id: String) -> bool:
	return Profile.is_relic_unlocked(id) and Relics.fits_deck(id, deck_tags())


## Le joker peut-il être proposé (pas déjà en main, et utile avec le deck) ?
func joker_available(id: String) -> bool:
	return not id in jokers and Jokers.is_unlocked(id) and Jokers.fits_deck(id, deck_tags())


## Ajoute une relique tirée au hasard (rareté minimale). Si l'inventaire est plein,
## elle est revendue : renvoie le nom de la relique, ou un texte qui explique la vente.
func gain_relic(min_rarity: String) -> String:
	var id := Relics.draw(rng, min_rarity, Profile.luck(), relic_available)
	var r := Relics.get_relic(id)
	if relics.size() >= Relics.MAX_HELD:
		treasure += 30
		return "%s (inventaire plein : revendue 30 trésor)" % r["name"]
	relics.append(id)
	return "%s (%s)" % [r["name"], Relics.RARITY_NAMES[r["rarity"]].to_lower()]


## Ajoute un joker d'une rareté donnée (ou la plus proche disponible).
func gain_joker(rarity: String) -> String:
	if jokers_sealed():
		treasure += Jokers.SEALED_TREASURE
		return "aucun joker (jokers scellés : +%d trésor)" % Jokers.SEALED_TREASURE
	if jokers.size() >= Profile.max_jokers():
		treasure += 30
		return "aucun joker (main pleine : +30 trésor)"
	var pool := []
	var others := []
	for id in Jokers.DATA:
		if not joker_available(id):
			continue
		if Jokers.rarity_of(id) == rarity:
			pool.append(id)
		else:
			others.append(id)
	if pool.is_empty():
		pool = others
	if pool.is_empty():
		return "aucun joker disponible"
	var pick: String = pool[rng.randi_range(0, pool.size() - 1)]
	add_joker(pick)
	return Jokers.get_joker(pick)["name"]


## Score de fin de niveau (sans l'ajouter) : lives_lost = vies perdues dans le niveau,
## kill_score = score des ennemis tués dans le niveau (plafond du malus).
func level_score(lives_lost: int, kill_score: int) -> Dictionary:
	var d := {"kills": kill_score, "level": SCORE_LEVEL * (biome_index + 1),
		"malus": mini(roundi(kill_score * LIFE_LOST_PCT * lives_lost), kill_score),
		"perfect": 0, "streak": 0, "streak_count": 0}
	if lives_lost == 0:
		d["perfect"] = roundi(kill_score * PERFECT_PCT)
		d["streak_count"] = mini(perfect_streak, STREAK_MAX)
		d["streak"] = roundi(kill_score * STREAK_PCT * d["streak_count"])
	d["bonus"] = d["level"] - d["malus"] + d["perfect"] + d["streak"]
	d["total"] = kill_score + d["bonus"]
	return d


func level_won(lives_lost := 0, kill_score := 0) -> void:
	levels_cleared += 1
	last_level_score = level_score(lives_lost, kill_score)
	score += last_level_score["bonus"]
	perfect_streak = perfect_streak + 1 if lives_lost == 0 else 0
	var boss_id: String = biome()["boss"] if current_node()["type"] == "boss" and boss_killed else ""
	new_ranks = Profile.level_cleared(boss_id, _score_to_xp())
	run_ranks.append_array(new_ranks)
	if current_node()["type"] == "boss" and not Fossils.get_fossil(biome()["id"]).is_empty():
		fossils.append(biome()["id"])   # la relique fossile du monde, à poser au sanctuaire
	if current_node()["type"] == "boss" and biome_index == Biomes.count() - 1:
		victory = true
		score += lives * 20
		_finish()
		get_tree().change_scene_to_file("res://scenes/end.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/reward.tscn")


func level_lost() -> void:
	victory = false
	_finish()
	get_tree().change_scene_to_file("res://scenes/end.tscn")


## Fin de l'expédition : le score part dans le profil et donne des points d'amélioration.
func _finish() -> void:
	finished = true
	started = false
	score_bonus = roundi(score * (Difficulty.score_mult(difficulty) - 1.0))
	score += score_bonus
	run_ranks.append_array(Profile.gain_xp(_score_to_xp()))   # ennemis du dernier niveau, bonus de fin
	points_gained = Profile.run_finished(score, victory)


## Le score pas encore compté en expérience d'architecte (il est compté une seule fois).
func _score_to_xp() -> int:
	var gain := maxi(0, score - score_xp_given)
	score_xp_given = maxi(score_xp_given, score)
	return gain


## Appelé quand la récompense est choisie : on passe à l'atelier de cartes.
func reward_done() -> void:
	get_tree().change_scene_to_file("res://scenes/cards.tscn")


## Améliore une carte du deck (au plus Cards.MAX_LEVEL fois). Renvoie vrai si c'est fait.
func upgrade_card(index: int) -> bool:
	if has_joker("plans"):
		return false
	if index < 0 or index >= deck.size() or deck[index]["lvl"] >= Cards.MAX_LEVEL:
		return false
	deck[index]["lvl"] += 1
	return true


## Fin de l'atelier de cartes : retour à la carte. Après un boss, on passe par le sanctuaire
## pour poser le fossile, puis on part vers le biome suivant.
func cards_done() -> void:
	if current_node()["type"] == "boss":
		if needs_sanctuary():
			get_tree().change_scene_to_file("res://scenes/sanctuary.tscn")
			return
		next_biome()
		return
	get_tree().change_scene_to_file("res://scenes/map.tscn")


## Un fossile attend d'être posé et il reste un autel libre ?
func needs_sanctuary() -> bool:
	return not fossils.is_empty() and sanctuary.size() < Fossils.SLOTS


## Pose le premier fossile en attente sur l'autel (définitif). Renvoie faux si l'autel est pris.
func place_fossil(altar_id: String) -> bool:
	if fossils.is_empty() or sanctuary.has(altar_id) or not altar_id in altars:
		return false
	sanctuary[altar_id] = fossils.pop_front()
	Profile.mark_curse_seen(altar_id)   # déclenchée une fois : plus de « ??? » aux expéditions suivantes
	return true


func next_biome() -> void:
	biome_index += 1
	_start_biome()
	get_tree().change_scene_to_file("res://scenes/map.tscn")
