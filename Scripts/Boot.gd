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
const UPDATE_ATTEMPTS = 3
const UPDATE_RETRY_SECONDS = 3.0

# --- État Partagé ---
static var _is_launched: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Au premier lancement, applique les options et regarde si le jeu est déjà ouvert ou installé. Ensuite, se connecte au serveur.
func _ready():
	# Le nom du projet garde sa faute : le dossier des données du joueur en dépend.
	get_window().title = GameFiles.GAME_NAME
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
		_show_step("Loading your game...")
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
	_show_step("The game is already open: check your taskbar.\nThis window is about to close.")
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
		_show_step(tr("A new version of the game is out: you need to install it to keep playing.\nYour version: %s. New version: %s.") % [
			GameConfig.get_client_version(), result.get("min_client_version", GameConfig.min_client_version)
		])
	else:
		_show_step("The server has a problem. Try again in a moment.")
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
		_show_step("Install the game on this PC?\nIt gets a shortcut on your desktop and updates itself.")
		%InstallButton.show()
		%PlayButton.show()

# 🔹 Installe le jeu sur ce PC, puis ouvre le jeu installé à la place de celui-ci.
func _install():
	_hide_buttons()
	_show_step("Installing the game...")
	# Le temps d'afficher ce texte : la copie bloque ensuite le jeu un instant.
	for i in range(2):
		await get_tree().process_frame
	if await GameFiles.install(GameConfig.get_client_version()):
		_relaunch(GameFiles.get_install_path())
		return
	_show_step("The game couldn't be installed. Check your free disk space, then try again.")
	%InstallButton.show()
	%PlayButton.show()

# 🔹 Met à jour le jeu installé, puis le relance. Un échec qui peut passer tout seul est réessayé avant d'être montré.
func _update():
	var updater = Updater.new()
	add_child(updater)
	var step = tr("Updating the game to version %s...") % GameConfig.min_client_version
	var error = ""
	_show_step(step)
	%ProgressBar.show()
	for attempt in range(1, UPDATE_ATTEMPTS + 1):
		%ProgressBar.value = 0.0
		if attempt > 1:
			_show_step("%s\n%s" % [step, tr("That didn't work, trying again (%d of %d).") % [attempt, UPDATE_ATTEMPTS]])
			%QuitButton.show()
			await get_tree().create_timer(UPDATE_RETRY_SECONDS).timeout
		error = await updater.update(GameConfig.get_client_version(), GameConfig.min_client_version, func(ratio): %ProgressBar.value = ratio)
		if not error in Updater.TEMPORARY_ERRORS:
			break
	updater.queue_free()
	%ProgressBar.hide()
	if error.is_empty():
		_relaunch(OS.get_executable_path(), GameFiles.read_version(OS.get_executable_path()))
		return
	_show_step("%s\n%s" % [tr("A new version of the game is out, but it couldn't be installed."), tr(Updater.ERROR_MESSAGES[error])])
	%RetryButton.show()
	%DownloadButton.show()
	%QuitButton.show()

# 🔹 Ouvre le jeu installé et ferme celui-ci. updated_version : la version qui vient d'être installée, après une mise à jour.
func _relaunch(exe_path: String, updated_version: String = ""):
	_hide_buttons()
	_show_step("Restarting the game...")
	# Avant de lancer l'autre fenêtre : elle s'ouvre avec la même taille.
	SaveManager.save_options()
	if GameFiles.launch(exe_path, updated_version):
		await get_tree().create_timer(RELAUNCH_SECONDS).timeout
		Backend.quit()
		return
	_show_step("The game is ready: close this window, then start it from your desktop.")
	%QuitButton.show()
