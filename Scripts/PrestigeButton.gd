# PrestigeButton.gd
# Le bouton « Prestige » de l'écran d'ouverture : une jauge jusqu'au premier point, puis les points à gagner.
extends Button

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const TreeTexts = preload("res://Scripts/TreeTexts.gd")
const READY_COLOR = Color("ffd43b")
const WAITING_COLOR = Color(1.0, 1.0, 1.0, 0.7)


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Suit les Coins chaque seconde, et tout de suite après un prestige ou un achat dans l'arbre.
func _ready():
	var timer = Timer.new()
	timer.autostart = true
	timer.timeout.connect(_refresh)
	add_child(timer)
	visibility_changed.connect(_refresh)
	DataManager.prestige_changed.connect(_refresh)
	_refresh()


# --- Méthodes Internes ---

# 🔹 Met à jour le texte et la jauge, si le bouton est visible.
func _refresh():
	if not is_visible_in_tree():
		return
	var points = DataManager.get_pending_points()
	var next_coins = GameConfig.get_prestige_coins(DataManager.received_points + points + 1)
	# La jauge n'a de sens qu'avant le premier point : ensuite, ils arrivent de plus en plus vite.
	%Gauge.visible = DataManager.received_points + points == 0
	%Gauge.value = DataManager.cycle_coins / next_coins
	if points > 0:
		%StatusLabel.text = "+ %s" % TreeTexts.format_points(points)
	elif %Gauge.visible:
		%StatusLabel.text = "%s / %s Coins" % [NumberFormat.format_short(DataManager.cycle_coins), NumberFormat.format_short(next_coins)]
	else:
		%StatusLabel.text = "Prochain point : %s Coins" % NumberFormat.format_short(next_coins)
	%StatusLabel.add_theme_color_override("font_color", READY_COLOR if points > 0 else WAITING_COLOR)
