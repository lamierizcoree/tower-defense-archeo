class_name Projectiles
extends Node2D
## Projectiles des tours et effets d'impact (éclats, étincelles, fumée, flash).
## Tout est géré et dessiné par ce seul nœud, sans nœud par projectile ni par particule,
## pour rester léger sur la version web (iPhone).
##
## Un tir est un dictionnaire : la tour qui tire, sa cible, le genre de projectile et le mode
## (ce qui se passe à l'arrivée). Les dégâts sont appliqués à l'impact, par la tour
## (Tower.projectile_hit), et seulement si elle existe encore.

# Genre de projectile -> vitesse (px/s), et pour les tirs en cloche : hauteur de la courbe
const KINDS := {
	"carreau": {"speed": 760.0},           # Arbalète
	"gros_carreau": {"speed": 620.0},      # Baliste
	"balle": {"speed": 1700.0},            # Carabine
	"obus": {"speed": 330.0, "arc": 70.0, "min_time": 0.45, "max_time": 0.85},     # Mortier
	"meteore": {"speed": 330.0, "arc": 110.0, "min_time": 0.5, "max_time": 0.9},   # Pluie de météores
	"eclat": {"speed": 520.0},             # Givre
	"fiole": {"speed": 360.0, "arc": 38.0, "min_time": 0.3, "max_time": 0.6},      # Alambic
	"boule_feu": {"speed": 430.0},         # Fournaise (traverse toujours)
}

const HIT_RADIUS := 18.0       # distance de contact d'un carreau qui traverse (Perce-rangs, Fusil du Pharaon)
const MAX_SHOTS := 160
const MAX_PARTICLES := 320

# Particules : forme de dessin
enum { DOT, STREAK, PUFF, RING, SHARD, FLASH }

var shots: Array = []
var parts: Array = []
var bolts: Array = []   # arcs électriques du Lance-foudre : {"pts", "t"}
var detail := 1.0       # densité des particules (réduite sur téléphone)


func _ready() -> void:
	z_index = 2   # au-dessus des tours et des ennemis
	if OS.has_feature("web_ios") or OS.has_feature("web_android") or OS.has_feature("mobile"):
		detail = 0.6


# --- Tirs --------------------------------------------------------------------

## Lance un projectile de la tour vers un ennemi. mode : ce que la tour fera à l'impact
## ("single", "splash", "poison", "shard"). extra : options en plus (first, pierce, dmg…).
func fire(tower: Node2D, target: Enemy, kind: String, mode: String, extra := {}) -> void:
	if shots.size() >= MAX_SHOTS:
		# trop de tirs à l'écran : on applique l'effet tout de suite, sans projectile
		var shot := {"tower": tower, "target": target, "kind": kind, "mode": mode, "pos": target.position, "dest": target.position}
		shot.merge(extra)
		_impact(shot)
		return
	var from: Vector2 = extra.get("from", _muzzle(tower, target.position, kind))
	var shot := {
		"tower": tower, "target": target, "kind": kind, "mode": mode,
		"start": from, "pos": from, "prev": from, "dest": target.position, "t": 0.0,
	}
	shot.merge(extra, true)
	var k: Dictionary = KINDS[kind]
	if k.has("arc"):
		var d := from.distance_to(target.position)
		shot["dur"] = clampf(d / float(k["speed"]), float(k["min_time"]), float(k["max_time"]))
	if shot.get("pierce", false):
		# Le carreau part tout droit et traverse tout jusqu'au bout de la portée
		var dir: Vector2 = (target.position - from).normalized().rotated(float(shot.get("spread", 0.0)))
		shot["dir"] = dir
		shot["dest"] = from + dir * float(shot.get("length", 400.0))
		shot["hits"] = {}
	shots.append(shot)
	if kind == "balle":
		_muzzle_flash(from, (target.position - from).angle())


