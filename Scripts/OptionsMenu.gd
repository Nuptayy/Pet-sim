# OptionsMenu.gd
extends PanelContainer

# --- Signaux ---
signal back_pressed
signal graphic_settings_changed(quality_index)

# --- Constantes ---
const DISPLAY_MODES = [
	{"text": "Fenêtré", "mode": Window.MODE_WINDOWED},
	{"text": "Fenêtré sans bordure", "mode": Window.MODE_FULLSCREEN},
	{"text": "Plein écran", "mode": Window.MODE_EXCLUSIVE_FULLSCREEN}
]

# --- Références aux Nœuds ---
@onready var display_mode_button: OptionButton = %DisplayModeButton
@onready var quality_button: OptionButton = %QualityButton
@onready var vsync_checkbox: CheckBox = %VsyncCheckbox
@onready var fps_limit_button: OptionButton = %FpsLimitButton
@onready var confirm_delete_checkbox: CheckBox = %ConfirmDeleteCheckbox

# --- État ---
var _is_loading_settings = false # Verrou pour éviter les signaux au chargement


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Initialise le menu, remplit les listes d'options et connecte les signaux (pas de mode d'affichage sur mobile, et un seul dans l'éditeur).
func _ready():
	display_mode_button.get_parent().visible = not OS.has_feature("mobile")
	_populate_option_buttons()
	if not SaveManager.can_change_window():
		display_mode_button.set_item_text(0, "Fenêtré (imposé par l'éditeur)")
		display_mode_button.disabled = true
	_connect_signals()
	visibility_changed.connect(_on_visibility_changed)

# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Charge l'état actuel des paramètres lorsque le menu devient visible.
func _on_visibility_changed():
	if visible:
		_load_and_display_settings()

# 🔹 Change le mode d'affichage sur l'écran où se trouve le jeu, après avoir retenu la taille de la fenêtre actuelle.
func _on_display_mode_changed(index: int):
	if _is_loading_settings: return
	var new_mode = DISPLAY_MODES[index].mode
	SaveManager.save_options()
	SaveManager.update_setting("display/window_mode", new_mode)
	SaveManager.apply_window_mode(new_mode, get_window().current_screen)

# 🔹 Modifie le préréglage de qualité graphique.
func _on_quality_changed(index: int):
	if _is_loading_settings: return
	graphic_settings_changed.emit(index)
	SaveManager.update_setting("display/quality_index", index)

# 🔹 Active ou désactive la synchronisation verticale (VSync).
func _on_vsync_toggled(is_on: bool):
	if _is_loading_settings: return
	var new_mode = DisplayServer.VSYNC_ENABLED if is_on else DisplayServer.VSYNC_DISABLED
	DisplayServer.window_set_vsync_mode(new_mode)
	SaveManager.update_setting("display/vsync_mode", new_mode)

# 🔹 Modifie la limite de FPS du moteur.
func _on_fps_limit_changed(index: int):
	if _is_loading_settings: return
	var selected_text = fps_limit_button.get_item_text(index)
	var new_limit = 0
	if selected_text != "Illimité":
		new_limit = selected_text.to_int()
	Engine.max_fps = new_limit
	SaveManager.update_setting("display/fps_limit", new_limit)

# 🔹 Active ou désactive la confirmation avant de supprimer un pet.
func _on_confirm_delete_toggled(is_on: bool):
	if _is_loading_settings: return
	SaveManager.update_setting("gameplay/confirm_delete", is_on)


# --- Méthodes Internes ---

# 🔹 Remplit les listes déroulantes avec les options disponibles.
func _populate_option_buttons():
	for display_mode in DISPLAY_MODES:
		display_mode_button.add_item(display_mode.text)
	quality_button.add_item("Basse")
	quality_button.add_item("Moyenne")
	quality_button.add_item("Haute")
	fps_limit_button.add_item("30")
	fps_limit_button.add_item("60")
	fps_limit_button.add_item("120")
	fps_limit_button.add_item("240")
	fps_limit_button.add_item("Illimité")

# 🔹 Connecte les signaux de tous les contrôles de l'interface utilisateur.
func _connect_signals():
	display_mode_button.item_selected.connect(_on_display_mode_changed)
	quality_button.item_selected.connect(_on_quality_changed)
	vsync_checkbox.toggled.connect(_on_vsync_toggled)
	fps_limit_button.item_selected.connect(_on_fps_limit_changed)
	confirm_delete_checkbox.toggled.connect(_on_confirm_delete_toggled)
	%BackButton.pressed.connect(func(): back_pressed.emit())

# 🔹 Affiche l'état réel de la fenêtre et du moteur (mode d'affichage, VSync, FPS) et les autres paramètres enregistrés.
func _load_and_display_settings():
	_is_loading_settings = true
	display_mode_button.select(_get_display_mode_index(get_window().mode))
	vsync_checkbox.button_pressed = DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	var fps_text = "Illimité" if Engine.max_fps == 0 else str(Engine.max_fps)
	for i in range(fps_limit_button.item_count):
		if fps_limit_button.get_item_text(i) == fps_text:
			fps_limit_button.select(i)
			break
	quality_button.select(SaveManager.load_setting("display/quality_index", 2))
	confirm_delete_checkbox.button_pressed = SaveManager.load_setting("gameplay/confirm_delete", true)
	await get_tree().process_frame
	_is_loading_settings = false

# 🔹 Retourne l'entrée de la liste qui correspond au mode réel de la fenêtre (agrandie ou réduite comptent comme fenêtré).
func _get_display_mode_index(window_mode: int) -> int:
	for i in range(DISPLAY_MODES.size()):
		if DISPLAY_MODES[i].mode == window_mode:
			return i
	return 0
