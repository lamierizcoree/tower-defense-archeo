class_name Art
extends RefCounted
## Dessins détaillés partagés : murs en pierre taillée et petits outils de dessin.
## Tout est dessiné par code (pas d'images) : ombres, faces éclairées et faces à l'ombre
## donnent du relief avec une lumière qui vient d'en haut à gauche.

const BRICK_H := 8.0      # hauteur d'une rangée de pierres
const BRICK_W := 16.0     # largeur d'une pierre
const WALL_FRONT := 9.0   # hauteur de la face avant visible d'un mur
const SHADOW := Color(0, 0, 0, 0.22)
const WALL_TEXTURES := {
	"desert": preload("res://art/sprites/mur_desert.png"),
	"glace": preload("res://art/sprites/mur_glace.png"),
	"tombeau": preload("res://art/sprites/mur_tombeau.png"),
}
## Entrée des ennemis (terriers dans le désert, grotte de glace) et campement à défendre.
const SPAWN_TEXTURES := {
	"desert": preload("res://art/sprites/terrier.png"),
	"glace": preload("res://art/sprites/grotte_glace.png"),
}
const CAMP_TEXTURES := {
	"desert": preload("res://art/sprites/campement_desert.png"),
	"glace": preload("res://art/sprites/campement_glace.png"),
}
const LANDMARK_SIZE := 64.0   # un peu plus grand qu'une case, pour qu'on les repère tout de suite

## Couleurs des murs selon le biome.
const WALL_PALETTES := {
	"desert": {"top": Color("c9a56b"), "mortar": Color("86683f"), "front": Color("94713f"),
		"edge": Color("e6c98e"), "base": Color("5e4528")},
	"glace": {"top": Color("98a6b3"), "mortar": Color("56636f"), "front": Color("66737f"),
		"edge": Color("c9d6e0"), "base": Color("3b4550"), "snow": Color("f4f8fb")},
	"tombeau": {"top": Color("a08a68"), "mortar": Color("5e4c36"), "front": Color("6e5a42"),
		"edge": Color("c8b08a"), "base": Color("3a2e22")},
}


## Petit hasard stable pour une position (même résultat à chaque image).
static func hash01(a: int, b: int, c := 0) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFF) / 65535.0


## Polygone d'une ellipse (pour les ombres et les socles vus en perspective).
static func ellipse(center: Vector2, radius: Vector2, points := 20) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in points:
		var a := TAU * i / points
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	return pts


## Ombres de tous les murs (à dessiner avant les murs eux-mêmes).
static func draw_wall_shadows(canvas: CanvasItem, walls: Dictionary) -> void:
	for cell in walls:
		var r := Grid.cell_rect(cell)
		var right := not walls.has(cell + Vector2i(1, 0))
		var below := not walls.has(cell + Vector2i(0, 1))
		var above := walls.has(cell + Vector2i(0, -1))
		var left := walls.has(cell + Vector2i(-1, 0))
		# les ombres se prolongent d'une case à l'autre, sans trou
		if right:
			var y0 := r.position.y + (0.0 if above else 6.0)
			canvas.draw_rect(Rect2(r.end.x - 2, y0, 6, r.end.y - y0 + (0.0 if below else 4.0)), SHADOW)
		if below:
			var x0 := r.position.x + (0.0 if left else 5.0)
			canvas.draw_rect(Rect2(x0, r.end.y - 1, r.end.x - x0 - (2.0 if right else 0.0), 5), SHADOW)


## Un mur : un bloc de pierres taillées qui se raccorde à ses voisins.
static func draw_wall(canvas: CanvasItem, cell: Vector2i, walls: Dictionary, biome_id: String, sealed: bool) -> void:
	var pal: Dictionary = WALL_PALETTES.get(biome_id, WALL_PALETTES["desert"])
	var r := Grid.cell_rect(cell)
	var n := walls.has(cell + Vector2i(0, -1))
	var s := walls.has(cell + Vector2i(0, 1))
	var w := walls.has(cell + Vector2i(-1, 0))
	var e := walls.has(cell + Vector2i(1, 0))
	var left := r.position.x + (0.0 if w else 3.0)
	var right := r.end.x - (0.0 if e else 3.0)
	var top := r.position.y + (0.0 if n else 2.0)
	var bottom := r.end.y - (0.0 if s else 2.0)
	var face_bottom := bottom if s else bottom - WALL_FRONT

	# Dessus : sprite de pierres taillées (art/sources/mur_*.svg), rendu en 2x.
	# Le motif se raccorde d'une case à l'autre, donc on découpe juste la partie visible.
	var face := Rect2(left, top, right - left, face_bottom - top)
	var tex: Texture2D = WALL_TEXTURES.get(biome_id, WALL_TEXTURES["desert"])
	canvas.draw_texture_rect_region(tex, face, Rect2((face.position - r.position) * 2.0, face.size * 2.0))

	# Neige sur les murs de glace
	if pal.has("snow") and not n:
		var snow: Color = pal["snow"]
		canvas.draw_rect(Rect2(left, top, right - left, 4), snow)
		for i in 3:
			var x := left + 4 + hash01(cell.x, cell.y, i) * (right - left - 12)
			canvas.draw_circle(Vector2(x, top + 4), 3.0 + hash01(cell.y, cell.x, i) * 2.0, snow)

	# Bords éclairés (haut, gauche) et à l'ombre (droite)
	if not n:
		canvas.draw_line(Vector2(left, top + 0.5), Vector2(right, top + 0.5), pal["edge"], 1.5)
	if not w:
		canvas.draw_line(Vector2(left + 0.5, top), Vector2(left + 0.5, face_bottom), Color(pal["edge"], 0.7), 1.0)
	if not e:
		canvas.draw_line(Vector2(right - 0.5, top), Vector2(right - 0.5, bottom), Color(0, 0, 0, 0.25), 1.5)

	# Face avant : la hauteur du mur, plus sombre
	if not s:
		var front := Rect2(left, face_bottom, right - left, WALL_FRONT)
		canvas.draw_rect(front, pal["front"])
		var row := int(floor((face_bottom - Grid.OFFSET.y) / BRICK_H))
		var shift := (BRICK_W / 2.0) if row % 2 != 0 else 0.0
		var k0 := int(ceil((left - shift) / BRICK_W))
		var x := shift + k0 * BRICK_W
		while x < right:
			canvas.draw_line(Vector2(x, face_bottom), Vector2(x, front.end.y), Color(pal["mortar"], 0.9), 1.0)
			x += BRICK_W
		canvas.draw_line(Vector2(left, face_bottom + 0.5), Vector2(right, face_bottom + 0.5), Color(pal["edge"], 0.35), 1.0)
		canvas.draw_line(Vector2(left, front.end.y - 0.5), Vector2(right, front.end.y - 0.5), pal["base"], 1.5)

	if sealed:
		# Rune du sceau gravée dans la pierre, qui luit doucement
		var c := Vector2((left + right) / 2.0, (top + face_bottom) / 2.0)
		var q := Grid.CELL * 0.2
		var glow := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 400.0 + cell.x)
		var pts := PackedVector2Array([c + Vector2(0, -q), c + Vector2(q, 0), c + Vector2(0, q), c + Vector2(-q, 0), c + Vector2(0, -q)])
		canvas.draw_polyline(pts, Color(0.6, 0.8, 1.0, glow), 2.0)
		canvas.draw_circle(c, 2.5, Color(0.8, 0.9, 1.0, glow))


