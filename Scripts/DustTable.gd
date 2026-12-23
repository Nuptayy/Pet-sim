# DustTable.gd
# Tableau de poussières : une ligne par œuf, une colonne par type de pet.
extends GridContainer

# --- Constantes ---
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const AMOUNT_WIDTH = 120.0
const EMPTY_ALPHA = 0.35


# --- Méthodes Publiques ---

# 🔹 Affiche toute la poussière du joueur.
func show_owned():
	_fill(DataManager.dust, GameConfig.egg_definitions.map(func(egg_def): return egg_def.name), "")

# 🔹 Affiche de la poussière gagnée, seulement pour les œufs qui en ont donné.
func show_gain(dust: Dictionary):
	_fill(dust, dust.keys(), "+")


# --- Méthodes Internes ---

# 🔹 Remplit le tableau. prefix s'écrit devant chaque quantité.
func _fill(dust: Dictionary, egg_names: Array, prefix: String):
	PetVisuals.clear_children(self)
	columns = GameConfig.pet_types.size() + 1
	_add_cell("", Color.WHITE)
	for type_info in GameConfig.pet_types:
		_add_cell(type_info.name, GameConfig.get_type_color(type_info.name))
	for egg_name in egg_names:
		_add_cell(GameConfig.get_dust_name(egg_name, GameConfig.BASE_TYPE), Color.WHITE)
		for type_info in GameConfig.pet_types:
			var amount = dust.get(egg_name, {}).get(type_info.name, 0.0)
			var color = GameConfig.get_type_color(type_info.name)
			if amount < 1.0:
				_add_cell("0", Color(color, EMPTY_ALPHA))
			else:
				_add_cell(prefix + NumberFormat.format_exact(amount), color)

# 🔹 Ajoute une case. La première colonne est alignée à gauche, les quantités à droite.
func _add_cell(text: String, color: Color):
	var label = Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	if get_child_count() % columns > 0:
		label.custom_minimum_size.x = AMOUNT_WIDTH
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(label)
