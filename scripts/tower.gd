class_name Tower
extends Node2D
## Une tour posée sur un mur. Son comportement dépend de son type (voir tower_types.gd),
## du biome (tempête, froid), des jokers du joueur et des reliques posées dedans.

var type_id := "arbalete"
var data: Dictionary = {}
var cell: Vector2i
var level: Node            # le niveau (level.gd)
var cooldown := 0.0
var relics: Array[int] = []    # index des reliques de Run.relics posées dans cette tour
var line_dir := Vector2i.RIGHT # direction de tir avec la Lance du Pharaon
var tier := 1                  # niveau de la tour : 1, 2 ou 3
var spec := ""                 # spécialisation choisie au niveau 3 : "a" ou "b"
var form := ""                 # forme éveillée choisie au niveau 4 : "a" ou "b" (voir TowerTypes.AWAKEN)
var freeze_timer := 0.0        # Cœur de l'hiver : temps avant le prochain gel
var spent := 0                 # or dépensé (pose + améliorations) ; une tour posée est définitive
var dealt := 0.0              # dégâts infligés dans ce niveau (bilan)
var kills := 0                 # ennemis achevés dans ce niveau (bilan)
var aim := -PI / 2            # direction de l'arme (dessin), vers le haut au départ
var aim_target := -PI / 2
var jammed := 0.0              # secondes restantes de sabotage (pilleur) ou de gel (Colosse gelé)

# Recul de l'arme au dernier tir (les projectiles sont dans projectiles.gd)
var shot_time := 0.0
const SHOT_DURATION := 0.12

const ECHO_RANGE := 110.0
const CHAIN_RANGE := 130.0
const GLOBAL_RANGE := 2000.0
const PLAGUE_RANGE := 80.0
const ECHO_DAMAGE := 0.6
const FAN_ANGLE := 0.28        # écart entre les boules du Soleil de Râ (radians)


func setup(id: String, lvl: Node, at: Vector2i) -> void:
	type_id = id
	data = TowerTypes.get_type(id)
	level = lvl
	cell = at
	position = Grid.cell_to_world(at)


# --- Niveaux et spécialisations ---------------------------------------------

## Valeur d'une option de la spécialisation choisie, ou default.
func spec_val(key: String, default: Variant = null) -> Variant:
	if spec == "":
		return default
	return data["specs"][spec].get(key, default)


## Valeur d'une option de la forme éveillée, ou default.
func form_val(key: String, default: Variant = null) -> Variant:
	if form == "":
		return default
	return TowerTypes.AWAKEN[type_id][form].get(key, default)


func form_data(which: String) -> Dictionary:
	return TowerTypes.AWAKEN[type_id][which]


## Multiplicateur combiné de la spécialisation et de la forme éveillée.
func mod_x(key: String) -> float:
	return float(spec_val(key, 1.0)) * float(form_val(key, 1.0))


## Nom affiché dans le bilan : type, niveau et spécialisation.
func display_name() -> String:
	if form != "":
		return "%s (%s)" % [form_data(form)["name"], spec_data(spec)["name"]]
	var txt: String = data["name"]
	if tier > 1:
		txt += " niv. %d" % tier
	if spec != "":
		txt += " (%s)" % spec_data(spec)["name"]
	return txt


func spec_data(which: String) -> Dictionary:
	return data["specs"][which]


## Bonus du niveau 2 (et 3) sur les dégâts et les effets.
func tier_power() -> float:
	return TowerTypes.TIER2_POWER if tier >= 2 else 1.0


## Totem de rage : bonus de dégâts donné par les totems voisins spécialisés.
func rage_bonus() -> float:
	var bonus := 0.0
	for t in level.towers.values():
		if t == self or not is_instance_valid(t) or t.data["attack"] != "support":
			continue
		var rage: float = float(t.spec_val("rage", 0.0)) + float(t.form_val("rage", 0.0))
		if rage > 0.0 and global_position.distance_to(t.global_position) <= t.range_px():
			bonus = maxf(bonus, rage)
	return bonus


# --- Reliques ----------------------------------------------------------------

## Nombre de reliques que la tour peut porter : 1, ou 2 avec le joker Écrin double.
## Dans tous les cas, une seule légendaire par tour.
func slot_count() -> int:
	return 2 if Run.has_joker("ecrin") else 1


