extends Node2D
## Un niveau : la grille, les murs, les vagues et l'interface.
##
## Contrôles :
##   Clic gauche  : poser un mur, ou jouer la carte choisie (tour ou torche sur un mur, piège sur une case libre)
##   Clic droit   : retirer une torche, sinon un mur sans tour (il revient dans la réserve, sans coût)
##                  Une tour posée est définitive.
##   1            : mode Mur
##   2 à 9, 0     : choisir ou jouer une carte de la main (voir data/cards.gd)
##   Espace       : lancer la vague suivante
##   F            : vitesse x2
##   E            : tourner une tour qui porte la Lance du Pharaon (au survol)
##   Barre du bas  : la main de cartes ; cliquer une relique, puis une tour, pour l'y poser
##   Boutons en haut à droite : lancer la vague, vitesse x2 (pour le tactile)
##   Tactile : appui long = clic droit (voir touch.gd)

const KILL_REWARD := 3
const WAVE_BONUS := 10
const START_GOLD := 60   # or au début du 1er niveau, +5 par niveau ensuite
const SPAWN_INTERVAL := 0.7
const DUNES_PER_WAVE := 4
const STORM_RANGE := 0.75
const MACON_RANGE := 12.0
const GLYPH_FX_TIME := 1.6
const WAVE_INFO_RECT := Rect2(6, 34, 614, 24)   # zone de la ligne « Prochaine vague » à survoler

# Deux dispositions, choisies selon la forme de l'écran (voir pick_layout et screen.gd) :
#   haute (960x736) : main et reliques sous la grille (écrans 4:3, 16:10 étroits, portrait)
#   large (1160x656) : main et reliques dans une colonne à droite (16:9, ultra-large, téléphone
#   en paysage) ; la grille y est plus grande car elle prend toute la hauteur.
const TALL_SIZE := Vector2(960, 736)
const WIDE_SIZE := Vector2(1160, 656)
const PANEL_X := 966.0    # colonne de droite en disposition large
const PANEL_W := 188.0
var wide := false

var node: Dictionary
var biome: Dictionary
var layout: Dictionary

var rocks := {}      # Vector2i -> true : bloquent, on ne construit pas dessus
var ice := {}        # Vector2i -> true : les ennemis y glissent
var dunes := {}      # Vector2i -> true : désert, bloquent pendant une vague
var spawns: Array[Vector2i] = []
var goal := Vector2i.ZERO

var astar := AStarGrid2D.new()       # chemin des ennemis normaux
var dig_astar := AStarGrid2D.new()   # chemin des fouisseurs, qui passent sous les murs
var walls := {}                      # Vector2i -> true
var sealed := {}                     # murs que les fouisseurs ne peuvent pas creuser (Sceau de granit)
var towers := {}                     # Vector2i -> Tower
var enemies: Array[Enemy] = []
var path_previews: Array = []        # un chemin par entrée (terrier, grotte)

var waves: Array = []
var wave_index := -1                 # vague en cours ou dernière jouée (-1 = aucune)
var spawn_queue: Array[String] = []
var spawn_timer := 0.0
var spawn_turn := 0
var wave_running := false
var crumble_timer := 0.0   # malédiction Murs friables (voir data/fossils.gd)
var storm := false

# Siège (mission spéciale, voir Levels.SIEGE_TIME) : un compte à rebours remplace les vagues.
# Les renforts (une « vague » toutes les 30 s) s'enchaînent sans pause et une carte est livrée
# dans la main à chaque renfort. Une vague de durée d'une carte = 30 s.
var siege := false
var siege_time := 0.0        # temps écoulé depuis le départ du siège
var siege_interval := 1.0    # temps entre deux ennemis du renfort en cours
var siege_cards := 0         # cartes livrées pendant le siège

var gold := 0
var gold_rest := 0.0   # morceaux d'or pas encore entiers (voir earn)
var leaks := 0          # ennemis qui se sont échappés dans ce niveau (mission « aucune fuite »)
var upgrade_cell := Vector2i(-1, -1)  # tour dont le menu d'amélioration est ouvert
var walls_left := 0     # murs encore dans la réserve (start_walls() au début, puis wave_walls() après chaque vague)

# Deck de cartes : on garde des index dans Run.deck
var draw_pile: Array = []
var hand: Array = []
var discard: Array = []
var selected_card := -1   # index dans hand de la carte à poser (tour ou piège), -1 = mode Mur
var traps := {}           # Vector2i -> {"id", "lvl", "waves", "hit": {id d'ennemi: true}}
var effects: Array = []   # malus et bonus en cours : {"id", "lvl", "waves"}
var card_fx := {"speed": 1.0, "vulnerable": 0.0}   # malus des ennemis, partagé avec eux
var cards_played := {}    # type de carte -> nombre de cartes jouées dans ce niveau

# Tutoriel (voir data/tutorial.gd)
var tut_step := 0
var tut_start := {}       # ce qui est noté au début de l'étape
const TUT_W := 400.0
var selected_relic := -1   # index dans Run.relics de la relique à poser (-1 = aucune)
## Reliques jetables : une relique posée sur une tour est engagée pour le niveau (on ne peut plus
## la retirer) et elle est consommée à la fin du niveau.
var used_relics: Array[int] = []   # index dans Run.relics des reliques posées pendant ce niveau
var ended := false
var message := ""
var message_time := 0.0
var projectiles: Projectiles   # tirs des tours et effets d'impact (projectiles.gd)
var overlay: Node2D   # calque dessiné par-dessus les tours et les ennemis (fiches d'infos)
var lighting: Lighting   # tombeau ancien : l'obscurité et les torches (null ailleurs)
var braziers: Array[Vector2i] = []   # braseros du plan (B), qui bloquent comme des rochers

# Bilan de fin de niveau
const SUMMARY_SIZE := Vector2(660, 600)
var summary: Dictionary = {}     # rempli à la fin du niveau ; vide pendant le jeu
var level_kills := 0
var gold_earned := 0             # or gagné pendant le niveau (ennemis, vagues, jokers)
var lives_lost := 0
var score_start := 0
var glyphs_found := 0            # glyphes d'éveil ramassés dans ce niveau
var glyph_fx: Array = []         # glyphes qui s'envolent après la mort d'un élite : {"pos", "t"}
## Fiches des ennemis rencontrés pour la première fois (voir bestiary.gd), à montrer dans l'ordre.
## Tant qu'il en reste, le jeu est en pause (Engine.time_scale à 0).
var intros: Array[String] = []
var intros_total := 0            # fiches de la série en cours (pour « 2 / 3 »)
var speed_before_intro := 1.0   # vitesse du jeu (x1 ou x2) à remettre après les fiches


func _ready() -> void:
	if Run.tutorial:
		node = {"type": "combat", "layout": Tutorial.LAYOUT}
		biome = Biomes.get_biome(0)
	else:
		node = Run.current_node()
		biome = Run.biome()
	score_start = Run.score
	siege = node["type"] == "siege"
	layout = Levels.get_layout(node["layout"])
	_load_layout()
	if Run.tutorial:
		waves = Tutorial.waves()
	else:
		waves = Levels.make_waves(Run.rng, Run.biome_index, Run.current.x, node["type"])
		_apply_difficulty_to_waves()
	# 10 or de moins qu'avec les anciennes cartes de murs : les murs sont gratuits maintenant.
	gold = Tutorial.START_GOLD if Run.tutorial else START_GOLD + 5 * (Run.biome_index * 5 + Run.current.x)
	if Difficulty.active("bourse"):
		gold = int(gold * Difficulty.START_GOLD)
	if Run.has_joker("rempart"):
		Run.lives += 2
	if Run.has_family("marchands", 2):
		gold += Jokers.MARCHANDS_GOLD
	if not Run.tutorial:
		gold += Fossils.start_gold()   # contrepartie de l'Autel du Tribut
	walls_left = start_walls()
	_setup_deck()
	_shift_dunes()
	_refresh_paths()
	if Run.tutorial:
		_say("Joue tes cartes, puis lance la vague")
	elif siege:
		_say("Siège : prépare ta défense, puis lance le compte à rebours", 4.0)
	else:
		_say(biome["intro"], 4.0)
	projectiles = Projectiles.new()
	add_child(projectiles)
	if biome.get("dark", false):
		lighting = Lighting.new()
		lighting.level = self
		lighting.braziers = braziers
		add_child(lighting)
	var layer := CanvasLayer.new()
	layer.follow_viewport_enabled = true   # suit la mise à l'échelle de l'écran (screen.gd)
	add_child(layer)
	overlay = Node2D.new()
	layer.add_child(overlay)
	overlay.draw.connect(_draw_overlay)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


## Un ennemi apparaît : si on ne l'avait jamais vu, sa fiche s'ouvre et le jeu se met en pause.
func _meet_enemy(type_id: String) -> void:
	if not Profile.mark_enemy_seen(type_id):
		return
	if intros.is_empty():
		speed_before_intro = Engine.time_scale if Engine.time_scale > 0.0 else 1.0
		intros_total = 0
		Engine.time_scale = 0.0
	intros.append(type_id)
	intros_total += 1


## Ferme la fiche affichée ; la partie reprend après la dernière.
func _next_intro() -> void:
	intros.pop_front()
	if intros.is_empty():
		Engine.time_scale = speed_before_intro


func _load_layout() -> void:
	for g in [astar, dig_astar]:
		g.region = Rect2i(0, 0, Grid.COLS, Grid.ROWS)
		g.cell_size = Vector2(Grid.CELL, Grid.CELL)
		g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER  # déplacements en croix uniquement
		g.update()
	var rows: Array = layout["rows"]
	for y in Grid.ROWS:
		for x in Grid.COLS:
			var cell := Vector2i(x, y)
			match rows[y][x]:
				"#", "B":
					rocks[cell] = true
					astar.set_point_solid(cell, true)
					dig_astar.set_point_solid(cell, true)
					if rows[y][x] == "B":
						braziers.append(cell)
				"~":
					ice[cell] = true
				"S":
					spawns.append(cell)
				"G":
					goal = cell


# --- Boucle de jeu -----------------------------------------------------------

func _process(delta: float) -> void:
	if message_time > 0.0:
		message_time -= delta
	for fx in glyph_fx:
		fx["t"] += delta / maxf(Engine.time_scale, 0.01)
	glyph_fx = glyph_fx.filter(func(fx): return fx["t"] < GLYPH_FX_TIME)
	if wave_running and not ended and Fossils.active("effritement"):
		crumble_timer -= delta
		if crumble_timer <= 0.0:
			crumble_timer = Fossils.CRUMBLE_EVERY
			_crumble_wall()
	if wave_running and not ended and siege:
		_siege_process(delta)
	elif wave_running and not ended:
		if not spawn_queue.is_empty():
			spawn_timer -= delta
			if spawn_timer <= 0.0:
				_spawn_enemy(spawn_queue.pop_front())
				spawn_timer = SPAWN_INTERVAL
		elif enemies.is_empty():
			_end_wave()
		_check_traps()
	if Run.tutorial:
		_tutorial_update()
	queue_redraw()
	overlay.queue_redraw()


func _start_wave() -> void:
	if ended or wave_running or wave_index >= waves.size() - 1:
		return
	wave_index += 1
	call_deferred("_update_seals")  # la tempête change la portée, donc la zone scellée
	wave_running = true
	crumble_timer = Fossils.CRUMBLE_EVERY
	spawn_queue.assign(waves[wave_index]["enemies"])
	spawn_timer = 0.0
	if siege:
		siege_time = 0.0
		siege_interval = Levels.SIEGE_STEP / maxf(1.0, spawn_queue.size())
	storm = _is_storm(wave_index)
	gold += Profile.wave_gold()  # amélioration Économie
	if Run.has_joker("detour"):
		var bonus := 0
		for p in path_previews:
			bonus = maxi(bonus, p.size() / (2 if Run.has_duo("cartographe") else 3))
		gold += bonus
		_say("Vague %d ! Long détour : +%d or" % [wave_index + 1, bonus])
	else:
		_say(("Le siège commence ! Tiens bon %s" % _clock(Levels.SIEGE_TIME)) if siege else
			("Vague %d !" % (wave_index + 1) + ("  Tempête de sable !" if storm else "")))


func _end_wave() -> void:
	wave_running = false
	storm = false
	_update_seals()
	if wave_index >= waves.size() - 1 and Run.tutorial:
		ended = true
		_say("Tutoriel terminé !", 99.0)
		return
	if wave_index >= waves.size() - 1:
		_level_cleared()
		return
	earn(WAVE_BONUS)
	_tick_cards()
	_shift_dunes()
	var drawn := _draw_cards(Cards.DRAW_PER_WAVE - (Jokers.PLANS_DRAW if Run.has_joker("plans") else 0))
	var new_walls := wave_walls()
	walls_left += new_walls
	_say("+%d or, +%d murs, +%d carte%s" % [WAVE_BONUS, new_walls, drawn, "s" if drawn > 1 else ""])


## Murs dans la réserve au début du niveau.
func start_walls() -> int:
	var n := Cards.BASE_WALLS + Fossils.start_walls()
	if Run.has_joker("moellons"):
		n += Jokers.MOELLONS_WALLS
	if Run.has_joker("architecte"):
		n += Jokers.ARCHITECTE_WALLS
	return n


## Murs ajoutés à la réserve après chaque vague (ou chaque renfort du siège).
func wave_walls() -> int:
	var n := Cards.WALLS_PER_WAVE + Fossils.wave_walls()
	if Run.has_joker("briques"):
		n += Jokers.BRIQUES_WALLS
	if Difficulty.active("murs_rares"):
		n -= Difficulty.WALL_WAVE_MALUS
	return maxi(0, n)


## Dernière vague finie (ou siège tenu) : trésor, mission, bilan.
func _level_cleared() -> void:
	ended = true
	var kept := int(gold * (Jokers.MARCHANDS_TREASURE if Run.has_family("marchands", 3) else 0.5))
	Run.treasure += kept
	if Run.mission != "":
		Run.mission_ok = _mission_ok()
	var msg := "Niveau réussi ! +%d trésor" % kept
	if leaks == 0 and Run.has_family("strateges", 3) and not Run.has_joker("dernier_carre"):
		Run.lives += Jokers.STRATEGES_LIVES
		msg += "  ·  Stratèges : +%d vies" % Jokers.STRATEGES_LIVES
	if Run.mission != "":
		msg += "  ·  mission " + ("réussie !" if Run.mission_ok else "ratée")
	_say(msg, 99.0)
	_make_summary(kept)


# --- Siège (mission spéciale) ---------------------------------------------------

