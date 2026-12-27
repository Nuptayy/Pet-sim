# DustTable.gd
# Tableau de poussières : une colonne par type de pet. Un type que le joueur n'a pas encore découvert garde son nom caché.
extends GridContainer

# --- Constantes ---
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const COLUMN_WIDTH = 130.0
const EMPTY_ALPHA = 0.35


# --- Méthodes Publiques ---

# 🔹 Affiche la poussière du joueur.
func show_owned():
	_fill(DataManager.dust, "")

# 🔹 Affiche de la poussière gagnée.
func show_gain(dust: Dictionary):
	_fill(dust, "+")


# --- Méthodes Internes ---

# 🔹 Remplit le tableau : les noms, puis les quantités. prefix s'écrit devant chacune.
func _fill(dust: Dictionary, prefix: String):
	PetVisuals.clear_children(self)
	columns = GameConfig.pet_types.size()
	for type_info in GameConfig.pet_types:
		var type_label = DataManager.get_type_label(type_info.name)
		_add_cell(type_label if type_label == DataManager.HIDDEN_TYPE_NAME else "%s Dust" % type_label, DataManager.get_type_label_color(type_info.name))
	for type_info in GameConfig.pet_types:
		var amount = dust.get(type_info.name, 0.0)
		var color = DataManager.get_type_label_color(type_info.name)
		if amount < 1.0:
			_add_cell("0", Color(color, EMPTY_ALPHA))
		else:
			_add_cell(prefix + NumberFormat.format_exact(amount), color)

# 🔹 Ajoute une case, au texte centré.
func _add_cell(text: String, color: Color):
	var label = Label.new()
	label.text = text
	label.custom_minimum_size.x = COLUMN_WIDTH
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", color)
	add_child(label)
