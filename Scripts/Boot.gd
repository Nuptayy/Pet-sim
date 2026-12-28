# Boot.gd
extends Control

# --- Constantes ---
const GameFiles = preload("res://Scripts/GameFiles.gd")
const Updater = preload("res://Scripts/Updater.gd")
const Activity = preload("res://Scripts/Activity.gd")
const MAIN_MENU_PATH = "res://Scenes/Main_menu.tscn"
const GAME_PATH = "res://Scenes/Main.tscn"
const LOGIN_SCENE_PATH = "res://Scenes/LoginScreen.tscn"
const SECOND_WINDOW_SECONDS = 3.0
# Le temps que l'autre fenêtre s'ouvre avant que celle-ci se ferme : le jeu ne disparaît pas de l'écran.
const RELAUNCH_SECONDS = 2.0

# --- État Partagé ---
static var _is_launched: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Au premier lancement, applique les options et regarde si le jeu est déjà ouvert ou installé. Ensuite, se connecte au serveur.
func _ready():
	%InstallButton.pressed.connect(_install)
	%PlayButton.pressed.connect(_start)
	%RetryButton.pressed.connect(_start)
	%DownloadButton.pressed.connect(func(): OS.shell_open(Updater.RELEASES_URL + "/latest"))
	%QuitButton.pressed.connect(Backend.quit)
	if _is_launched:
		_start()
		return
	_is_launched = true
	SaveManager.load_options()
	if not GameFiles.take_lock():
		_close_second_window()
		return
	if GameFiles.is_downloaded_exe():
		_open_downloaded_game()
		return
	if GameFiles.is_installed_game():
		GameFiles.delete_leftovers(OS.get_executable_path())
	Activity.read_previous_window(not GameFiles.get_updated_version().is_empty())
	_start()


# --- Lancement ---

# 🔹 Charge la configuration puis la partie, et ouvre le menu principal, la partie qu'une mise à jour a interrompue, ou l'écran de connexion.
func _start():
	_hide_buttons()
	var result = await Backend.connect_to_server(_show_step)
	if result.ok:
		_show_step("Chargement de la partie...")
		result = await Backend.load_game()
	if result.ok:
		get_tree().change_scene_to_file(MAIN_MENU_PATH if Activity.get_current().is_empty() else GAME_PATH)
	elif result.error == "login_required":
		Activity.forget()
		get_tree().change_scene_to_file(LOGIN_SCENE_PATH)
	elif result.error in ["config_changed", "login_changed"]:
		_start()
	elif result.error == "client_outdated" and GameFiles.is_installed_game():
		_update()
	else:
		_show_problem(result)

# 🔹 Prévient que le jeu est déjà ouvert, puis ferme cette fenêtre.
func _close_second_window():
	_show_step("Le jeu est déjà ouvert : regarde dans ta barre des tâches.\nCette fenêtre va se fermer.")
	await get_tree().create_timer(SECOND_WINDOW_SECONDS).timeout
	get_tree().quit()

# 🔹 Affiche l'étape en cours.
func _show_step(text: String):
	%StatusLabel.text = text

# 🔹 Cache tous les boutons et l'avancement du téléchargement.
func _hide_buttons():
	for control in [%ProgressBar, %InstallButton, %PlayButton, %RetryButton, %DownloadButton, %QuitButton]:
		control.hide()

# 🔹 Explique pourquoi le jeu ne peut pas démarrer, avec les boutons utiles.
func _show_problem(result: Dictionary):
	var is_outdated = result.error == "client_outdated"
	if is_outdated:
		_show_step("Une nouvelle version du jeu est sortie : il faut l'installer pour continuer.\nTa version : %s. Nouvelle version : %s." % [
			GameConfig.get_client_version(), result.get("min_client_version", GameConfig.min_client_version)
		])
	else:
		_show_step("Le serveur a un problème. Réessaie dans un moment.")
	# L'exe téléchargé s'installe tel quel : c'est le jeu installé qui se met ensuite à jour.
	%InstallButton.visible = is_outdated and GameFiles.is_downloaded_exe()
	%DownloadButton.visible = is_outdated and not %InstallButton.visible
	%RetryButton.visible = not is_outdated
	%QuitButton.show()


# --- Installation et Mise à Jour ---

# 🔹 Depuis l'exe téléchargé : ouvre le jeu déjà installé s'il est plus récent, le remplace sinon, ou propose de l'installer.
func _open_downloaded_game():
	var installed_version = GameFiles.get_installed_version()
	if GameFiles.is_newer(installed_version, GameConfig.get_client_version()):
		_relaunch(GameFiles.get_install_path())
	elif not installed_version.is_empty():
		_install()
	else:
		_show_step("Installer le jeu sur ce PC ?\nIl aura un raccourci sur ton bureau et se mettra à jour tout seul.")
		%InstallButton.show()
		%PlayButton.show()

# 🔹 Installe le jeu sur ce PC, puis ouvre le jeu installé à la place de celui-ci.
func _install():
	_hide_buttons()
	_show_step("Installation du jeu...")
	# Le temps d'afficher ce texte : la copie bloque ensuite le jeu un instant.
	for i in range(2):
		await get_tree().process_frame
	if GameFiles.install(GameConfig.get_client_version()):
		_relaunch(GameFiles.get_install_path())
		return
	_show_step("Le jeu n'a pas pu être installé. Vérifie la place sur ton disque, puis réessaie.")
	%InstallButton.show()
	%PlayButton.show()

# 🔹 Met à jour le jeu installé, puis le relance.
func _update():
	var updater = Updater.new()
	add_child(updater)
	_show_step("Mise à jour du jeu vers la version %s..." % GameConfig.min_client_version)
	%ProgressBar.value = 0.0
	%ProgressBar.show()
	var error = await updater.update(GameConfig.get_client_version(), GameConfig.min_client_version, func(ratio): %ProgressBar.value = ratio)
	updater.queue_free()
	%ProgressBar.hide()
	if error.is_empty():
		_relaunch(OS.get_executable_path(), GameFiles.read_version(OS.get_executable_path()))
		return
	_show_step("Une nouvelle version du jeu est sortie, mais elle n'a pas pu être installée.\n" + Updater.ERROR_MESSAGES[error])
	%RetryButton.show()
	%DownloadButton.show()
	%QuitButton.show()

# 🔹 Ouvre le jeu installé et ferme celui-ci. updated_version : la version qui vient d'être installée, après une mise à jour.
func _relaunch(exe_path: String, updated_version: String = ""):
	_hide_buttons()
	_show_step("Redémarrage du jeu...")
	# Avant de lancer l'autre fenêtre : elle s'ouvre avec la même taille.
	SaveManager.save_options()
	if GameFiles.launch(exe_path, updated_version):
		await get_tree().create_timer(RELAUNCH_SECONDS).timeout
		Backend.quit()
		return
	_show_step("Le jeu est prêt : ferme cette fenêtre, puis lance-le depuis ton bureau.")
	%QuitButton.show()
