extends Node2D
## Le sanctuaire, juste après un boss : on pose la relique fossile du monde sur un des 3 autels.
## C'est obligatoire et définitif. Chaque autel réveille une malédiction (les ennemis des mondes
## suivants sont plus forts) et donne une contrepartie jusqu'à la fin de l'expédition.
## Voir data/fossils.gd.

const ALTAR_SIZE := Vector2(270, 330)
const CONFIRM := Rect2(300, 640, 360, 46)

var selected := ""      # autel choisi, en attente de confirmation
var placed := ""        # autel où le fossile vient d'être posé


func _process(_delta: float) -> void:
	queue_redraw()


func _fossil_biome() -> String:
	return Run.fossils[0] if not Run.fossils.is_empty() else ""


func _altar_rect(i: int) -> Rect2:
	var n := Run.altars.size()
	var total := n * ALTAR_SIZE.x + (n - 1) * 24.0
	return Rect2(Vector2((Grid.SCREEN.x - total) / 2.0 + i * (ALTAR_SIZE.x + 24.0), 230), ALTAR_SIZE)


func _unhandled_input(event: InputEvent) -> void:
	var key_go: bool = event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER, KEY_SPACE]
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if not (click or key_go):
		return
	var p := get_global_mouse_position()
	if placed != "":
		if key_go or CONFIRM.has_point(p):
			Run.next_biome()
		return
	if selected != "" and (key_go or CONFIRM.has_point(p)):
		if Run.place_fossil(selected):
			placed = selected
		selected = ""
		return
	if not click:
		return
	for i in Run.altars.size():
		var id: String = Run.altars[i]
		if _altar_rect(i).has_point(p) and not Run.sanctuary.has(id):
			selected = id
			return