## Pendant le siège : les ennemis arrivent en flux continu, un renfort et une carte
## toutes les 30 s, jusqu'à la fin du compte à rebours.
func _siege_process(delta: float) -> void:
	siege_time += delta
	if siege_time >= Levels.SIEGE_TIME:
		_siege_won()
		return
	if not spawn_queue.is_empty():
		spawn_timer -= delta
		if spawn_timer <= 0.0:
			_spawn_enemy(spawn_queue.pop_front())
			spawn_timer += siege_interval
	if wave_index < waves.size() - 1 and siege_time >= (wave_index + 1) * Levels.SIEGE_STEP:
		_siege_step()
	_check_traps()


## Toutes les 30 s : nouveau renfort d'ennemis, et une carte livrée dans la main.
## Les effets des cartes et les pièges perdent une « vague ».
func _siege_step() -> void:
	wave_index += 1
	spawn_queue.append_array(waves[wave_index]["enemies"])
	siege_interval = Levels.SIEGE_STEP / maxf(1.0, spawn_queue.size())
	spawn_timer = minf(spawn_timer, siege_interval)
	var was_storm := storm
	storm = _is_storm(wave_index)
	if storm != was_storm:
		call_deferred("_update_seals")
	gold += Profile.wave_gold()  # amélioration Économie
	_tick_cards()
	var before := hand.size()
	_draw_cards(1)
	siege_cards += 1
	var text := "Livraison : "
	if wave_index > 0:   # le premier renfort part avec la réserve de départ
		walls_left += wave_walls()
		text = "+%d murs  ·  Livraison : " % wave_walls()
	if hand.size() > before:
		text += Cards.get_card(_card_id(hand.size() - 1))["name"]
	else:
		text += "main pleine, carte défaussée"
	_say(text + ("  ·  Tempête de sable !" if storm and not was_storm else ""), 3.0)


## Fin du compte à rebours : les créatures encore là battent en retraite.
func _siege_won() -> void:
	spawn_queue.clear()
	for e in enemies.duplicate():
		_remove_enemy(e)
	wave_running = false
	storm = false
	_update_seals()
	_level_cleared()


## Temps restant du siège.
func siege_left() -> float:
	return maxf(0.0, Levels.SIEGE_TIME - siege_time)


## 245.3 -> « 4:05 ».
static func _clock(seconds: float) -> String:
	var s := int(ceil(seconds))
	return "%d:%02d" % [s / 60, s % 60]


func _is_storm(index: int) -> bool:
	return biome["id"] == "desert" and index % 2 == 1 and not Run.tutorial


## Difficulté : transforme certains ennemis en élites et ajoute l'escorte du boss.
## Un élite est noté avec une étoile devant son type : "*eclaireur".
func _apply_difficulty_to_waves() -> void:
	for w in waves:
		var list: Array = w["enemies"]
		if Difficulty.active("elites"):
			var n := int(round(list.size() * Difficulty.ELITE_SHARE))
			var candidates := []
			for i in list.size():
				if not list[i].begins_with("*") and not EnemyTypes.get_type(list[i]).get("boss", false):
					candidates.append(i)
			for k in mini(n, candidates.size()):
				var pick: int = candidates.pop_at(Run.rng.randi_range(0, candidates.size() - 1))
				list[pick] = "*" + list[pick]
		if Difficulty.active("escorte") and not list.is_empty() and EnemyTypes.get_type(base_type(list.back())).get("boss", false):
			for k in Difficulty.BOSS_ESCORT:
				list.insert(list.size() - 1, "*colosse")


## Type d'ennemi sans l'étoile des élites.
static func base_type(t: String) -> String:
	return t.trim_prefix("*")


func _spawn_enemy(type_id: String) -> void:
	var start := spawns[spawn_turn % spawns.size()]
	spawn_turn += 1
	var speed_mult: float = biome["enemy_speed"]
	if wave_index == 0 and Run.has_joker("sablier"):
		speed_mult *= 0.7
	if Difficulty.active("vitesse"):
		speed_mult *= Difficulty.SPEED_BONUS
	var e := _add_enemy(base_type(type_id), start, enemy_hp_mult(wave_index), speed_mult)
	if type_id.begins_with("*"):
		e.make_elite(Difficulty.ELITE_HP)


func _add_enemy(type_id: String, start: Vector2i, hp_mult: float, speed_mult: float) -> Enemy:
	var e := Enemy.new()
	var grid := dig_astar if EnemyTypes.get_type(type_id).get("digs", false) else astar
	e.setup(type_id, grid, start, goal, hp_mult, speed_mult)
	e.ice = ice
	e.walls = walls
	e.venin = Run.has_joker("venin")
	e.miasme = Run.has_joker("miasme")
	e.alchemy = Run.has_family("alchimistes", 3)
	e.others = enemies
	e.towers = towers
	e.card_fx = card_fx
	e.phase_changed.connect(_on_boss_phase)
	if Difficulty.active("regen"):
		e.regen = Difficulty.REGEN
	if Fossils.active("carapace"):
		e.shield = Fossils.SHIELD_BOSS if e.is_boss() else Fossils.SHIELD
	e.revenant = Fossils.active("revenants") and not e.is_boss() and not e.data.has("splits") \
		and Run.rng.randf() < Fossils.REVENANT_SHARE
	e.died.connect(_on_enemy_died)
	e.reached_goal.connect(_on_enemy_reached_goal)
	enemies.append(e)
	add_child(e)
	_meet_enemy(type_id)
	return e


func _on_enemy_died(e: Enemy) -> void:
	var reward: int = e.data.get("gold", KILL_REWARD) * (2 if e.elite else 1)
	if Difficulty.active("maigre_butin"):
		reward = maxi(1, reward - 1)
	if (e.elite or e.is_boss()) and Run.has_duo("chasseur"):
		reward += Jokers.CHASSEUR_GOLD
	earn(reward + (2 if Run.has_joker("prime") else 0) + Fossils.kill_gold())
	Run.score += e.data["score"] * (3 if e.elite else 1)
	Run.kills += 1
	level_kills += 1
	if e.last_hit != null and is_instance_valid(e.last_hit):
		e.last_hit.kills += 1
	if e.is_boss():
		Run.boss_killed = true
	var was_poisoned := e.is_poisoned()
	var where := e.global_position
	_drop_glyph(e, where)
	_remove_enemy(e)
	_split(e, where)
	if e.revenant:
		# Revenants : il se relève là où il est tombé, une seule fois
		var back := _add_enemy(e.type_id, e.next_cell, e.hp_mult * Fossils.REVENANT_HP, e.speed / e.data["speed"])
		back.revenant = false
		back.risen = true
	if was_poisoned and e.poison_source is Tower and is_instance_valid(e.poison_source):
		e.poison_source.spread_plague(where)
	if was_poisoned and Run.has_joker("fiole"):
		var powder := Run.has_duo("poudre")
		for other in enemies.duplicate():
			if is_instance_valid(other) and other.global_position.distance_to(where) <= (90.0 if powder else 60.0):
				other.take_damage(30.0 if powder else 15.0)


## Glyphes d'éveil : un boss en lâche toujours, un élite parfois (voir Run.glyph_elite_chance).
func _drop_glyph(e: Enemy, where: Vector2) -> void:
	if Run.tutorial:
		return
	var n := 0
	if e.is_boss():
		n = Run.GLYPH_BOSS
	elif e.elite and Run.rng.randf() < Run.glyph_elite_chance():
		n = 1
	if n == 0:
		return
	Run.glyphs += n
	glyphs_found += n
	glyph_fx.append({"pos": where, "t": 0.0})
	_say("Glyphe d'éveil ramassé%s ! Il éveille une tour niveau 3" % (" (x%d)" % n if n > 1 else ""), 3.5)


func _on_enemy_reached_goal(e: Enemy) -> void:
	_remove_enemy(e)
	if ended:
		return
	Run.lives -= e.lives_cost()
	lives_lost += e.lives_cost()
	leaks += 1
	_say("Campement attaqué ! -%d vie%s" % [e.lives_cost(), "s" if e.lives_cost() > 1 else ""], 2.0)
	if Run.has_joker("pillard"):
		earn(6)
	if Run.lives <= 0:
		Run.lives = 0
		ended = true
		for other in enemies:
			other.set_process(false)
		_say("Le campement est tombé !", 99.0)
		get_tree().create_timer(1.5).timeout.connect(Run.level_lost)


## Jarre : en mourant, elle libère des larves là où elle se trouvait.
## Elles gardent la difficulté de la vague (même multiplicateur de PV et de vitesse).
func _split(e: Enemy, where: Vector2) -> void:
	var child_id: String = e.data.get("splits", "")
	if child_id == "" or ended:
		return
	var hp_mult: float = e.hp_mult  # les larves d'une jarre élite ne sont pas élites
	var speed_mult: float = e.speed / e.data["speed"]
	var n: int = e.data.get("split_count", 3)
	for i in n:
		var larva := _add_enemy(child_id, e.next_cell, hp_mult, speed_mult)
		larva.position = where + Vector2.from_angle(TAU * i / n) * 10.0


## Boss en deux phases : renforts et éventuellement gel des tours proches.
func _on_boss_phase(e: Enemy) -> void:
	var p: Dictionary = e.data["phase2"]
	_say(p["text"], 3.0)
	for i in int(p["count"]):
		var add := _add_enemy(p["summon"], e.next_cell, e.hp_mult, e.speed / e.data["speed"])
		add.position = e.position + Vector2.from_angle(TAU * i / float(p["count"])) * 18.0
	if float(p["freeze"]) > 0.0:
		for t in towers.values():
			if is_instance_valid(t) and t.position.distance_to(e.position) <= float(p["freeze_range"]):
				t.jam(float(p["freeze"]))
	if lighting and p.has("snuff"):
		lighting.snuff(e.position, float(p["snuff_range"]), float(p["snuff"]))


func _remove_enemy(e: Enemy) -> void:
	enemies.erase(e)
	e.queue_free()


# --- Dunes (désert) ----------------------------------------------------------

## Entre deux vagues, les dunes bougent : les anciennes disparaissent et de nouvelles
## recouvrent des cases libres, sans jamais fermer complètement le passage.
func _shift_dunes() -> void:
	if biome["id"] != "desert" or Run.tutorial:
		return
	for cell in dunes:
		astar.set_point_solid(cell, false)
		dig_astar.set_point_solid(cell, false)
	dunes.clear()
	var tries := 0
	while dunes.size() < DUNES_PER_WAVE and tries < 200:
		tries += 1
		var cell := Vector2i(Run.rng.randi_range(0, Grid.COLS - 1), Run.rng.randi_range(0, Grid.ROWS - 1))
		if not _is_free(cell):
			continue
		astar.set_point_solid(cell, true)
		if _every_path_open():
			dunes[cell] = true
			dig_astar.set_point_solid(cell, true)
		else:
			astar.set_point_solid(cell, false)
	_on_grid_changed()


## Case vide : ni mur, ni rocher, ni dune, ni entrée, ni sortie.
func _is_free(cell: Vector2i) -> bool:
	return not (walls.has(cell) or rocks.has(cell) or dunes.has(cell) or traps.has(cell) or cell in spawns or cell == goal)


