# Boot.gd
extends Control

# --- Constantes ---
const MAIN_MENU_PATH = "res://Scenes/Main_menu.tscn"
const LOGIN_SCENE_PATH = "res://Scenes/LoginScreen.tscn"
const DOWNLOAD_URL = "https://github.com/Nuptayy/Pet-sim/releases"

# --- État Partagé ---
static var _options_are_loaded: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Applique les options au premier lancement, puis se connecte au serveur.
func _ready():
	%RetryButton.pressed.connect(_start)
	%DownloadButton.pressed.connect(func(): OS.shell_open(DOWNLOAD_URL))
	%QuitButton.pressed.connect(Backend.quit)
	if not _options_are_loaded:
		SaveManager.load_options()
		_options_are_loaded = true
	_start()


# --- Méthodes Internes ---

# 🔹 Charge la configuration puis la partie, et ouvre le menu principal ou l'écran de connexion.
func _start():
	for button in [%RetryButton, %DownloadButton, %QuitButton]:
		button.hide()
	var result = await Backend.connect_to_server(_show_step)
	if result.ok:
		_show_step("Chargement de la partie...")
		result = await Backend.load_game()
	if result.ok:
		get_tree().change_scene_to_file(MAIN_MENU_PATH)
	elif result.error == "login_required":
		get_tree().change_scene_to_file(LOGIN_SCENE_PATH)
	elif result.error in ["config_changed", "login_changed"]:
		_start()
	else:
		_show_problem(result)

# 🔹 Affiche l'étape en cours.
func _show_step(text: String):
	%StatusLabel.text = text

# 🔹 Explique pourquoi le jeu ne peut pas démarrer, avec les boutons utiles.
func _show_problem(result: Dictionary):
	var is_outdated = result.error == "client_outdated"
	if is_outdated:
		_show_step("Une nouvelle version du jeu est sortie : il faut l'installer pour continuer.\nTa version : %s. Nouvelle version : %s." % [
			GameConfig.get_client_version(), result.get("min_client_version", GameConfig.min_client_version)
		])
	else:
		_show_step("Le serveur a un problème. Réessaie dans un moment.")
	%DownloadButton.visible = is_outdated
	%RetryButton.visible = not is_outdated
	%QuitButton.show()
