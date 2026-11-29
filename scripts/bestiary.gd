class_name Bestiary
extends RefCounted
## La fiche d'un ennemi : image, nom, biomes, chiffres, quelques mots sur la créature et sa
## capacité spéciale. Elle s'ouvre en grand :
## - pendant un niveau, la première fois qu'on rencontre un ennemi (le jeu est en pause, voir
##   level.gd ; plusieurs nouveaux ennemis d'un coup = plusieurs fiches à la suite) ;
## - dans le carnet, onglet Bestiaire, en touchant un ennemi déjà rencontré.
## Les ennemis rencontrés sont gardés d'une partie à l'autre (Profile.enemies_seen).
## Grands caractères : la fiche doit rester lisible sur un téléphone en paysage.

const SIZE := Vector2(700, 480)
const ART := 190.0          # taille de l'image de l'ennemi
const BTN := Vector2(170, 46)
const GOLD := Color("ffe066")
const BIOME_NAMES := {"desert": "Désert", "glace": "Glace", "tombeau": "Tombeau ancien"}


## Agrandissement de la fiche : 1 sur un écran de PC ; sur un petit écran (téléphone), la fiche
## grandit pour que le texte reste lisible, sans sortir de l'écran.
static func scale() -> float:
	var fit := minf(Grid.SCREEN.x * 0.94 / SIZE.x, Grid.SCREEN.y * 0.94 / SIZE.y)
	# taille réelle d'un pixel de la zone, en points de l'écran (un iPhone en paysage : ~0,6)
	var win := Vector2(DisplayServer.window_get_size()) / maxf(DisplayServer.screen_get_scale(), 1.0)
	var pts := minf(win.x / Grid.SCREEN.x, win.y / Grid.SCREEN.y)
	return clampf(0.8 / maxf(pts, 0.01), 1.0, maxf(fit, 1.0))


## Cadre de la fiche, centré dans la zone de l'écran (coordonnées de l'écran).
static func panel_rect() -> Rect2:
	var sz := SIZE * scale()
	return Rect2((Grid.SCREEN - sz) / 2.0, sz)


## Bouton pour fermer la fiche (ou passer à la suivante), en coordonnées de l'écran.
static func button_rect() -> Rect2:
	var k := scale()
	var r := _local_button()
	return Rect2(Grid.SCREEN / 2.0 + r.position * k, r.size * k)


## Le bouton dans la fiche dessinée autour de (0, 0), avant agrandissement.
static func _local_button() -> Rect2:
	return Rect2(SIZE / 2.0 - BTN - Vector2(22, 20), BTN)


## Vitesse en mots, plus parlant qu'un nombre de pixels.
static func speed_word(id: String) -> String:
	var s: float = EnemyTypes.get_type(id)["speed"]
	if s < 40.0:
		return "très lent"
	if s < 55.0:
		return "lent"
	if s < 75.0:
		return "moyen"
	if s < 120.0:
		return "rapide"
	return "très rapide"


## « Boss · Désert », « Volant · Tombeau ancien », « Tous les biomes »...
static func kind_line(id: String) -> String:
	var d := EnemyTypes.get_type(id)
	var parts := []
	if d.get("boss", false):
		parts.append("Boss")
	elif d.get("flies", false):
		parts.append("Volant")
	var b := EnemyTypes.biomes_of(id)
	if b.size() == Biomes.LIST.size():
		parts.append("Tous les biomes")
	else:
		parts.append(", ".join(b.map(func(x): return BIOME_NAMES.get(x, x))))
	return "  ·  ".join(parts)


## PV, vitesse, vies perdues, or : une ligne.
static func stats_line(id: String) -> String:
	var d := EnemyTypes.get_type(id)
	var lives: int = d["damage"]
	return "PV %d  ·  Vitesse : %s  ·  %d vie%s s'il passe  ·  %d or" % [int(d["hp"]), speed_word(id),
		lives, "s" if lives > 1 else "", int(d.get("gold", 3))]


## Dessine l'image de l'ennemi dans le carré r (sprite agrandi, sans le déformer).
static func draw_art(canvas: CanvasItem, id: String, r: Rect2, alpha := 1.0) -> void:
	var tex: Texture2D = Enemy.SPRITES.get(id)
	if tex == null:
		canvas.draw_circle(r.get_center(), r.size.x * 0.35, Color(EnemyTypes.get_type(id)["color"], alpha))
		return
	var ts := tex.get_size()
	var k := minf(r.size.x / ts.x, r.size.y / ts.y)
	var sz := ts * k
	canvas.draw_texture_rect(tex, Rect2(r.get_center() - sz / 2.0, sz), false, Color(1, 1, 1, alpha))


