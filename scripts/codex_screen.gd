extends Node2D
## Le carnet de l'expédition : la liste de toutes les reliques et de tous les jokers (pouvoirs).
## Les reliques et jokers pas encore débloqués sont masqués, avec le rang qui les débloque.
## L'onglet Rangs montre la progression d'architecte (voir data/ranks.gd).
## L'onglet Bestiaire montre les ennemis : « ? ? ? » tant qu'on ne les a jamais rencontrés,
## sinon leur capacité spéciale ; toucher un ennemi ouvre sa fiche (voir bestiary.gd).

const TABS := ["Reliques", "Jokers", "Synergies", "Rangs", "Bestiaire"]
const ENEMY_ICON := 46.0   # image de l'ennemi au bout de sa ligne
const BTN_BACK := Rect2(20, 20, 120, 34)
const ROW_TOP := 120.0
const ROW_H := 52.0
const LIST_X := 214.0
const LIST_W := 734.0
const SIDE := Rect2(12, ROW_TOP, 194, 520)
const PAGER := Rect2(LIST_X, ROW_TOP + 10 * ROW_H + 6, LIST_W, 34)

var tab := 0
## Une liste paginée (10 par page) avec ses filtres, par onglet (voir PagedList).
var lists: Array = []
var detail := ""   # bestiaire : ennemi dont la fiche est ouverte


