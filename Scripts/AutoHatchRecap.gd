# AutoHatchRecap.gd
extends "res://Scripts/OverlayMenu.gd"

# --- Constantes ---
const PET_SLOT_SCENE = preload("res://Scenes/PetSlot.tscn")
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const TreeTexts = preload("res://Scripts/TreeTexts.gd")
const CELL_WIDTH = 180.0


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte le bouton de fermeture.
func _ready():
	%CloseButton.pressed.connect(close)

# 🔹 Garde le clavier : Entrée ferme le récap, et aucun raccourci du jeu ne passe derrière. Pendant une coupure
# du serveur, le récap est caché : les touches vont à l'écran de coupure.
func _input(event: InputEvent):
	if not event is InputEventKey or event.is_action("pause") or not Backend.get_connection_trouble().is_empty():
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_accept"):
		close()


# --- Méthodes Publiques ---

# 🔹 Ferme le récap pour de bon.
func close():
	queue_free()

# 🔹 Affiche le récap d'une session d'auto-hatch (best_groups : groupes de pets identiques, du plus rare au moins rare ;
# dust : poussière gagnée ; prestiges et points : ceux du prestige automatique).
func setup(recap: Dictionary):
	%StopReasonLabel.text = recap.stop_reason
	%StopReasonLabel.visible = not recap.stop_reason.is_empty()
	%DurationLabel.text = "Durée : %s" % NumberFormat.format_duration(recap.seconds)
	%EggsLabel.text = "Œufs ouverts : %s" % NumberFormat.format_compact(recap.eggs)
	%PrestigesLabel.visible = recap.prestiges > 0
	%PrestigesLabel.text = "Prestiges : %d (+ %s)" % [recap.prestiges, TreeTexts.format_points(recap.points)]
	%DustBox.visible = not recap.dust.is_empty()
	%DustTable.show_gain(recap.dust)
	%PetsTitle.text = "Aucun pet gardé." if recap.best_groups.is_empty() else "Meilleurs pets trouvés :"
	for pet_group in recap.best_groups:
		_add_pet_cell(pet_group)


# --- Méthodes Internes ---

# 🔹 Ajoute la case d'un groupe de pets, avec son nom et sa chance en dessous.
func _add_pet_cell(pet_group: Dictionary):
	var cell = VBoxContainer.new()
	cell.custom_minimum_size.x = CELL_WIDTH
	%PetGrid.add_child(cell)
	var slot = PET_SLOT_SCENE.instantiate()
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.focus_mode = Control.FOCUS_NONE
	cell.add_child(slot)
	slot.setup_grouped(pet_group)
	var label = Label.new()
	var pet_name = GameConfig.get_pet_label(pet_group.data.base_name, pet_group.data.type.name)
	label.text = "%s\n%s" % [pet_name, NumberFormat.format_chance(GameConfig.get_combined_chance(pet_group.data))]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cell.add_child(label)
