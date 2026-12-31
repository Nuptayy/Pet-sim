# OptionsMenu.gd
extends PanelContainer

# --- Signaux ---
signal back_pressed
signal graphic_settings_changed(quality_index)
signal language_changed

# --- Constantes ---
const Language = preload("res://Scripts/Language.gd")
const DISPLAY_MODES = [
	{"text": "Windowed", "mode": Window.MODE_WINDOWED},
	{"text": "Borderless", "mode": Window.MODE_FULLSCREEN},
	{"text": "Fullscreen", "mode": Window.MODE_EXCLUSIVE_FULLSCREEN}
]
const NO_FPS_LIMIT = "Unlimited"

# --- Références aux Nœuds ---
@onready var language_button: OptionButton = %LanguageButton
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
		display_mode_button.set_item_text(0, "Windowed (forced by the editor)")
		display_mode_button.disabled = true
	_connect_signals()
	visibility_changed.connect(_on_visibility_changed)

# 🔹 Hors d'un changement en cours, la case du mode privé suit ce que le serveur a gardé : sa réponse peut arriver après un changement d'écran.
func _process(_delta: float):
	if is_visible_in_tree() and not %PrivateModeCheckbox.disabled:
		%PrivateModeCheckbox.set_pressed_no_signal(DataManager.is_private)


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Charge l'état actuel des paramètres lorsque le menu devient visible.
func _on_visibility_changed():
	if is_visible_in_tree():
		_load_and_display_settings()

# 🔹 Change la langue du jeu. Les textes fixes suivent tout seuls ; en pleine partie, main.gd refait ses écrans.
func _on_language_changed(index: int):
	if _is_loading_settings: return
	var language = Language.NAMES.keys()[index]
	SaveManager.update_setting("display/language", language)
	Language.apply(language)
	language_changed.emit()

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
	if selected_text != NO_FPS_LIMIT:
		new_limit = selected_text.to_int()
	Engine.max_fps = new_limit
	SaveManager.update_setting("display/fps_limit", new_limit)

# 🔹 Active ou désactive la confirmation avant de supprimer un pet.
func _on_confirm_delete_toggled(is_on: bool):
	if _is_loading_settings: return
	SaveManager.update_setting("gameplay/confirm_delete", is_on)

# 🔹 Ouvre ou ferme le profil du joueur aux autres, la case bloquée jusqu'à la réponse.
func _on_private_mode_toggled(is_on: bool):
	%PrivateModeCheckbox.disabled = true
	await Backend.set_private_mode(is_on)
	%PrivateModeCheckbox.disabled = false


# --- Méthodes Internes ---

# 🔹 Remplit les listes déroulantes avec les options disponibles.
func _populate_option_buttons():
	for language in Language.NAMES:
		language_button.add_item(Language.NAMES[language])
	for display_mode in DISPLAY_MODES:
		display_mode_button.add_item(display_mode.text)
	quality_button.add_item("Low")
	quality_button.add_item("Medium")
	quality_button.add_item("High")
	fps_limit_button.add_item("30")
	fps_limit_button.add_item("60")
	fps_limit_button.add_item("120")
	fps_limit_button.add_item("240")
	fps_limit_button.add_item(NO_FPS_LIMIT)

# 🔹 Connecte les signaux de tous les contrôles de l'interface utilisateur.
func _connect_signals():
	language_button.item_selected.connect(_on_language_changed)
	display_mode_button.item_selected.connect(_on_display_mode_changed)
	quality_button.item_selected.connect(_on_quality_changed)
	vsync_checkbox.toggled.connect(_on_vsync_toggled)
	fps_limit_button.item_selected.connect(_on_fps_limit_changed)
	confirm_delete_checkbox.toggled.connect(_on_confirm_delete_toggled)
	%PrivateModeCheckbox.toggled.connect(_on_private_mode_toggled)
	%BackButton.pressed.connect(func(): back_pressed.emit())

# 🔹 Affiche l'état réel de la fenêtre et du moteur (mode d'affichage, VSync, FPS) et les autres paramètres enregistrés.
func _load_and_display_settings():
	_is_loading_settings = true
	language_button.select(Language.NAMES.keys().find(TranslationServer.get_locale()))
	display_mode_button.select(_get_display_mode_index(get_window().mode))
	vsync_checkbox.button_pressed = DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	var fps_text = NO_FPS_LIMIT if Engine.max_fps == 0 else str(Engine.max_fps)
	for i in range(fps_limit_button.item_count):
		if fps_limit_button.get_item_text(i) == fps_text:
			fps_limit_button.select(i)
			break
	quality_button.select(SaveManager.load_setting("display/quality_index", 2))
	confirm_delete_checkbox.button_pressed = SaveManager.load_setting("gameplay/confirm_delete", true)
	%TypeLuckSetting.visible = DataManager.can_set_type_luck()
	await get_tree().process_frame
	_is_loading_settings = false

# 🔹 Retourne l'entrée de la liste qui correspond au mode réel de la fenêtre (agrandie ou réduite comptent comme fenêtré).
func _get_display_mode_index(window_mode: int) -> int:
	for i in range(DISPLAY_MODES.size()):
		if DISPLAY_MODES[i].mode == window_mode:
			return i
	return 0