## Point de départ du tir : le bout de l'arme, dans la direction de la cible.
func _muzzle(tower: Node2D, at: Vector2, kind: String) -> Vector2:
	var dir := (at - tower.position).normalized()
	match kind:
		"obus", "meteore":
			return tower.position + Vector2(0, -8) + dir * 10.0
		"boule_feu":
			return tower.position + Vector2(0, -10) + dir * 20.0
		"fiole":
			return tower.position + Vector2(0, -14)
		"eclat":
			return tower.position + Vector2(0, -10) + dir * 8.0
		"balle":
			return tower.position + Vector2(0, -8) + dir * 26.0
	return tower.position + Vector2(0, -6) + dir * 18.0


func _process(delta: float) -> void:
	var i := 0
	while i < shots.size():
		var s: Dictionary = shots[i]
		if _advance(s, delta):
			shots.remove_at(i)
			_impact(s)
		else:
			i += 1
	_update_particles(delta)
	if not shots.is_empty() or not parts.is_empty() or not bolts.is_empty():
		queue_redraw()
	elif get_meta("drawn", false):
		set_meta("drawn", false)
		queue_redraw()  # efface la dernière image


## Fait avancer un tir. Renvoie vrai quand il arrive.
func _advance(s: Dictionary, delta: float) -> bool:
	var target = s["target"]
	var alive: bool = target != null and is_instance_valid(target) and not target.dead
	s["prev"] = s["pos"]
	var k: Dictionary = KINDS[s["kind"]]
	if s.has("dur"):
		# Tir en cloche : la position au sol suit la cible, la hauteur fait une parabole
		if alive:
			s["dest"] = (s["dest"] as Vector2).lerp(target.position, minf(1.0, delta * 6.0))
		s["t"] += delta
		var u: float = minf(1.0, s["t"] / s["dur"])
		s["ground"] = (s["start"] as Vector2).lerp(s["dest"], u)
		s["height"] = float(k["arc"]) * 4.0 * u * (1.0 - u)
		s["pos"] = s["ground"] - Vector2(0, s["height"])
		if s["kind"] == "meteore" and randf() < 0.7 * detail:
			_add(s["pos"], Vector2(randf_range(-15, 15), randf_range(-30, -10)), 0.35, PUFF, 4.0, Color(1.0, 0.55, 0.15, 0.7))
		return u >= 1.0
	if s.get("pierce", false):
		var step: float = float(k["speed"]) * delta
		var dest: Vector2 = s["dest"]
		var arrived: bool = (s["pos"] as Vector2).distance_to(dest) <= step
		s["pos"] = dest if arrived else (s["pos"] as Vector2) + (s["dir"] as Vector2) * step
		_pierce_hits(s)
		if s["kind"] == "boule_feu" and randf() < 0.8 * detail:
			# traînée de flammes et de braises
			_add(s["pos"] + Vector2(randf_range(-5, 5), randf_range(-5, 5)), -(s["dir"] as Vector2) * randf_range(20, 60) + Vector2(0, -20),
					randf_range(0.25, 0.45), PUFF, randf_range(4.0, 7.0), Color(1.0, randf_range(0.35, 0.65), 0.1, 0.65))
		if arrived and s["kind"] == "boule_feu":
			_hit_fx("boule_feu", s["pos"], (s["dir"] as Vector2).angle(), true, s)
		return arrived
	# Tir direct, guidé vers la cible tant qu'elle vit
	if alive:
		s["dest"] = target.position
	var to: Vector2 = s["dest"] - s["pos"]
	var move: float = float(k["speed"]) * delta
	if to.length() <= move:
		s["pos"] = s["dest"]
		return true
	s["pos"] = (s["pos"] as Vector2) + to.normalized() * move
	return false


## Carreau qui traverse : touche chaque ennemi croisé une seule fois.
func _pierce_hits(s: Dictionary) -> void:
	var level := get_parent()
	var hits: Dictionary = s["hits"]
	for e in level.enemies.duplicate():
		if not is_instance_valid(e) or e.dead or hits.has(e.get_instance_id()):
			continue
		if Geometry2D.get_closest_point_to_segment(e.position, s["prev"], s["pos"]).distance_to(e.position) <= float(s.get("radius", HIT_RADIUS)):
			hits[e.get_instance_id()] = true
			var tower = s["tower"]
			if tower != null and is_instance_valid(tower):
				tower.pierce_hit(e, s)
			_hit_fx(s["kind"], e.position, (s["dir"] as Vector2).angle(), false)