func relic_ids() -> Array[String]:
	var ids: Array[String] = []
	for i in relics:
		ids.append(Run.relics[i])
	return ids


## Somme d'un bonus en pourcentage sur toutes les reliques de la tour.
func relic_bonus(stat: String) -> float:
	var total := 0.0
	for id in relic_ids():
		total += float(Relics.get_relic(id).get(stat, 0.0))
	return total


## Valeur d'un bonus de légendaire (multiplicateur ou option), ou default si absent.
func legendary(key: String, default: Variant = null) -> Variant:
	for id in relic_ids():
		var r := Relics.get_relic(id)
		if r.has(key):
			return r[key]
	return default


func has_legendary() -> bool:
	for id in relic_ids():
		if Relics.is_legendary(id):
			return true
	return false


func is_line() -> bool:
	return legendary("line", false)


## Longueur de la ligne de tir, en cases : la portée de base de la tour.
func line_cells() -> int:
	return maxi(1, roundi(float(data["range"]) / Grid.CELL))


## Multiplicateur des effets spéciaux (ralentissement, poison, explosion, totem).
func effect_mult() -> float:
	var m := (1.0 + relic_bonus("effect")) * tier_power()
	if Run.has_family("alchimistes", 2):
		m *= 1.0 + Jokers.ALCHIMISTES_EFFECT
	return m


# --- Statistiques ------------------------------------------------------------

func range_px() -> float:
	var fixed: Variant = legendary("fixed_range")
	if fixed != null:
		return fixed
	if form_val("global_range", false):
		return GLOBAL_RANGE
	var r: float = level.tower_range(type_id, cell) * (1.0 + relic_bonus("range"))
	if tier >= 2:
		r *= TowerTypes.TIER2_RANGE
	r *= mod_x("range_x")
	if Run.has_family("batisseurs", 2):
		r *= 1.0 + Jokers.BATISSEURS_RANGE
	if Run.has_duo("forteresse") and level.blocked_neighbors(cell) >= 3:
		r *= Jokers.FORTERESSE_RANGE
	return r * Fossils.range_mult()


## Bonus de cadence que ce Totem donne à ses voisins.
func buff_value() -> float:
	if jammed > 0.0:
		return 0.0
	return float(data.get("buff", 0.0)) * effect_mult() * mod_x("buff_x")


## La tour ne fait plus rien pendant "duration" secondes (pilleur, Colosse gelé).
func jam(duration: float) -> void:
	jammed = maxf(jammed, duration)
	queue_redraw()


func _process(delta: float) -> void:
	shot_time -= delta
	if is_line():
		aim_target = Vector2(line_dir).angle()
	aim = lerp_angle(aim, aim_target, minf(1.0, delta * 14.0))
	if jammed > 0.0:
		jammed -= delta
		queue_redraw()
		return
	if data["attack"] == "support":
		queue_redraw()
		return
	var freeze: Variant = form_val("freeze")
	if freeze != null:
		freeze_timer -= delta
		if freeze_timer <= 0.0 and _freeze(freeze[1]):
			freeze_timer = freeze[0]
	cooldown -= delta * _fire_rate()
	if cooldown <= 0.0 and _attack():
		cooldown = data["delay"]
	queue_redraw()


## Vitesse de tir : froid du biome × reliques × bonus des totems voisins.
func _fire_rate() -> float:
	var rate: float = Run.biome()["tower_cadence"]
	rate *= (1.0 + relic_bonus("rate")) * float(legendary("rate_x", 1.0)) * Profile.rate_mult()
	var bonus := 0.0
	for t in level.towers.values():
		if t == self or not is_instance_valid(t) or t.data["attack"] != "support":
			continue
		if global_position.distance_to(t.global_position) <= t.range_px():
			if Run.has_joker("ancetres"):
				bonus += t.buff_value()
			else:
				bonus = maxf(bonus, t.buff_value())
	rate *= (1.0 + bonus) * (1.0 + pack_bonus()) * mod_x("rate_x")
	rate *= 1.0 + level.card_rate_bonus()  # cartes de bonus (Huile de lampe)
	if Run.has_family("strateges", 2):
		rate *= 1.0 + Jokers.STRATEGES_RATE
	if rivalry():
		rate *= Difficulty.RIVALRY_RATE
	return rate


