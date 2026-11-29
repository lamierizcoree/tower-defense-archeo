class_name Lighting
extends Node2D
## La lumière du tombeau ancien (voir data/tomb.gd).
##
## Le tombeau est plongé dans le noir. Une case est éclairée si son centre est à portée
## d'une source de lumière : un brasero du plan, le feu du campement (la sortie) ou une
## torche posée sur un mur avec une carte Torche. Les tours ne visent que les ennemis
## qui se trouvent sur une case éclairée (Tower._target_allowed).
##
## Les chauves-souris et le Roi-Momie soufflent les torches : une torche soufflée
## n'éclaire plus pendant quelques secondes, puis se rallume toute seule.
##
## Ce nœud est dessiné par-dessus les murs, les tours et les ennemis (z_index), mais sous
## les tirs, pour que l'obscurité les recouvre.

const DARK := Color(0.02, 0.015, 0.04, 0.74)   # voile sur les cases dans le noir
const LIT_EDGE := 0.28                          # voile au bord de la lumière (0 au centre)
const GLOW := Color(1.0, 0.62, 0.22)

var level: Node2D
var braziers: Array[Vector2i] = []
var torches := {}        # Vector2i (mur) -> {"radius": cases, "snuffed": secondes restantes}
var lit := {}            # Vector2i -> intensité entre 0 (bord) et 1 (centre)
var _dirty := true


func _ready() -> void:
	z_index = 1   # au-dessus des tours (0) et sous les projectiles (2)


## Vrai si ce point (en pixels) est dans la lumière.
func is_lit(pos: Vector2) -> bool:
	if _dirty:
		_recompute()
	return lit.has(Grid.world_to_cell(pos))


func add_torch(cell: Vector2i, radius: float) -> void:
	torches[cell] = {"radius": radius, "snuffed": 0.0}
	_dirty = true


func remove_torch(cell: Vector2i) -> void:
	if torches.erase(cell):
		_dirty = true


## Souffle les torches à moins de "range_px" pixels de ce point, pendant "duration" secondes.
## Renvoie le nombre de torches soufflées. Les braseros et le campement ne s'éteignent pas.
func snuff(where: Vector2, range_px: float, duration: float) -> int:
	var n := 0
	for cell in torches:
		if Grid.cell_to_world(cell).distance_to(where) <= range_px:
			if torches[cell]["snuffed"] <= 0.0:
				n += 1
			torches[cell]["snuffed"] = maxf(torches[cell]["snuffed"], duration)
			_dirty = true
	return n


## Cases qu'une torche posée ici éclairerait (pour l'aperçu avant de la poser).
static func cells_around(center: Vector2i, radius: float) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var r := int(ceil(radius))
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := center + Vector2i(dx, dy)
			if Grid.in_bounds(c) and Vector2(dx, dy).length() <= radius + 0.01:
				result.append(c)
	return result


func _sources() -> Array:
	var list := []   # [case, rayon]
	for b in braziers:
		list.append([b, Tomb.BRAZIER_RADIUS])
	list.append([level.goal, Tomb.CAMP_RADIUS])
	for cell in torches:
		if torches[cell]["snuffed"] <= 0.0:
			list.append([cell, float(torches[cell]["radius"])])
	return list


func _recompute() -> void:
	_dirty = false
	lit.clear()
	for s in _sources():
		var center: Vector2i = s[0]
		var radius: float = s[1]
		for c in cells_around(center, radius):
			var k := 1.0 - Vector2(c - center).length() / maxf(radius, 0.01)
			lit[c] = maxf(float(lit.get(c, 0.0)), clampf(k, 0.0, 1.0))


func _process(delta: float) -> void:
	for cell in torches:
		var t: Dictionary = torches[cell]
		if t["snuffed"] > 0.0:
			t["snuffed"] -= delta
			if t["snuffed"] <= 0.0:
				t["snuffed"] = 0.0
				_dirty = true
	# Chauves-souris : elles éteignent les torches qu'elles frôlent
	for e in level.enemies:
		if is_instance_valid(e) and not e.dead and e.data.get("snuffs", false):
			snuff(e.position, Tomb.BAT_SNUFF_RANGE * Grid.CELL, Tomb.BAT_SNUFF_TIME)
	if _dirty:
		_recompute()
	queue_redraw()


