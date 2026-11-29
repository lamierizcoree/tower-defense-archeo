extends Node2D
## Un événement de la carte : une petite histoire et un choix (voir data/events.gd).

const CHOICE_W := 600.0
const CONTINUE := Rect2(380, 620, 200, 44)

var event_id := ""
var event: Dictionary = {}
var result := ""        # texte du résultat, une fois le choix fait


func _ready() -> void:
	# reliques indestructibles ou jokers scellés : les événements qui les visent ne sortent plus
	event_id = Events.random_id(Run.rng, not Run.relics.is_empty() and not Run.relics_indestructible(),
		not Run.removable_jokers().is_empty())
	event = Events.get_event(event_id)


func _process(_delta: float) -> void:
	queue_redraw()


func _choice_rect(i: int) -> Rect2:
	return Rect2(Vector2((Grid.SCREEN.x - CHOICE_W) / 2.0, 330 + i * 78), Vector2(CHOICE_W, 64))


## Un choix qui coûte du trésor est impossible si on n'en a pas assez.
func _allowed(choice: Dictionary) -> bool:
	return Run.treasure + int(choice.get("treasure", 0)) >= 0


func _unhandled_input(event_in: InputEvent) -> void:
	if not (event_in is InputEventMouseButton and event_in.pressed and event_in.button_index == MOUSE_BUTTON_LEFT):
		return
	var p := get_global_mouse_position()
	if result != "":
		if CONTINUE.has_point(p):
			Run.stop_done()
		return
	var choices: Array = event["choices"]
	for i in choices.size():
		if _choice_rect(i).has_point(p) and _allowed(choices[i]):
			result = _apply(choices[i])
			return


## Applique les effets d'un choix et renvoie le texte du résultat.
func _apply(effect: Dictionary) -> String:
	if effect.has("chance"):
		return _apply(effect["success"] if Run.rng.randf() < effect["chance"] else effect["fail"])
	if effect.has("outcomes"):
		return _apply(_pick_outcome(effect["outcomes"]))
	var parts := [effect.get("text", "")]
	# les pertes d'abord : une relique gagnée dans le même choix est gardée
	if effect.has("lose_relics") and Run.relics_indestructible() and not Run.relics.is_empty():
		parts.append("Le Pacte d'airain protège tes reliques : rien ne t'est pris.")
	elif effect.has("lose_relics"):
		var lost := _lose_relics(effect["lose_relics"])
		if lost.is_empty():
			parts.append("Tu n'avais aucune relique à perdre.")
		else:
			parts.append("Reliques perdues : " + ", ".join(lost))
			if effect.has("treasure_per_relic"):
				var gain := int(effect["treasure_per_relic"]) * lost.size()
				Run.treasure += gain
				parts.append("%+d trésor" % gain)
	if (effect.has("lose_joker") or effect.has("upgrade_joker")) and Run.jokers_sealed():
		parts.append("Tes jokers sont scellés : aucun ne bouge.")
	elif (effect.has("lose_joker") or effect.has("upgrade_joker")) and Run.removable_jokers().is_empty() and not Run.jokers.is_empty():
		parts.append("Tes pactes tiennent bon : aucun joker ne bouge.")
	elif effect.has("lose_joker"):
		var lost := _lose_jokers(int(effect["lose_joker"]))
		parts.append("Joker perdu : " + ", ".join(lost) if not lost.is_empty() else "Tu n'avais aucun joker à perdre.")
	elif effect.has("upgrade_joker"):
		parts.append(_upgrade_joker())
	if effect.has("reroll_relics"):
		parts.append(_reroll_relics())
	if effect.has("lives"):
		var before := Run.lives
		Run.lives = maxi(1, Run.lives + int(effect["lives"]))  # un événement ne peut pas tuer
		if Run.lives == before and int(effect["lives"]) > 0:
			parts.append("Dernier carré : tes vies ne remontent pas.")
		else:
			parts.append("%+d vies" % (Run.lives - before))
	if effect.has("treasure"):
		Run.treasure += int(effect["treasure"])
		parts.append("%+d trésor" % int(effect["treasure"]))
	if effect.has("relic"):
		parts.append("Relique : " + (_gain_legendary() if effect["relic"] == "legendaire" else Run.gain_relic(effect["relic"])))
	if effect.has("joker"):
		parts.append("Joker : " + Run.gain_joker(effect["joker"]))
	return "\n".join(parts)


## Une relique légendaire promise par un événement l'est vraiment, même si aucune n'est encore débloquée.
func _gain_legendary() -> String:
	var id := Relics.draw_legendary(Run.rng, Profile.is_relic_unlocked)
	var r := Relics.get_relic(id)
	if Run.relics.size() >= Relics.MAX_HELD:
		Run.treasure += 30
		return "%s (inventaire plein : revendue 30 trésor)" % r["name"]
	Run.relics.append(id)
	return "%s (légendaire)" % r["name"]


