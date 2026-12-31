# main_menu.gd
extends Control

# --- Références aux Nœuds ---
@onready var options_menu: PanelContainer = %OptionsMenu
@onready var account_menu: PanelContainer = %AccountMenu
@onready var main_buttons: VBoxContainer = %MainButtons


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Initialise le menu principal et connecte les boutons (les gains passifs continuent pendant le menu).
func _ready():
	Backend.set_in_menu(true)
	options_menu.hide()
	account_menu.hide()
	%StartButton.pressed.connect(_on_play_game_pressed)
	%AccountButton.pressed.connect(_on_account_pressed)
	options_menu.back_pressed.connect(_on_submenu_back_pressed)
	account_menu.back_pressed.connect(_on_submenu_back_pressed)

# 🔹 Échap revient d'un sous-menu aux boutons principaux.
func _input(event: InputEvent):
	if event.is_action_pressed("pause") and not main_buttons.visible:
		_on_submenu_back_pressed()


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Lance la scène de jeu principale.
func _on_play_game_pressed():
	get_tree().change_scene_to_file("res://Scenes/LoadingScreen.tscn")

# 🔹 Affiche le sous-menu des options et cache les boutons principaux.
func _on_options_pressed():
	main_buttons.hide()
	options_menu.show()

# 🔹 Affiche le sous-menu du compte et cache les boutons principaux.
func _on_account_pressed():
	main_buttons.hide()
	account_menu.show()

# 🔹 Ferme l'application, comme la croix de la fenêtre.
func _on_exit_pressed():
	Backend.quit()

# 🔹 Gère le retour depuis un sous-menu (options ou compte).
func _on_submenu_back_pressed():
	options_menu.hide()
	account_menu.hide()
	main_buttons.show()
