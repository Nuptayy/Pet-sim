# PrestigeMenu.gd
# La fenêtre du prestige : les points à gagner, ce que le joueur perd et ce qu'il garde.
extends "res://Scripts/OverlayMenu.gd"

# --- Signaux ---
signal prestige_tree_requested

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const TreeTexts = preload("res://Scripts/TreeTexts.gd")
const FIRST_PRESTIGE_HINT = "Dépense tes points dans le Prestige Tree, en haut à droite du Gem Tree."

# --- État ---
var _is_waiting: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons, et met la fenêtre à jour chaque seconde : les Coins continuent de monter derrière.
func _ready():
	%CloseButton.pressed.connect(hide)
	%PrestigeTreeButton.pressed.connect(func(): prestige_tree_requested.emit())
	%PrestigeButton.pressed.connect(_do_prestige)
	visibility_changed.connect(_on_visibility_changed)
	var timer = Timer.new()
	timer.autostart = true
	timer.timeout.connect(_refresh)
	add_child(timer)


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 À l'ouverture, met la fenêtre à jour et prend le clavier (sans montrer de contour).
func _on_visibility_changed():
	if is_visible_in_tree():
		_refresh()
		%CloseButton.grab_focus(true)

# 🔹 Fait le prestige, ferme la fenêtre et annonce les points reçus. La première fois, dit où les dépenser.
func _do_prestige():
	if _is_waiting:
		return
	_is_waiting = true
	_refresh()
	var result = await Backend.prestige()
	_is_waiting = false
	_refresh()
	if not result.ok:
		return
	hide()
	DataManager.notify("Prestige : + %s !" % TreeTexts.format_points(int(result.points)))
	if DataManager.prestiges == 1:
		DataManager.notify(FIRST_PRESTIGE_HINT)


# --- Méthodes Internes ---

# 🔹 Met à jour les points à gagner et les textes, si la fenêtre est visible.
func _refresh():
	if not is_visible_in_tree():
		return
	var points = DataManager.get_pending_points()
	%PointsLabel.text = "+ %s" % TreeTexts.format_points(points)
	%NextPointLabel.text = "Prochain point à %s Coins gagnés depuis le dernier rebirth (tu en es à %s)" % [
		NumberFormat.format_short(_get_next_point_coins(points)), NumberFormat.format_short(DataManager.cycle_coins)
	]
	var kept_pets = int(DataManager.bonuses.kept_pets)
	%LostPetsLabel.text = "Tes pets normaux, changés en poussière"
	if kept_pets == 1:
		%LostPetsLabel.text += ", sauf le meilleur"
	elif kept_pets > 1:
		%LostPetsLabel.text += ", sauf les %d meilleurs" % kept_pets
	%StartCoinsLabel.visible = DataManager.bonuses.start_coins > 0.0
	%StartCoinsLabel.text = "Tu recommences avec %s Coins." % NumberFormat.format_short(DataManager.bonuses.start_coins)
	%KeptTreeLabel.visible = DataManager.prestiges > 0
	%PrestigeTreeButton.visible = DataManager.prestiges > 0
	%PrestigeButton.disabled = points == 0 or _is_waiting

# 🔹 Retourne les Coins qui donneront un point de plus.
func _get_next_point_coins(pending_points: int) -> float:
	return GameConfig.get_prestige_coins(DataManager.received_points + pending_points + 1)
