extends Node
## Le profil du joueur, gardé d'une expédition à l'autre et sauvegardé sur le disque.
## Chargé automatiquement sous le nom « Profile » (voir project.godot).
##
## - Le score gagné en expédition donne de l'expérience d'architecte, toutes expéditions confondues.
##   Chaque rang d'architecte débloque une chose : tour, place dans le deck, joker, relique
##   ou carte (voir data/ranks.gd).
## - Le score cumulé donne des points d'amélioration (voir data/upgrades.gd).

const SAVE_PATH := "user://profil.json"

var xp := 0                   # expérience d'architecte = score gagné (voir data/ranks.gd)
var rank := 0                 # rang d'architecte, calculé à partir de xp
var total_score := 0
var best_score := 0
var runs := 0
var victories := 0
var bosses := {}              # identifiant du boss -> nombre de victoires
var alloc := {}               # catégorie d'amélioration -> points
var difficulty_unlocked := 0  # plus haut niveau de difficulté débloqué (voir data/difficulty.gd)
var difficulty := 0           # niveau choisi pour la prochaine expédition
var tutorial_done := false   # le tutoriel a été vu (le bouton du camp n'est plus mis en avant)
var curses_seen: Array = []   # malédictions du sanctuaire déjà déclenchées (voir data/fossils.gd)
var enemies_seen: Array = []  # ennemis déjà rencontrés : bestiaire du carnet (voir bestiary.gd)
var deck := {}                # deck construit au camp : identifiant de carte -> exemplaires (voir data/cards.gd)


func _ready() -> void:
	load_profile()


# --- Sauvegarde --------------------------------------------------------------

func load_profile() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var data = JSON.parse_string(file.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return
	bosses = data.get("bosses", {})
	# Ancien profil : le score cumulé devient l'expérience.
	xp = int(data.get("xp", data.get("total_score", 0)))
	rank = Ranks.rank_for_xp(xp)
	total_score = int(data.get("total_score", 0))
	best_score = int(data.get("best_score", 0))
	runs = int(data.get("runs", 0))
	victories = int(data.get("victories", 0))
	difficulty_unlocked = clampi(int(data.get("difficulty_unlocked", 0)), 0, Difficulty.MAX)
	difficulty = clampi(int(data.get("difficulty", 0)), 0, difficulty_unlocked)
	tutorial_done = bool(data.get("tutorial_done", false))
	curses_seen = data.get("curses_seen", [])
	enemies_seen = data.get("enemies_seen", []).filter(func(id): return EnemyTypes.DATA.has(id))
	deck = {}
	var saved_deck: Dictionary = data.get("deck", {})
	for k in saved_deck:
		if Cards.DATA.has(k):
			deck[k] = int(saved_deck[k])
	# Ancien deck (cartes de murs disparues, deck de 20 cartes, cartes pas encore débloquées) :
	# on le ramène à la taille du deck du rang.
	if not deck.is_empty():
		_fit_deck()
	alloc = {}
	var saved_alloc: Dictionary = data.get("alloc", {})
	for k in saved_alloc:
		if Upgrades.DATA.has(k):
			alloc[k] = int(saved_alloc[k])


func save_profile() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({
		"xp": xp, "rank": rank, "total_score": total_score, "best_score": best_score,
		"runs": runs, "victories": victories, "bosses": bosses, "alloc": alloc,
		"difficulty_unlocked": difficulty_unlocked, "difficulty": difficulty,
		"deck": deck, "tutorial_done": tutorial_done,
		"curses_seen": curses_seen,
		"enemies_seen": enemies_seen,
	}, "  "))


## Remet le profil à zéro (bouton du camp de base).
func reset() -> void:
	xp = 0
	rank = 0
	total_score = 0
	best_score = 0
	runs = 0
	victories = 0
	bosses = {}
	alloc = {}
	difficulty_unlocked = 0
	difficulty = 0
	deck = {}
	enemies_seen = []
	save_profile()


