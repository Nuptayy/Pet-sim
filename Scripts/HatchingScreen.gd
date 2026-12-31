# HatchingScreen.gd
extends PanelContainer

# --- Signaux ---
signal hatch_requested(egg_name, count)
signal auto_delete_requested(egg_name)

# --- Constantes ---
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const EGG_PANEL_SCENE = preload("res://Scenes/EggPanel.tscn")

# --- Références aux Nœuds ---
@onready var egg_list_container: VBoxContainer = %EggList
@onready var auto_delete_menu = %AutoDeleteMenu

# --- État ---
var selected_egg_name: String = ""
var egg_panels: Array[PanelContainer] = []
# Ce dont dépend la liste des œufs : elle n'est reconstruite que si cela change.
var _shown_state: Array = []


# --- Méthodes Publiques ---

# 🔹 Construit la liste des œufs ouverts, puis du prochain que donnera un rebirth. Rien n'est refait si elle n'a pas changé.
func setup(hatching_logic_node: Node):
	var new_state = [hatching_logic_node.NumberOfEggMax, DataManager.rebirths, DataManager.get_upgrade_level("offline_rewards")]
	if new_state == _shown_state:
		_update_all_offline_targets()
		return
	_shown_state = new_state
	PetVisuals.clear_children(egg_list_container)
	egg_panels.clear()
	for egg_def in GameConfig.egg_definitions.filter(func(egg): return egg.available):
		var panel = EGG_PANEL_SCENE.instantiate()
		egg_list_container.add_child(panel)
		if not DataManager.is_egg_open(egg_def):
			panel.setup_locked(egg_def)
			break
		panel.setup(egg_def, hatching_logic_node.NumberOfEggMax)
		egg_panels.append(panel)
		panel.hatch_requested.connect(_on_panel_hatch_requested)
		panel.select_requested.connect(_on_egg_selected)
		panel.auto_delete_requested.connect(auto_delete_requested.emit)
		panel.offline_target_requested.connect(_on_offline_target_requested)
		panel.hunt_requested.connect(_on_hunt_requested)
	_update_all_offline_targets()
	if egg_panels.is_empty():
		return
	if selected_egg_name.is_empty():
		selected_egg_name = SaveManager.load_setting("gameplay/selected_egg", "")
	var egg_to_select = egg_panels[0].egg_name
	for panel in egg_panels:
		if panel.egg_name == selected_egg_name:
			egg_to_select = selected_egg_name
	_on_egg_selected(egg_to_select)
	_scroll_to_selected_egg()

# 🔹 Retourne le nom de l'œuf actuellement sélectionné.
func get_selected_egg_name() -> String:
	return selected_egg_name


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Relaye la demande d'éclosion d'un panneau vers la scène principale.
func _on_panel_hatch_requested(egg_name: String, count: int):
	hatch_requested.emit(egg_name, count)

# 🔹 Met à jour l'état de sélection lorsqu'un œuf est choisi, et le retient sur ce PC pour la prochaine fois.
func _on_egg_selected(egg_name: String):
	selected_egg_name = egg_name
	if SaveManager.load_setting("gameplay/selected_egg", "") != egg_name:
		SaveManager.update_setting("gameplay/selected_egg", egg_name)
	for panel in egg_panels:
		panel.set_selected(panel.egg_name == selected_egg_name)

# 🔹 Demande au backend de définir la cible de l'éclosion hors ligne.
func _on_offline_target_requested(egg_name: String):
	await Backend.set_offline_hatch_target(egg_name)
	_update_all_offline_targets()

# 🔹 Demande au backend de traquer un secret (vide : aucun). Tous les œufs montrent ensuite celui que le serveur a gardé.
func _on_hunt_requested(pet_name: String):
	await Backend.set_hunted_secret(pet_name)
	for panel in egg_panels:
		panel.refresh_hunt()

# 🔹 Montre l'œuf choisi dans la liste, une fois ses panneaux placés.
func _scroll_to_selected_egg():
	await get_tree().process_frame
	for panel in egg_panels:
		if is_instance_valid(panel) and panel.egg_name == selected_egg_name:
			%EggScroll.ensure_control_visible(panel)

# 🔹 Met à jour l'état visuel de tous les boutons de cible hors ligne.
func _update_all_offline_targets():
	for panel in egg_panels:
		panel.set_as_offline_target(panel.egg_name == DataManager.offline_hatch_target)