func _pick_outcome(outcomes: Array) -> Dictionary:
	var total := 0.0
	for o in outcomes:
		total += float(o.get("weight", 1.0))
	var roll := Run.rng.randf() * total
	for o in outcomes:
		roll -= float(o.get("weight", 1.0))
		if roll < 0.0:
			return o
	return outcomes[-1]


## Retire des reliques au hasard ("all" = toutes) et renvoie leurs noms.
func _lose_relics(count) -> Array[String]:
	var n: int = Run.relics.size() if str(count) == "all" else mini(int(count), Run.relics.size())
	var names: Array[String] = []
	for i in n:
		var index := Run.rng.randi_range(0, Run.relics.size() - 1)
		names.append(Relics.get_relic(Run.relics[index])["name"])
		Run.relics.remove_at(index)
	return names


## Retire des jokers au hasard et renvoie leurs noms.
func _lose_jokers(count: int) -> Array[String]:
	var names: Array[String] = []
	for i in count:
		var free := Run.removable_jokers()   # un joker à pacte ne part jamais
		if free.is_empty():
			break
		var index: int = free[Run.rng.randi_range(0, free.size() - 1)]
		names.append(Jokers.get_joker(Run.jokers[index])["name"])
		Run.remove_joker(index)
	return names


## Remplace un joker au hasard par un joker d'une rareté au-dessus (un légendaire reste légendaire).
func _upgrade_joker() -> String:
	var free := Run.removable_jokers()
	if free.is_empty():
		return "Tu n'avais aucun joker à échanger."
	var index: int = free[Run.rng.randi_range(0, free.size() - 1)]
	var old: String = Run.jokers[index]
	var rank := mini(Jokers.RARITIES.find(Jokers.rarity_of(old)) + 1, Jokers.RARITIES.size() - 1)
	Run.remove_joker(index)
	var gained := Run.gain_joker(Jokers.RARITIES[rank])
	var new_id: String = Run.jokers[-1] if not Run.jokers.is_empty() else ""
	if new_id != "" and Jokers.get_joker(new_id)["name"] == gained:
		gained += " (%s)" % Jokers.RARITY_NAMES[Jokers.rarity_of(new_id)].to_lower()
	return "%s (%s) part, %s arrive" % [Jokers.get_joker(old)["name"], Jokers.RARITY_NAMES[Jokers.rarity_of(old)].to_lower(), gained]


## Chaque relique devient une autre relique, d'une rareté au-dessus, en dessous ou la même.
func _reroll_relics() -> String:
	if Run.relics.is_empty():
		return "Tu n'avais aucune relique."
	var lines: Array[String] = []
	for i in Run.relics.size():
		var old: String = Run.relics[i]
		var rank := clampi(Relics.RARITIES.find(Relics.get_relic(old)["rarity"]) + Run.rng.randi_range(-1, 1), 0, Relics.RARITIES.size() - 1)
		var rarity: String = Relics.RARITIES[rank]
		var id := Relics.draw(Run.rng, rarity, 0.0, Profile.is_relic_unlocked, rarity)
		if rarity == "legendaire":
			id = Relics.draw_legendary(Run.rng, Profile.is_relic_unlocked)
		Run.relics[i] = id
		lines.append("%s → %s" % [Relics.get_relic(old)["name"], Relics.get_relic(id)["name"]])
	return "\n".join(lines)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var mouse := get_global_mouse_position()
	draw_rect(Screen.visible_rect(), Color("1f2430"))
	draw_string(font, Vector2(0, 80), event["name"], HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 32, Color("ffe066"))
	draw_multiline_string(font, Vector2(150, 140), event["text"], HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x - 300, 18, -1, Color(1, 1, 1, 0.85))
	draw_string(font, Vector2(0, 270), "Vies : %d    Trésor : %d    Reliques : %d    Jokers : %d" % [Run.lives, Run.treasure, Run.relics.size(), Run.jokers.size()], HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x, 16, Color(1, 1, 1, 0.6))
	if result != "":
		draw_multiline_string(font, Vector2(150, 360), result, HORIZONTAL_ALIGNMENT_CENTER, Grid.SCREEN.x - 300, 18, -1, Color.WHITE)
		UI.button(self, CONTINUE, "Continuer", CONTINUE.has_point(mouse))
		return
	var choices: Array = event["choices"]
	for i in choices.size():
		var c: Dictionary = choices[i]
		var r := _choice_rect(i)
		var ok := _allowed(c)
		var hot := r.has_point(mouse) and ok
		draw_rect(r, Color(1, 1, 1, 0.14 if hot else 0.06))
		draw_rect(r, Color("ffe066") if hot else Color(1, 1, 1, 0.25), false, 2.0 if hot else 1.0)
		draw_string(font, r.position + Vector2(16, 26), c["label"], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 32, 18, Color.WHITE if ok else Color(1, 1, 1, 0.35))
		var desc: String = c["desc"] if ok else c["desc"] + "  (pas assez de trésor)"
		draw_string(font, r.position + Vector2(16, 50), desc, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 32, 14, Color(1, 1, 1, 0.6 if ok else 0.3))