## Difficulté « Rivalité des ateliers » : trop de tours identiques tirent moins vite.
func rivalry() -> bool:
	if not Difficulty.active("rivalite"):
		return false
	var same := 0
	for t in level.towers.values():
		if is_instance_valid(t) and not t.is_queued_for_deletion() and t.type_id == type_id:
			same += 1
	return same >= Difficulty.RIVALRY_FROM


## Esprit de meute : +10 % de cadence par autre tour du même type, plafonné.
func pack_bonus() -> float:
	if not Run.has_joker("meute"):
		return 0.0
	var same := 0
	for t in level.towers.values():
		if t != self and is_instance_valid(t) and not t.is_queued_for_deletion() and t.type_id == type_id:
			same += 1
	return minf(same * Jokers.MEUTE_PER_TOWER, Jokers.MEUTE_MAX)


func _damage() -> float:
	var dmg: float = data["damage"]
	dmg *= (1.0 + relic_bonus("damage")) * float(legendary("damage_x", 1.0)) * Profile.damage_mult() * Fossils.damage_mult()
	dmg *= tier_power() * mod_x("damage_x") * (1.0 + rage_bonus())
	dmg *= 1.0 + level.card_damage_bonus()  # cartes de bonus (Pierre à aiguiser)
	if Run.has_joker("cul_de_sac") and level.blocked_neighbors(cell) >= 3:
		dmg *= 2.0
	if Run.has_family("batisseurs", 3):
		dmg *= 1.0 + Jokers.BATISSEURS_WALL_DAMAGE * level.blocked_neighbors(cell)
	if Run.has_joker("dernier_carre"):
		dmg *= Jokers.DERNIER_CARRE_DAMAGE
	return dmg


## Multiplicateur de dégâts des reliques (utilisé pour le poison).
func _damage_mult() -> float:
	return (1.0 + relic_bonus("damage")) * float(legendary("damage_x", 1.0)) * Profile.damage_mult() * Fossils.damage_mult() * (1.0 + level.card_damage_bonus()) \
		* (Jokers.DERNIER_CARRE_DAMAGE if Run.has_joker("dernier_carre") else 1.0)


func _poison_dps() -> float:
	return float(data["poison_dps"]) * _damage_mult() * effect_mult() * mod_x("poison_x") * (1.0 + rage_bonus())


func _slow() -> Array:
	var slow: float = data["slow"]
	var slow_time: float = float(data["slow_time"]) * effect_mult()
	if Run.has_joker("givre_eternel"):
		slow = 0.35
		slow_time *= 2.0
	slow = minf(slow, float(spec_val("deep_slow", 1.0)))
	return [slow, slow_time]


func _splash_radius() -> float:
	return float(data["splash_radius"]) * (1.5 if Run.has_joker("artilleur") else 1.0) * effect_mult() * mod_x("radius_x")


# --- Attaque -----------------------------------------------------------------

## Tire si possible. Renvoie true si un tir a eu lieu.
## Les tirs partent en projectiles (voir projectiles.gd) : les dégâts arrivent à l'impact.
func _attack() -> bool:
	if is_line():
		return _attack_line()
	var fx: Projectiles = level.projectiles
	match data["attack"]:
		"single":
			var shots := int(form_val("multishot", 1))
			var targets := _find_targets(shots)
			if targets.is_empty():
				return false
			_show_shot(targets[0])
			var pierce: bool = spec_val("pierce", false) or form_val("pierce", false)
			# Salve (Arbalète jumelle) : chaque carreau fait une part des dégâts, et pas d'Écho,
			# pour que l'Arbalète ne touche jamais plus de 2 ennemis.
			var dmg_x: float = float(form_val("multi_damage", 1.0)) if shots > 1 else 1.0
			for k in targets.size():
				fx.fire(self, targets[k], _projectile_kind(), "single",
						{"first": k == 0 and shots == 1, "pierce": pierce, "length": minf(range_px(), 900.0), "dmg_x": dmg_x})
		"fireball":
			var target := _find_target()
			if target == null:
				return false
			_show_shot(target)
			var n := int(form_val("fan", 1))
			var length: float = GLOBAL_RANGE if form_val("endless", false) else range_px() + Grid.CELL * 0.5
			for k in n:
				var spread := (k - (n - 1) / 2.0) * FAN_ANGLE
				fx.fire(self, target, "boule_feu", "fireball",
						{"pierce": true, "length": length, "spread": spread, "radius": ball_radius()})
		"zap":
			var targets := _find_targets(zap_targets())
			if targets.is_empty():
				return false
			_show_shot(targets[0])
			# L'éclair est instantané : pas de projectile, les dégâts tombent tout de suite.
			var from := position + Vector2(0, -16)
			for e in targets:
				fx.lightning(from, e.position)
				_zap(e)
		"splash":
			var targets := _find_targets(int(form_val("multishot", 1)), data.get("min_range", 0.0))
			if targets.is_empty():
				return false
			_show_shot(targets[0])
			var kind := "meteore" if form_val("hits_air", false) else "obus"
			for t in targets:
				fx.fire(self, t, kind, "splash", {"fire": spec_val("fire") != null})
		"aura":
			# Givre : un éclat de glace vers chaque ennemi à portée
			var hit := false
			for e in level.enemies:
				if _in_range(e):
					fx.fire(self, e, "eclat", "shard")
					hit = true
			if not hit:
				return false
			shot_time = SHOT_DURATION * 2
		"poison":
			var target := _find_target(0.0, true)
			if target == null:
				return false
			_show_shot(target)
			fx.fire(self, target, "fiole", "poison")
	return true


