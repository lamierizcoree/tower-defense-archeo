extends Node2D
## Construire son deck au camp de base : de 10 à 15 cartes (selon le rang d'architecte) choisies
## parmi celles débloquées, avec au moins une carte de tour (les murs ne sont plus des cartes).
## Les cartes et les places du deck se débloquent avec le rang d'architecte (voir data/ranks.gd).
## Le deck est sauvegardé dans le profil.
## Les cartes s'affichent 10 par page, avec des filtres par étiquettes à gauche (voir PagedList).

const ROW_H := 48.0
const TOP := 128.0
const LIST_X := 214.0
const LIST_W := 734.0
const BACK := Rect2(560, 682, 200, 40)
const DEFAULT_BTN := Rect2(200, 682, 200, 40)

## Filtres proposés à gauche. "_deck" = cartes déjà dans le deck.
const FILTERS := [
	["Mon deck", ["_deck"]],
	["Type", ["tower", "trap", "boost", "curse"]],
	["Élément", ["feu", "gel", "poison", "electrique"]],
	["Effet", ["monocible", "multicible", "zone", "explosion", "ligne", "ralentit", "anti_air", "soutien"]],
]

var counts := {}
var list := PagedList.new(Rect2(12, TOP, 194, 470), Rect2(LIST_X, TOP + 10 * ROW_H + 6, LIST_W, 34), "cartes")


func _ready() -> void:
	counts = Profile.deck_counts()
	list.groups = FILTERS
	list.names = {"_deck": "Dans le deck", "boost": "Bonus", "curse": "Malus"}
	for k in Cards.KINDS:
		list.names[k] = list.names.get(k, Cards.KINDS[k]["name"])
		list.colors[k] = Cards.KINDS[k]["color"]
	for e in TowerTypes.ELEMENTS:
		list.colors[e] = _element_color(e)
	_refresh_list()


static func _element_color(e: String) -> Color:
	for t in TowerTypes.ORDER:
		if TowerTypes.element_of(t) == e:
			return TowerTypes.get_type(t)["color"]
	return Color.WHITE


## Étiquettes des cartes (les cartes verrouillées n'en ont pas : on ne les trouve pas en filtrant).
func _refresh_list() -> void:
	var ids := Cards.camp_ids()
	var tags := {}
	for id in ids:
		if not Profile.is_card_unlocked(id):
			tags[id] = []
			continue
		var t := Cards.tags_of(id)
		if int(counts.get(id, 0)) > 0:
			t.append("_deck")
		tags[id] = t
	list.set_items(ids, tags)


func _process(_delta: float) -> void:
	queue_redraw()


func _row_rect(k: int) -> Rect2:
	return Rect2(LIST_X, TOP + k * ROW_H, LIST_W, ROW_H - 4)


func _minus_rect(k: int) -> Rect2:
	var r := _row_rect(k)
	return Rect2(r.end.x - 118, r.position.y + 5, 36, r.size.y - 10)


func _plus_rect(k: int) -> Rect2:
	var r := _row_rect(k)
	return Rect2(r.end.x - 42, r.position.y + 5, 36, r.size.y - 10)