## Arrivée d'un tir : la tour applique l'effet, puis on dessine l'impact.
func _impact(s: Dictionary) -> void:
	var tower = s["tower"]
	var at: Vector2 = s["pos"] if not s.has("ground") else s["ground"]
	s["at"] = at
	if not s.get("pierce", false) and tower != null and is_instance_valid(tower):
		tower.projectile_hit(s)
	var angle := ((s["dest"] as Vector2) - (s.get("start", at) as Vector2)).angle()
	if s.get("pierce", false):
		return  # les impacts ont été dessinés en route
	var target = s["target"]
	var hit: bool = target != null and is_instance_valid(target)
	_hit_fx(s["kind"], at, angle, not hit, s)


# --- Effets d'impact ---------------------------------------------------------

func _hit_fx(kind: String, at: Vector2, angle: float, missed: bool, s := {}) -> void:
	match kind:
		"carreau":
			_flash(at, 7.0, Color(1, 0.95, 0.8))
			_burst(at, angle + PI, 4, 60.0, 140.0, 0.25, STREAK, 5.0, Color("c89b62"), 0.9)   # échardes
			if missed:
				_dust(at, 2)
		"gros_carreau":
			_flash(at, 11.0, Color(1, 0.95, 0.85))
			_burst(at, angle + PI, 7, 70.0, 180.0, 0.32, STREAK, 7.0, Color("a5733f"), 1.0)
			_burst(at, angle + PI, 3, 30.0, 90.0, 0.35, SHARD, 3.0, Color("c9ced4"), 1.0)  # bouts de fer
			_ring(at, 18.0, 0.22, Color(1, 1, 1, 0.5))
			_dust(at, 3)
		"balle":
			_flash(at, 9.0, Color(1, 0.9, 0.55))
			_burst(at, angle + PI, 7, 120.0, 260.0, 0.18, STREAK, 6.0, Color("ffd36b"), 1.3)  # étincelles
			_dust(at, 2)
		"obus", "meteore":
			var r := 60.0
			var tower = s.get("tower")
			if tower != null and is_instance_valid(tower):
				r = tower._splash_radius()
			var fire: bool = kind == "meteore" or s.get("fire", false)
			_flash(at, r * 0.55, Color(1.0, 0.85, 0.45))
			_ring(at, r, 0.35, Color(1.0, 0.75, 0.35, 0.7))
			_burst(at, 0.0, 10, 80.0, 220.0, 0.4, STREAK, 6.0, Color("ffb347"), TAU)       # gerbe de feu
			_burst(at, 0.0, 7, 60.0, 170.0, 0.55, SHARD, 3.5, Color("6b5640"), TAU)       # cailloux
			_smoke(at, r * 0.4, 5, Color(0.42, 0.38, 0.34, 0.55))
			if fire:
				_burst(at, -PI / 2, 8, 20.0, 70.0, 0.9, DOT, 2.5, Color("ff7a2a"), 2.0)  # braises
		"boule_feu":
			if missed:
				# la boule s'éteint au bout de sa course
				_flash(at, 14.0, Color(1.0, 0.7, 0.3))
				_burst(at, -PI / 2, 8, 20.0, 80.0, 0.6, DOT, 2.5, Color("ff7a2a"), 2.4)
				_smoke(at, 8.0, 3, Color(0.35, 0.3, 0.28, 0.5))
			else:
				_flash(at, 10.0, Color(1.0, 0.8, 0.4))
				_burst(at, angle, 6, 50.0, 150.0, 0.3, STREAK, 5.0, Color("ffb347"), 1.4)
		"eclat":
			_flash(at, 6.0, Color(0.9, 0.98, 1.0))
			_burst(at, angle + PI, 5, 40.0, 120.0, 0.3, SHARD, 2.5, Color("d8f4ff"), 1.6)
			_add(at, Vector2.ZERO, 0.35, PUFF, 7.0, Color(0.85, 0.96, 1.0, 0.5))
		"fiole":
			var cloud := 0.0
			var tower = s.get("tower")
			if tower != null and is_instance_valid(tower):
				cloud = float(tower.spec_val("cloud", 0.0))
			_burst(at, 0.0, 5, 50.0, 140.0, 0.3, SHARD, 2.5, Color(0.85, 1.0, 0.9, 0.9), TAU)   # verre brisé
			_burst(at, -PI / 2, 8, 40.0, 130.0, 0.45, DOT, 2.5, Color("8fd14f"), 2.6)            # gouttes
			_smoke(at, maxf(10.0, cloud * 0.5), 3 if cloud <= 0.0 else 6, Color(0.45, 0.8, 0.3, 0.45))
			_flash(at, 8.0, Color(0.75, 1.0, 0.55))