func _draw() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# Le voile : noir hors de la lumière, de plus en plus léger vers le centre des sources
	for x in Grid.COLS:
		for y in Grid.ROWS:
			var cell := Vector2i(x, y)
			var r := Grid.cell_rect(cell)
			if lit.has(cell):
				var k: float = lit[cell]
				draw_rect(r, Color(DARK, LIT_EDGE * (1.0 - k)))
			else:
				draw_rect(r, DARK)
	# Bord de la lumière : un fin liseré doré, pour lire d'un coup d'œil où les tours visent
	for cell in lit:
		for d in Grid.DIRS:
			var n: Vector2i = cell + d
			if Grid.in_bounds(n) and not lit.has(n):
				var r := Grid.cell_rect(cell)
				var a := r.get_center() + Vector2(d) * Grid.CELL * 0.5
				var side := Vector2(d).orthogonal() * Grid.CELL * 0.5
				draw_line(a - side, a + side, Color(1.0, 0.75, 0.35, 0.35), 1.5)
	# Chemin des ennemis : on le devine même dans le noir
	for p in level.path_previews:
		for cell in p:
			if not lit.has(cell):
				draw_circle(Grid.cell_to_world(cell), 3.0, Color(0.85, 0.35, 0.25, 0.35))
	# Halos des flammes (qui vacillent un peu)
	for s in _sources():
		var c := Grid.cell_to_world(s[0])
		var flick := 1.0 + 0.06 * sin(t * 9.0 + s[0].x * 1.7) + 0.04 * sin(t * 23.0 + s[0].y)
		draw_circle(c, Grid.CELL * float(s[1]) * 0.55 * flick, Color(GLOW, 0.07))
		draw_circle(c, Grid.CELL * 0.6 * flick, Color(GLOW, 0.12))
	for b in braziers:
		_draw_brazier(Grid.cell_to_world(b), t)
	for cell in torches:
		_draw_torch(Grid.cell_to_world(cell), t, torches[cell]["snuffed"] > 0.0, cell)
	_draw_campfire(Grid.cell_to_world(level.goal), t)
	_draw_preview()


func _flame(at: Vector2, size: float, t: float, seed: float) -> void:
	var sway := sin(t * 11.0 + seed) * size * 0.18
	var h := size * (1.0 + 0.12 * sin(t * 17.0 + seed * 2.0))
	draw_colored_polygon(PackedVector2Array([at + Vector2(-size * 0.45, 0), at + Vector2(sway, -h), at + Vector2(size * 0.45, 0),
		at + Vector2(0, size * 0.25)]), Color("ff8a2a"))
	draw_colored_polygon(PackedVector2Array([at + Vector2(-size * 0.22, 0), at + Vector2(sway * 0.6, -h * 0.6), at + Vector2(size * 0.22, 0),
		at + Vector2(0, size * 0.12)]), Color("ffe27a"))


## Brasero : une vasque de bronze sur un pied, avec un grand feu.
func _draw_brazier(c: Vector2, t: float) -> void:
	draw_colored_polygon(Art.ellipse(c + Vector2(0, 14), Vector2(14, 5)), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(c + Vector2(-3, 0), Vector2(6, 14)), Color("5a3d22"))
	draw_colored_polygon(PackedVector2Array([c + Vector2(-15, -4), c + Vector2(15, -4), c + Vector2(9, 5), c + Vector2(-9, 5)]), Color("a8742e"))
	draw_line(c + Vector2(-15, -4), c + Vector2(15, -4), Color("e0b060"), 2.0)
	_flame(c + Vector2(0, -4), 16.0, t, c.x)


## Torche fixée sur un mur. Soufflée : un bout noirci qui fume.
func _draw_torch(c: Vector2, t: float, snuffed: bool, cell: Vector2i) -> void:
	var base := c + Vector2(0, 6)
	draw_line(base + Vector2(0, 8), base + Vector2(0, -10), Color("4a2e18"), 5.0)
	draw_rect(Rect2(base + Vector2(-5, -12), Vector2(10, 5)), Color("8a8f96"))
	if snuffed:
		draw_circle(base + Vector2(0, -13), 3.5, Color("2a2420"))
		for i in 3:
			var k := fmod(t * 0.8 + i / 3.0, 1.0)
			draw_circle(base + Vector2(sin(k * 6.0 + cell.x) * 4.0, -16 - k * 22.0), 3.0 + k * 4.0, Color(0.6, 0.6, 0.65, 0.35 * (1.0 - k)))
	else:
		_flame(base + Vector2(0, -12), 12.0, t, float(cell.x * 7 + cell.y))


## Feu du campement des archéologues, sur la sortie.
func _draw_campfire(c: Vector2, t: float) -> void:
	for i in 3:
		var a := PI * 0.15 + i * PI * 0.35
		draw_line(c + Vector2(cos(a), 0.4) * 12.0 + Vector2(0, 10), c + Vector2(-cos(a), -0.2) * 12.0 + Vector2(0, 8), Color("5a3a20"), 4.0)
	_flame(c + Vector2(0, 8), 14.0, t, 3.0)


## Carte Torche choisie : aperçu des cases que la torche éclairerait.
func _draw_preview() -> void:
	var radius: float = level.selected_torch_radius()
	if radius <= 0.0:
		return
	var hover := Grid.world_to_cell(get_global_mouse_position())
	if not Grid.in_bounds(hover):
		return
	for c in cells_around(hover, radius):
		draw_rect(Grid.cell_rect(c).grow(-1), Color(1.0, 0.8, 0.4, 0.13))
	draw_arc(Grid.cell_to_world(hover), (radius + 0.3) * Grid.CELL, 0.0, TAU, 48, Color(1.0, 0.75, 0.3, 0.7), 2.0)
