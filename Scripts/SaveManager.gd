# SaveManager.gd
# Options enregistrées sur ce PC. La partie, elle, est sur le serveur (voir Backend.gd).
extends Node

# --- Constantes ---
const Language = preload("res://Scripts/Language.gd")
const SAVE_DIR = "user://saves"
const SETTINGS_PATH = "user://saves/settings.cfg"

const MIN_WINDOW_SIZE = Vector2i(640, 360)

const DEFAULT_SETTINGS = {
	"display/window_mode": Window.MODE_WINDOWED,
	"display/window_maximized": true,
	"display/window_size": Vector2i(1280, 720),
	"display/vsync_mode": DisplayServer.VSYNC_ENABLED,
	"display/fps_limit": 0,
	"display/quality_index": 2,
	"display/language": Language.DEFAULT,
	"gameplay/confirm_delete": true
}

# --- État Interne ---
var _settings: ConfigFile


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Avant le premier écran, met le jeu dans la langue du joueur, et rend le fond des infobulles presque opaque : à travers celui de
# Godot, on lit aussi les textes de dessous.
func _ready():
	Language.apply(load_setting("display/language", DEFAULT_SETTINGS["display/language"]))
	ThemeDB.get_default_theme().get_stylebox("panel", "TooltipPanel").bg_color.a = 0.95

# 🔹 Enregistre les options quand l'application passe en arrière-plan (mobile) : elle peut être fermée sans prévenir.
func _notification(what: int):
	if what == NOTIFICATION_APPLICATION_PAUSED:
		save_options()


# --- Options ---

# 🔹 Charge les options depuis le disque et les applique au moteur.
func load_options():
	var config = _get_settings()
	Engine.max_fps = config.get_value("display", "fps_limit", DEFAULT_SETTINGS["display/fps_limit"])
	DisplayServer.window_set_vsync_mode(config.get_value("display", "vsync_mode", DEFAULT_SETTINGS["display/vsync_mode"]))
	apply_window_mode(load_setting("display/window_mode", DEFAULT_SETTINGS["display/window_mode"]), DisplayServer.get_primary_screen())

# 🔹 Applique un mode d'affichage sur un écran : fenêtré (taille et agrandissement retenus), sans bordure ou plein écran.
func apply_window_mode(window_mode: int, screen: int):
	if not can_change_window():
		return
	var window = get_window()
	window.mode = Window.MODE_WINDOWED
	window.current_screen = screen
	if window_mode == Window.MODE_FULLSCREEN or window_mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
		window.mode = window_mode
		return
	# Taille normale d'abord (bornée à l'écran, centrée), pour que « Restaurer » donne une vraie fenêtre.
	var usable_rect = DisplayServer.screen_get_usable_rect(screen)
	var max_size = Vector2i(Vector2(usable_rect.size) * 0.9).max(MIN_WINDOW_SIZE)
	var window_size: Vector2i = load_setting("display/window_size", DEFAULT_SETTINGS["display/window_size"])
	window_size = window_size.clamp(MIN_WINDOW_SIZE, max_size)
	window.size = window_size
	window.position = usable_rect.position + (usable_rect.size - window_size) / 2
	if load_setting("display/window_maximized", DEFAULT_SETTINGS["display/window_maximized"]):
		window.mode = Window.MODE_MAXIMIZED

# 🔹 Enregistre l'état actuel des options sur le disque, dont la taille de la fenêtre et son agrandissement en mode fenêtré.
func save_options():
	var config = _get_settings()
	config.set_value("display", "vsync_mode", DisplayServer.window_get_vsync_mode())
	config.set_value("display", "fps_limit", Engine.max_fps)
	if can_change_window():
		var window = get_window()
		if window.mode == Window.MODE_WINDOWED:
			config.set_value("display", "window_size", window.size)
			config.set_value("display", "window_maximized", false)
		elif window.mode == Window.MODE_MAXIMIZED:
			config.set_value("display", "window_maximized", true)
	_write_settings()

# 🔹 Retourne la valeur d'un paramètre ("section/clé") ou sa valeur par défaut.
func load_setting(key: String, default_value):
	return _get_settings().get_value(key.get_slice("/", 0), key.get_slice("/", 1), default_value)

# 🔹 Modifie un paramètre ("section/clé") et l'enregistre sur le disque.
func update_setting(key: String, value):
	_get_settings().set_value(key.get_slice("/", 0), key.get_slice("/", 1), value)
	_write_settings()

# 🔹 Retourne les paramètres en mémoire, en les lisant sur le disque au premier appel.
func _get_settings() -> ConfigFile:
	if _settings == null:
		_settings = ConfigFile.new()
		_settings.load(SETTINGS_PATH)
	return _settings

# 🔹 Écrit les paramètres en mémoire sur le disque.
func _write_settings():
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	_get_settings().save(SETTINGS_PATH)

# 🔹 Indique si le jeu a sa propre fenêtre : pas sur mobile, ni dans l'onglet Game de l'éditeur, où Godot impose le mode fenêtré.
func can_change_window() -> bool:
	return not OS.has_feature("mobile") and not Engine.is_embedded_in_editor()