## Petit éclair blanc au point d'impact.
func _flash(at: Vector2, size: float, color: Color) -> void:
	_add(at, Vector2.ZERO, 0.12, FLASH, size, color, true)


## Cercle qui s'agrandit (onde de choc).
func _ring(at: Vector2, size: float, life: float, color: Color) -> void:
	_add(at, Vector2.ZERO, life, RING, size, color, true)


## Gerbe de particules autour de angle (spread = largeur du cône en radians).
func _burst(at: Vector2, angle: float, n: int, vmin: float, vmax: float, life: float, shape: int, size: float, color: Color, spread: float) -> void:
	for k in maxi(1, roundi(n * detail)):
		var a := angle + randf_range(-spread / 2.0, spread / 2.0)
		_add(at, Vector2.from_angle(a) * randf_range(vmin, vmax), life * randf_range(0.7, 1.2), shape, size * randf_range(0.7, 1.2), color)


## Volutes de fumée qui montent et grossissent.
func _smoke(at: Vector2, spread: float, n: int, color: Color) -> void:
	for k in maxi(1, roundi(n * detail)):
		var off := Vector2.from_angle(randf() * TAU) * randf() * spread
		_add(at + off, Vector2(randf_range(-10, 10), randf_range(-28, -8)), randf_range(0.5, 0.9), PUFF, randf_range(7.0, 12.0), color)


## Poussière soulevée au sol (tir qui rate ou gros impact).
func _dust(at: Vector2, n: int) -> void:
	_smoke(at, 6.0, n, Color(0.75, 0.68, 0.55, 0.4))


func _muzzle_flash(at: Vector2, angle: float) -> void:
	_add(at, Vector2.ZERO, 0.08, FLASH, 10.0, Color(1.0, 0.85, 0.4), true)
	_burst(at, angle, 3, 60.0, 120.0, 0.12, STREAK, 5.0, Color("ffe08a"), 0.5)
	_add(at, Vector2.from_angle(angle) * 20.0 + Vector2(0, -15), 0.5, PUFF, 6.0, Color(0.8, 0.8, 0.78, 0.4))


## Effets en dehors des tirs : gel du Cœur de l'hiver, onde du Givre.
func frost_burst(at: Vector2, radius: float) -> void:
	_ring(at, radius, 0.45, Color(0.85, 0.97, 1.0, 0.8))
	_burst(at, 0.0, 14, radius * 0.8, radius * 1.6, 0.5, SHARD, 3.0, Color("e6f8ff"), TAU)


## Arc électrique entre deux points (rebonds du Lance-foudre).
func lightning(a: Vector2, b: Vector2) -> void:
	var pts := PackedVector2Array([a])
	var n := 6
	var side := (b - a).orthogonal().normalized()
	for k in range(1, n):
		pts.append(a.lerp(b, float(k) / n) + side * randf_range(-9.0, 9.0))
	pts.append(b)
	bolts.append({"pts": pts, "t": 0.18})
	_flash(b, 8.0, Color(0.8, 0.92, 1.0))
	_burst(b, 0.0, 4, 60.0, 140.0, 0.15, STREAK, 4.0, Color("bfe6ff"), TAU)