func _ready() -> void:
	var rarities := Relics.RARITIES.map(func(r): return "rar:" + r)
	var towers := TowerTypes.ORDER.duplicate()

	var relics := PagedList.new(SIDE, PAGER, "reliques")
	relics.groups = [["Rareté", rarities], ["Bonus", Relics.STAT_KEYS.map(func(k): return "stat:" + k)],
		["Tours", towers], ["Carnet", ["_unlocked", "_locked"]]]
	var relic_tags := {}
	for id in _relic_ids():
		var r := Relics.get_relic(id)
		var t := ["rar:" + r["rarity"]]
		if Profile.is_relic_unlocked(id):
			t.append("_unlocked")
			for k in Relics.STAT_KEYS:
				if r.has(k):
					t.append("stat:" + k)
			t.append_array(Relics.towers_of(id))
		else:
			t.append("_locked")
		relic_tags[id] = t
	relics.set_items(_relic_ids(), relic_tags)

	var jokers := PagedList.new(SIDE, PAGER, "jokers")
	jokers.groups = [["Rareté", rarities], ["Clan", Jokers.FAMILIES.keys().map(func(f): return "fam:" + f)],
		["Élément", TowerTypes.ELEMENTS], ["Tours", towers], ["Spécial", ["_held", "_duo", "_paire", "_pact"]],
		["Carnet", ["_unlocked", "_locked"]]]
	var joker_ids := []
	var joker_tags := {}
	for rar in Jokers.RARITIES:
		for id in Jokers.DATA:
			if Jokers.rarity_of(id) == rar:
				joker_ids.append(id)
				joker_tags[id] = _joker_tags(id)
	jokers.set_items(joker_ids, joker_tags)

	var syn := PagedList.new(SIDE, PAGER, "synergies")
	syn.groups = [["Type", ["_clan", "_paire"]], ["Clan", Jokers.FAMILIES.keys().map(func(f): return "fam:" + f)], ["Tours", towers]]
	var syn_ids := []
	var syn_tags := {}
	for f in Jokers.FAMILIES:
		syn_ids.append("fam:" + f)
		syn_tags["fam:" + f] = ["_clan", "fam:" + f]
	for d in Jokers.DUOS:
		syn_ids.append("duo:" + d)
		var t := ["_paire"]
		for j in Jokers.DUOS[d]["jokers"]:
			t.append("fam:" + Jokers.family_of(j))
		t.append_array(Jokers.DUOS[d].get("towers", []))
		syn_tags["duo:" + d] = t
	syn.set_items(syn_ids, syn_tags)

	var ranks := PagedList.new(SIDE, PAGER, "rangs")
	ranks.groups = [["Déblocage", Ranks.KIND_NAMES.keys().map(func(k): return "kind:" + k)], ["Carnet", ["_unlocked", "_locked"]]]
	var rank_ids := []
	var rank_tags := {}
	for n in range(1, Ranks.max_rank() + 1):
		rank_ids.append(n)
		rank_tags[n] = ["kind:" + Ranks.TABLE[n - 1]["kind"], "_unlocked" if n <= Profile.rank else "_locked"]
	ranks.set_items(rank_ids, rank_tags)
	# on ouvre la page du prochain rang
	ranks.page = clampi(floori(Profile.rank / float(PagedList.PER_PAGE)), 0, ranks.page_count() - 1)
	for k in Ranks.KIND_NAMES:
		ranks.names["kind:" + k] = Ranks.KIND_NAMES[k]
		ranks.colors["kind:" + k] = Ranks.KIND_COLORS[k]

	var beasts := PagedList.new(SIDE, PAGER, "ennemis")
	beasts.groups = [["Biome", Biomes.LIST.map(func(b): return "bio:" + b["id"])],
		["Type", ["_boss", "_flyer", "_special"]], ["Carnet", ["_seen", "_unseen"]]]
	var beast_tags := {}
	for id in EnemyTypes.ORDER:
		var d := EnemyTypes.get_type(id)
		var t: Array = EnemyTypes.biomes_of(id).map(func(b): return "bio:" + b)
		if d.get("boss", false):
			t.append("_boss")
		if Profile.enemy_seen(id):
			t.append("_seen")
			if d.get("flies", false):
				t.append("_flyer")
			if EnemyTypes.has_special(id) and not d.get("boss", false):
				t.append("_special")
		else:
			t.append("_unseen")
		beast_tags[id] = t
	beasts.set_items(EnemyTypes.ORDER.duplicate(), beast_tags)
	for b in Biomes.LIST:
		beasts.names["bio:" + b["id"]] = String(b["name"]).get_slice(" ", 0)   # « Tombeau » : tient dans le filtre
		beasts.colors["bio:" + b["id"]] = b["colors"]["tile_a"]
	beasts.names.merge({"_boss": "Boss", "_flyer": "Volants", "_special": "Capacité", "_seen": "Rencontrés",
		"_unseen": "Inconnus"})

	lists = [relics, jokers, syn, ranks, beasts]
	tab = clampi(Run.codex_tab, 0, TABS.size() - 1)
	for l in lists:
		for r in Relics.RARITIES:
			l.names["rar:" + r] = (Relics.RARITY_NAMES if l == relics else Jokers.RARITY_NAMES)[r]
			l.colors["rar:" + r] = Relics.RARITY_COLORS[r]
		for k in Relics.STAT_KEYS:
			l.names["stat:" + k] = Relics.STAT_NAMES[k].capitalize() if k != "effect" else "Effets"
		for f in Jokers.FAMILIES:
			l.names["fam:" + f] = Jokers.FAMILIES[f]["name"]
			l.colors["fam:" + f] = Jokers.FAMILIES[f]["color"]
		for t in TowerTypes.ORDER:
			l.colors[t] = TowerTypes.get_type(t)["color"]
		l.names.merge({"_unlocked": "Débloquées", "_locked": "À débloquer", "_held": "En main", "_duo": "Duo élém.",
			"_paire": "Paire", "_pact": "Pacte", "_clan": "Clan"})


