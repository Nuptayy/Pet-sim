# LuckSetting.gd
# Une ligne du menu Options : la part de ses bonus de luck, ou de Type Luck, que le joueur utilise pour ouvrir les œufs.
extends HBoxContainer

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const LUCK_NAME = "Luck used"
const LUCK_TOOLTIP = "How much of your luck bonuses is used to hatch eggs.\nWith a lot of luck, common pets disappear from the eggs:\nlower this setting to find them again.\nYour Secret Luck stays the same."
const TYPE_LUCK_NAME = "Type Luck used"
const TYPE_LUCK_TOOLTIP = "How much of your Type Luck bonuses is used to hatch eggs.\nWith a lot of Type Luck, Classic pets disappear from the eggs:\nlower this setting to find them again."

# --- Propriétés Exportées ---
@export var is_type_luck: bool = false

# --- Références aux Nœuds ---
@onready var slider: HSlider = %Slider
@onready var send_timer: Timer = %SendTimer

# --- État ---
var _requests: int = 0


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Écrit les textes de la ligne et connecte ses signaux.
func _ready():
	%NameLabel.text = TYPE_LUCK_NAME if is_type_luck else LUCK_NAME
	tooltip_text = TYPE_LUCK_TOOLTIP if is_type_luck else LUCK_TOOLTIP
	slider.value_changed.connect(_on_value_changed)
	send_timer.timeout.connect(_send)
	visibility_changed.connect(_send_last_choice)

# 🔹 Tant que le joueur ne choisit rien, suit la part que le serveur utilise : sa réponse peut arriver après un changement d'écran, ou
# son refus remettre l'ancienne.
func _process(_delta: float):
	if is_visible_in_tree() and _requests == 0 and send_timer.is_stopped():
		_show_used()

# 🔹 Fermer le jeu envoie aussi un choix en attente, tant que la requête peut encore partir.
func _notification(what: int):
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_send_last_choice()

# 🔹 Changer de langue refait l'écran : un choix en attente part avant.
func _exit_tree():
	_send_last_choice()


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Montre la part choisie pendant que le slider bouge. Elle est envoyée au serveur une fois qu'il s'arrête.
func _on_value_changed(percent: float):
	_show_value(int(percent))
	send_timer.start()

# 🔹 Envoie un choix encore en attente quand le menu se ferme ou disparaît.
func _send_last_choice():
	if not send_timer.is_stopped():
		_send()

# 🔹 Envoie la part choisie au serveur. La ligne ne la suit de nouveau qu'après sa réponse.
func _send():
	send_timer.stop()
	_requests += 1
	if is_type_luck:
		await Backend.set_type_luck_percent(int(slider.value))
	else:
		await Backend.set_luck_percent(int(slider.value))
	_requests -= 1


# --- Méthodes Internes ---

# 🔹 Place le slider sur la part que le serveur utilise.
func _show_used():
	var percent = DataManager.type_luck_percent if is_type_luck else DataManager.luck_percent
	slider.set_value_no_signal(percent)
	_show_value(percent)

# 🔹 Écrit une part des bonus, et le multiplicateur que cela donne.
func _show_value(percent: int):
	var boost = DataManager.get_type_luck_boost_at(percent) if is_type_luck else DataManager.get_luck_boost_at(percent)
	%ValueLabel.text = "%d%%  (%s)" % [percent, NumberFormat.format_multiplier(boost)]