## Silhouette d'un ennemi pas encore rencontré.
static func draw_unknown(canvas: CanvasItem, id: String, r: Rect2) -> void:
	var tex: Texture2D = Enemy.SPRITES.get(id)
	if tex == null:
		return
	var ts := tex.get_size()
	var k := minf(r.size.x / ts.x, r.size.y / ts.y)
	var sz := ts * k
	canvas.draw_texture_rect(tex, Rect2(r.get_center() - sz / 2.0, sz), false, Color(0, 0, 0, 0.75))


## La fiche en grand. header = petit titre en haut (« Nouvel ennemi ! », « Bestiaire »),
## count = « 2 / 3 » si plusieurs fiches s'enchaînent, button = texte du bouton.
static func draw_card(canvas: CanvasItem, id: String, mouse: Vector2, header: String, count := "", button := "Compris") -> void:
	var font := ThemeDB.fallback_font
	var d := EnemyTypes.get_type(id)
	var color: Color = d["color"]
	canvas.draw_rect(Screen.visible_rect(), Color(0, 0, 0, 0.6))
	# on dessine autour de (0, 0), agrandi au besoin et centré dans l'écran
	var k := scale()
	canvas.draw_set_transform(Grid.SCREEN / 2.0, 0.0, Vector2(k, k))
	mouse = (mouse - Grid.SCREEN / 2.0) / k
	var p := Rect2(-SIZE / 2.0, SIZE)
	canvas.draw_rect(Rect2(p.position + Vector2(5, 6), p.size), Color(0, 0, 0, 0.4))
	canvas.draw_rect(p, Color("221d18"))
	canvas.draw_rect(Rect2(p.position, Vector2(p.size.x, 6)), color.lerp(Color.WHITE, 0.15))
	canvas.draw_rect(p, GOLD, false, 2.0)
	canvas.draw_string(font, p.position + Vector2(24, 40), header.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, 400, 16, GOLD)
	if count != "":
		canvas.draw_string(font, p.position + Vector2(p.size.x - 124, 40), count, HORIZONTAL_ALIGNMENT_RIGHT, 100, 16, Color(1, 1, 1, 0.55))

	# Image, sur un médaillon de la couleur de l'ennemi
	var art := Rect2(p.position + Vector2(24, 62), Vector2(ART, ART))
	canvas.draw_circle(art.get_center(), ART * 0.5, Color(color, 0.22))
	canvas.draw_arc(art.get_center(), ART * 0.5, 0.0, TAU, 64, Color(color.lerp(Color.WHITE, 0.3), 0.8), 3.0)
	draw_art(canvas, id, art.grow(-ART * (0.08 if d.get("boss", false) else 0.16)))

	# Texte à droite de l'image
	var x := art.end.x + 26.0
	var w := p.end.x - x - 24.0
	var y := p.position.y + 86.0
	canvas.draw_string(font, Vector2(x, y), EnemyTypes.title(id), HORIZONTAL_ALIGNMENT_LEFT, w, 32, Color.WHITE)
	y += 30.0
	canvas.draw_string(font, Vector2(x, y), kind_line(id), HORIZONTAL_ALIGNMENT_LEFT, w, 16, color.lerp(Color.WHITE, 0.45))
	y += 22.0
	y = _paragraph(canvas, font, d["lore"], x, y + 6.0, w, 17, Color(1, 1, 1, 0.75))

	# Capacité spéciale, sous l'image et le texte, sur toute la largeur
	var cx := p.position.x + 24.0
	var cw := p.size.x - 48.0
	y = maxf(y + 10.0, art.end.y + 18.0)
	canvas.draw_line(Vector2(cx, y - 6.0), Vector2(p.end.x - 24.0, y - 6.0), Color(1, 1, 1, 0.12), 1.0)
	var special := EnemyTypes.has_special(id)
	canvas.draw_string(font, Vector2(cx, y + 18.0), "Capacité spéciale" if special else "Capacité spéciale : aucune",
		HORIZONTAL_ALIGNMENT_LEFT, cw, 18, GOLD if special else Color(1, 1, 1, 0.5))
	y += 26.0
	if special:
		y = _paragraph(canvas, font, d["ability"], cx, y + 4.0, cw, 19, Color.WHITE)
	canvas.draw_string(font, Vector2(cx, p.end.y - 36.0), stats_line(id), HORIZONTAL_ALIGNMENT_LEFT, cw - BTN.x - 16.0, 15, Color(1, 1, 1, 0.6))
	var b := _local_button()
	UI.button(canvas, b, button, b.has_point(mouse), true, 19)
	canvas.draw_set_transform(Vector2.ZERO)


## Texte sur plusieurs lignes ; renvoie le bas du texte.
static func _paragraph(canvas: CanvasItem, font: Font, text: String, x: float, y: float, w: float, size: int, color: Color) -> float:
	var h := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, size).y
	canvas.draw_multiline_string(font, Vector2(x, y + size), text, HORIZONTAL_ALIGNMENT_LEFT, w, size, -1, color)
	return y + h