## Genre de projectile des tours à cible unique.
func _projectile_kind() -> String:
	match type_id:
		"baliste":
			return "gros_carreau"
		"carabine":
			return "balle"
	return "carreau"


## Un projectile arrive (appelé par projectiles.gd) : on applique son effet.
func projectile_hit(s: Dictionary) -> void:
	var target = s["target"]
	var alive: bool = target != null and is_instance_valid(target) and not target.dead
	var at: Vector2 = s["at"]
	match s["mode"]:
		"single":
			if alive:
				_hit_single(target, s.get("first", true), s.get("dmg_x", 1.0))
		"echo":
			if alive:
				target.take_damage(s["dmg"], self)
		"splash":
			_explode(at)
		"shard":
			if alive:
				var sl := _slow()
				target.apply_slow(sl[0], sl[1])
				_make_brittle(target, sl[1])
				target.take_damage(_damage(), self)
		"poison":
			if alive:
				_poison(target)
			var cloud: float = spec_val("cloud", 0.0)
			if cloud > 0.0:
				for e in level.enemies:
					if e != target and is_instance_valid(e) and not e.dead and e.position.distance_to(at) <= cloud:
						_poison(e)


## Un carreau qui traverse (Perce-rangs, Fusil du Pharaon) touche un ennemi en route.
func pierce_hit(e: Enemy, s: Dictionary) -> void:
	if s["mode"] == "fireball":
		_burn_hit(e)
	elif e == s["target"]:
		_hit_single(e, s.get("first", true))
	else:
		e.take_damage(_damage(), self)


## Explosion d'un obus au point d'impact.
func _explode(center: Vector2) -> void:
	var fire: Variant = spec_val("fire")
	var air: bool = form_val("hits_air", false)
	for e in level.enemies.duplicate():
		if is_instance_valid(e) and not e.dead and (air or not e.flies()) and e.position.distance_to(center) <= _splash_radius():
			if fire != null:
				e.apply_burn(fire[0] * _damage_mult() * tier_power(), fire[1], self)
			e.take_damage(_damage(), self)


## Un tir sur une cible unique (Arbalète, Baliste, Carabine), avec tous ses effets, à l'impact.
## first : seul le premier tir d'une salve déclenche l'Écho.
func _hit_single(target: Enemy, first: bool, dmg_x := 1.0) -> void:
	var dmg := _damage() * dmg_x
	var harpoon: Variant = spec_val("harpoon")
	if harpoon != null:
		target.apply_slow(harpoon[0], harpoon[1])
	var stun: float = form_val("stun", 0.0)
	if stun > 0.0:
		target.stun(stun)
	if first and Run.has_joker("echo"):
		# Écho : le tir ricoche sur l'ennemi le plus proche
		var second := _closest_other(target)
		if second:
			level.projectiles.fire(self, second, _projectile_kind(), "echo",
					{"from": target.position, "dmg": dmg * (1.0 if Run.has_duo("arsenal") else ECHO_DAMAGE)})
	var chain: Variant = form_val("chain")
	if chain != null:
		# Lance-foudre : rebondit d'ennemi en ennemi
		var hit := [target]
		var from := target
		for k in int(chain[0]):
			var next := _closest_other(from, hit, CHAIN_RANGE)
			if next == null:
				break
			hit.append(next)
			level.projectiles.lightning(from.position, next.position)
			next.take_damage(dmg * float(chain[1]), self)
			from = next
	target.take_damage(dmg * (float(data.get("air_damage", 1.0)) if target.flies() else 1.0), self)
	var execute: float = form_val("execute", 0.0)
	if execute > 0.0 and is_instance_valid(target) and not target.dead and not target.is_boss() \
			and target.hp <= target.max_hp * execute:
		target.take_damage(target.hp + 1.0, self)


