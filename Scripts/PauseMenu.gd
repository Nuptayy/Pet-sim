# PauseMenu.gd
extends CanvasLayer

# --- Signaux ---
signal continue_game
signal return_to_main_menu

# --- Références aux Nœuds ---
@onready var options_menu: PanelContainer = %OptionsMenu
@onready var stats_page: PanelContainer = %StatsPage
@onready var main_buttons: VBoxContainer = %MainButtons


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Initialise le menu, connecte les signaux et s'assure qu'il est invisible au départ.
func _ready():
	hide()
	options_menu.hide()
	stats_page.hide()
	%ContinueButton.pressed.connect(_on_continue_pressed)
	%StatsButton.pressed.connect(func(): _show_submenu(stats_page))
	%OptionsButton.pressed.connect(func(): _show_submenu(options_menu))
	%SaveAndExitButton.pressed.connect(_on_return_to_menu_pressed)
	options_menu.back_pressed.connect(_show_main_buttons)
	stats_page.back_pressed.connect(_show_main_buttons)


# --- Méthodes Publiques ---

# 🔹 Affiche le menu, toujours sur ses boutons principaux, ou le cache.
func set_open(is_open: bool):
	if is_open:
		_show_main_buttons()
		show()
	else:
		hide()


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Gère l'action du bouton "Continue". Cacher le menu relâche un bouton encore enfoncé : ce clic-là ne compte pas.
func _on_continue_pressed():
	if visible:
		continue_game.emit()

# 🔹 Gère l'action du bouton "Main menu".
func _on_return_to_menu_pressed():
	return_to_main_menu.emit()


# --- Méthodes de Navigation Interne ---

# 🔹 Affiche un sous-menu spécifique (Options ou Stats).
func _show_submenu(submenu_node: CanvasItem):
	main_buttons.hide()
	submenu_node.show()

# 🔹 Affiche les boutons principaux et cache tous les sous-menus.
func _show_main_buttons():
	options_menu.hide()
	stats_page.hide()
	main_buttons.show()