func _joker_tags(id: String) -> Array:
	var t := ["rar:" + Jokers.rarity_of(id), "fam:" + Jokers.family_of(id),
		"_unlocked" if Profile.is_joker_unlocked(id) else "_locked"]
	for tw in Jokers.towers_of(id):
		t.append(tw)
		var e := TowerTypes.element_of(tw)
		if e != "" and not e in t:
			t.append(e)
	for e in Jokers.elements_of(id):
		if not e in t:
			t.append(e)
	if not Jokers.elements_of(id).is_empty():
		t.append("_duo")
	if Jokers.duo_of(id) != "":
		t.append("_paire")
	if Jokers.is_pact(id):
		t.append("_pact")
	if Run.codex_return.ends_with("map.tscn") and id in Run.jokers:
		t.append("_held")
	return t


func _process(_delta: float) -> void:
	queue_redraw()


func _tab_rect(i: int) -> Rect2:
	return Rect2(Vector2((Grid.SCREEN.x - TABS.size() * 155 + 10) / 2.0 + i * 155, 70), Vector2(145, 32))


func _unhandled_input(event: InputEvent) -> void:
	if detail != "":
		# fiche d'un ennemi ouverte : le bouton, un toucher hors de la fiche ou Échap la ferment
		var p0 := get_global_mouse_position()
		if (event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and (Bestiary.button_rect().has_point(p0) or not Bestiary.panel_rect().has_point(p0))):
			detail = ""
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file(Run.codex_return)
		return
	var p := get_global_mouse_position()
	if lists[tab].handle(event, p):
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if BTN_BACK.has_point(p):
		get_tree().change_scene_to_file(Run.codex_return)
	for i in TABS.size():
		if _tab_rect(i).has_point(p):
			tab = i
			return
	if tab == 4:
		var ids: Array = lists[4].page_items()
		for k in ids.size():
			if _row_rect(k).has_point(p) and Profile.enemy_seen(ids[k]):
				detail = ids[k]


func _relic_ids() -> Array:
	var ids := []
	for rarity in Relics.RARITIES:
		for id in Relics.DATA:
			if Relics.DATA[id]["rarity"] == rarity:
				ids.append(id)
	return ids


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var mouse := get_global_mouse_position()
	draw_rect(Screen.visible_rect(), Color("1f1b22"))
	draw_string(font, Vector2(0, 46), "Carnet de l'expédition", HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 26, Color("ffe066"))
	UI.button(self, BTN_BACK, "Retour", BTN_BACK.has_point(mouse), true, 15)
	for i in TABS.size():
		var r := _tab_rect(i)
		UI.button(self, r, TABS[i], r.has_point(mouse) or i == tab, true, 15)

	lists[tab].draw(self, mouse)
	if tab == 0:
		_draw_relics(font)
	elif tab == 1:
		_draw_jokers(font)
	elif tab == 2:
		_draw_synergies(font)
	elif tab == 3:
		_draw_ranks(font)
	else:
		_draw_bestiary(font)
	if detail != "":
		Bestiary.draw_card(self, detail, mouse, "Bestiaire", "", "Fermer")


func _row_rect(k: int) -> Rect2:
	return Rect2(LIST_X, ROW_TOP + k * ROW_H, LIST_W, ROW_H - 4)


func _draw_row(font: Font, k: int, color: Color, title: String, label: String, desc: String, dim := false, towers: Array = [], right := 0.0) -> void:
	var r := _row_rect(k)
	draw_rect(r, Color(1, 1, 1, 0.04 if k % 2 == 0 else 0.02))
	draw_rect(Rect2(r.position, Vector2(5, r.size.y)), color if not dim else Color(color, 0.3))
	var text_color := Color.WHITE if not dim else Color(1, 1, 1, 0.4)
	draw_string(font, r.position + Vector2(14, 20), title, HORIZONTAL_ALIGNMENT_LEFT, 200, 15, text_color)
	draw_string(font, r.position + Vector2(14, 38), label, HORIZONTAL_ALIGNMENT_LEFT, 200, 12, color if not dim else Color(color, 0.5))
	var desc_w := LIST_W - 230.0 - towers.size() * 26.0 - 8.0 - right
	# texte plus petit s'il prend 3 lignes, pour rester dans la ligne
	var size := 12 if font.get_multiline_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT, desc_w, 12).y <= 36.0 else 11
	draw_multiline_string(font, r.position + Vector2(222, 15 if size == 12 else 13), desc, HORIZONTAL_ALIGNMENT_LEFT, desc_w, size, 3, text_color if not dim else Color(1, 1, 1, 0.45))
	if not towers.is_empty() and not dim:
		# images des tours concernées, au bout de la ligne
		TowerArt.draw_icon_row(self, towers, Vector2(r.end.x - 8 - towers.size() * 13.0, r.position.y + r.size.y / 2), 22.0)


