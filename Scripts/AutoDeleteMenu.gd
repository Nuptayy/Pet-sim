# AutoDeleteMenu.gd
extends "res://Scripts/OverlayMenu.gd"

# --- Constantes ---
const RARITY_GROUP_SCENE = preload("res://Scenes/RarityFilterGroup.tscn")

# --- État ---
var current_egg_name: String
var rarity_groups: Dictionary = {}
var _filters_being_saved: Dictionary = {}


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les signaux initiaux et prépare le nœud.
func _ready():
	%CloseButton.pressed.connect(hide)


# --- Méthodes Publiques ---

# 🔹 Ouvre et configure le menu pour un œuf spécifique.
func open_for_egg(egg_name: String):
	current_egg_name = egg_name
	%EggNameLabel.text = tr("Auto-delete for %s") % egg_name
	var rarity_list_container = %RarityList
	for child in rarity_list_container.get_children():
		child.free()
	rarity_groups.clear()
	var egg_filters = _filters_being_saved.get(egg_name, DataManager.auto_delete_filters.get(egg_name, {}))
	# Les raretés des pets secrets n'y sont pas : ils ne sont jamais supprimés.
	var secret_order = GameConfig.rarities[GameConfig.secret_rarity].order
	var all_rarity_names: Array = GameConfig.rarities.keys().filter(func(rarity_name): return GameConfig.rarities[rarity_name].order < secret_order)
	all_rarity_names.sort_custom(func(a, b): return GameConfig.rarities[a].order < GameConfig.rarities[b].order)
	var discovered_types_names = DataManager.get_discovered_types()
	var discovered_types_data = GameConfig.pet_types.filter(func(t): return t.name in discovered_types_names)
	for rarity_name in all_rarity_names:
		var group = RARITY_GROUP_SCENE.instantiate()
		group.setup(rarity_name, discovered_types_data, egg_filters.get(rarity_name, []))
		group.filter_changed.connect(on_filter_changed)
		rarity_list_container.add_child(group)
		rarity_groups[rarity_name] = group
	show()


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Envoie au backend les filtres choisis par le joueur pour l'œuf affiché, et remet les vrais si le serveur les refuse.
func on_filter_changed():
	var filters = {}
	for rarity_name in rarity_groups:
		var selected_types = rarity_groups[rarity_name].get_selected_types()
		if not selected_types.is_empty():
			filters[rarity_name] = selected_types
	var egg_name = current_egg_name
	_filters_being_saved[egg_name] = filters
	var result = await Backend.set_auto_delete_filters(egg_name, filters)
	if not is_same(_filters_being_saved.get(egg_name), filters):
		return
	_filters_being_saved.erase(egg_name)
	if not result.ok and visible and current_egg_name == egg_name:
		open_for_egg(egg_name)
