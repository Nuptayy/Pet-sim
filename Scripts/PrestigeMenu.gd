# PrestigeMenu.gd
# La fenêtre du prestige : les points à gagner, ce que le joueur perd et ce qu'il garde.
extends "res://Scripts/OverlayMenu.gd"

# --- Signaux ---
signal prestige_tree_requested

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const Dust = preload("res://Scripts/Dust.gd")
const TreeTexts = preload("res://Scripts/TreeTexts.gd")
const FIRST_PRESTIGE_HINT = "Spend your points in the Prestige Tree, at the top right of the Gem Tree."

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

# 🔹 Fait le prestige, ferme la fenêtre et annonce les points et la poussière reçus. La première fois, dit où les dépenser.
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
	DataManager.notify(Dust.add_line(tr("Prestige: + %s!") % TreeTexts.format_points(int(result.points)), result.dust))
	if not result.get("nodes", []).is_empty():
		DataManager.notify(TreeTexts.get_auto_purchase_text(result.nodes.size()))
	if DataManager.prestiges == 1:
		DataManager.notify(tr(FIRST_PRESTIGE_HINT))


# --- Méthodes Internes ---

# 🔹 Met à jour les points à gagner et les textes, si la fenêtre est visible.
func _refresh():
	if not is_visible_in_tree():
		return
	var points = DataManager.get_pending_points()
	%PointsLabel.text = "+ %s" % TreeTexts.format_points(points)
	%NextPointLabel.text = tr("Next point at %s Coins earned since your last rebirth (you're at %s)") % [
		NumberFormat.format_short(DataManager.get_next_point_coins()), NumberFormat.format_short(DataManager.cycle_coins)
	]
	var kept_pets = int(DataManager.bonuses.kept_pets)
	var keeps_all_pets = DataManager.bonuses.get("keeps_all_pets", false)
	%KeptPetsLabel.text = "All your pets" if keeps_all_pets else "Your secret pets"
	%LostPetsLabel.visible = not keeps_all_pets
	%LostPetsLabel.text = "Your pets, turned into dust"
	if kept_pets == 1:
		%LostPetsLabel.text = "Your pets, turned into dust, except the best one"
	elif kept_pets > 1:
		%LostPetsLabel.text = tr("Your pets, turned into dust, except the best %d") % kept_pets
	%StartCoinsLabel.visible = DataManager.bonuses.start_coins > 0.0
	%StartCoinsLabel.text = tr("You start over with %s Coins.") % NumberFormat.format_short(DataManager.bonuses.start_coins)
	%KeptTreeLabel.visible = DataManager.prestiges > 0
	%PrestigeTreeButton.visible = DataManager.prestiges > 0
	%PrestigeButton.disabled = points == 0 or _is_waiting