func _add(p: Vector2, v: Vector2, life: float, shape: int, size: float, color: Color, force := false) -> void:
	if parts.size() >= MAX_PARTICLES * detail and not force:
		return
	parts.append({"p": p, "v": v, "life": life, "max": life, "shape": shape, "size": size, "color": color, "rot": randf() * TAU})


func _update_particles(delta: float) -> void:
	var i := 0
	while i < parts.size():
		var q: Dictionary = parts[i]
		q["life"] -= delta
		if q["life"] <= 0.0:
			parts.remove_at(i)
			continue
		q["p"] += q["v"] * delta
		match q["shape"]:
			STREAK, DOT:
				q["v"] *= maxf(0.0, 1.0 - 5.0 * delta)   # freinées par l'air
			SHARD:
				q["v"] = q["v"] * maxf(0.0, 1.0 - 3.0 * delta) + Vector2(0, 260.0 * delta)  # retombent
				q["rot"] += delta * 9.0
			PUFF:
				q["v"] *= maxf(0.0, 1.0 - 1.5 * delta)
		i += 1
	i = 0
	while i < bolts.size():
		bolts[i]["t"] -= delta
		if bolts[i]["t"] <= 0.0:
			bolts.remove_at(i)
		else:
			i += 1


# --- Dessin ------------------------------------------------------------------

func _draw() -> void:
	set_meta("drawn", true)
	for q in parts:
		_draw_particle(q)
	for b in bolts:
		var a: float = b["t"] / 0.18
		draw_polyline(b["pts"], Color(0.6, 0.85, 1.0, 0.5 * a), 5.0)
		draw_polyline(b["pts"], Color(1, 1, 1, a), 2.0)
	for s in shots:
		_draw_shot(s)


func _draw_particle(q: Dictionary) -> void:
	var u: float = q["life"] / q["max"]   # 1 au début, 0 à la fin
	var c: Color = q["color"]
	var p: Vector2 = q["p"]
	var size: float = q["size"]
	match q["shape"]:
		DOT:
			draw_circle(p, size * (0.5 + 0.5 * u), Color(c, c.a * u))
		STREAK:
			var v: Vector2 = q["v"]
			var len := minf(size * 2.0, v.length() * 0.05 + 1.0)
			draw_line(p - v.normalized() * len, p, Color(c, c.a * u), 1.6)
		PUFF:
			draw_circle(p, size * (1.6 - 0.6 * u), Color(c, c.a * u))
		RING:
			var r := size * (1.0 - u * u * 0.7)
			draw_arc(p, r, 0.0, TAU, 28, Color(c, c.a * u), 2.0 + 3.0 * u)
		SHARD:
			var d := Vector2.from_angle(q["rot"]) * size
			var o := d.orthogonal() * 0.45
			draw_colored_polygon(PackedVector2Array([p + d, p + o, p - d, p - o]), Color(c, c.a * minf(1.0, u * 2.0)))
		FLASH:
			draw_circle(p, size * (1.4 - 0.4 * u), Color(c, 0.35 * u))
			draw_circle(p, size * 0.6 * u, Color(1, 1, 1, 0.9 * u))