## Mondes que la malédiction touchera encore (le monde du boss final compté à part s'il n'existe pas).
func _worlds_left() -> String:
	var n := Biomes.count() - 1 - Run.biome_index
	var names := []
	for k in n:
		names.append(Biomes.get_biome(Run.biome_index + 1 + k)["name"])
	if n <= 0:
		return "le monde du boss final"
	return ", ".join(names) + " et le monde du boss final"


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var mouse := get_global_mouse_position()
	var t := Time.get_ticks_msec() / 1000.0
	draw_rect(Screen.visible_rect(), Color("15121a"))
	draw_string(font, Vector2(0, 64), "Le sanctuaire des fossiles", HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 32, Color("c8a0e8"))
	var biome_id: String = _fossil_biome() if placed == "" else Run.sanctuary[placed]
	var f := Fossils.get_fossil(biome_id)
	if placed == "":
		draw_string(font, Vector2(0, 104), "Le %s t'a laissé un fossile : %s." % [f["from"], f["name"]], HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 17, Color.WHITE)
		draw_string(font, Vector2(0, 130), "Pose-le sur un autel libre. C'est obligatoire et définitif.", HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 15, Color(1, 1, 1, 0.7))
		draw_string(font, Vector2(0, 154), "La malédiction renforcera les ennemis de : %s." % _worlds_left(), HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 14, Color("ff8a5c"))
		draw_string(font, Vector2(0, 178), "« ??? » : malédiction jamais déclenchée. Sur un autel en résonance (✦), la contrepartie est plus forte.", HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 14, Color(1, 1, 1, 0.6))
		_draw_fossil(Vector2(Grid.SCREEN.x / 2.0, 204), f["color"], 1.0 + 0.06 * sin(t * 3.0))
	else:
		var a := Fossils.get_altar(placed)
		draw_string(font, Vector2(0, 110), "%s repose sur l'%s." % [f["name"], a["name"]], HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 18, Color.WHITE)
		draw_string(font, Vector2(0, 140), "Malédiction réveillée : " + a["curse_text"], HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 15, Color("ff8a5c"))
		draw_string(font, Vector2(0, 166), "Elle touchera : %s." % _worlds_left(), HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 14, Color(1, 1, 1, 0.6))

	for i in Run.altars.size():
		var id: String = Run.altars[i]
		var a := Fossils.get_altar(id)
		var known := Profile.curse_seen(id)
		var r := _altar_rect(i)
		var taken: bool = Run.sanctuary.has(id)
		var hot := r.has_point(mouse) and not taken and placed == ""
		var chosen := selected == id or placed == id
		draw_rect(r, Color(1, 1, 1, 0.12 if (hot or chosen) else 0.05))
		draw_rect(r, Color("ffe066") if chosen else (a["color"] if hot or taken else Color(1, 1, 1, 0.25)), false, 3.0 if chosen else 1.5)
		draw_string(font, r.position + Vector2(0, 32), a["name"] if known else "Autel inconnu", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 17, a["color"] if known else Color(1, 1, 1, 0.6))
		# Le socle, avec le fossile s'il est posé
		var socle := r.position + Vector2(r.size.x / 2.0, 100)
		var stone: Color = a["color"] if known else Color("6a6470")
		draw_rect(Rect2(socle + Vector2(-46, 10), Vector2(92, 22)), stone.darkened(0.5))
		draw_rect(Rect2(socle + Vector2(-34, 32), Vector2(68, 40)), stone.darkened(0.65))
		if not known:
			draw_string(font, socle + Vector2(-40, 60), "???", HORIZONTAL_ALIGNMENT_CENTER, 80, 18, Color(1, 1, 1, 0.5))
		if taken:
			var fid: String = Run.sanctuary[id]
			_draw_fossil(socle, Fossils.get_fossil(fid)["color"], 0.8 + (0.08 * sin(t * 4.0) if id == placed else 0.0))
		var lines := []
		if taken:
			var fid: String = Run.sanctuary[id]
			lines.append([Fossils.get_fossil(fid)["name"] + (" ✦" if Fossils.resonates(id, fid) else ""), Fossils.get_fossil(fid)["color"]])
			lines.append(["Malédiction : " + a["curse_text"], Color("ff8a5c")])
			lines.append([Fossils.boon_text(id, fid), Color("9fe0a0")])
			if id != placed:
				lines.append(["Déjà occupé", Color(1, 1, 1, 0.45)])
		else:
			lines.append(["Malédiction : " + (a["curse_text"] if known else "???"), Color("ff8a5c")])
			if biome_id != "":
				var res := Fossils.resonates(id, biome_id)
				lines.append([Fossils.boon_text(id, biome_id), Color("9fe0a0")])
				if res:
					lines.append(["✦ Résonance avec ce fossile", Color("ffe066")])
		var y := r.position.y + 190
		for l in lines:
			y = _wrap(font, l[0], Vector2(r.position.x + 14, y), r.size.x - 28, 14, l[1]) + 8

	if placed != "":
		var next_name: String = Biomes.get_biome(Run.biome_index + 1)["name"] if Run.biome_index + 1 < Biomes.count() else "la suite"
		UI.button(self, CONFIRM, "Partir vers : %s" % next_name, CONFIRM.has_point(mouse))
	elif selected != "":
		var label: String = ("sur l'" + Fossils.get_altar(selected)["name"]) if Profile.curse_seen(selected) else "sur l'autel inconnu"
		UI.button(self, CONFIRM, "Poser le fossile " + label, CONFIRM.has_point(mouse), true, 15)
	else:
		draw_string(font, Vector2(0, CONFIRM.position.y + 28), "Clique sur un autel libre.", HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 15, Color(1, 1, 1, 0.55))


## Un petit fossile (spirale d'ammonite) en pierre colorée.
func _draw_fossil(at: Vector2, color: Color, scale: float) -> void:
	var r := 18.0 * scale
	draw_circle(at, r + 6, Color(color, 0.15))
	draw_circle(at, r, color.darkened(0.35))
	draw_arc(at, r, 0, TAU, 32, color.darkened(0.6), 2.0)
	var pts := PackedVector2Array()
	for k in 40:
		var a := k * 0.42
		pts.append(at + Vector2(cos(a), sin(a)) * r * (1.0 - k / 44.0))
	draw_polyline(pts, color.lightened(0.3), 2.0)


## Texte sur plusieurs lignes (coupé aux mots). Renvoie la hauteur atteinte.
func _wrap(font: Font, text: String, at: Vector2, width: float, size: int, color: Color) -> float:
	var line := ""
	var y := at.y
	for word in text.split(" "):
		var test := word if line == "" else line + " " + word
		if font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and line != "":
			draw_string(font, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, width, size, color)
			y += size + 4
			line = word
		else:
			line = test
	if line != "":
		draw_string(font, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, width, size, color)
		y += size + 4
	return y