## Boule de feu (Fournaise) : dégâts et brûlure sur chaque ennemi traversé.
func _burn_hit(e: Enemy) -> void:
	var burn: Array = data["burn"]
	var mult: float = mod_x("burn_x") * (Jokers.BRAISES_BURN if Run.has_joker("braises") else 1.0)
	var dmg := _damage()
	if Run.has_joker("sublimation") and is_chilled(e):
		# Sublimation (Feu + Glace) : le givre éclate sous la chaleur
		mult *= Jokers.SUBLIMATION_DAMAGE
		dmg *= Jokers.SUBLIMATION_DAMAGE
	e.apply_burn(float(burn[0]) * _damage_mult() * effect_mult() * mult, float(burn[1]), self)
	e.take_damage(dmg, self)


## Largeur de la boule de feu (rayon de contact, en pixels).
func ball_radius() -> float:
	return float(data.get("ball_radius", 20.0)) * mod_x("ball_x")


## Nombre d'ennemis frappés à la fois par la Bobine.
func zap_targets() -> int:
	var n: int = int(form_val("targets", int(data.get("targets", 3)) + int(spec_val("targets_add", 0))))
	if Run.has_joker("surtension"):
		n += Jokers.SURTENSION_TARGETS
	return mini(n, TowerTypes.ZAP_MAX_TARGETS)


## Vrai si l'ennemi est ralenti ou gelé (Bobine, jokers duo Conduction et Sublimation).
static func is_chilled(e: Enemy) -> bool:
	return e.slow_time > 0.0 or e.stun_time > 0.0


## Multiplicateur de la Bobine contre les ennemis ralentis ou gelés.
func chilled_mult() -> float:
	var m: float = float(form_val("slowed_x", spec_val("slowed_x", data.get("slowed_x", 1.0))))
	if Run.has_joker("conduction"):
		m *= Jokers.CONDUCTION_DAMAGE
	return m


## Un éclair de la Bobine touche un ennemi.
func _zap(e: Enemy) -> void:
	var dmg := _damage()
	if is_chilled(e):
		dmg *= chilled_mult()
		var st: float = form_val("freeze_stun", 0.0)
		if st > 0.0:
			e.stun(st)
	if Run.has_joker("electrolyse") and e.is_poisoned():
		# Électrolyse (Poison + Électrique)
		dmg *= Jokers.ELECTROLYSE_DAMAGE
		e.poison_time = maxf(e.poison_time, minf(e.poison_time + Jokers.ELECTROLYSE_EXTEND, Jokers.ELECTROLYSE_MAX))
	if Run.has_joker("plasma"):
		# Plasma (Feu + Électrique) : l'éclair met le feu
		e.apply_burn(Jokers.PLASMA_BURN[0] * _damage_mult() * effect_mult(), Jokers.PLASMA_BURN[1], self)
	e.take_damage(dmg, self)


## Cœur de l'hiver : gèle net tous les ennemis à portée. Renvoie vrai si au moins un est gelé.
func _freeze(duration: float) -> bool:
	var hit := false
	for e in level.enemies:
		if _in_range(e):
			e.stun(duration * effect_mult())
			hit = true
	if hit:
		shot_time = SHOT_DURATION * 4
		level.projectiles.frost_burst(position, range_px())
	return hit


## Givre mordant : les ennemis touchés subissent plus de dégâts de toutes les tours.
func _make_brittle(e: Enemy, duration: float) -> void:
	var b: float = form_val("brittle", 0.0)
	if b > 0.0:
		e.brittle = maxf(e.brittle, b)
		e.brittle_time = maxf(e.brittle_time, duration)


