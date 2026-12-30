# EggPanel.gd
extends PanelContainer

# --- Signaux ---
signal hatch_requested(egg_name, count)
signal select_requested(egg_name)
signal auto_delete_requested(egg_name)
signal offline_target_requested(egg_name)
signal hunt_requested(pet_name)

# --- Constantes ---
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const OtherPets = preload("res://Scripts/OtherPets.gd")
const LOCKED_COLOR = Color(1.0, 1.0, 1.0, 0.55)
const HUNTED_COLOR = Color(1.0, 0.8, 0.2)
const HUNT_TOOLTIP = "The secret you track drops more often: its pity builds up %sx faster, even while you're away.\nOne secret at a time. Switching never loses any pity."

# --- Références aux Nœuds ---
@onready var preview_viewport_container: SubViewportContainer = %EggPreview

# --- État ---
var egg_name: String
var _egg_definition: Dictionary = {}
# Bouton de chaque secret de l'œuf à traquer.
var _hunt_buttons: Dictionary = {}


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Attend que la scène de preview soit prête, puis charge le modèle 3D.
func _ready():
	visibility_changed.connect(refresh_hunt)
	await get_tree().process_frame
	if preview_viewport_container.get_child_count() > 0:
		load_preview_model()
	else:
		printerr("ERREUR dans EggPanel: Le SubViewport est vide ou sa scène enfant n'est pas prête.")


# --- Méthodes Publiques ---

# 🔹 Configure le panneau avec les données d'un œuf et connecte les signaux.
func setup(egg_definition: Dictionary, number_of_egg_max: int):
	_set_egg(egg_definition)
	var hatch_text = tr("Hatch %d (%s Coins)")
	%Hatch1Button.text = "(E) " + hatch_text % [1, NumberFormat.format_short(egg_definition.cost)]
	%HatchMaxButton.text = "(R) " + hatch_text % [number_of_egg_max, NumberFormat.format_short(egg_definition.cost * number_of_egg_max)]
	%Hatch1Button.pressed.connect(func(): hatch_requested.emit(egg_name, 1))
	%HatchMaxButton.pressed.connect(func(): hatch_requested.emit(egg_name, number_of_egg_max))
	%AutoHatchButton.pressed.connect(func(): hatch_requested.emit(egg_name, -1))
	%AutoDeleteButton.pressed.connect(func(): auto_delete_requested.emit(egg_name))
	%SelectButton.pressed.connect(func(): select_requested.emit(egg_name))
	%OfflineTargetButton.pressed.connect(func(): offline_target_requested.emit(egg_name))
	%OfflineTargetButton.visible = DataManager.get_upgrade_level("offline_rewards") > 0
	if DataManager.get_hunt_speed() > 1.0:
		for pet_name in egg_definition.secret_pets:
			_add_hunt_button(pet_name)
	refresh_hunt()

# 🔹 Montre un œuf que le joueur ne peut pas encore ouvrir, avec le rebirth qui l'ouvre.
func setup_locked(egg_definition: Dictionary):
	_set_egg(egg_definition)
	%ButtonContainer.hide()
	%LockedLabel.show()
	%LockedLabel.text = tr("Opens at rebirth %d") % egg_definition.rebirths
	modulate = LOCKED_COLOR

# 🔹 Met à jour l'apparence du bouton "Select" pour indiquer s'il est actif.
func set_selected(is_selected: bool):
	%SelectButton.text = "Selected" if is_selected else "Select"
	%SelectButton.disabled = is_selected

# 🔹 Met à jour l'état visuel du bouton de cible hors ligne.
func set_as_offline_target(is_target: bool):
	%OfflineTargetButton.button_pressed = is_target

# 🔹 Montre quel secret est traqué. Un secret jamais trouvé garde son nom caché.
func refresh_hunt():
	for pet_name in _hunt_buttons:
		var is_hunted = pet_name == DataManager.hunted_secret
		var text = tr("Tracking %s") if is_hunted else tr("Track %s")
		_hunt_buttons[pet_name].text = "🎯 " + text % OtherPets.get_label(pet_name, GameConfig.BASE_TYPE)
		_hunt_buttons[pet_name].set_pressed_no_signal(is_hunted)


# --- Méthodes Internes ---

# 🔹 Ajoute le bouton qui traque un secret, ou arrête de le traquer.
func _add_hunt_button(pet_name: String):
	var button = Button.new()
	button.toggle_mode = true
	button.tooltip_text = tr(HUNT_TOOLTIP) % NumberFormat.format_gain(DataManager.get_hunt_speed())
	for color_name in ["font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(color_name, HUNTED_COLOR)
	button.pressed.connect(func(): hunt_requested.emit("" if pet_name == DataManager.hunted_secret else pet_name))
	%ButtonContainer.add_child(button)
	_hunt_buttons[pet_name] = button

# 🔹 Associe le panneau à un œuf et montre son nom.
func _set_egg(egg_definition: Dictionary):
	egg_name = egg_definition.name
	_egg_definition = egg_definition
	%NameLabel.text = egg_name

# 🔹 Charge le modèle 3D de l'œuf dans la fenêtre de prévisualisation.
func load_preview_model():
	if _egg_definition.is_empty():
		return
	var preview_scene = preview_viewport_container.get_child(0).get_child(0)
	var object_holder: Node3D = preview_scene.get_node_or_null("ObjectHolder")
	if not is_instance_valid(object_holder):
		printerr("ERREUR dans EggPanel: 'ObjectHolder' non trouvé dans la scène de preview.")
		return
	PetVisuals.clear_children(object_holder)
	var egg_model = GameConfig.get_egg_scene(egg_name).instantiate()
	object_holder.add_child(egg_model)
	PetVisuals.set_render_layer(egg_model, PetVisuals.RENDER_LAYER_EGG_PREVIEW)