func _total() -> int:
	var n := 0
	for id in counts:
		n += int(counts[id])
	return n


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://scenes/hub.tscn")
		return
	var p := get_global_mouse_position()
	if list.handle(event, p):
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if BACK.has_point(p):
		get_tree().change_scene_to_file("res://scenes/hub.tscn")
		return
	if DEFAULT_BTN.has_point(p):
		counts = Profile.default_deck()
		Profile.set_deck(counts)
		_refresh_list()
		return
	var ids := list.page_items()
	for k in ids.size():
		var id: String = ids[k]
		if not Profile.is_card_unlocked(id):
			continue
		var n := int(counts.get(id, 0))
		if _minus_rect(k).has_point(p) and n > 0:
			counts[id] = n - 1
			Profile.set_deck(counts)
			_refresh_list()
		elif _plus_rect(k).has_point(p) and n < Cards.MAX_COPIES and _total() < Profile.deck_size():
			counts[id] = n + 1
			Profile.set_deck(counts)
			_refresh_list()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var mouse := get_global_mouse_position()
	draw_rect(Screen.visible_rect(), Color("231d19"))
	draw_string(font, Vector2(0, 52), "Ton deck de cartes", HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 32, Color("ffe066"))
	var towers := 0
	for id in counts:
		if Cards.kind_of(id) == "tower":
			towers += counts[id]
	var head := "%d / %d cartes  ·  %d de tour  ·  %d exemplaires au plus par carte" % [_total(), Profile.deck_size(), towers, Cards.MAX_COPIES]
	if Profile.deck_size() < Ranks.MAX_DECK:
		head += "  ·  jusqu'à %d avec le rang d'architecte" % Ranks.MAX_DECK
	draw_string(font, Vector2(0, 84), head, HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 15, Color.WHITE)
	var problem := Cards.deck_problem(counts, Profile.deck_size())
	var info := "Retire une carte (-) pour en ajouter une autre (+). Main de départ : %d cartes, dont toujours une tour. +%d cartes après chaque vague. Murs : %d au départ, +%d par vague." % [Cards.DRAW_START, Cards.DRAW_PER_WAVE, Cards.BASE_WALLS, Cards.WALLS_PER_WAVE]
	draw_string(font, Vector2(0, 108), problem + "  Sinon, le deck de départ sera utilisé." if problem != "" else info, HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 12, Color(1, 0.55, 0.45) if problem != "" else Color(1, 1, 1, 0.55))

	list.draw(self, mouse)
	var ids := list.page_items()
	var hover := ""
	for k in ids.size():
		var id: String = ids[k]
		var c := Cards.get_card(id)
		var r := _row_rect(k)
		var unlocked := Profile.is_card_unlocked(id)
		var n := int(counts.get(id, 0))
		var color := Cards.color_of(id)
		if r.has_point(mouse):
			hover = id
		draw_rect(r, Color(1, 1, 1, 0.1 if r.has_point(mouse) else (0.06 if n > 0 else 0.025)))
		draw_rect(Rect2(r.position, Vector2(5, r.size.y)), color if unlocked else Color(1, 1, 1, 0.15))
		if not unlocked:
			draw_string(font, r.position + Vector2(16, 27), "???  ·  débloquée au rang d'architecte %d" % Cards.unlock_rank(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.35))
			continue
		if c["kind"] == "tower":
			TowerArt.draw_icon(self, c["tower"], r.position + Vector2(28, r.size.y / 2), 32.0)
		else:
			UI.card_symbol(self, c["kind"], r.position + Vector2(28, r.size.y / 2), color)
		draw_string(font, r.position + Vector2(52, 19), c["name"], HORIZONTAL_ALIGNMENT_LEFT, 168, 14, Color.WHITE)
		draw_string(font, r.position + Vector2(52, 36), "%s  ·  %d or" % [Cards.KINDS[c["kind"]]["name"], Cards.base_cost(id, 0)], HORIZONTAL_ALIGNMENT_LEFT, 168, 11, color)
		draw_multiline_string(font, r.position + Vector2(226, 19), Cards.describe(id, 0), HORIZONTAL_ALIGNMENT_LEFT, LIST_W - 226 - 128, 12, 2, Color(1, 1, 1, 0.75))
		UI.button(self, _minus_rect(k), "-", _minus_rect(k).has_point(mouse), n > 0, 16)
		draw_string(font, Vector2(r.end.x - 82, r.position.y + 28), str(n), HORIZONTAL_ALIGNMENT_CENTER, 40, 16, Color.WHITE if n > 0 else Color(1, 1, 1, 0.4))
		UI.button(self, _plus_rect(k), "+", _plus_rect(k).has_point(mouse), n < Cards.MAX_COPIES and _total() < Profile.deck_size(), 16)
	if hover != "" and Profile.is_card_unlocked(hover):
		var up := "Améliorations (pendant l'expédition) : 1) %s   2) %s" % [Cards.upgrade_text(hover, 0), Cards.upgrade_text(hover, 1)]
		draw_string(font, Vector2(0, 674), up, HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 12, Color("ffd54a"))
	UI.button(self, DEFAULT_BTN, "Deck de départ", DEFAULT_BTN.has_point(mouse), true, 14)
	UI.button(self, BACK, "Retour au camp", BACK.has_point(mouse), true, 14)
