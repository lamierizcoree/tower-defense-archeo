class_name PagedList
extends RefCounted
## Liste paginée avec une colonne de filtres par étiquettes, partagée par les menus qui listent
## beaucoup d'éléments (deck au camp, carnet, atelier de cartes).
##
## - PER_PAGE éléments au plus par page ; ◀ ▶ en bas, la molette ou les flèches gauche/droite
##   changent de page.
## - Colonne de filtres sur le côté : des étiquettes rangées par groupes. Plusieurs filtres
##   choisis : on garde les éléments qui ont toutes ces étiquettes. « Tout voir » les retire.
##   Une étiquette qu'aucun élément n'a n'est pas affichée ; une étiquette qui ne laisserait
##   plus rien est grisée.
##
## L'écran donne les éléments (identifiants, index… n'importe quoi) et leurs étiquettes avec
## set_items, appelle draw dans son _draw et handle dans son _unhandled_input, puis dessine
## lui-même les lignes de page_items().

const PER_PAGE := 10
const CHIP_H := 30.0       # hauteur d'un filtre (réduite si la colonne est trop courte)
const CHIP_MIN_H := 22.0
const GAP := 4.0
const TITLE_H := 17.0      # titre d'un groupe de filtres
const ON := Color("ffe066")

var per_page := PER_PAGE
var side := Rect2()        # colonne des filtres
var pager := Rect2()       # barre des pages, sous la liste
var noun := "éléments"     # pour « 12 éléments »

var items: Array = []
var tags := {}             # élément -> étiquettes
var groups: Array = []     # [[titre, [étiquettes]], ...] : filtres proposés, dans l'ordre
var names := {}            # étiquette -> nom affiché (sinon Cards.tag_name)
var colors := {}           # étiquette -> couleur du petit repère
var selected: Array = []   # filtres choisis
var page := 0

var _shown: Array = []


func _init(side_rect := Rect2(), pager_rect := Rect2(), what := "éléments") -> void:
	side = side_rect
	pager = pager_rect
	noun = what


## Change les éléments et leurs étiquettes (garde les filtres et la page si possible).
func set_items(new_items: Array, new_tags: Dictionary) -> void:
	items = new_items
	tags = new_tags
	_refresh()


func _has_all(item, wanted: Array) -> bool:
	var t: Array = tags.get(item, [])
	for w in wanted:
		if not w in t:
			return false
	return true


func _refresh() -> void:
	_shown = items.filter(func(it): return _has_all(it, selected))
	page = clampi(page, 0, page_count() - 1)


## Les éléments qui passent les filtres.
func shown() -> Array:
	return _shown


func page_count() -> int:
	return maxi(1, ceili(_shown.size() / float(per_page)))


## Les éléments de la page en cours (PER_PAGE au plus).
func page_items() -> Array:
	return _shown.slice(page * per_page, (page + 1) * per_page)


## Nombre d'éléments qui resteraient avec ce filtre en plus.
func count_with(tag: String) -> int:
	var wanted := selected.duplicate()
	if not tag in wanted:
		wanted.append(tag)
	var n := 0
	for it in items:
		if _has_all(it, wanted):
			n += 1
	return n


func name_of(tag: String) -> String:
	return names.get(tag, Cards.tag_name(tag))


func _prev_rect() -> Rect2:
	return Rect2(pager.position, Vector2(56, pager.size.y))


func _next_rect() -> Rect2:
	return Rect2(Vector2(pager.end.x - 56, pager.position.y), Vector2(56, pager.size.y))


func _clear_rect() -> Rect2:
	return Rect2(side.position + Vector2(0, 22), Vector2(side.size.x, 28))


## Place les filtres dans la colonne : [[étiquette, Rect2], ...] et les titres [[texte, y], ...].
func _layout() -> Dictionary:
	var present := {}
	for it in items:
		for t in tags.get(it, []):
			present[t] = true
	var blocks: Array = []   # [titre, [étiquettes présentes]]
	var rows := 0
	for g in groups:
		var list: Array = g[1].filter(func(t): return present.has(t))
		if list.is_empty():
			continue
		blocks.append([g[0], list])
		rows += ceili(list.size() / 2.0)
	var top := _clear_rect().end.y + 8.0
	var free := side.end.y - top - blocks.size() * TITLE_H
	var h := CHIP_H
	if rows > 0:
		h = clampf(free / rows - GAP, CHIP_MIN_H, CHIP_H)
	var chips: Array = []
	var titles: Array = []
	var w := (side.size.x - GAP) / 2.0
	var y := top
	for b in blocks:
		titles.append([b[0], y + 12.0])
		y += TITLE_H
		for k in b[1].size():
			var x: float = side.position.x + (k % 2) * (w + GAP)
			chips.append([b[1][k], Rect2(x, y + (k / 2) * (h + GAP), w, h)])
		y += ceili(b[1].size() / 2.0) * (h + GAP)
	return {"chips": chips, "titles": titles}


