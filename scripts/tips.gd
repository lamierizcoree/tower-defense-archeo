extends Node
## Durée de vie des infobulles pendant un niveau (pas dans les menus) : une infobulle reste affichée tant que le curseur (ou le doigt)
## reste sur le même objet, et 3 secondes au plus. Ensuite elle disparaît pour laisser voir le
## terrain, jusqu'à ce que le curseur passe sur un autre objet (ou revienne sur celui-ci après
## l'avoir quitté).
## Elle disparaît aussi dès qu'on lève le doigt (écran tactile), quand la souris sort de la
## fenêtre ou quand la fenêtre perd le focus.
##
## Utilisation, dans un _draw() redessiné à chaque image :
##     if Tips.allow("tour:%s" % cell):
##         _draw_panel(...)
## La clé désigne l'objet survolé : deux objets différents doivent avoir deux clés différentes.

const MAX_TIME := 3.0   # en vraies secondes, même en vitesse x2

var _key := ""
var _since := 0         # Time.get_ticks_msec() du début du survol
var _last_frame := -10  # dernière image où une infobulle a été demandée
var _blocked := false   # doigt levé, souris hors de la fenêtre ou fenêtre sans focus


func _ready() -> void:
	var win := get_tree().root
	win.mouse_exited.connect(func(): _blocked = true)
	win.mouse_entered.connect(func(): _blocked = false)
	win.focus_exited.connect(func(): _blocked = true)
	win.focus_entered.connect(func(): _blocked = false)


func _input(event: InputEvent) -> void:
	# Vraie souris qui bouge (les mouvements créés par touch.gd n'ont pas de déplacement relatif)
	if event is InputEventMouseMotion and event.relative != Vector2.ZERO:
		_blocked = false


## Vrai si l'infobulle de l'objet « key », survolé en ce moment, doit être dessinée.
func allow(key: String) -> bool:
	var frame := Engine.get_process_frames()
	var now := Time.get_ticks_msec()
	# Nouvel objet, ou le même après une image sans survol : le compte repart de zéro
	if key != _key or frame - _last_frame > 2:
		_key = key
		_since = now
	_last_frame = frame
	if _blocked:
		return false
	return now - _since < int(MAX_TIME * 1000.0)


## Écran tactile (touch.gd) : un doigt se pose ou se lève.
func finger_down() -> void:
	_blocked = false
	_key = ""   # chaque nouvel appui montre de nouveau l'infobulle


func finger_up() -> void:
	_blocked = true