# --- Rang d'architecte et déblocages (voir data/ranks.gd) -----------------------

func is_relic_unlocked(id: String) -> bool:
	return rank >= Ranks.unlock_rank("relic", id)


func is_joker_unlocked(id: String) -> bool:
	return rank >= Ranks.unlock_rank("joker", id)


## Nombre de cartes du deck au rang actuel (10 au départ, 15 au plus).
func deck_size() -> int:
	return Ranks.deck_size(rank)


## Expérience gagnée dans le rang actuel, et nécessaire pour le suivant ([0, 0] au rang maximum).
func rank_progress() -> Array:
	if rank >= Ranks.max_rank():
		return [0, 0]
	return [xp - Ranks.xp_for_rank(rank), Ranks.xp_cost(rank + 1)]


## Appelé à chaque niveau réussi, avec le score gagné depuis le dernier compte (voir Run).
## Renvoie les rangs atteints (numéros, souvent aucun ou un seul).
func level_cleared(boss_id := "", score_gain := 0) -> Array:
	if boss_id != "":
		bosses[boss_id] = int(bosses.get(boss_id, 0)) + 1
	return gain_xp(score_gain)


## Ajoute de l'expérience d'architecte. Renvoie les rangs atteints.
func gain_xp(amount: int) -> Array:
	var before := rank
	xp += maxi(0, amount)
	rank = Ranks.rank_for_xp(xp)
	if deck_size() != Ranks.deck_size(before) and not deck.is_empty():
		_fit_deck()   # une place de plus : le deck construit au camp est complété
	save_profile()
	return range(before + 1, rank + 1)


## Une malédiction du sanctuaire vient d'être déclenchée : elle ne sera plus cachée.
func mark_curse_seen(id: String) -> void:
	if not id in curses_seen:
		curses_seen.append(id)
		save_profile()


func curse_seen(id: String) -> bool:
	return id in curses_seen


## Première rencontre d'un ennemi : il entre dans le bestiaire. Renvoie true si c'est nouveau.
func mark_enemy_seen(id: String) -> bool:
	if id in enemies_seen:
		return false
	enemies_seen.append(id)
	save_profile()
	return true


func enemy_seen(id: String) -> bool:
	return id in enemies_seen


func mark_tutorial_done() -> void:
	if not tutorial_done:
		tutorial_done = true
		save_profile()


func is_card_unlocked(id: String) -> bool:
	return Cards.is_unlocked(id, rank)


## Ramène le deck à la taille du rang : retire les cartes pas encore débloquées et des
## exemplaires des cartes les plus nombreuses, ou complète avec les cartes du deck de départ.
func _fit_deck() -> void:
	var size := deck_size()
	for id in deck.keys():
		if not is_card_unlocked(id):
			deck.erase(id)
	var total := 0
	for id in deck:
		total += deck[id]
	while total > size:
		var most := ""
		for id in deck:
			if deck[id] > 0 and (most == "" or deck[id] > deck[most]):
				most = id
		deck[most] -= 1
		total -= 1
	for id in deck.keys():
		if deck[id] <= 0:
			deck.erase(id)
	# On complète d'abord avec ce qui manque par rapport au deck de départ (les tours spéciales
	# débloquées en premier), puis une carte de chaque à tour de rôle.
	var target := default_deck()
	var ids: Array = Cards.EXTRA_DECK.filter(func(id): return target.has(id)) + Cards.BASE_DECK.keys()
	for id in ids:
		while total < size and int(deck.get(id, 0)) < int(target.get(id, 0)):
			deck[id] = int(deck.get(id, 0)) + 1
			total += 1
	var k := 0
	var tries := 0
	while total < size and tries < 200:
		var id: String = ids[k % ids.size()]
		k += 1
		tries += 1
		if int(deck.get(id, 0)) < Cards.MAX_COPIES:
			deck[id] = int(deck.get(id, 0)) + 1
			total += 1