func _draw_relics(font: Font) -> void:
	var unlocked := 0
	for id in lists[0].items:
		if Profile.is_relic_unlocked(id):
			unlocked += 1
	var ids: Array = lists[0].page_items()
	for k in ids.size():
		var id: String = ids[k]
		var r := Relics.get_relic(id)
		var color: Color = Relics.RARITY_COLORS[r["rarity"]]
		var label: String = Relics.RARITY_NAMES[r["rarity"]]
		if Profile.is_relic_unlocked(id):
			_draw_row(font, k, color, r["name"], label, Relics.describe_short(id), false, Relics.towers_of(id))
		else:
			_draw_row(font, k, color, "? ? ?", label, "Se débloque au rang d'architecte %d (tu es au rang %d)." % [Ranks.unlock_rank("relic", id), Profile.rank], true)
	var foot := "%d reliques débloquées sur %d  ·  1 relique par tour (2 avec Écrin double), une seule légendaire" % [unlocked, lists[0].items.size()]
	draw_string(font, Vector2(0, Grid.SCREEN.y - 18), foot, HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 13, Color(1, 1, 1, 0.55))


func _draw_jokers(font: Font) -> void:
	var mouse := get_global_mouse_position()
	var tip := ""
	var ids: Array = lists[1].page_items()
	for k in ids.size():
		var j := Jokers.get_joker(ids[k])
		var fam: Dictionary = Jokers.FAMILIES[j["family"]]
		var label := "%s  ·  %s %s" % [Jokers.RARITY_NAMES[j["rarity"]], fam["symbol"], fam["name"]]
		if not Profile.is_joker_unlocked(ids[k]):
			_draw_row(font, k, Jokers.color_of(ids[k]), "? ? ?", label, "Se débloque au rang d'architecte %d (tu es au rang %d)." % [Ranks.unlock_rank("joker", ids[k]), Profile.rank], true)
			continue
		_draw_row(font, k, Jokers.color_of(ids[k]), j["name"], label, Jokers.short_desc(ids[k]), false, Jokers.towers_of(ids[k]))
		var row := _row_rect(k)
		if row.has_point(mouse):
			tip = ids[k]
			draw_rect(row, Color(1, 1, 1, 0.06))
	var foot := "Les jokers changent une règle du jeu pour toute l'expédition. Tu peux en garder %d. Survole un joker pour le détail." % Profile.max_jokers()
	draw_string(font, Vector2(0, Grid.SCREEN.y - 18), foot, HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 13, Color(1, 1, 1, 0.55))
	if tip != "":
		UI.joker_tip(self, tip, mouse, Run.jokers if Run.codex_return.ends_with("map.tscn") else null)