## Peste ancienne : un ennemi empoisonné par cette tour meurt et contamine ses voisins.
func spread_plague(where: Vector2) -> void:
	var n: int = form_val("plague", 0)
	if n <= 0:
		return
	var near := []
	for e in level.enemies:
		if is_instance_valid(e) and not e.dead and e.global_position.distance_to(where) <= PLAGUE_RANGE:
			near.append(e)
	near.sort_custom(func(a, b): return a.global_position.distance_to(where) < b.global_position.distance_to(where))
	for k in mini(n, near.size()):
		_poison(near[k])


## Empoisonne un ennemi (et le rend vulnérable avec la spécialisation Acide).
func _poison(e: Enemy) -> void:
	e.apply_poison(_poison_dps(), data["poison_time"], self)
	if Run.has_duo("cryotoxine"):
		e.apply_slow(Jokers.CRYOTOXINE_SLOW, data["poison_time"])
	var acid: float = maxf(spec_val("acid", 0.0), form_val("acid", 0.0))
	if acid > 0.0:
		e.acid = maxf(e.acid, acid)


## Lance du Pharaon : touche tous les ennemis sur la ligne de tir.
func _attack_line() -> bool:
	var hits := []
	for e in level.enemies:
		if _in_line(e) and _target_allowed(e):
			hits.append(e)
	if hits.is_empty():
		return false
	shot_time = SHOT_DURATION * 1.5
	for e in hits:
		match data["attack"]:
			"aura":
				var s := _slow()
				e.apply_slow(s[0], s[1])
				_make_brittle(e, s[1])
				e.take_damage(_damage(), self)
			"poison":
				_poison(e)
			_:
				e.take_damage(_damage(), self)
	return true


## Vrai si l'ennemi est dans la bande de cases devant la tour.
func _in_line(e: Enemy) -> bool:
	if not is_instance_valid(e) or e.dead:
		return false
	var rel := e.global_position - global_position
	var dir := Vector2(line_dir)
	var along := rel.dot(dir)
	var side := absf(rel.dot(dir.orthogonal()))
	return along >= Grid.CELL * 0.3 and along <= (line_cells() + 0.5) * Grid.CELL and side <= Grid.CELL * 0.5


## Cœur du Colosse gelé : seuls les ennemis ralentis peuvent être visés.
## Tombeau ancien : seuls les ennemis dans la lumière peuvent être visés.
func _target_allowed(e: Enemy) -> bool:
	if e.flies() and data["attack"] == "splash" and not form_val("hits_air", false):
		return false  # les obus ne touchent pas les ennemis volants
	if not level.is_lit(e.global_position):
		return false
	return not legendary("only_slowed", false) or e.slow_time > 0.0


func _in_range(e: Enemy, min_range := 0.0) -> bool:
	if not is_instance_valid(e) or e.dead or not _target_allowed(e):
		return false
	var d := global_position.distance_to(e.global_position)
	return d <= range_px() and d >= min_range


## Vise l'ennemi à portée le plus proche de la sortie.
## Si prefer_healthy est vrai, préfère les ennemis qui ne sont pas encore empoisonnés.
func _find_target(min_range := 0.0, prefer_healthy := false, exclude: Array = []) -> Enemy:
	var best: Enemy = null
	for e in level.enemies:
		if not _in_range(e, min_range) or e in exclude:
			continue
		if best == null:
			best = e
			continue
		if data.get("anti_air", false) and best.flies() != e.flies():
			if e.flies():
				best = e  # Carabine : les volants d'abord
			continue
		if prefer_healthy and best.is_poisoned() != e.is_poisoned():
			if not e.is_poisoned():
				best = e
			continue
		if spec_val("strongest", false):
			if e.hp > best.hp:
				best = e
		elif e.remaining_steps() < best.remaining_steps():
			best = e
	return best


## Jusqu'à n cibles différentes, dans l'ordre de préférence de la tour (salves des formes éveillées).
func _find_targets(n: int, min_range := 0.0) -> Array:
	var list := []
	for k in n:
		var t := _find_target(min_range, false, list)
		if t == null:
			break
		list.append(t)
	return list


## L'ennemi le plus proche d'une cible (pour le rebond de l'Écho et du Lance-foudre).
func _closest_other(target: Enemy, exclude: Array = [], max_d := ECHO_RANGE) -> Enemy:
	var best: Enemy = null
	var best_d := max_d
	for e in level.enemies:
		if e == target or e in exclude or not is_instance_valid(e) or e.dead:
			continue
		var d: float = e.global_position.distance_to(target.global_position)
		if d <= best_d:
			best = e
			best_d = d
	return best