## Rectangle d'un repère (entrée, campement) : centré sur sa case, mais gardé dans la grille
## pour ne pas déborder sous la barre d'infos ou la main de cartes.
static func landmark_rect(cell: Vector2i) -> Rect2:
	var size := Vector2(LANDMARK_SIZE, LANDMARK_SIZE)
	var pos := Grid.cell_to_world(cell) - size / 2.0
	var area := Rect2(Grid.OFFSET, Vector2(Grid.COLS, Grid.ROWS) * Grid.CELL)
	pos.x = clampf(pos.x, area.position.x, area.end.x - size.x)
	pos.y = clampf(pos.y, area.position.y, area.end.y - size.y)
	return Rect2(pos, size)


## L'entrée des ennemis. Pendant une vague, des yeux luisent au fond du trou.
static func draw_spawn(canvas: CanvasItem, cell: Vector2i, biome_id: String, awake: bool) -> void:
	var k := LANDMARK_SIZE / 64.0
	var tex: Texture2D = SPAWN_TEXTURES.get(biome_id, SPAWN_TEXTURES["desert"])
	var r := landmark_rect(cell)
	canvas.draw_texture_rect(tex, r, false)
	if not awake:
		return
	var t := Time.get_ticks_msec() / 1000.0
	# clignement : les yeux se ferment un court instant de temps en temps
	var blink := fmod(t + cell.x * 0.7 + cell.y * 0.3, 3.2) < 0.15
	if blink:
		return
	var eye := Color("ffcf3a") if biome_id == "desert" else Color("8ff0ff")
	var hole := Vector2(30, 37) if biome_id == "desert" else Vector2(32, 44)
	var at := r.position + hole * k + Vector2(sin(t * 0.9 + cell.y) * 2.0, 0)
	for side in [-1.0, 1.0]:
		var p: Vector2 = at + Vector2(side * 3.2, 0)
		canvas.draw_circle(p, 3.2, Color(eye, 0.25))
		canvas.draw_circle(p, 1.5, eye)


## Le campement des archéologues : tente, caisses et un petit feu qui crépite.
## danger (0 à 1) : le feu rougeoie quand il reste peu de vies.
static func draw_camp(canvas: CanvasItem, cell: Vector2i, biome_id: String, danger: float) -> void:
	var k := LANDMARK_SIZE / 64.0
	var tex: Texture2D = CAMP_TEXTURES.get(biome_id, CAMP_TEXTURES["desert"])
	var r := landmark_rect(cell)
	canvas.draw_texture_rect(tex, r, false)
	var t := Time.get_ticks_msec() / 1000.0
	var fire := r.position + Vector2(33, 53) * k
	var flick := 0.8 + 0.2 * sin(t * 11.0) * sin(t * 7.3 + 1.0)
	canvas.draw_circle(fire, 9.0 * flick, Color(1.0, 0.55 - 0.3 * danger, 0.15, 0.18))
	var h := 9.0 * flick
	canvas.draw_colored_polygon(PackedVector2Array([fire + Vector2(-4, 0), fire + Vector2(-1.5, -h * 0.6),
		fire + Vector2(0.5 * sin(t * 9.0), -h), fire + Vector2(2, -h * 0.55), fire + Vector2(4, 0)]), Color("f08a24"))
	canvas.draw_colored_polygon(PackedVector2Array([fire + Vector2(-2, 0), fire + Vector2(0, -h * 0.6), fire + Vector2(2, 0)]), Color("ffe27a"))