## Deck utilisé pour la prochaine expédition : celui construit au camp s'il est valable,
## sinon le deck de départ.
func deck_counts() -> Dictionary:
	if not deck.is_empty() and Cards.deck_problem(deck, deck_size()) == "":
		var ok := true
		for id in deck:
			if deck[id] > 0 and not is_card_unlocked(id):
				ok = false
		if ok:
			return deck.duplicate()
	return default_deck()


## Deck de départ à la taille du rang, avec les tours spéciales débloquées.
func default_deck() -> Dictionary:
	return Cards.default_deck(deck_size(), rank)


func set_deck(counts: Dictionary) -> void:
	deck = counts.duplicate()
	save_profile()


## Le prochain rang à atteindre (0 si tous les rangs sont atteints).
func next_rank() -> int:
	return rank + 1 if rank < Ranks.max_rank() else 0


## Appelé à la fin d'une expédition. Renvoie le nombre de points d'amélioration gagnés.
func run_finished(score: int, victory: bool) -> int:
	var before := points_earned()
	runs += 1
	if victory:
		victories += 1
		# Réussir au niveau le plus haut débloqué ouvre le suivant.
		if Run.difficulty >= difficulty_unlocked and difficulty_unlocked < Difficulty.MAX:
			difficulty_unlocked += 1
			Run.difficulty_unlocked_now = true
	total_score += score
	best_score = maxi(best_score, score)
	save_profile()
	return points_earned() - before


## Change la difficulté choisie au camp de base (step = -1 ou +1).
func change_difficulty(step: int) -> void:
	difficulty = clampi(difficulty + step, 0, difficulty_unlocked)
	save_profile()


# --- Améliorations -----------------------------------------------------------

func points_earned() -> int:
	return Upgrades.points_for_score(total_score)


## Score cumulé qu'il faut atteindre pour le prochain point (-1 si le plafond est atteint).
func next_point_score() -> int:
	var n := points_earned()
	if n >= Upgrades.CAP:
		return -1
	return Upgrades.score_for_points(n + 1)


## Points qu'on peut répartir : ceux gagnés, dans la limite du plafond.
func points_available() -> int:
	return mini(points_earned(), Upgrades.CAP)


func points_used() -> int:
	var total := 0
	for k in alloc:
		total += int(alloc[k])
	return total


func level_of(category: String) -> int:
	return int(alloc.get(category, 0))


func can_add(category: String) -> bool:
	return not Upgrades.get_upgrade(category).get("disabled", false) \
		and level_of(category) < Upgrades.MAX_PER_CATEGORY \
		and points_used() < points_available()


func add_point(category: String) -> void:
	if can_add(category):
		alloc[category] = level_of(category) + 1
		save_profile()


func remove_point(category: String) -> void:
	if level_of(category) > 0:
		alloc[category] = level_of(category) - 1
		save_profile()


func clear_points() -> void:
	alloc = {}
	save_profile()


## Multiplicateurs et bonus utilisés pendant le jeu.
func damage_mult() -> float:
	return 1.0 + 0.01 * level_of("puissance")


func rate_mult() -> float:
	return 1.0 + 0.01 * level_of("cadence")


func wave_gold() -> int:
	return 5 * level_of("economie")


## Amélioration Forge : prix des fusions de reliques.
func forge_mult() -> float:
	return 1.0 - 0.03 * level_of("forge")


func bonus_lives() -> int:
	return level_of("rempart")


## Stat Chance, de 0 (aucun point) à 1 (10 points) : voir Relics.lucky_weights.
func luck() -> float:
	return float(level_of("chance")) / Upgrades.MAX_PER_CATEGORY


func max_jokers() -> int:
	return Jokers.MAX_HELD + (1 if level_of("preparation") >= 10 else 0)


func starting_relic() -> bool:
	return level_of("preparation") >= 5