func _show_shot(target: Enemy) -> void:
	shot_time = SHOT_DURATION
	aim_target = (target.global_position - global_position).angle()


func _draw() -> void:
	var color: Color = data["color"]
	var s := Grid.CELL * 0.7
	var dark := color.darkened(0.5)
	if is_line():
		# Bande de tir de la Lance du Pharaon
		var band := _line_rect()
		var flash := shot_time > 0.0
		draw_rect(band, Color(1.0, 0.75, 0.2, 0.45 if flash else 0.14))
		draw_rect(band, Color(1.0, 0.75, 0.2, 0.6), false, 1.5)
	if form != "":
		# Forme éveillée : halo doré qui pulse sous la tour
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 300.0)
		draw_circle(Vector2.ZERO, s * 0.72, Color(1.0, 0.8, 0.3, 0.12 + 0.1 * pulse))
		draw_arc(Vector2.ZERO, s * 0.72, 0.0, TAU, 32, Color(1.0, 0.85, 0.35, 0.55 + 0.35 * pulse), 2.0)
	TowerArt.draw(self, type_id, color, aim, shot_time / SHOT_DURATION if shot_time > 0.0 else 0.0)
	if data["attack"] == "support":
		draw_arc(Vector2.ZERO, range_px(), 0.0, TAU, 48, Color(color, 0.25), 1.5)

	# Niveau de la tour : un chevron doré par niveau au-dessus du premier (l'éveil : un œil)
	if form != "":
		var eye := Vector2(s / 2 - 8, -s / 2 + 5)
		draw_colored_polygon(PackedVector2Array([eye + Vector2(-7, 0), eye + Vector2(0, -4), eye + Vector2(7, 0), eye + Vector2(0, 4)]), Color("ffd54a"))
		draw_circle(eye, 2.0, Color("5a3a10"))
	for k in mini(tier, 3) - 1:
		var x := s / 2 - 6 - k * 9
		draw_colored_polygon(PackedVector2Array([Vector2(x - 4, -s / 2 + 7), Vector2(x, -s / 2 + 2), Vector2(x + 4, -s / 2 + 7)]), Color("ffd54a"))
	if spec != "":
		draw_string(ThemeDB.fallback_font, Vector2(-s / 2 + 2, -s / 2 + 11), spec.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("ffd54a"))

	# Reliques posées : une pierre par relique, de la couleur de sa rareté
	var ids := relic_ids()
	for k in ids.size():
		var p := Vector2(-s / 2 + 5 + k * 9, s / 2 - 4)
		draw_circle(p, 4.5, Color(0, 0, 0, 0.6))
		draw_circle(p, 3.5, Relics.RARITY_COLORS[Relics.get_relic(ids[k])["rarity"]])

	if jammed > 0.0:
		# Tour sabotée ou gelée : voile et compte à rebours
		draw_rect(Rect2(-s / 2, -s / 2, s, s), Color(0.15, 0.1, 0.25, 0.55))
		draw_arc(Vector2.ZERO, s * 0.45, -PI / 2, -PI / 2 + TAU * minf(1.0, jammed / 4.0), 24, Color("c8a6ff"), 3.0)
		return
	if shot_time > SHOT_DURATION and data["attack"] == "aura":
		# Givre : léger souffle froid autour de la tour quand elle lance ses éclats
		draw_arc(Vector2.ZERO, s * 0.6 + (SHOT_DURATION * 2 - shot_time) * 120.0, 0.0, TAU, 24, Color(0.85, 0.97, 1.0, 0.5 * (shot_time / SHOT_DURATION - 1.0)), 2.0)


## Rectangle de la ligne de tir, en coordonnées de la tour.
func _line_rect() -> Rect2:
	var length := line_cells() * Grid.CELL
	var half := Grid.CELL * 0.5
	match line_dir:
		Vector2i.RIGHT:
			return Rect2(half, -half, length, Grid.CELL)
		Vector2i.LEFT:
			return Rect2(-half - length, -half, length, Grid.CELL)
		Vector2i.DOWN:
			return Rect2(-half, half, Grid.CELL, length)
	return Rect2(-half, -half - length, Grid.CELL, length)