# --- Construction ------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not intros.is_empty():
		# Fiche d'un nouvel ennemi : on la ferme (bouton, Espace, Entrée ou Échap), rien d'autre
		var close: bool = event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]
		close = close or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and Bestiary.button_rect().has_point(get_global_mouse_position()))
		if close:
			_next_intro()
		return
	if not summary.is_empty():
		var go: bool = event is InputEventKey and event.pressed and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]
		go = go or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and _summary_continue().has_point(get_global_mouse_position()))
		if go:
			summary = {}
			_consume_relics()
			Run.level_won(lives_lost, Run.score - score_start)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				selected_card = -1
				selected_relic = -1
			KEY_E:
				var hover := Grid.world_to_cell(get_global_mouse_position())
				if towers.has(hover) and towers[hover].is_line():
					_rotate_line(towers[hover])
			KEY_SPACE:
				_start_wave()
			KEY_U:
				var hover_u := Grid.world_to_cell(get_global_mouse_position())
				if towers.has(hover_u):
					upgrade_cell = hover_u
			KEY_ESCAPE:
				upgrade_cell = Vector2i(-1, -1)
			KEY_F:
				Engine.time_scale = 2.0 if Engine.time_scale == 1.0 else 1.0
		var keys := [KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
		var k := keys.find(event.keycode)
		if k >= 0 and not ended:
			_click_card(k)
		return

	if Run.tutorial and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _tutorial_click(get_global_mouse_position()):
			return
	if ended:
		return
	if event is InputEventMouseButton and event.pressed:
		var pos := get_global_mouse_position()
		if event.button_index == MOUSE_BUTTON_LEFT and not towers.has(upgrade_cell):
			if _wave_button().has_point(pos):
				_start_wave()
				return
			if _speed_button().has_point(pos):
				Engine.time_scale = 2.0 if Engine.time_scale == 1.0 else 1.0
				return
		# Menu d'amélioration ouvert : un clic choisit une option, ou ferme le menu
		if towers.has(upgrade_cell):
			var t: Tower = towers[upgrade_cell]
			for b in _upgrade_buttons(t):
				if b[0].has_point(pos) and event.button_index == MOUSE_BUTTON_LEFT:
					_try_upgrade(t, b[1])
					return
			upgrade_cell = Vector2i(-1, -1)
			return
		var bar_slot := _hand_slot(pos)
		if bar_slot >= 0:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if bar_slot == 0:
					selected_card = -1
					selected_relic = -1
				else:
					_click_card(bar_slot - 1)
			return
		var relic_slot := _relic_bar_slot(pos)
		if relic_slot >= 0:
			_click_relic(relic_slot)
			return
		var cell := Grid.world_to_cell(pos)
		if not Grid.in_bounds(cell):
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if selected_relic >= 0:
				_try_socket(cell, selected_relic)
			elif towers.has(cell):
				upgrade_cell = cell  # clic sur une tour : menu d'amélioration
			elif selected_card < 0:
				_try_place_wall(cell)
			elif Cards.kind_of(_card_id(selected_card)) == "tower":
				_try_place_tower(cell, selected_card)
			elif Cards.kind_of(_card_id(selected_card)) == "light":
				_try_place_torch(cell, selected_card)
			else:
				_try_place_trap(cell, selected_card)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if selected_relic >= 0:
				selected_relic = -1  # le clic droit annule la relique choisie
			elif selected_card >= 0:
				selected_card = -1   # ... et la carte choisie
			else:
				_remove_at(cell)


func tower_cost(id: String) -> int:
	var cost: float = TowerTypes.get_type(id)["cost"]
	if Run.has_joker("fondations"):
		cost *= 0.75
	if Run.has_joker("architecte"):
		cost *= Jokers.ARCHITECTE_TOWER
	return int(ceil(cost))


## Or gagné pendant une vague (ennemis tués, fin de vague, Pillard).
## Butin de fouille et Trésor maudit l'augmentent. Les centimes sont gardés de côté
## pour qu'un +30 % sur 3 or ne soit pas perdu à l'arrondi.
func earn(amount: int) -> void:
	var mult := 1.0
	if Run.has_joker("butin"):
		mult += Jokers.BUTIN_GOLD
	if Run.has_joker("maudit"):
		mult *= Jokers.MAUDIT_GOLD
	gold_rest += amount * mult
	var whole := int(gold_rest)
	gold += whole
	gold_rest -= whole
	gold_earned += whole


## Multiplicateur de PV des ennemis d'une vague (Trésor maudit compris).
func enemy_hp_mult(index: int) -> float:
	var m: float = waves[index]["hp_mult"]
	if Run.has_joker("maudit"):
		m *= Jokers.MAUDIT_HP
	return m


func _try_place_wall(cell: Vector2i) -> void:
	if walls.has(cell):
		return
	if rocks.has(cell) or dunes.has(cell) or cell in spawns or cell == goal:
		_say("Impossible de construire ici")
		return
	if traps.has(cell):
		_say("Un piège occupe cette case")
		return
	if walls.size() >= _mission_limit("max_walls"):
		_say("Mission : %d murs au maximum" % _mission_limit("max_walls"))
		return
	if Difficulty.active("carriere") and walls.size() >= Difficulty.WALL_LIMIT:
		_say("Carrière épuisée : %d murs au maximum" % Difficulty.WALL_LIMIT)
		return
	if walls_left <= 0:
		_say("Plus de murs : +%d après la prochaine vague, ou retires-en un (clic droit)" % wave_walls())
		return
	if _cell_has_enemy(cell):
		_say("Un ennemi est sur cette case")
		return

	if Fossils.active("sol_instable") and _wall_run(cell) > Fossils.LINE_MAX:
		_say("Sol instable : pas plus de %d murs alignés" % Fossils.LINE_MAX, 3.0)
		return

	# On essaie le mur, et on l'annule s'il bloque complètement le passage.
	astar.set_point_solid(cell, true)
	if not _every_path_open():
		astar.set_point_solid(cell, false)
		_say("Ce mur bloquerait le chemin")
		return

	walls[cell] = true  # les fouisseurs l'ignorent : pour eux, un mur compte comme du sable
	walls_left -= 1
	_on_grid_changed()


## Sol instable : plus longue file de murs alignés (ligne, colonne ou diagonale) qu'on obtiendrait
## en posant un mur sur cette case.
func _wall_run(cell: Vector2i) -> int:
	var best := 1
	for dir in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
		var n := 1
		for sgn in [1, -1]:
			var c: Vector2i = cell + dir * sgn
			while walls.has(c):
				n += 1
				c += dir * sgn
		best = maxi(best, n)
	return best


## Pierres jalouses : une tour du même type est-elle voisine de cette case ?
func _jealous_neighbor(cell: Vector2i, type_id: String) -> bool:
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var t = towers.get(cell + Vector2i(dx, dy))
			if (dx != 0 or dy != 0) and t != null and is_instance_valid(t) and t.type_id == type_id:
				return true
	return false


## Murs friables : un mur sans tour ni torche s'effondre et revient dans la réserve.
func _crumble_wall() -> void:
	var free := []
	for c in walls:
		if not towers.has(c) and not (lighting and lighting.torches.has(c)):
			free.append(c)
	if free.is_empty():
		return
	var cell: Vector2i = free[Run.rng.randi_range(0, free.size() - 1)]
	_remove_at(cell)
	_say("Murs friables : un mur s'est effondré !", 2.5)


## Pose la tour d'une carte de la main sur un mur.
func _try_place_tower(cell: Vector2i, slot: int) -> void:
	if not walls.has(cell):
		_say("Une tour se pose sur un mur")
		return
	if towers.has(cell):
		_say("Il y a déjà une tour ici")
		return
	if lighting and lighting.torches.has(cell):
		_say("Une torche occupe ce mur")
		return
	var card: Dictionary = Run.deck[hand[slot]]
	var id: String = Cards.get_card(card["id"])["tower"]
	var cost := card_cost(hand[slot])
	if towers.size() >= _mission_limit("max_towers"):
		_say("Mission : %d tours au maximum" % _mission_limit("max_towers"))
		return
	var element := TowerTypes.element_of(id)
	if element != "" and element_count(element) >= TowerTypes.ELEMENT_MAX:
		_say("%d tours %s au maximum dans ce niveau" % [TowerTypes.ELEMENT_MAX, Cards.tag_name(element)], 3.0)
		return
	if Fossils.active("jalousie") and _jealous_neighbor(cell, id):
		_say("Pierres jalouses : deux tours %s ne peuvent pas être voisines" % TowerTypes.get_type(id)["name"], 3.0)
		return
	if gold < cost:
		_say("Pas assez d'or (%d)" % cost)
		return
	var t := Tower.new()
	t.setup(id, self, cell)
	if card["lvl"] >= 2:
		t.tier = 2  # carte améliorée 2 fois : la tour arrive au niveau 2
	towers[cell] = t
	add_child(t)
	gold -= cost
	t.spent = cost
	_discard_card(slot)


## Nombre de tours d'un élément posées sur la carte (voir TowerTypes.ELEMENT_MAX).
func element_count(element: String) -> int:
	var n := 0
	for t in towers.values():
		if is_instance_valid(t) and not t.is_queued_for_deletion() and TowerTypes.element_of(t.type_id) == element:
			n += 1
	return n


## Tombeau ancien : pose la torche d'une carte de la main sur un mur sans tour.
## Elle éclaire jusqu'à la fin du niveau (voir lighting.gd).
func _try_place_torch(cell: Vector2i, slot: int) -> void:
	if lighting == null:
		_say("Les torches ne servent que dans le tombeau")
		return
	if not walls.has(cell):
		_say("Une torche se pose sur un mur")
		return
	if towers.has(cell) or lighting.torches.has(cell):
		_say("Ce mur est déjà occupé")
		return
	var index: int = hand[slot]
	var cost := card_cost(index)
	if gold < cost:
		_say("Pas assez d'or (%d)" % cost)
		return
	gold -= cost
	var card: Dictionary = Run.deck[index]
	lighting.add_torch(cell, float(Cards.get_card(card["id"])["radius"][card["lvl"]]))
	_say("Torche allumée")
	_discard_card(slot)


## Rayon de la torche de la carte choisie, en cases (0 si aucune carte Torche n'est choisie).
func selected_torch_radius() -> float:
	if selected_card < 0 or selected_card >= hand.size():
		return 0.0
	var card: Dictionary = Run.deck[hand[selected_card]]
	if Cards.kind_of(card["id"]) != "light":
		return 0.0
	return float(Cards.get_card(card["id"])["radius"][card["lvl"]])


## Vrai si les tours peuvent viser à cet endroit : partout, sauf dans le noir du tombeau.
func is_lit(pos: Vector2) -> bool:
	return lighting == null or lighting.is_lit(pos)


## Pose le piège d'une carte de la main sur une case libre (pas sur un mur).
func _try_place_trap(cell: Vector2i, slot: int) -> void:
	if not _is_free(cell):
		_say("Un piège se pose sur une case libre")
		return
	var index: int = hand[slot]
	var cost := card_cost(index)
	if gold < cost:
		_say("Pas assez d'or (%d)" % cost)
		return
	gold -= cost
	var card: Dictionary = Run.deck[index]
	traps[cell] = {"id": card["id"], "lvl": card["lvl"], "waves": Cards.waves_of(card["id"], card["lvl"]), "hit": {}}
	_say("%s posé" % Cards.get_card(card["id"])["name"])
	_discard_card(slot)


# --- Amélioration des tours --------------------------------------------------

## Limite imposée par la mission de fouille (très grand nombre s'il n'y en a pas).
func _mission_limit(key: String) -> int:
	if Run.mission == "":
		return 1 << 30
	return int(Missions.get_mission(Run.mission).get(key, 1 << 30))


## La mission est-elle réussie ? Les limites sont imposées pendant la partie,
## il ne reste qu'à vérifier les fuites.
func _mission_ok() -> bool:
	if Run.mission == "aucune_fuite":
		return leaks == 0
	return true


## Prix de la prochaine amélioration d'une tour (-1 si elle est au maximum).
func upgrade_cost(t: Tower) -> int:
	match t.tier:
		1:
			return int(ceil(tower_cost(t.type_id) * TowerTypes.TIER2_COST))
		2:
			return int(ceil(tower_cost(t.type_id) * TowerTypes.TIER3_COST))
		3:
			return int(ceil(tower_cost(t.type_id) * TowerTypes.AWAKEN_COST))
	return -1


## L'éveil de ce type de tour demande-t-il encore un glyphe (première fois dans l'expédition) ?
func needs_glyph(t: Tower) -> bool:
	return not Run.awakened.has(t.type_id)


## Forme finale déjà choisie pour ce type de tour dans l'expédition ("" si pas encore choisie).
func locked_form(t: Tower) -> String:
	return String(Run.awakened.get(t.type_id, ""))


## Améliore une tour. which = "next" pour le niveau 2, "a" ou "b" pour la spécialisation.
func _try_upgrade(t: Tower, which: String) -> void:
	var cost := upgrade_cost(t)
	if cost < 0:
		return
	if t.tier == 3 and locked_form(t) != "" and which != locked_form(t):
		return  # la forme finale de ce type de tour est fixée pour l'expédition
	if t.tier == 3 and needs_glyph(t) and Run.glyphs < 1:
		_say("Il faut un glyphe d'éveil (lâché par les élites et les boss)", 3.0)
		return
	if gold < cost:
		_say("Pas assez d'or (%d)" % cost)
		return
	gold -= cost
	t.spent += cost
	t.tier += 1
	if t.tier == 4:
		if needs_glyph(t):
			Run.glyphs -= 1
			Run.awakened[t.type_id] = which   # choix définitif pour l'expédition
			t.form = which
			_say("Éveil ! %s (définitif)" % t.form_data(which)["name"], 4.0)
		else:
			t.form = which
			_say("Éveil ! %s" % t.form_data(which)["name"], 3.0)
	elif t.tier == 3:
		t.spec = which
		_say("%s : %s !" % [t.data["name"], t.spec_data(which)["name"]])
	else:
		_say("%s niveau %d" % [t.data["name"], t.tier])
	upgrade_cell = Vector2i(-1, -1)
	_update_seals()  # la portée a pu changer


## Position du menu d'amélioration, à côté de la tour.
func _upgrade_origin(t: Tower) -> Vector2:
	var p := t.global_position + Vector2(34, -30)
	if p.x + UPGRADE_W > Grid.SCREEN.x - 6:
		p.x = t.global_position.x - 34 - UPGRADE_W
	p.y = clampf(p.y, Grid.OFFSET.y + 4, Grid.OFFSET.y + Grid.ROWS * Grid.CELL - _upgrade_height(t) - 4)
	return p


## Hauteur du menu d'amélioration.
func _upgrade_height(t: Tower) -> float:
	match t.tier:
		1:
			return 130.0
		2:
			return 194.0
		3:
			return 208.0 if locked_form(t) != "" else 272.0
	return 134.0


const UPGRADE_W := 380.0

## Boutons du menu : [rectangle, choix].
func _upgrade_buttons(t: Tower) -> Array:
	var o := _upgrade_origin(t) + Vector2(10, 56)
	match t.tier:
		1:
			return [[Rect2(o, Vector2(UPGRADE_W - 20, 48)), "next"]]
		2, 3:
			if t.tier == 3:
				o.y += 30  # sous la ligne de la spécialisation
				if locked_form(t) != "":
					# forme finale déjà choisie pour ce type de tour : un seul bouton
					return [[Rect2(o, Vector2(UPGRADE_W - 20, 56)), locked_form(t)]]
			return [[Rect2(o, Vector2(UPGRADE_W - 20, 56)), "a"], [Rect2(o + Vector2(0, 64), Vector2(UPGRADE_W - 20, 56)), "b"]]
	return []


func _draw_upgrade_menu(font: Font, t: Tower, mouse: Vector2) -> void:
	var o := _upgrade_origin(t)
	var buttons := _upgrade_buttons(t)
	var h := _upgrade_height(t)
	var gold_col := Color("ffd54a")
	overlay.draw_rect(Rect2(o, Vector2(UPGRADE_W, h)), Color(0.08, 0.07, 0.06, 0.95))
	overlay.draw_rect(Rect2(o, Vector2(UPGRADE_W, h)), gold_col, false, 1.5)
	var title := "%s  ·  niveau %d" % [t.data["name"], mini(t.tier, 3)]
	if t.form != "":
		title = "%s  ·  éveillée" % t.data["name"]
	elif t.spec != "":
		title += "  ·  " + t.spec_data(t.spec)["name"]
	# image de la tour concernée par l'amélioration
	overlay.draw_rect(Rect2(o + Vector2(6, 5), Vector2(44, 44)), Color(1, 1, 1, 0.06))
	TowerArt.draw_icon(overlay, t.type_id, o + Vector2(28, 27), 44.0)
	overlay.draw_string(font, o + Vector2(58, 22), title, HORIZONTAL_ALIGNMENT_LEFT, UPGRADE_W - 66, 16, Color.WHITE)
	var cost := upgrade_cost(t)
	var hint: String = ["Améliorer (clic ailleurs pour fermer)", "Choisis une spécialisation", "Éveil : choisis la forme finale", "Forme finale"][mini(t.tier, 4) - 1]
	if t.tier == 3 and locked_form(t) != "":
		hint = "Éveil : forme fixée pour l'expédition"
	overlay.draw_string(font, o + Vector2(58, 40), hint, HORIZONTAL_ALIGNMENT_LEFT, UPGRADE_W - 66, 12, Color(1, 1, 1, 0.55))
	if t.tier >= 3:
		overlay.draw_string(font, o + Vector2(10, 76), "Voie %s : %s" % [t.spec.to_upper(), t.spec_data(t.spec)["desc"]], HORIZONTAL_ALIGNMENT_LEFT, UPGRADE_W - 20, 13, gold_col)
	if t.tier >= 4:
		var fd := t.form_data(t.form)
		UI.glyph(overlay, o + Vector2(20, 98), 18.0)
		overlay.draw_string(font, o + Vector2(36, 102), fd["name"], HORIZONTAL_ALIGNMENT_LEFT, UPGRADE_W - 46, 14, Color("ffe9a8"))
		overlay.draw_string(font, o + Vector2(36, 120), fd["desc"], HORIZONTAL_ALIGNMENT_LEFT, UPGRADE_W - 46, 12, Color(1, 1, 1, 0.75))
		return
	if t.tier == 3:
		# Prix de l'éveil : un glyphe la première fois pour ce type de tour, puis de l'or seulement
		var g := needs_glyph(t)
		var note: String
		var note2 := "Choix définitif pour toutes tes %ss de l'expédition" % t.data["name"]
		var note_col := Color(1, 1, 1, 0.6)
		if not g:
			note = "Forme choisie au 1er éveil : plus que de l'or"
			note2 = ""
			note_col = Color("8fdc6a")
		elif Run.glyphs > 0:
			note = "1er éveil d'une %s : 1 glyphe (tu en as %d)." % [t.data["name"], Run.glyphs]
		else:
			note = "Il faut 1 glyphe d'éveil : les élites et les boss en lâchent"
			note_col = Color(1, 0.55, 0.45)
		UI.glyph(overlay, o + Vector2(UPGRADE_W - 20, h - 24), 18.0, 1.0 if (not g or Run.glyphs > 0) else 0.4)
		overlay.draw_string(font, o + Vector2(10, h - 28 if note2 != "" else h - 18), note, HORIZONTAL_ALIGNMENT_LEFT, UPGRADE_W - 44, 12, note_col)
		if note2 != "":
			overlay.draw_string(font, o + Vector2(10, h - 12), note2, HORIZONTAL_ALIGNMENT_LEFT, UPGRADE_W - 44, 12, note_col)
	var ok := gold >= cost and (t.tier < 3 or not needs_glyph(t) or Run.glyphs > 0)
	for b in buttons:
		var r: Rect2 = b[0]
		var hot := r.has_point(mouse)
		var awaken := t.tier == 3
		var accent := Color("ffb347") if awaken else gold_col
		overlay.draw_rect(r, Color(1, 0.85, 0.4, 0.12) if awaken and not (hot and ok) else Color(1, 1, 1, 0.16 if hot and ok else 0.07))
		overlay.draw_rect(r, accent if hot and ok else Color(1, 1, 1, 0.25), false, 1.5)
		var label: String
		var desc: String
		if b[1] == "next":
			label = "Niveau 2"
			desc = "Dégâts et effets +%d %%, portée +%d %%" % [roundi((TowerTypes.TIER2_POWER - 1.0) * 100), roundi((TowerTypes.TIER2_RANGE - 1.0) * 100)]
		elif awaken:
			var fd := t.form_data(b[1])
			label = fd["name"]
			desc = fd["desc"]
		else:
			var sd := t.spec_data(b[1])
			label = "Voie %s : %s" % [String(b[1]).to_upper(), sd["name"]]
			desc = sd["desc"]
		var col := Color.WHITE if ok else Color(1, 1, 1, 0.4)
		var price := "%d or" % cost
		if awaken and needs_glyph(t):
			price = "1 glyphe + %d or" % cost
		overlay.draw_string(font, r.position + Vector2(10, 20), label, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 140, 14, Color("ffe9a8") if awaken and ok else col)
		overlay.draw_string(font, r.position + Vector2(r.size.x - 140, 20), price, HORIZONTAL_ALIGNMENT_RIGHT, 130, 13, Color("ffe066") if ok else Color(1, 0.5, 0.4))
		overlay.draw_multiline_string(font, r.position + Vector2(10, 38), desc, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20, 12, 2, Color(1, 1, 1, 0.7 if ok else 0.4))


func _remove_at(cell: Vector2i) -> void:
	if towers.has(cell):
		_say("Une tour posée est définitive : ni elle ni son mur ne se retirent")
	elif lighting and lighting.torches.has(cell):
		lighting.remove_torch(cell)   # la carte est déjà dans la défausse
		_say("Torche retirée")
	elif walls.has(cell):
		walls.erase(cell)
		astar.set_point_solid(cell, false)
		dig_astar.set_point_solid(cell, false)
		sealed.erase(cell)
		walls_left += 1  # le mur revient dans la réserve, sans coût
		_on_grid_changed()


# --- Cartes ------------------------------------------------------------------

## Début du niveau : tout le deck est mélangé dans la pioche, puis on pioche la main de départ,
## qui contient toujours au moins une carte de tour.
func _setup_deck() -> void:
	if Run.tutorial:
		# main et pioche fixées pour que les explications collent (voir data/tutorial.gd)
		hand = range(Tutorial.HAND.size())
		draw_pile = range(Tutorial.HAND.size(), Run.deck.size())
		return
	draw_pile = range(Run.deck.size())
	_shuffle(draw_pile)
	_draw_cards(Cards.DRAW_START)
	_force_kind("tower", "")
	if lighting_needed() and _hand_count("light") == 0:
		# tombeau : toujours une torche dans la main de départ
		for k in draw_pile.size():
			if Cards.kind_of(Run.deck[draw_pile[k]]["id"]) == "light":
				hand.append(draw_pile.pop_at(k))
				break


func lighting_needed() -> bool:
	return biome.get("dark", false) and not Run.tutorial


## Mélange avec le générateur de l'expédition.
func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := Run.rng.randi_range(0, i)
		var tmp = list[i]
		list[i] = list[j]
		list[j] = tmp


## Pioche n cartes. Pioche vide : la défausse est remélangée. Main pleine : la carte va à la défausse.
## Renvoie le nombre de cartes ajoutées à la main.
func _draw_cards(n: int) -> int:
	var added := 0
	for i in n:
		if draw_pile.is_empty():
			if discard.is_empty():
				break
			draw_pile = discard
			discard = []
			_shuffle(draw_pile)
		var c: int = draw_pile.pop_back()
		if hand.size() >= Cards.HAND_MAX:
			discard.append(c)
		else:
			hand.append(c)
			added += 1
	return added


func _hand_count(kind: String) -> int:
	var n := 0
	for c in hand:
		if Cards.kind_of(Run.deck[c]["id"]) == kind:
			n += 1
	return n


## S'il n'y a aucune carte de ce type en main, on en échange une avec la pioche,
## sans retirer la seule carte de l'autre type obligatoire (keep, "" = aucun).
func _force_kind(kind: String, keep: String) -> void:
	if _hand_count(kind) > 0:
		return
	var j := -1
	for k in draw_pile.size():
		if Cards.kind_of(Run.deck[draw_pile[k]]["id"]) == kind:
			j = k
			break
	if j < 0:
		return
	var swap_out := -1
	for k in range(hand.size() - 1, -1, -1):
		if Cards.kind_of(Run.deck[hand[k]]["id"]) != keep or _hand_count(keep) > 1:
			swap_out = k
			break
	var incoming: int = draw_pile.pop_at(j)
	if swap_out < 0:
		hand.append(incoming)
		return
	var outgoing: int = hand[swap_out]
	hand[swap_out] = incoming
	draw_pile.insert(Run.rng.randi_range(0, draw_pile.size()), outgoing)


func _card_id(slot: int) -> String:
	return Run.deck[hand[slot]]["id"]


## Tour de la carte choisie ("" si aucune carte de tour n'est choisie).
func _selected_tower() -> String:
	if selected_card < 0 or selected_card >= hand.size():
		return ""
	var c := Cards.get_card(_card_id(selected_card))
	return c.get("tower", "")


## Prix en or d'une carte du deck (jokers et difficulté compris).
func card_cost(deck_index: int) -> int:
	var card: Dictionary = Run.deck[deck_index]
	var cost := float(Cards.base_cost(card["id"], card["lvl"]))
	match Cards.kind_of(card["id"]):
		"tower":
			if Run.has_joker("fondations"):
				cost *= 0.75
			if Run.has_joker("architecte"):
				cost *= Jokers.ARCHITECTE_TOWER
			if Fossils.active("tribut"):
				cost += Fossils.TRIBUTE * towers.size()
	return int(ceil(cost))


## Clic sur une carte de la main : les tours et les pièges se choisissent (puis se posent),
## les autres cartes se jouent tout de suite.
func _click_card(slot: int) -> void:
	if slot >= hand.size():
		return
	selected_relic = -1
	upgrade_cell = Vector2i(-1, -1)
	var id := _card_id(slot)
	var kind := Cards.kind_of(id)
	if kind == "tower" or kind == "trap" or kind == "light":
		selected_card = -1 if selected_card == slot else slot
		return
	var index: int = hand[slot]
	var cost := card_cost(index)
	if gold < cost:
		_say("Pas assez d'or (%d)" % cost)
		return
	gold -= cost
	var lvl: int = Run.deck[index]["lvl"]
	var c := Cards.get_card(id)
	match kind:
		_:
			effects.append({"id": id, "lvl": lvl, "waves": Cards.waves_of(id, lvl)})
			_update_card_fx()
			_say("%s : %s" % [c["name"], Cards.describe(id, lvl)], 3.5)
	_discard_card(slot)


## La carte jouée part dans la défausse.
func _discard_card(slot: int) -> void:
	var kind := Cards.kind_of(_card_id(slot))
	cards_played[kind] = int(cards_played.get(kind, 0)) + 1
	discard.append(hand[slot])
	hand.remove_at(slot)
	if selected_card == slot:
		selected_card = -1
	elif selected_card > slot:
		selected_card -= 1


## Fin de vague : les effets et les pièges perdent une vague.
func _tick_cards() -> void:
	for fx in effects:
		fx["waves"] -= 1
	effects = effects.filter(func(fx): return fx["waves"] > 0)
	for cell in traps.keys():
		traps[cell]["waves"] -= 1
		traps[cell]["hit"] = {}
		if traps[cell]["waves"] <= 0:
			traps.erase(cell)
	_update_card_fx()


## Malus des ennemis : les ralentissements se multiplient, les dégâts subis s'additionnent.
func _update_card_fx() -> void:
	var speed := 1.0
	var vulnerable := 0.0
	for fx in effects:
		var c := Cards.get_card(fx["id"])
		if c["kind"] != "curse":
			continue
		speed *= float(c.get("speed", 1.0))
		vulnerable += float(c.get("vulnerable", 0.0))
	card_fx["speed"] = speed
	card_fx["vulnerable"] = vulnerable


## Bonus de cadence des cartes en cours (Huile de lampe).
func card_rate_bonus() -> float:
	return _boost_sum("rate")


## Bonus de dégâts des cartes en cours (Pierre à aiguiser).
func card_damage_bonus() -> float:
	return _boost_sum("damage")


func _boost_sum(key: String) -> float:
	var total := 0.0
	for fx in effects:
		var c := Cards.get_card(fx["id"])
		if c["kind"] == "boost":
			total += float(c.get(key, 0.0))
	return total


## Pièges : chaque ennemi qui marche dessus le déclenche une fois par vague. Les ibis volent au-dessus.
func _check_traps() -> void:
	if traps.is_empty():
		return
	for e in enemies.duplicate():
		if not is_instance_valid(e) or e.dead or e.flies():
			continue
		var cell := Grid.world_to_cell(e.position)
		if not traps.has(cell):
			continue
		var tr: Dictionary = traps[cell]
		var key: int = e.get_instance_id()
		if tr["hit"].has(key):
			continue
		tr["hit"][key] = true
		var c := Cards.get_card(tr["id"])
		if c.has("damage"):
			e.take_damage(float(c["damage"][tr["lvl"]]) * Profile.damage_mult() * Fossils.damage_mult())
		if c.has("slow"):
			e.apply_slow(float(c["slow"]), float(c["slow_time"][tr["lvl"]]))


func _draw_trap(font: Font, cell: Vector2i) -> void:
	var tr: Dictionary = traps[cell]
	var r := Grid.cell_rect(cell).grow(-6)
	var center := r.get_center()
	if tr["id"] == "pointes":
		draw_rect(r, Color(0.2, 0.12, 0.08, 0.75))
		for i in 3:
			for j in 3:
				var p := r.position + Vector2(6 + i * 12, 8 + j * 12)
				draw_colored_polygon(PackedVector2Array([p + Vector2(-4, 4), p + Vector2(0, -5), p + Vector2(4, 4)]), Color("d8d0c0"))
	else:
		draw_circle(center, 15.0, Color(0.85, 0.55, 0.15, 0.75))
		draw_circle(center + Vector2(-5, -4), 6.0, Color(1.0, 0.8, 0.4, 0.7))
	draw_string(font, r.position + Vector2(r.size.x - 10, 12), str(tr["waves"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)


## Barre du bas : la réserve de murs (case 0), puis les cartes de la main.
func _draw_hand(font: Font) -> void:
	var mouse := get_global_mouse_position()
	# Réserve de murs, pioche et défausse
	var r0 := _hand_rect(0)
	var wall_mode := selected_card < 0 and selected_relic < 0
	draw_rect(r0, Color(1, 1, 1, 0.15) if wall_mode else Color(1, 1, 1, 0.05))
	if wall_mode:
		draw_rect(r0, Color("ffe066"), false, 2.0)
	var wr := Rect2(r0.position + Vector2(5, 9), Vector2(26, 22))
	draw_texture_rect_region(Art.WALL_TEXTURES.get(biome["id"], Art.WALL_TEXTURES["desert"]), Rect2(wr.position, Vector2(26, 16)), Rect2(0, 0, 52, 32))
	draw_rect(Rect2(wr.position + Vector2(0, 16), Vector2(26, 6)), Art.WALL_PALETTES.get(biome["id"], Art.WALL_PALETTES["desert"])["front"])
	var wall_txt := "1 Murs : %d" % walls_left
	draw_string(font, r0.position + Vector2(36, 17), wall_txt, HORIZONTAL_ALIGNMENT_LEFT, r0.size.x - 38, 13, Color.WHITE if walls_left > 0 else Color(1, 0.55, 0.45))
	var pile_txt := "Pioche %d · Déf. %d" % [draw_pile.size(), discard.size()]
	if not effects.is_empty():
		pile_txt = "%d effet%s actif%s" % [effects.size(), "s" if effects.size() > 1 else "", "s" if effects.size() > 1 else ""]
	draw_string(font, r0.position + Vector2(36, 33), pile_txt, HORIZONTAL_ALIGNMENT_LEFT, r0.size.x - 38, 10, Color(1, 1, 1, 0.6) if effects.is_empty() else Cards.KINDS["boost"]["color"])
	# Cartes
	var keys := ["2", "3", "4", "5", "6", "7", "8", "9", "0"]
	for i in Cards.HAND_MAX:
		var r := _hand_rect(i + 1)
		if i >= hand.size():
			draw_rect(r, Color(1, 1, 1, 0.025))
			continue
		var card: Dictionary = Run.deck[hand[i]]
		var id: String = card["id"]
		var c := Cards.get_card(id)
		var color := Cards.color_of(id)
		var cost := card_cost(hand[i])
		var ok := gold >= cost
		var active := i == selected_card
		var hot := r.has_point(mouse)
		draw_rect(r, Color(1, 1, 1, 0.16 if active or hot else 0.07))
		draw_rect(Rect2(r.position, Vector2(4, r.size.y)), color)
		draw_rect(r, Color("ffe066") if active else Color(color, 0.5), false, 2.0 if active else 1.0)
		if c["kind"] == "tower":
			TowerArt.draw_icon(self, c["tower"], r.position + Vector2(20, 22), 28.0)
		else:
			UI.card_symbol(self, c["kind"], r.position + Vector2(20, 22), color)
		if not ok:
			draw_rect(Rect2(r.position + Vector2(4, 0), Vector2(32, r.size.y)), Color(0.1, 0.1, 0.1, 0.55))
		var text_color := Color.WHITE if ok else Color(1, 1, 1, 0.45)
		draw_string(font, r.position + Vector2(7, 11), keys[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.6))
		draw_string(font, r.position + Vector2(36, 16), Cards.short_name(id), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 38, 12, text_color)
		var lvl_txt: String = "★".repeat(card["lvl"])
		draw_string(font, r.position + Vector2(36, 33), "%d or" % cost, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffe066") if ok else Color(1, 0.5, 0.4))
		if lvl_txt != "":
			draw_string(font, r.position + Vector2(r.size.x - 26, 33), lvl_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("ffd54a"))


## Case 0 : réserve de murs (plus large), puis une case par carte.
func _hand_rect(i: int) -> Rect2:
	if wide:  # colonne de droite : une carte par ligne
		return Rect2(PANEL_X, Grid.OFFSET.y + 2 + i * 40, PANEL_W, 36)
	var top := Grid.OFFSET.y + Grid.ROWS * Grid.CELL
	const FIRST := 132.0
	if i == 0:
		return Rect2(3, top + 4, FIRST - 6, 40)
	var w := (Grid.SCREEN.x - FIRST) / Cards.HAND_MAX
	return Rect2(FIRST + (i - 1) * w + 2, top + 4, w - 4, 40)


func _hand_slot(pos: Vector2) -> int:
	for i in Cards.HAND_MAX + 1:
		if _hand_rect(i).has_point(pos):
			return i
	return -1


## Fiche d'une carte de la main.
func _card_panel(slot: int) -> Array:
	if slot >= hand.size():
		return [_line("Emplacement vide", 13, Color(1, 1, 1, 0.5)), _line("+%d cartes après chaque vague" % Cards.DRAW_PER_WAVE)]
	var card: Dictionary = Run.deck[hand[slot]]
	var id: String = card["id"]
	var c := Cards.get_card(id)
	var head: String = c["name"] + ("  " + "★".repeat(card["lvl"]) if card["lvl"] > 0 else "")
	var lines := [_line(head, 17, Color.WHITE), _line("Carte %s" % Cards.KINDS[c["kind"]]["name"].to_lower(), 13, Cards.color_of(id))]
	if c["kind"] == "tower":
		lines.append_array(_tower_panel(c["tower"], null).slice(1))
		if card["lvl"] >= 1:
			lines.append(_line("Carte améliorée : 30 % moins chère" + (", arrive au niveau 2" if card["lvl"] >= 2 else ""), 13, Color("ffd54a")))
		lines.append(_line("Prix : %d or  ·  choisis-la, puis clique sur un mur" % card_cost(hand[slot]), 13, Color("ffe066")))
		lines.append(_line("Définitive : une tour posée ne se retire plus", 13, Color(1, 1, 1, 0.6)))
	else:
		lines.append(_line(Cards.describe(id, card["lvl"])))
		var how := "choisis-la, puis clique sur une case libre" if c["kind"] == "trap" else "clique pour la jouer"
		if c["kind"] == "light":
			how = "choisis-la, puis clique sur un mur sans tour"
		lines.append(_line("Prix : %d or  ·  %s" % [card_cost(hand[slot]), how], 13, Color("ffe066")))
	return lines


## Fiche de la réserve : murs, pioche, défausse et effets en cours.
func _pile_panel() -> Array:
	var lines := [_line("Murs à poser : %d" % walls_left, 17, Color.WHITE)]
	lines.append(_line("%d murs au début du niveau, +%d après chaque vague" % [start_walls(), wave_walls()]))
	lines.append(_line("Clic droit sur un mur sans tour : il revient dans la réserve, sans coût", 13, Color(1, 1, 1, 0.6)))
	lines.append(_line("Pioche : %d cartes  ·  défausse : %d  ·  deck : %d" % [draw_pile.size(), discard.size(), Run.deck.size()], 14, Color.WHITE))
	lines.append(_line("+%d cartes après chaque vague ; pioche vide = défausse remélangée" % Cards.DRAW_PER_WAVE, 13, Color(1, 1, 1, 0.6)))
	if not effects.is_empty():
		lines.append(_line("Effets en cours", 14, Color.WHITE))
		for fx in effects:
			lines.append(_line("  • %s : %s (encore %d vague%s)" % [Cards.get_card(fx["id"])["name"], Cards.describe(fx["id"], fx["lvl"]).split(" pendant")[0], fx["waves"], "s" if fx["waves"] > 1 else ""], 13, Cards.color_of(fx["id"])))
	if not traps.is_empty():
		lines.append(_line("Pièges posés : %d" % traps.size(), 13, Cards.KINDS["trap"]["color"]))
	if lighting:
		lines.append(_line("Torches posées : %d  ·  les tours ne visent que dans la lumière" % lighting.torches.size(), 13, Cards.KINDS["light"]["color"]))
	return lines


# --- Reliques ----------------------------------------------------------------

## La tour qui porte une relique, ou null si la relique est libre.
func relic_owner(index: int) -> Tower:
	for t in towers.values():
		if index in t.relics:
			return t
	return null


func _click_relic(index: int) -> void:
	if index >= Run.relics.size():
		return
	var owner := relic_owner(index)
	if owner:
		_say("Relique engagée pour ce niveau", 3.0)
		return
	if index in used_relics:
		_say("Relique déjà utilisée", 3.0)
		return
	selected_relic = -1 if selected_relic == index else index
	selected_card = -1


func _try_socket(cell: Vector2i, index: int) -> void:
	if not towers.has(cell):
		_say("Clique sur une tour pour y poser la relique")
		return
	var t: Tower = towers[cell]
	var id := Run.relics[index]
	if t.relics.size() >= t.slot_count():
		if t.slot_count() == 1:
			_say("Une seule relique par tour (2 avec le joker Écrin double)")
		else:
			_say("Plus d'emplacement libre (%d)" % t.slot_count())
		return
	if Relics.is_legendary(id):
		if t.data["attack"] == "support":
			_say("Le Totem n'attaque pas : pas de légendaire")
			return
		if t.has_legendary():
			_say("Une seule légendaire par tour")
			return
	t.relics.append(index)
	used_relics.append(index)
	_update_seals()
	selected_relic = -1
	if t.is_line():
		t.line_dir = _best_line_dir(t)
	_say("%s posée%s" % [Relics.get_relic(id)["name"], " (Pacte d'airain : elle reviendra)" if Run.relics_indestructible() else " (jetable)"], 3.0)


## Choisit la direction où la ligne de tir couvre le plus de cases du chemin.
func _best_line_dir(t: Tower) -> Vector2i:
	var best := Vector2i.RIGHT
	var best_count := -1
	for d in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
		var count := 0
		for k in range(1, t.line_cells() + 1):
			var c: Vector2i = t.cell + d * k
			for p in path_previews:
				if c in p:
					count += 1
		if count > best_count:
			best = d
			best_count = count
	return best


func _rotate_line(t: Tower) -> void:
	var order := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
	t.line_dir = order[(order.find(t.line_dir) + 1) % 4]


## Vérifie qu'il reste un chemin depuis chaque entrée ET depuis chaque ennemi déjà en route.
## Les fouisseurs ne comptent pas : ils passent sous les murs.
func _every_path_open() -> bool:
	for s in spawns:
		if astar.get_id_path(s, goal).is_empty():
			return false
	for e in enemies:
		if not e.digs() and astar.get_id_path(e.next_cell, goal).is_empty():
			return false
	return true


func _cell_has_enemy(cell: Vector2i) -> bool:
	for e in enemies:
		if e.digs():
			continue
		if e.next_cell == cell or Grid.world_to_cell(e.position) == cell:
			return true
	return false


## Appelé après chaque changement de la grille : tout le monde recalcule son chemin.
func _on_grid_changed() -> void:
	_refresh_paths()
	_update_seals()
	for e in enemies:
		e.repath()


## Sceau de granit : les murs à portée d'une tour qui porte la relique deviennent
## impossibles à creuser. Les fouisseurs doivent alors faire le tour comme les autres.
func _update_seals() -> void:
	var new_sealed := {}
	for t in towers.values():
		if not is_instance_valid(t) or t.is_queued_for_deletion() or not t.legendary("seal", false):
			continue
		for w in walls:
			if Grid.cell_to_world(w).distance_to(t.global_position) <= t.range_px() + 1.0:
				new_sealed[w] = true
	# On ne scelle pas un mur sous lequel un fouisseur est en train de passer.
	for e in enemies:
		if e.digs():
			new_sealed.erase(e.next_cell)
			new_sealed.erase(Grid.world_to_cell(e.position))
	if new_sealed == sealed:
		return
	sealed = new_sealed
	for w in walls:
		dig_astar.set_point_solid(w, sealed.has(w))
	for e in enemies:
		if e.digs():
			e.repath()


func _refresh_paths() -> void:
	path_previews.clear()
	for s in spawns:
		path_previews.append(astar.get_id_path(s, goal))


## Nombre de côtés d'une case bloqués par un mur, un rocher, une dune ou le bord.
func blocked_neighbors(cell: Vector2i) -> int:
	var n := 0
	for d in Grid.DIRS:
		var c: Vector2i = cell + d
		if not Grid.in_bounds(c) or walls.has(c) or rocks.has(c) or dunes.has(c):
			n += 1
	return n


## Portée d'une tour à cet endroit : tempête et joker Maçon compris.
func tower_range(id: String, cell: Vector2i) -> float:
	var r: float = TowerTypes.get_type(id)["range"]
	if storm:
		r *= STORM_RANGE
	if Run.has_joker("macon"):
		var n := 0
		for d in Grid.DIRS:
			var c: Vector2i = cell + d
			if walls.has(c) or rocks.has(c):
				n += 1
		r += MACON_RANGE * n
	return r


func _say(text: String, duration := 2.5) -> void:
	message = text
	message_time = duration


# --- Dessin ------------------------------------------------------------------

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var colors: Dictionary = biome["colors"]

	draw_rect(Screen.visible_rect(), colors["background"])

	# Cases
	for x in Grid.COLS:
		for y in Grid.ROWS:
			var cell := Vector2i(x, y)
			var r := Grid.cell_rect(cell)
			draw_rect(r, colors["tile_a"] if (x + y) % 2 == 0 else colors["tile_b"])
			if ice.has(cell):
				draw_rect(r, Color("9fd3ea"))
				draw_line(r.position + Vector2(10, 34), r.position + Vector2(30, 14), Color(1, 1, 1, 0.7), 2.0)
	for cell in rocks:
		# Rochers : un amas de pierres arrondies, pour ne pas les confondre avec les murs
		var c := Grid.cell_to_world(cell)
		var q := Grid.CELL * 0.25
		for p in [Vector2(-q, q * 0.5), Vector2(q, q * 0.6), Vector2(0, -q * 0.6)]:
			draw_circle(c + p, q * 1.25, colors["rock_edge"])
			draw_circle(c + p + Vector2(-1, -2), q * 1.05, colors["rock"])
	for cell in traps:
		_draw_trap(font, cell)
	for cell in dunes:
		var center := Grid.cell_to_world(cell)
		draw_circle(center + Vector2(0, 6), Grid.CELL * 0.45, Color("c9a467"))
		draw_circle(center + Vector2(-6, 2), Grid.CELL * 0.3, Color("d9b878"))

	# Chemins actuels des ennemis
	for p in path_previews:
		for cell in p:
			draw_circle(Grid.cell_to_world(cell), 4.0, Color(0.55, 0.2, 0.15, 0.5))

	# Murs
	Art.draw_wall_shadows(self, walls)
	for cell in walls:
		Art.draw_wall(self, cell, walls, biome["id"], sealed.has(cell))

	# Entrées des ennemis (terriers, grotte de glace) et campement des archéologues
	for s in spawns:
		Art.draw_spawn(self, s, biome["id"], wave_running)
	Art.draw_camp(self, goal, biome["id"], 1.0 - clampf(Run.lives / 10.0, 0.0, 1.0))

	# Tempête : voile de sable
	if storm:
		draw_rect(Rect2(Grid.OFFSET, Vector2(Grid.COLS, Grid.ROWS) * Grid.CELL), Color(0.85, 0.65, 0.35, 0.18))

	# Case survolée + aperçu de la portée
	var hover := Grid.world_to_cell(get_global_mouse_position())
	if Grid.in_bounds(hover) and not ended:
		draw_rect(Grid.cell_rect(hover), Color(1, 1, 1, 0.8), false, 2.0)
		var preview_range := 0.0
		if towers.has(hover):
			preview_range = 0.0 if towers[hover].is_line() else towers[hover].range_px()
		elif _selected_tower() != "":
			preview_range = tower_range(_selected_tower(), hover)
		if preview_range > 0.0:
			draw_arc(Grid.cell_to_world(hover), preview_range, 0.0, TAU, 48, Color(0.25, 0.5, 0.82, 0.7), 2.0)

	if wide:  # fond de la colonne de droite
		draw_rect(Rect2(PANEL_X - 4, Grid.OFFSET.y - 2, PANEL_W + 8, WIDE_SIZE.y - Grid.OFFSET.y), Color(0, 0, 0, 0.14))
	_draw_hud(font)
	_draw_hand(font)
	_draw_relic_bar(font)


func _draw_hud(font: Font) -> void:
	var type_names := {"combat": "", "elite": "  ·  ÉLITE", "boss": "  ·  BOSS", "fouille": "  ·  FOUILLE", "siege": "  ·  MISSION SPÉCIALE : SIÈGE"}
	var title := "%s · %s%s" % [biome["name"], layout["name"], type_names[node["type"]]]
	if Run.tutorial:
		title = "Tutoriel · " + layout["name"]
	if Run.mission != "":
		var m := Missions.get_mission(Run.mission)
		title = "%s · Mission : %s" % [layout["name"], m["desc"]]
	if Run.difficulty > 0:
		title += "  ·  D%d" % Run.difficulty
	draw_string(font, Vector2(12, 24), title, HORIZONTAL_ALIGNMENT_LEFT, 470, 17, Color.WHITE)
	var stats := "Vies %d    Or %d    Vague %d/%d" % [Run.lives, gold, wave_index + 1, waves.size()]
	if siege:
		stats = "Vies %d    Or %d    ⌛ %s" % [Run.lives, gold, _clock(siege_left())]
	if Engine.time_scale > 1.0:
		stats += "    x2"
	draw_string(font, Vector2(500, 24), stats, HORIZONTAL_ALIGNMENT_LEFT, 450, 17, Color.WHITE)
	if not Run.tutorial:
		# Glyphes d'éveil
		var gx := 500.0 + font.get_string_size(stats, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 22.0
		UI.glyph(self, Vector2(gx, 18), 18.0, 1.0 if Run.glyphs > 0 else 0.45)
		draw_string(font, Vector2(gx + 11, 24), str(Run.glyphs), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("ffe9a8") if Run.glyphs > 0 else Color(1, 1, 1, 0.5))
	# Glyphes qui s'envolent vers le compteur
	for fx in glyph_fx:
		var k: float = fx["t"] / GLYPH_FX_TIME
		var at: Vector2 = fx["pos"] + Vector2(0, -60.0 * k)
		var size := 26.0 + 10.0 * sin(k * PI)
		draw_circle(at, size * 0.9, Color(1, 0.85, 0.35, 0.25 * (1.0 - k)))
		UI.glyph(self, at, size, 1.0 - k * k)

	var line2 := ""
	if siege and wave_running:
		var next := (wave_index + 1) * Levels.SIEGE_STEP - siege_time
		line2 = "Renfort %d/%d  ·  Restants %d" % [wave_index + 1, waves.size(), spawn_queue.size() + enemies.size()]
		if wave_index < waves.size() - 1:
			line2 = "Prochaine carte dans %d s  ·  " % int(ceil(next)) + line2
	elif siege and not ended:
		line2 = "Tiens %s · 1 carte toutes les 30 s · 1er renfort : %s" % [_clock(Levels.SIEGE_TIME), _describe_wave(0)]
	elif not wave_running and wave_index < waves.size() - 1:
		line2 = "Prochaine vague : " + _describe_wave(wave_index + 1)
		if _is_storm(wave_index + 1):
			line2 += "  ·  tempête"
	elif wave_running:
		line2 = "Restants : %d" % (spawn_queue.size() + enemies.size())
	if line2 != "":
		line2 += "   (i)"
		var hot := WAVE_INFO_RECT.has_point(get_global_mouse_position())
		if hot:
			draw_rect(WAVE_INFO_RECT, Color(1, 1, 1, 0.08))
	draw_string(font, Vector2(12, 50), line2, HORIZONTAL_ALIGNMENT_LEFT, 600, 14, Color(1, 1, 1, 0.75))
	if message_time > 0.0:
		draw_string(font, Vector2(630, 50), message, HORIZONTAL_ALIGNMENT_LEFT, Grid.SCREEN.x - 750, 14, Color("ffe066"))
	var mouse := get_global_mouse_position()
	var can_start := not wave_running and wave_index < waves.size() - 1 and not ended
	var wb := _wave_button()
	var sb := _speed_button()
	UI.button(self, wb, "Siège ▶" if siege else "Vague ▶", wb.has_point(mouse), can_start, 15)
	if siege:
		_draw_siege_bar()
	UI.button(self, sb, "Vitesse x2" if Engine.time_scale == 1.0 else "Vitesse x1", sb.has_point(mouse), true, 12)


## Siège : barre du compte à rebours au-dessus de la grille, avec un cran par livraison de carte.
func _draw_siege_bar() -> void:
	var r := Rect2(0, Grid.OFFSET.y - 6, Grid.COLS * Grid.CELL, 6)
	draw_rect(r, Color(0, 0, 0, 0.35))
	var left := siege_left() / Levels.SIEGE_TIME
	var col := Color("ff6b4a") if siege_left() <= Levels.SIEGE_STEP else Color("ffb347")
	draw_rect(Rect2(r.position, Vector2(r.size.x * left, r.size.y)), col)
	var steps := int(Levels.SIEGE_TIME / Levels.SIEGE_STEP)
	for k in range(1, steps):
		var x := r.size.x * k / steps
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0, 0, 0, 0.6), 2.0)


## Lancer la vague (comme Espace) et vitesse x2 (comme F), en haut à droite.
func _wave_button() -> Rect2:
	return Rect2(Grid.SCREEN.x - 114, 6, 106, 26)


func _speed_button() -> Rect2:
	return Rect2(Grid.SCREEN.x - 114, 36, 106, 22)


## Choisit la disposition qui affiche la grille le plus grand possible. Appelée par Screen.
func pick_layout(vis: Vector2) -> Vector2:
	# à taille presque égale (16:10, Steam Deck), la colonne de droite laisse plus de place aux cartes
	wide = Screen.fit_zoom(vis, WIDE_SIZE) >= Screen.fit_zoom(vis, TALL_SIZE) * 0.98
	return WIDE_SIZE if wide else TALL_SIZE


func _describe_wave(index: int) -> String:
	var counts := {}
	for t in waves[index]["enemies"]:
		counts[t] = counts.get(t, 0) + 1
	var parts := []
	for t in counts:
		parts.append(_enemy_count_name(t, counts[t]))
	return ", ".join(parts)


## « 3 éclaireurs », « 1 colosse élite », « 2 colosses élites ».
func _enemy_count_name(t: String, n: int) -> String:
	var d := EnemyTypes.get_type(base_type(t))
	var s := "%d %s" % [n, d["name"] if n == 1 else d["plural"]]
	if t.begins_with("*"):
		s += " élite" if n == 1 else " élites"
	return s


## Barre des reliques, sous la barre de construction.
func _draw_relic_bar(font: Font) -> void:
	var hint := "%d/%d" % [Run.relics.size(), Relics.MAX_HELD]
	if wide:
		var y := _relic_bar_rect(0).position.y - 8
		draw_string(font, Vector2(PANEL_X + 2, y), "Reliques", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		draw_string(font, Vector2(PANEL_X + 2, y), hint, HORIZONTAL_ALIGNMENT_RIGHT, PANEL_W - 4, 12, Color(1, 1, 1, 0.5))
	else:
		var top := Grid.OFFSET.y + Grid.ROWS * Grid.CELL + 48
		draw_string(font, Vector2(10, top + 20), "Reliques", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		draw_string(font, Vector2(10, top + 38), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.5))
	for i in Relics.MAX_HELD:
		var r := _relic_bar_rect(i)
		if i >= Run.relics.size():
			draw_rect(r, Color(1, 1, 1, 0.03))
			continue
		var relic := Relics.get_relic(Run.relics[i])
		var color: Color = Relics.RARITY_COLORS[relic["rarity"]]
		var owner := relic_owner(i)
		var active := i == selected_relic
		draw_rect(r, Color(1, 1, 1, 0.15) if active else Color(1, 1, 1, 0.06))
		draw_rect(r, Color("ffe066") if active else Color(color, 0.6), false, 2.0 if active else 1.0)
		if owner:
			TowerArt.draw_icon(self, owner.type_id, r.position + Vector2(10, 20), 18.0)  # tour qui porte la relique
		else:
			draw_circle(r.position + Vector2(10, 20), 5.0, color)
		var text_color := Color(1, 1, 1, 0.45) if owner or i in used_relics else Color.WHITE
		draw_string(font, r.position + Vector2(19, 17), relic["name"], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 21, 11, text_color)
		var status: String = "posée : %s" % owner.data["name"] if owner else ("utilisée" if i in used_relics else Relics.RARITY_NAMES[relic["rarity"]])
		draw_string(font, r.position + Vector2(19, 33), status, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 21, 11, Color(color, 0.9) if not owner else Color(1, 1, 1, 0.45))


func _relic_bar_rect(i: int) -> Rect2:
	if wide:  # sous la main, deux colonnes
		var w := PANEL_W / 2.0
		return Rect2(PANEL_X + (i % 2) * w, Grid.OFFSET.y + 2 + (Cards.HAND_MAX + 1) * 40 + 22 + (i / 2) * 40, w - 4, 36)
	var top := Grid.OFFSET.y + Grid.ROWS * Grid.CELL + 48
	var left := 84.0
	var w := (Grid.SCREEN.x - left - 4) / Relics.MAX_HELD
	return Rect2(left + i * w + 2, top + 4, w - 4, 40)


func _relic_bar_slot(pos: Vector2) -> int:
	for i in Relics.MAX_HELD:
		if _relic_bar_rect(i).has_point(pos):
			return i
	return -1


# --- Fiches d'informations (au survol) ---------------------------------------

func _draw_overlay() -> void:
	if not intros.is_empty():
		if Run.tutorial:
			_draw_tutorial()
		var n := intros_total - intros.size() + 1
		Bestiary.draw_card(overlay, intros[0], get_global_mouse_position(), "Nouvel ennemi !",
			("%d / %d" % [n, intros_total]) if intros_total > 1 else "", "Suivant" if intros.size() > 1 else "Compris")
		return
	if not summary.is_empty():
		_draw_summary()
		return
	if Run.tutorial:
		_draw_tutorial()
	if ended:
		return
	var mouse := get_global_mouse_position()
	var font := ThemeDB.fallback_font

	# Menu d'amélioration d'une tour
	if towers.has(upgrade_cell):
		_draw_upgrade_menu(font, towers[upgrade_cell], mouse)
		return

	# Infobulles : 3 s au plus sur le même objet, pour ne pas cacher le terrain (voir tips.gd)
	# Détail de la vague à venir (ou en cours)
	if WAVE_INFO_RECT.has_point(mouse):
		var index := wave_index if wave_running else wave_index + 1
		if index >= 0 and index < waves.size() and Tips.allow("vague:%d" % index):
			_draw_panel(font, Vector2(12, 62), _wave_panel(index))
		return

	# Carte de la main (ou réserve de murs)
	var slot := _hand_slot(mouse)
	if slot >= 0:
		if not Tips.allow("main:%d:%d" % [slot, hand[slot - 1] if slot > 0 and slot - 1 < hand.size() else -1]):
			return
		var r := _hand_rect(slot)
		var lines := _pile_panel() if slot == 0 else _card_panel(slot - 1)
		if wide:
			_draw_panel(font, Vector2(r.position.x - 8, r.position.y), lines, false, true)
		else:
			_draw_panel(font, Vector2(r.position.x, r.position.y - 8), lines, true)
		return

	# Relique dans la barre
	var rslot := _relic_bar_slot(mouse)
	if rslot >= 0 and rslot < Run.relics.size():
		if not Tips.allow("relique:%d" % rslot):
			return
		var r := _relic_bar_rect(rslot)
		if wide:
			_draw_panel(font, Vector2(PANEL_X - 8, r.position.y), _relic_panel(rslot), false, true)
		else:
			_draw_panel(font, Vector2(r.position.x, r.position.y - 8), _relic_panel(rslot), true)
		return

	var cell := Grid.world_to_cell(mouse)
	# Ennemi sous la souris
	for e in enemies:
		if is_instance_valid(e) and e.global_position.distance_to(mouse) <= e.data["radius"] + 4:
			if Tips.allow("ennemi:%d" % e.get_instance_id()):
				_draw_panel(font, mouse + Vector2(18, 18), _enemy_panel(e))
			return
	# Piège
	if traps.has(cell):
		var tr: Dictionary = traps[cell]
		if Tips.allow("piège:%s" % cell):
			_draw_panel(font, mouse + Vector2(18, 18), [_line(Cards.get_card(tr["id"])["name"], 16, Color.WHITE),
				_line(Cards.describe(tr["id"], tr["lvl"])), _line("Encore %d vague%s" % [tr["waves"], "s" if tr["waves"] > 1 else ""], 13, Color("ffe066"))])
		return
	# Tour posée
	if Grid.in_bounds(cell) and towers.has(cell):
		if Tips.allow("tour:%s" % cell):
			_draw_panel(font, mouse + Vector2(18, 18), _tower_panel(towers[cell].type_id, towers[cell]))
		return
	# Entrée des ennemis et campement
	if cell in spawns and Tips.allow("entrée:%s" % cell):
		_draw_panel(font, mouse + Vector2(18, 18), [_line(biome["spawn_name"], 16, Color.WHITE)]
			+ _lines(biome["spawn_desc"]) + [_line("Les ennemis en sortent et marchent vers le campement.", 13, Color(1, 1, 1, 0.6))])
	elif cell == goal and Tips.allow("campement"):
		_draw_panel(font, mouse + Vector2(18, 18), [_line(Biomes.CAMP_NAME, 16, Color.WHITE)]
			+ _lines(Biomes.CAMP_DESC) + [_line("Vies restantes : %d" % Run.lives, 13, Color("ff8a5c"))])


## Plusieurs lignes de fiche à partir d'un texte avec des retours à la ligne.
func _lines(text: String) -> Array:
	var out := []
	for l in text.split("\n"):
		out.append(_line(l))
	return out


## Une ligne de fiche : [texte, taille, couleur]
func _line(text: String, size := 13, color := Color(1, 1, 1, 0.85)) -> Array:
	return [text, size, color]


func _tower_panel(id: String, t: Tower) -> Array:
	var d := TowerTypes.get_type(id)
	var head: String = d["name"]
	if t and t.form != "":
		head += "  ·  éveillée"
	elif t and t.tier > 1:
		head += "  ·  niveau %d" % t.tier
	var lines := [_line(head, 17, Color.WHITE), _line(d["desc"], 13, Color(1, 1, 1, 0.6))]
	var element := TowerTypes.element_of(id)
	if element != "":
		lines.append(_line("Élément %s : %d/%d posées (toutes tours %s confondues)" % [Cards.tag_name(element),
				element_count(element), TowerTypes.ELEMENT_MAX, Cards.tag_name(element)], 13, Color("9fd3ea")))
	if t and t.spec != "":
		var sd := t.spec_data(t.spec)
		lines.append(_line("%s : %s" % [sd["name"], sd["desc"]], 13, Color("ffd54a")))
	if t and t.form != "":
		var fd := t.form_data(t.form)
		lines.append(_line("%s : %s" % [fd["name"], fd["desc"]], 13, Color("ffb347")))
	var cell: Vector2i = t.cell if t else Vector2i(-10, -10)
	var line_mode: bool = t != null and t.is_line()
	var effect: float = t.effect_mult() if t else 1.0
	if d["attack"] != "support":
		var dmg: float = t._damage() if t else d["damage"]
		var rate: float = (t._fire_rate() if t else float(biome["tower_cadence"])) / float(d["delay"])
		if d["attack"] == "poison":
			var dps: float = t._poison_dps() if t else d["poison_dps"]
			lines.append(_line("Poison : %s dégâts/s pendant %d s (%d au total)" % [_num(dps), d["poison_time"], roundi(dps * d["poison_time"])]))
		else:
			var dmg_note := "  (Cul-de-sac x2)" if t and Run.has_joker("cul_de_sac") and blocked_neighbors(cell) >= 3 else ""
			lines.append(_line("Dégâts : %s%s" % [_num(dmg), dmg_note]))
		lines.append(_line("Tirs par seconde : %s" % _num(rate)))
	if line_mode:
		lines.append(_line("Tir en ligne droite : %d cases (E pour tourner)" % t.line_cells(), 13, Relics.RARITY_COLORS["legendaire"]))
	else:
		var rng: float = t.range_px() if t else tower_range(id, cell)
		lines.append(_line("Portée : %d%s" % [rng, "  (tempête -25 %)" if storm else ""]))
	match d["attack"]:
		"single":
			if d.get("anti_air", false) and not line_mode:
				lines.append(_line("Vise d'abord les volants (dégâts x%s contre eux)," % _num(d["air_damage"]).replace(".", ","), 13, Color("ffd59a")))
				lines.append(_line("puis l'ennemi le plus proche du campement"))
			else:
				lines.append(_line("Touche tout ce qui est sur la ligne" if line_mode else "Vise l'ennemi le plus proche du campement"))
			if t and int(t.form_val("multishot", 1)) > 1 and not line_mode:
				lines.append(_line("Salve : %d carreaux à %d %% des dégâts" % [t.form_val("multishot", 1), roundi(float(t.form_val("multi_damage", 1.0)) * 100)], 13, Color("ffb347")))
			elif Run.has_joker("echo") and not line_mode and id in ["arbalete", "baliste"]:
				lines.append(_line("Écho : rebondit sur un 2e ennemi (60 %)", 13, Color("ffd54a")))
		"fireball":
			if line_mode:
				lines.append(_line("Touche tout ce qui est sur la ligne"))
			else:
				var burn: Array = d["burn"]
				var bx: float = (t.mod_x("burn_x") * t._damage_mult() * effect if t else 1.0) * (Jokers.BRAISES_BURN if Run.has_joker("braises") else 1.0)
				lines.append(_line("Boule de feu en ligne droite : traverse tous les ennemis"))
				lines.append(_line("Brûlure : %s dégâts/s pendant %s s" % [_num(float(burn[0]) * bx), _num(burn[1])]))
				if Run.has_joker("sublimation"):
					lines.append(_line("Sublimation : +60 % contre les ralentis ou gelés", 13, Color("ffd54a")))
				if t and t.form_val("fan", 1) > 1:
					lines.append(_line("%d boules en éventail" % t.form_val("fan", 1), 13, Color("ffb347")))
		"zap":
			if line_mode:
				lines.append(_line("Touche tout ce qui est sur la ligne"))
			else:
				var n: int = t.zap_targets() if t else int(d["targets"]) + (Jokers.SURTENSION_TARGETS if Run.has_joker("surtension") else 0)
				var cx: float = t.chilled_mult() if t else float(d["slowed_x"]) * (Jokers.CONDUCTION_DAMAGE if Run.has_joker("conduction") else 1.0)
				lines.append(_line("Éclair sur %d ennemis à la fois" % n))
				lines.append(_line("Ralentis ou gelés : dégâts x%s" % _num(cx), 13, Color("9fd3ea")))
				if Run.has_joker("electrolyse"):
					lines.append(_line("Électrolyse : +50 % contre les empoisonnés, poison +1 s", 13, Color("ffd54a")))
				if Run.has_joker("plasma"):
					lines.append(_line("Plasma : les éclairs brûlent (4 dégâts/s, 2 s)", 13, Color("ffd54a")))
		"splash":
			if line_mode:
				lines.append(_line("Touche tout ce qui est sur la ligne"))
			else:
				var radius: float = t._splash_radius() if t else d["splash_radius"] * (1.5 if Run.has_joker("artilleur") else 1.0)
				lines.append(_line("Explosion : rayon %d" % radius))
				lines.append(_line("Ne tire pas à moins de %d" % d["min_range"]))
		"aura":
			var slow: float = 0.35 if Run.has_joker("givre_eternel") else d["slow"]
			var slow_time: float = d["slow_time"] * (2.0 if Run.has_joker("givre_eternel") else 1.0) * effect
			lines.append(_line("Touche tout ce qui est sur la ligne" if line_mode else "Touche tous les ennemis à portée"))
			lines.append(_line("Ralentit de %d %% pendant %s s" % [roundi((1.0 - slow) * 100), _num(slow_time)]))
		"poison":
			lines.append(_line("Touche tout ce qui est sur la ligne" if line_mode else "Vise d'abord les ennemis pas encore empoisonnés"))
		"support":
			var buff: float = t.buff_value() if t else d["buff"]
			lines.append(_line("N'attaque pas"))
			lines.append(_line("Tours à portée : +%d %% de cadence" % roundi(buff * 100)))
			if Run.has_joker("ancetres"):
				lines.append(_line("Totems ancestraux : les bonus se cumulent", 13, Color("ffd54a")))
	if t and t.rivalry():
		lines.append(_line("Rivalité des ateliers : cadence -%d %%" % roundi((1.0 - Difficulty.RIVALRY_RATE) * 100), 13, Color("ff8a5c")))
	if t and t.pack_bonus() > 0.0:
		lines.append(_line("Esprit de meute : +%d %% de cadence" % roundi(t.pack_bonus() * 100), 13, Relics.RARITY_COLORS["legendaire"]))
	if t and t.legendary("only_slowed", false):
		lines.append(_line("Ne vise que les ennemis ralentis", 13, Relics.RARITY_COLORS["legendaire"]))
	if biome["tower_cadence"] < 1.0:
		lines.append(_line("Froid : cadence -%d %%" % roundi((1.0 - biome["tower_cadence"]) * 100), 13, Color("9fd3ea")))
	# Reliques
	if t:
		lines.append(_line("Reliques : %d/%d" % [t.relics.size(), t.slot_count()], 14, Color.WHITE))
		for rid in t.relic_ids():
			var r := Relics.get_relic(rid)
			lines.append(_line("  • %s : %s" % [r["name"], _short_relic(rid)], 13, Relics.RARITY_COLORS[r["rarity"]]))
		if t.tier < 3:
			lines.append(_line("Clic ou U : améliorer (%d or)" % upgrade_cost(t), 13, Color("ffe066")))
		elif t.tier == 3:
			lines.append(_line("Clic ou U : éveil (%s%d or)" % ["1 glyphe + " if needs_glyph(t) else "", upgrade_cost(t)], 13, Color("ffb347")))
		lines.append(_line("Tour définitive : elle ne se retire pas", 13, Color(1, 1, 1, 0.6)))
	else:
		lines.append(_line("Reliques : %d (une seule légendaire)" % (2 if Run.has_joker("ecrin") else 1)))
	return lines


## Effet court d'une relique pour la fiche d'une tour.
func _short_relic(id: String) -> String:
	var r := Relics.get_relic(id)
	if r.get("seal", false):
		return "murs à portée impossibles à creuser, +15 % portée"
	if not Relics.is_legendary(id):
		return Relics.describe(id)
	var parts := []
	if r.has("damage_x"):
		parts.append("dégâts x%s" % _num(r["damage_x"]))
	if r.has("rate_x"):
		parts.append("cadence x%s" % _num(r["rate_x"]))
	if r.get("line", false):
		parts.append("tir en ligne")
	if r.has("fixed_range"):
		parts.append("portée 1,5 case")
	if r.get("only_slowed", false):
		parts.append("ralentis seulement")
	return ", ".join(parts)


func _relic_panel(index: int) -> Array:
	var id := Run.relics[index]
	var r := Relics.get_relic(id)
	var color: Color = Relics.RARITY_COLORS[r["rarity"]]
	var lines := [_line(r["name"], 17, Color.WHITE), _line("Relique " + Relics.RARITY_NAMES[r["rarity"]].to_lower(), 13, color)]
	var words := Relics.describe(id).split(" ")
	var current := ""
	for w in words:  # coupe la description en lignes de 50 caractères environ
		if current.length() + w.length() > 50:
			lines.append(_line(current))
			current = ""
		current += ("" if current == "" else " ") + w
	if current != "":
		lines.append(_line(current))
	var owner := relic_owner(index)
	var pact := Run.relics_indestructible()
	if owner:
		lines.append(_line("Engagée sur : %s. %s" % [owner.data["name"], "Revient au sac à la fin du niveau." if pact else "Consommée à la fin du niveau."], 13, Color(1, 1, 1, 0.6)))
	elif index in used_relics:
		lines.append(_line("Déjà utilisée : %s" % ("revient au sac à la fin du niveau." if pact else "consommée à la fin du niveau."), 13, Color(1, 1, 1, 0.6)))
	elif pact:
		lines.append(_line("Indestructible (Pacte d'airain) : posée sur une tour,", 13, Color("ffe066")))
		lines.append(_line("elle revient au sac après le niveau. Clique, puis sur une tour.", 13, Color("ffe066")))
	else:
		lines.append(_line("Jetable : posée sur une tour, elle sert pour ce niveau", 13, Color("ffe066")))
		lines.append(_line("puis disparaît. Clique, puis clique sur une tour.", 13, Color("ffe066")))
	return lines


func _wave_panel(index: int) -> Array:
	var wave: Dictionary = waves[index]
	var hp_mult: float = enemy_hp_mult(index)
	var speed_mult: float = biome["enemy_speed"]
	var counts := {}
	var order := []
	for t in wave["enemies"]:
		if not counts.has(t):
			order.append(t)
		counts[t] = counts.get(t, 0) + 1
	var title := "Vague %d/%d : %d ennemis" % [index + 1, waves.size(), wave["enemies"].size()]
	if siege:
		title = "Renfort %d/%d : %d ennemis en 30 s" % [index + 1, waves.size(), wave["enemies"].size()]
	var lines := [_line(title, 17, Color.WHITE)]
	if siege:
		lines.append(_line("Siège : les renforts s'enchaînent sans pause, une carte livrée à chacun", 13, Color("ffb347")))
		lines.append(_line("Les effets de cartes et les pièges comptent 30 s par vague", 13, Color("ffb347")))
	if _is_storm(index):
		lines.append(_line("Tempête de sable : portée des tours -25 %", 13, Color("e0b070")))
	if index == 0 and Run.has_joker("sablier"):
		lines.append(_line("Sablier ancien : ennemis 30 % plus lents", 13, Color("ffd54a")))
	if Difficulty.active("vitesse"):
		speed_mult *= Difficulty.SPEED_BONUS
	for t in order:
		var d := EnemyTypes.get_type(base_type(t))
		var n: int = counts[t]
		var elite: bool = t.begins_with("*")
		var hp := roundi(d["hp"] * hp_mult * (Difficulty.ELITE_HP if elite else 1.0))
		var speed: float = d["speed"] * speed_mult / Grid.CELL
		var lost: int = d["damage"] + (1 if elite else 0)
		var label: String = (d["name"] if n == 1 else d["plural"]) + ((" élite" if n == 1 else " élites") if elite else "")
		lines.append(_line("%d × %s" % [n, label], 15, Color("ffd54a") if elite else d["color"].lightened(0.35)))
		lines.append(_line("    PV %d  ·  vitesse %s cases/s  ·  -%d vie%s" % [hp, _num(speed), lost, "s" if lost > 1 else ""]))
		lines.append(_line("    " + d["ability"], 13, Color(1, 1, 1, 0.6)))
		if d.has("splits"):
			var c := EnemyTypes.get_type(d["splits"])
			var c_speed: float = c["speed"] * speed_mult / Grid.CELL
			lines.append(_line("    puis %d × %s : PV %d  ·  vitesse %s cases/s" % [d["split_count"], c["plural"], roundi(c["hp"] * hp_mult), _num(c_speed)], 13, c["color"]))
	if not ice.is_empty():
		lines.append(_line("Sur la glace, tous les ennemis vont 2 fois plus vite", 13, Color("9fd3ea")))
	for c in Fossils.curse_lines():
		lines.append(_line("Malédiction : " + c, 13, Color("c8a0e8")))
	if Run.difficulty > 0:
		lines.append(_line("%s : %d règle%s active%s (voir le camp de base)" % [Difficulty.name_of(Run.difficulty), Run.difficulty, "s" if Run.difficulty > 1 else "", "s" if Run.difficulty > 1 else ""], 13, Color("ff8a5c")))
	return lines


func _enemy_panel(e: Enemy) -> Array:
	var d := e.data
	var title: String = d["name"].capitalize() if not e.is_boss() else d["name"]
	if e.elite:
		title += " élite"
	var lines := [_line(title, 16, Color("ffd54a") if e.elite else Color.WHITE)]
	lines.append(_line("PV %d / %d" % [ceili(e.hp), roundi(e.max_hp)]))
	lines.append(_line("Vitesse %s cases/s  ·  -%d vie%s" % [_num(e.speed / Grid.CELL), e.lives_cost(), "s" if e.lives_cost() > 1 else ""]))
	lines.append(_line(d["ability"], 13, Color(1, 1, 1, 0.6)))
	if e.shield > 0:
		lines.append(_line("Carapace : ignore encore %d coup%s" % [e.shield, "s" if e.shield > 1 else ""], 13, Color("b8aa90")))
	if e.revenant:
		lines.append(_line("Revenant : se relèvera une fois à sa mort", 13, Color("c8a0e8")))
	elif e.risen:
		lines.append(_line("Revenu d'entre les morts", 13, Color("c8a0e8")))
	if e.slow_time > 0.0:
		lines.append(_line("Ralenti (%s s)" % _num(e.slow_time), 13, Color("7fd6e8")))
	if e.is_poisoned():
		lines.append(_line("Empoisonné (%s s)" % _num(e.poison_time), 13, Color("8fd14f")))
	if e.is_burning():
		lines.append(_line("En feu (%s s)" % _num(e.burn_time), 13, Color("ff9a4a")))
	if card_fx["speed"] < 1.0:
		lines.append(_line("Bandelettes : -%d %% de vitesse" % roundi((1.0 - card_fx["speed"]) * 100), 13, Cards.KINDS["curse"]["color"]))
	if card_fx["vulnerable"] > 0.0:
		lines.append(_line("Malédiction : +%d %% de dégâts subis" % roundi(card_fx["vulnerable"] * 100), 13, Cards.KINDS["curse"]["color"]))
	return lines


## Dessine une fiche. Si above est vrai, la fiche est posée au-dessus du point donné.
## above : la fiche finit au-dessus de at ; left : elle finit à gauche de at.
func _draw_panel(font: Font, at: Vector2, lines: Array, above := false, left := false) -> void:
	var pad := 10.0
	var w := 0.0
	var h := pad
	for l in lines:
		w = maxf(w, font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[1]).x)
		h += l[1] + 6
	w += pad * 2
	h += pad - 6
	var pos := at - Vector2(0, h) if above else at
	if left:
		pos.x -= w
	pos.x = clampf(pos.x, 4, Grid.SCREEN.x - w - 4)
	pos.y = clampf(pos.y, 4, Grid.SCREEN.y - h - 4)
	overlay.draw_rect(Rect2(pos, Vector2(w, h)), Color(0.08, 0.07, 0.09, 0.93), true)
	overlay.draw_rect(Rect2(pos, Vector2(w, h)), Color(1, 1, 1, 0.25), false, 1.0)
	var y := pos.y + pad
	for l in lines:
		y += l[1]
		overlay.draw_string(font, Vector2(pos.x + pad, y), l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[1], l[2])
		y += 6


## Nombre court : 1 décimale si besoin.
func _num(x: float) -> String:
	if absf(x - roundf(x)) < 0.05:
		return str(roundi(x))
	return "%.1f" % x


# --- Tutoriel ----------------------------------------------------------------

## Passe aux étapes suivantes dès que leur condition est remplie.
func _tutorial_update() -> void:
	while tut_step < Tutorial.STEPS.size() - 1 and Tutorial.done(tut_step, self, tut_start):
		_tutorial_next()


func _tutorial_next() -> void:
	tut_step = mini(tut_step + 1, Tutorial.STEPS.size() - 1)
	tut_start = {}


## Rectangles du panneau et de ses boutons : {"panel", "next", "skip", "deck", "camp"}.
func _tutorial_rects() -> Dictionary:
	var font := ThemeDB.fallback_font
	var step: Dictionary = Tutorial.STEPS[tut_step]
	var final: bool = step["until"] == "end"
	var w := 560.0 if final else TUT_W
	var text_h := font.get_multiline_string_size(step["text"], HORIZONTAL_ALIGNMENT_LEFT, w - 24, 13).y
	var h := 44.0 + text_h + 48.0
	var pos := Vector2((Grid.SCREEN.x - w) / 2.0, 150) if final else Vector2(Grid.COLS * Grid.CELL - w - 8, 66)
	var p := Rect2(pos, Vector2(w, h))
	var r := {"panel": p}
	var by := p.end.y - 38
	if final:
		r["deck"] = Rect2(p.position.x + 12, by, 260, 30)
		r["camp"] = Rect2(p.end.x - 212, by, 200, 30)
	else:
		r["skip"] = Rect2(p.position.x + 12, by, 150, 26)
		if step["until"] == "next":
			r["next"] = Rect2(p.end.x - 132, by, 120, 30)
	return r


## Clic dans le panneau du tutoriel. Renvoie vrai si le clic a été utilisé.
func _tutorial_click(pos: Vector2) -> bool:
	var r := _tutorial_rects()
	if r.has("next") and r["next"].has_point(pos):
		_tutorial_next()
		return true
	if r.has("skip") and r["skip"].has_point(pos):
		Run.end_tutorial("res://scenes/hub.tscn")
		return true
	if r.has("deck") and r["deck"].has_point(pos):
		Run.end_tutorial("res://scenes/deck.tscn")
		return true
	if r.has("camp") and r["camp"].has_point(pos):
		Run.end_tutorial("res://scenes/hub.tscn")
		return true
	return r["panel"].has_point(pos)


func _draw_tutorial() -> void:
	var font := ThemeDB.fallback_font
	var mouse := get_global_mouse_position()
	var step: Dictionary = Tutorial.STEPS[tut_step]
	var r := _tutorial_rects()
	var p: Rect2 = r["panel"]
	if step["until"] == "end":
		overlay.draw_rect(Screen.visible_rect(), Color(0, 0, 0, 0.5))
	overlay.draw_rect(Rect2(p.position + Vector2(4, 5), p.size), Color(0, 0, 0, 0.35))
	overlay.draw_rect(p, Color("1f1a15"))
	overlay.draw_rect(p, Color("ffd54a"), false, 2.0)
	overlay.draw_string(font, p.position + Vector2(12, 26), step["title"], HORIZONTAL_ALIGNMENT_LEFT, p.size.x - 80, 17, Color("ffe066"))
	overlay.draw_string(font, p.position + Vector2(p.size.x - 62, 24), "%d / %d" % [tut_step + 1, Tutorial.STEPS.size()], HORIZONTAL_ALIGNMENT_RIGHT, 50, 12, Color(1, 1, 1, 0.45))
	overlay.draw_multiline_string(font, p.position + Vector2(12, 52), step["text"], HORIZONTAL_ALIGNMENT_LEFT, p.size.x - 24, 13, -1, Color(1, 1, 1, 0.9))
	if r.has("next"):
		UI.button(overlay, r["next"], "Suivant", r["next"].has_point(mouse), true, 14)
	elif r.has("skip"):
		overlay.draw_string(font, Vector2(p.end.x - 200, p.end.y - 18), "à toi de jouer…", HORIZONTAL_ALIGNMENT_RIGHT, 188, 12, Color("ffd54a"))
	if r.has("skip"):
		UI.button(overlay, r["skip"], "Passer le tutoriel", r["skip"].has_point(mouse), true, 11)
	if r.has("deck"):
		UI.button(overlay, r["deck"], "Construire mon deck", r["deck"].has_point(mouse), true, 14)
		UI.button(overlay, r["camp"], "Partir en expédition" if Run.tutorial_first_run else "Retour au camp", r["camp"].has_point(mouse), true, 14)


# --- Bilan de fin de niveau --------------------------------------------------

## Reliques jetables : celles qui ont servi dans ce niveau disparaissent de l'inventaire.
func _consume_relics() -> void:
	var gone := used_relics.duplicate()
	if Run.relics_indestructible():
		gone.clear()   # Pacte d'airain : les reliques reviennent toutes dans le sac
	gone.sort()
	gone.reverse()  # la plus loin d'abord pour garder les bons index
	for i in gone:
		if i < Run.relics.size():
			Run.relics.remove_at(i)
	used_relics.clear()
	for t in towers.values():
		if is_instance_valid(t):
			t.relics.clear()


## Rassemble les chiffres du niveau. Le bilan reste affiché jusqu'à ce que le joueur continue.
func _make_summary(treasure_kept: int) -> void:
	var rows := []
	for t in towers.values():
		if is_instance_valid(t):
			rows.append([t.display_name(), t.dealt, t.kills, t.data["color"]])
	rows.sort_custom(func(a, b): return a[1] > b[1])
	var total := 0.0
	for r in rows:
		total += r[1]
	summary = {
		"rows": rows,
		"total": total,
		"kills": level_kills,
		"leaks": leaks,
		"lives_lost": lives_lost,
		"gold_earned": gold_earned,
		"gold_left": gold,
		"treasure": treasure_kept,
		"score": Run.level_score(lives_lost, Run.score - score_start),  # bonus ajoutés par Run.level_won
		"mission": Run.mission,
		"mission_ok": Run.mission_ok,
		"synergies": Jokers.active_synergies(Run.jokers),
		"glyphs": glyphs_found,
		"siege_cards": siege_cards,
		"relics_used": used_relics.map(func(i): return Relics.get_relic(Run.relics[i])["name"]),
	}


func _draw_summary() -> void:
	var font := ThemeDB.fallback_font
	var mouse := get_global_mouse_position()
	var p := _summary_panel()
	overlay.draw_rect(Screen.visible_rect(), Color(0, 0, 0, 0.55))
	overlay.draw_rect(p, Color("221d18"))
	overlay.draw_rect(p, Color("ffd54a"), false, 2.0)
	var title := "Siège tenu !" if siege else "Niveau réussi !"
	overlay.draw_string(font, p.position + Vector2(0, 44), title, HORIZONTAL_ALIGNMENT_CENTER, p.size.x, 28, Color("ffe066"))
	overlay.draw_string(font, p.position + Vector2(0, 72), "%s · %s" % [biome["name"], layout.get("name", "")], HORIZONTAL_ALIGNMENT_CENTER, p.size.x, 14, Color(1, 1, 1, 0.55))

	# Chiffres clés sur une ligne
	var stats := [
		["Ennemis vaincus", str(summary["kills"])],
		["Fuites", "%d (-%d vies)" % [summary["leaks"], summary["lives_lost"]] if summary["leaks"] > 0 else "aucune"],
		["Or gagné", str(summary["gold_earned"])],
		["Trésor gardé", "+%d" % summary["treasure"]],
		["Score", "+%d" % summary["score"]["total"]],
	]
	var w := (p.size.x - 40) / stats.size()
	for i in stats.size():
		var x := p.position.x + 20 + i * w
		overlay.draw_string(font, Vector2(x, p.position.y + 112), stats[i][0], HORIZONTAL_ALIGNMENT_CENTER, w, 12, Color(1, 1, 1, 0.55))
		var col := Color.WHITE
		if i == 1:
			col = Color("6fd36a") if summary["leaks"] == 0 else Color("ff8a6b")
		overlay.draw_string(font, Vector2(x, p.position.y + 136), stats[i][1], HORIZONTAL_ALIGNMENT_CENTER, w, 18, col)

	# Détail du score : la prime à l'efficacité (voir Run.level_score)
	var sc: Dictionary = summary["score"]
	var parts := ["ennemis +%d" % sc["kills"], "niveau +%d" % sc["level"]]
	if sc["malus"] > 0:
		parts.append("vies perdues -%d" % sc["malus"])
	if sc["perfect"] > 0:
		parts.append("sans vie perdue +%d" % sc["perfect"])
	if sc["streak"] > 0:
		parts.append("série de %d +%d" % [sc["streak_count"] + 1, sc["streak"]])
	overlay.draw_string(font, p.position + Vector2(0, 157), "Score : " + "  ·  ".join(parts), HORIZONTAL_ALIGNMENT_CENTER, p.size.x, 12,
		Color("6fd36a") if sc["perfect"] > 0 else Color(1, 1, 1, 0.6))

	# Dégâts par tour
	overlay.draw_string(font, p.position + Vector2(24, 178), "Dégâts par tour", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("ffd59a"))
	var rows: Array = summary["rows"]
	var shown := mini(rows.size(), 9)
	var best: float = rows[0][1] if not rows.is_empty() else 0.0
	for i in shown:
		var r: Array = rows[i]
		var y := p.position.y + 194 + i * 30
		var name_txt: String = r[0]
		if i == 0 and r[1] > 0.0:
			name_txt = "★ " + name_txt
		overlay.draw_rect(Rect2(p.position.x + 24, y + 6, 10, 10), r[3])
		overlay.draw_string(font, Vector2(p.position.x + 42, y + 16), name_txt, HORIZONTAL_ALIGNMENT_LEFT, 220, 13, Color("ffe066") if i == 0 else Color.WHITE)
		var bar_x := p.position.x + 270
		var bar_w := 225.0
		overlay.draw_rect(Rect2(bar_x, y + 4, bar_w, 14), Color(1, 1, 1, 0.06))
		if best > 0.0:
			overlay.draw_rect(Rect2(bar_x, y + 4, bar_w * r[1] / best, 14), Color(r[3], 0.85))
		var pct: float = 100.0 * r[1] / summary["total"] if summary["total"] > 0.0 else 0.0
		var right := "%d  ·  %d %%  ·  %d élim." % [roundi(r[1]), roundi(pct), r[2]]
		if r[1] <= 0.0 and r[2] == 0:
			right = "soutien (cadence)" if r[0].begins_with("Totem") else "n'a pas tiré"
		overlay.draw_string(font, Vector2(bar_x + bar_w + 8, y + 16), right, HORIZONTAL_ALIGNMENT_LEFT, p.end.x - bar_x - bar_w - 16, 12, Color(1, 1, 1, 0.75))
	if rows.is_empty():
		overlay.draw_string(font, p.position + Vector2(0, 220), "Aucune tour n'a tiré.", HORIZONTAL_ALIGNMENT_CENTER, p.size.x, 14, Color(1, 1, 1, 0.5))
	elif rows.size() > shown:
		overlay.draw_string(font, Vector2(p.position.x + 42, p.position.y + 194 + shown * 30 + 14), "+ %d autres tours" % (rows.size() - shown), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.5))

	# Mission et synergies
	var notes := []
	if summary["mission"] != "":
		notes.append("Mission %s : %s" % ["réussie" if summary["mission_ok"] else "ratée", Missions.get_mission(summary["mission"])["desc"]])
	if siege:
		notes.append("Mission spéciale : %s tenues, %d cartes livrées, relique rare garantie" % [_clock(Levels.SIEGE_TIME), summary["siege_cards"]])
	if not summary["relics_used"].is_empty():
		notes.append(("Reliques utilisées (Pacte d'airain : gardées) : " if Run.relics_indestructible() else "Reliques consommées : ") + ", ".join(summary["relics_used"]))
	if summary["glyphs"] > 0:
		notes.append("Glyphes d'éveil ramassés : %d (tu en as %d)" % [summary["glyphs"], Run.glyphs])
	if not summary["synergies"].is_empty():
		notes.append("Synergies : " + ", ".join(summary["synergies"]))
	notes = notes.slice(0, 3)  # place pour 3 lignes au-dessus du bouton
	for i in notes.size():
		overlay.draw_string(font, Vector2(p.position.x, p.position.y + 462 + i * 22), notes[i], HORIZONTAL_ALIGNMENT_CENTER, p.size.x, 13,
			Color("ffcf9f") if i > 0 or summary["mission"] == "" else (Color("6fd36a") if summary["mission_ok"] else Color("ff8a6b")))
	var cont := _summary_continue()
	overlay.draw_string(font, Vector2(p.position.x, cont.position.y - 16), "Espace ou clic pour continuer", HORIZONTAL_ALIGNMENT_CENTER, p.size.x, 11, Color(1, 1, 1, 0.4))
	UI.button(overlay, cont, "Continuer", cont.has_point(mouse))


## Panneau du bilan, centré dans la zone de jeu.
func _summary_panel() -> Rect2:
	return Rect2(((Grid.SCREEN - SUMMARY_SIZE) / 2.0).floor(), SUMMARY_SIZE)


func _summary_continue() -> Rect2:
	return Rect2(_summary_panel().position + Vector2(230, 536), Vector2(200, 44))