## Les clans de jokers (bonus à 2 et 3 jokers) et les paires : une ligne chacun.
func _draw_synergies(font: Font) -> void:
	var ids: Array = lists[2].page_items()
	for k in ids.size():
		var key: String = ids[k]
		if key.begins_with("fam:"):
			var f := key.substr(4)
			var fam: Dictionary = Jokers.FAMILIES[f]
			var members := []
			for id in Jokers.DATA:
				if Jokers.family_of(id) == f:
					members.append(Jokers.get_joker(id)["name"])
			var desc := "2 jokers : %s\n3 jokers : %s" % [fam["bonus"][2], fam["bonus"][3]]
			_draw_row(font, k, fam["color"], "%s %s" % [fam["symbol"], fam["name"]], "Clan  ·  %d jokers" % members.size(), desc)
		else:
			var duo: Dictionary = Jokers.DUOS[key.substr(4)]
			var a: String = Jokers.get_joker(duo["jokers"][0])["name"]
			var b: String = Jokers.get_joker(duo["jokers"][1])["name"]
			_draw_row(font, k, Color("ff9f6b"), "Paire " + duo["name"], "Paire", "%s + %s : %s" % [a, b, duo["desc"]], false, duo.get("towers", []))
	var foot := "Avoir plusieurs jokers d'un même clan, ou les deux jokers d'une paire, débloque un bonus en plus."
	draw_string(font, Vector2(0, Grid.SCREEN.y - 18), foot, HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 13, Color(1, 1, 1, 0.55))


## La progression d'architecte : un déblocage par rang, dans l'ordre.
func _draw_ranks(font: Font) -> void:
	var ids: Array = lists[3].page_items()
	for k in ids.size():
		var n: int = ids[k]
		var kind: String = Ranks.TABLE[n - 1]["kind"]
		var done := n <= Profile.rank
		var label := "Rang %d  ·  %s" % [n, Ranks.KIND_NAMES[kind]]
		var desc := Ranks.entry_desc(n)
		if not done:
			desc = "À %d d'expérience (tu en as %d).  " % [Ranks.xp_for_rank(n), Profile.xp] + desc
		_draw_row(font, k, Ranks.entry_color(n), ("✓ " if done else "") + Ranks.entry_title(n), label, desc, not done and n != Profile.rank + 1)
	var prog := Profile.rank_progress()
	var foot := "Rang %d sur %d  ·  expérience = score gagné (primes si tu ne perds aucune vie)" % [Profile.rank, Ranks.max_rank()]
	if prog[1] > 0:
		foot += "  ·  prochain rang : %d / %d" % [prog[0], prog[1]]
	draw_string(font, Vector2(0, Grid.SCREEN.y - 18), foot, HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 13, Color(1, 1, 1, 0.55))


## Le bestiaire : chaque ennemi, « ? ? ? » tant qu'il n'a jamais été rencontré.
func _draw_bestiary(font: Font) -> void:
	var mouse := get_global_mouse_position()
	var ids: Array = lists[4].page_items()
	for k in ids.size():
		var id: String = ids[k]
		var d := EnemyTypes.get_type(id)
		var row := _row_rect(k)
		var icon := Rect2(Vector2(row.end.x - ENEMY_ICON - 6.0, row.position.y + (row.size.y - ENEMY_ICON) / 2.0), Vector2(ENEMY_ICON, ENEMY_ICON))
		if not Profile.enemy_seen(id):
			_draw_row(font, k, d["color"], "? ? ?", Bestiary.kind_line(id),
				"Pas encore rencontré. Sa fiche s'ouvrira la première fois qu'il apparaîtra.", true, [], ENEMY_ICON + 8.0)
			Bestiary.draw_unknown(self, id, icon)
			continue
		var desc: String = d["ability"] if EnemyTypes.has_special(id) else d["lore"]
		_draw_row(font, k, d["color"], EnemyTypes.title(id), Bestiary.kind_line(id), desc, false, [], ENEMY_ICON + 8.0)
		Bestiary.draw_art(self, id, icon)
		if detail == "" and row.has_point(mouse):
			draw_rect(row, Color(1, 1, 1, 0.06))
	var seen := EnemyTypes.ORDER.filter(func(id): return Profile.enemy_seen(id)).size()
	var foot := "%d ennemis rencontrés sur %d  ·  touche un ennemi pour ouvrir sa fiche" % [seen, EnemyTypes.ORDER.size()]
	draw_string(font, Vector2(0, Grid.SCREEN.y - 18), foot, HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 13, Color(1, 1, 1, 0.55))