func _draw_shot(s: Dictionary) -> void:
	var p: Vector2 = s["pos"]
	var kind: String = s["kind"]
	var dir: Vector2
	if s.has("dur"):
		# direction réelle de la courbe (pour l'obus et la fiole qui tournoie)
		dir = (p - (s["prev"] as Vector2))
		if dir.length() < 0.01:
			dir = (s["dest"] as Vector2) - (s["start"] as Vector2)
		dir = dir.normalized()
		var h: float = s.get("height", 0.0)
		var sh: float = clampf(1.0 - h / 160.0, 0.4, 1.0)
		draw_set_transform(s.get("ground", p), 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, 7.0 * sh, Color(0, 0, 0, 0.25 * sh))   # ombre au sol
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		dir = s.get("dir", ((s["dest"] as Vector2) - p).normalized())
		if dir.length() < 0.01:
			dir = Vector2.RIGHT
	var side := dir.orthogonal()
	match kind:
		"carreau", "gros_carreau":
			var big := kind == "gros_carreau"
			var length := 26.0 if big else 17.0
			var w := 3.0 if big else 2.0
			var tail := p - dir * length
			# traînée d'air
			draw_line(tail - dir * length * 0.8, tail, Color(1, 1, 1, 0.18), w)
			draw_line(tail, p - dir * 3.0, Color("6b4423"), w)        # hampe en bois
			var head := 7.0 if big else 5.5
			draw_colored_polygon(PackedVector2Array([p + dir * 2.0, p - dir * head + side * head * 0.55, p - dir * head - side * head * 0.55]), Color("cfd5dc"))   # pointe en fer
			var f := 5.0 if big else 3.8
			draw_colored_polygon(PackedVector2Array([tail + dir * f, tail + side * f * 0.8, tail]), Color("e8e2cf"))   # empennage
			draw_colored_polygon(PackedVector2Array([tail + dir * f, tail - side * f * 0.8, tail]), Color("d8cfb6"))
		"boule_feu":
			var r: float = clampf(float(s.get("radius", 20.0)) * 0.5, 7.0, 18.0)
			var flick := 1.0 + 0.12 * sin(s["t"] * 40.0 + p.x)
			s["t"] = float(s["t"]) + get_process_delta_time()
			draw_line(p - dir * r * 2.6, p, Color(1.0, 0.45, 0.1, 0.35), r * 1.4)       # flammes en traîne
			draw_circle(p, r * 1.35 * flick, Color(1.0, 0.45, 0.1, 0.35))                # halo
			draw_circle(p, r * flick, Color("ff7a1f"))
			draw_circle(p + dir * r * 0.15, r * 0.62, Color("ffc24a"))
			draw_circle(p + dir * r * 0.25, r * 0.3, Color("fff4c2"))
		"balle":
			draw_line(p - dir * 26.0, p, Color(1.0, 0.85, 0.45, 0.35), 2.0)   # traçante
			draw_line(p - dir * 9.0, p, Color(1.0, 0.95, 0.75, 0.9), 2.0)
			draw_circle(p, 2.2, Color("e0b060"))
		"obus":
			draw_circle(p, 7.5, Color("2f2b28"))
			draw_circle(p + Vector2(-2.2, -2.2), 2.6, Color(1, 1, 1, 0.35))
			draw_circle(p - dir * 7.5, 3.0, Color(1.0, 0.7, 0.3, 0.85))   # mèche
		"meteore":
			draw_line(p - dir * 20.0, p, Color(1.0, 0.55, 0.15, 0.5), 8.0)
			draw_circle(p, 7.5, Color("ff8a2a"))
			draw_circle(p, 4.5, Color("ffe08a"))
		"eclat":
			var tip := p + dir * 6.0
			draw_line(p - dir * 16.0, p, Color(0.85, 0.97, 1.0, 0.3), 3.5)
			draw_colored_polygon(PackedVector2Array([tip, p + side * 3.2, p - dir * 8.0, p - side * 3.2]), Color("dff6ff"))
			draw_line(p - dir * 5.0, tip, Color(1, 1, 1, 0.9), 1.0)
		"fiole":
			var spin: float = s["t"] * 14.0
			draw_set_transform(p, spin, Vector2(1.3, 1.3))
			draw_circle(Vector2(0, 2), 5.0, Color(0.75, 0.95, 0.85, 0.9))    # verre
			draw_circle(Vector2(0, 2.5), 3.6, Color("7cc843"))                # poison
			draw_rect(Rect2(-1.8, -6.5, 3.6, 4.5), Color(0.75, 0.95, 0.85, 0.9))   # goulot
			draw_rect(Rect2(-2.2, -8.0, 4.4, 2.0), Color("8a5a2b"))           # bouchon
			draw_circle(Vector2(-1.6, 0.6), 1.2, Color(1, 1, 1, 0.7))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Vide tout (fin de niveau).
func clear() -> void:
	shots.clear()
	parts.clear()
	bolts.clear()
	queue_redraw()
