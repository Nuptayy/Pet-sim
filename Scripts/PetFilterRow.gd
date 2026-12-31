# PetFilterRow.gd
# Une ligne du menu d'auto-delete : un pet, et une case par type que le joueur connaît.
extends HBoxContainer

# --- Signaux ---
signal filter_changed

# --- Constantes ---
const PetIconCache = preload("res://Scripts/PetIconCache.gd")
const SlotBadges = preload("res://Scripts/SlotBadges.gd")

# --- État ---
var pet_name: String
var _type_boxes: Dictionary = {}


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte la case qui coche ou décoche tous les types d'un coup.
func _ready():
	%AllCheckbox.toggled.connect(_on_all_toggled)
	%AllCheckbox.gui_input.connect(_ignore_double_click)


# --- Méthodes Publiques ---

# 🔹 Montre un pet, et coche les types à supprimer. Tant que le joueur ne l'a trouvé dans aucun type, son nom et son image restent
# cachés, comme dans l'index.
func setup(new_pet_name: String, known_types: Array, deleted_types: Array):
	pet_name = new_pet_name
	if DataManager.discovered_pets.has(pet_name):
		%NameLabel.text = pet_name
		%PetIcon.texture = PetIconCache.get_icon(pet_name, GameConfig.get_type_by_name(GameConfig.BASE_TYPE))
	else:
		%NameLabel.text = "???"
		%PetIcon.texture = PetIconCache.get_icon(pet_name, {}, true)
	%RarityLabel.text = GameConfig.get_pet_rarity(pet_name)
	SlotBadges.set_frame(%PetIcon, GameConfig.get_rarity_color(pet_name))
	# Avec un seul type, elle ferait la même chose que la case de ce type.
	%AllCheckbox.visible = known_types.size() > 1
	for type_name in known_types:
		var box = CheckBox.new()
		box.text = type_name
		box.button_pressed = type_name in deleted_types
		box.toggled.connect(_on_type_toggled)
		box.gui_input.connect(_ignore_double_click)
		add_child(box)
		_type_boxes[type_name] = box
	_update_all_checkbox()

# 🔹 Retourne les types cochés.
func get_selected_types() -> Array:
	return _type_boxes.keys().filter(func(type_name): return _type_boxes[type_name].button_pressed)


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Coche ou décoche tous les types.
func _on_all_toggled(is_on: bool):
	for box in _type_boxes.values():
		box.set_pressed_no_signal(is_on)
	filter_changed.emit()

# 🔹 Suit le changement d'un type.
func _on_type_toggled(_is_on: bool):
	_update_all_checkbox()
	filter_changed.emit()

# 🔹 Le deuxième clic d'un double-clic ne coche rien : c'est celui du bouton qui vient d'ouvrir le menu, juste dessous.
func _ignore_double_click(event: InputEvent):
	if event is InputEventMouseButton and event.double_click:
		accept_event()


# --- Méthodes Internes ---

# 🔹 Coche la case de tous les types quand ils le sont tous.
func _update_all_checkbox():
	%AllCheckbox.set_pressed_no_signal(get_selected_types().size() == _type_boxes.size())
