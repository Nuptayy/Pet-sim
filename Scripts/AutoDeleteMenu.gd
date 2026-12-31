# AutoDeleteMenu.gd
extends "res://Scripts/OverlayMenu.gd"

# --- Constantes ---
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const ROW_SCENE = preload("res://Scenes/PetFilterRow.tscn")

# --- État ---
var current_egg_name: String
var _filters_being_saved: Dictionary = {}


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les signaux initiaux et prépare le nœud.
func _ready():
	%CloseButton.pressed.connect(hide)


# --- Méthodes Publiques ---

# 🔹 Ouvre le menu d'un œuf : une ligne par pet, du plus commun au plus rare. Ses secrets n'y sont pas : ils ne sont jamais supprimés.
func open_for_egg(egg_name: String):
	current_egg_name = egg_name
	%EggNameLabel.text = tr("Auto-delete for %s") % egg_name
	# {pet: [types]} : les filtres que le serveur est en train d'enregistrer, ou ceux de la partie.
	var filters = _filters_being_saved.get(egg_name, DataManager.auto_delete_filters.get(egg_name, {}))
	var known_types = DataManager.get_all_types().filter(DataManager.is_type_known)
	var egg_def = GameConfig.get_egg_definition(egg_name)
	PetVisuals.clear_children(%PetList)
	for pet in egg_def.pets:
		if pet.name in egg_def.secret_pets:
			continue
		var row = ROW_SCENE.instantiate()
		%PetList.add_child(row)
		row.setup(pet.name, known_types, filters.get(pet.name, []))
		row.filter_changed.connect(_on_filter_changed)
	show()


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Envoie au backend les filtres choisis par le joueur pour l'œuf affiché, et remet les vrais si le serveur les refuse.
func _on_filter_changed():
	var egg_name = current_egg_name
	var filters = {}
	for row in %PetList.get_children():
		var selected_types = row.get_selected_types()
		if not selected_types.is_empty():
			filters[row.pet_name] = selected_types
	_filters_being_saved[egg_name] = filters
	var result = await Backend.set_auto_delete_filters(egg_name, filters)
	if not is_same(_filters_being_saved.get(egg_name), filters):
		return
	_filters_being_saved.erase(egg_name)
	if not result.ok and visible and current_egg_name == egg_name:
		open_for_egg(egg_name)