## Gère un clic, la molette ou les flèches. Renvoie vrai si l'évènement concernait la liste.
func handle(event: InputEvent, p: Vector2) -> bool:
	if event is InputEventKey and event.pressed:
		if event.keycode in [KEY_LEFT, KEY_PAGEUP]:
			return turn(-1)
		if event.keycode in [KEY_RIGHT, KEY_PAGEDOWN]:
			return turn(1)
		return false
	if not (event is InputEventMouseButton and event.pressed):
		return false
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return turn(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	if event.button_index != MOUSE_BUTTON_LEFT:
		return false
	if _prev_rect().has_point(p):
		turn(-1)
		return true
	if _next_rect().has_point(p):
		turn(1)
		return true
	if _clear_rect().has_point(p):
		selected.clear()
		page = 0
		_refresh()
		return true
	for c in _layout()["chips"]:
		if c[1].has_point(p):
			toggle(c[0])
			return true
	return false


## Change de page (dir = -1 ou 1). Renvoie vrai si la page a changé.
func turn(dir: int) -> bool:
	var before := page
	page = clampi(page + dir, 0, page_count() - 1)
	return page != before


## Choisit ou retire un filtre (sauf s'il ne laisserait plus rien).
func toggle(tag: String) -> void:
	if tag in selected:
		selected.erase(tag)
	elif count_with(tag) > 0:
		selected.append(tag)
	page = 0
	_refresh()


func draw(canvas: CanvasItem, mouse: Vector2) -> void:
	var font := ThemeDB.fallback_font
	# Colonne des filtres
	canvas.draw_rect(side.grow(6.0), Color(0, 0, 0, 0.18))
	canvas.draw_string(font, side.position + Vector2(0, 14), "Filtres", HORIZONTAL_ALIGNMENT_LEFT, side.size.x, 14, Color(1, 1, 1, 0.75))
	var clear := _clear_rect()
	UI.button(canvas, clear, "Tout voir" if not selected.is_empty() else "Tout voir  ·  %d" % items.size(), clear.has_point(mouse), not selected.is_empty(), 13)
	var lay := _layout()
	for t in lay["titles"]:
		canvas.draw_string(font, Vector2(side.position.x, t[1]), t[0], HORIZONTAL_ALIGNMENT_LEFT, side.size.x, 11, Color(1, 1, 1, 0.45))
	for c in lay["chips"]:
		var tag: String = c[0]
		var r: Rect2 = c[1]
		var on := tag in selected
		var n := count_with(tag)
		var usable := on or n > 0
		var hot := r.has_point(mouse) and usable
		canvas.draw_rect(r, Color(1, 0.88, 0.4, 0.22) if on else Color(1, 1, 1, 0.13 if hot else 0.05))
		canvas.draw_rect(r, ON if on or hot else Color(1, 1, 1, 0.18), false, 2.0 if on else 1.0)
		var x := r.position.x + 6.0
		if colors.has(tag):
			canvas.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(4, r.size.y - 2)), Color(colors[tag], 1.0 if usable else 0.3))
			x += 3.0
		# le nom rapetisse un peu s'il est trop long pour la case
		var label := name_of(tag)
		var room := r.end.x - x - 16.0
		var size := 12 if r.size.y >= 26.0 else 11
		while size > 9 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > room:
			size -= 1
		var ty := r.position.y + r.size.y / 2.0 + size * 0.36
		var text_color := Color.WHITE if usable else Color(1, 1, 1, 0.3)
		canvas.draw_string(font, Vector2(x, ty), label, HORIZONTAL_ALIGNMENT_LEFT, room, size, text_color)
		canvas.draw_string(font, Vector2(r.end.x - 16, r.position.y + r.size.y / 2.0 + 4), str(n) if not on else "✓", HORIZONTAL_ALIGNMENT_RIGHT, 13, 10, ON if on else Color(1, 1, 1, 0.4 if usable else 0.2))

	# Barre des pages
	var prev := _prev_rect()
	var next := _next_rect()
	UI.button(canvas, prev, "◀", prev.has_point(mouse) and page > 0, page > 0, 16)
	UI.button(canvas, next, "▶", next.has_point(mouse) and page < page_count() - 1, page < page_count() - 1, 16)
	var label := "Page %d / %d  ·  %d %s" % [page + 1, page_count(), _shown.size(), noun]
	if _shown.is_empty():
		label = "Aucun résultat avec ces filtres"
	canvas.draw_string(font, Vector2(prev.end.x, pager.position.y + pager.size.y / 2.0 + 5), label, HORIZONTAL_ALIGNMENT_CENTER, next.position.x - prev.end.x, 14, Color(1, 1, 1, 0.7))
