# EggPanel.gd
extends PanelContainer

# --- Signaux ---
signal hatch_requested(egg_name, count)
signal select_requested(egg_name)
signal auto_delete_requested(egg_name)
signal offline_target_requested(egg_name)

# --- Constantes ---
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const PITY_GAUGE_SCENE = preload("res://Scenes/PityGauge.tscn")
const LOCKED_COLOR = Color(1.0, 1.0, 1.0, 0.55)

# --- Références aux Nœuds ---
@onready var preview_viewport_container: SubViewportContainer = %EggPreview

# --- État ---
var egg_name: String
var _egg_definition: Dictionary = {}


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Attend que la scène de preview soit prête, puis charge le modèle 3D.
func _ready():
	await get_tree().process_frame
	if preview_viewport_container.get_child_count() > 0:
		load_preview_model()
	else:
		printerr("ERREUR dans EggPanel: Le SubViewport est vide ou sa scène enfant n'est pas prête.")


# --- Méthodes Publiques ---

# 🔹 Configure le panneau avec les données d'un œuf et connecte les signaux.
func setup(egg_definition: Dictionary, number_of_egg_max: int):
	_set_egg(egg_definition)
	%Hatch1Button.text = "(E) Hatch 1 (%s Coins)" % NumberFormat.format_short(egg_definition.cost)
	%HatchMaxButton.text = "(R) Hatch %d (%s Coins)" % [number_of_egg_max, NumberFormat.format_short(egg_definition.cost * number_of_egg_max)]
	%AutoHatchButton.text = "(T) Auto Hatch"
	%SelectButton.text = "Select"
	%Hatch1Button.pressed.connect(func(): hatch_requested.emit(egg_name, 1))
	%HatchMaxButton.pressed.connect(func(): hatch_requested.emit(egg_name, number_of_egg_max))
	%AutoHatchButton.pressed.connect(func(): hatch_requested.emit(egg_name, -1))
	%AutoDeleteButton.pressed.connect(func(): auto_delete_requested.emit(egg_name))
	%SelectButton.pressed.connect(func(): select_requested.emit(egg_name))
	%OfflineTargetButton.pressed.connect(func(): offline_target_requested.emit(egg_name))
	%OfflineTargetButton.visible = DataManager.get_upgrade_level("offline_rewards") > 0
	DataManager.pity_changed.connect(_on_pity_changed)
	_show_pity_gauges()

# 🔹 Montre un œuf que le joueur ne peut pas encore ouvrir, avec le rebirth qui l'ouvre.
func setup_locked(egg_definition: Dictionary):
	_set_egg(egg_definition)
	%ButtonContainer.hide()
	%LockedLabel.show()
	%LockedLabel.text = "S'ouvre au rebirth %d" % egg_definition.rebirths
	modulate = LOCKED_COLOR

# 🔹 Met à jour l'apparence du bouton "Select" pour indiquer s'il est actif.
func set_selected(is_selected: bool):
	%SelectButton.text = "Selected" if is_selected else "Select"
	%SelectButton.disabled = is_selected

# 🔹 Met à jour l'état visuel du bouton de cible hors ligne.
func set_as_offline_target(is_target: bool):
	%OfflineTargetButton.button_pressed = is_target


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Met à jour les jauges quand elles concernent cet œuf.
func _on_pity_changed(changed_egg_name: String):
	if changed_egg_name == egg_name:
		_show_pity_gauges()


# --- Méthodes Internes ---

# 🔹 Associe le panneau à un œuf et montre son nom.
func _set_egg(egg_definition: Dictionary):
	egg_name = egg_definition.name
	_egg_definition = egg_definition
	%NameLabel.text = egg_name

# 🔹 Affiche une jauge par pet rare de l'œuf.
func _show_pity_gauges():
	PetVisuals.clear_children(%PityList)
	var gauges = DataManager.get_egg_pity(egg_name)
	for pet_name in gauges:
		var gauge = PITY_GAUGE_SCENE.instantiate()
		%PityList.add_child(gauge)
		gauge.setup(pet_name, pet_name in _egg_definition.secret_pets, gauges[pet_name])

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
