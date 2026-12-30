# AutoHatchRecap.gd
extends "res://Scripts/OverlayMenu.gd"

# --- Constantes ---
const PET_CELL_SCENE = preload("res://Scenes/FoundPetCell.tscn")
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const TreeTexts = preload("res://Scripts/TreeTexts.gd")
const STREAK_TEXT = "Streak: %s eggs (%s luck)\nHatch again within %d min to keep it."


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

# 🔹 Affiche le récap d'une session d'auto-hatch (best_groups : groupes de pets identiques, du meilleur au moins bon ;
# dust : poussière gagnée ; prestiges et points : ceux du prestige automatique).
func setup(recap: Dictionary):
	%StopReasonLabel.text = recap.stop_reason
	%StopReasonLabel.visible = not recap.stop_reason.is_empty()
	%DurationLabel.text = tr("Duration: %s") % NumberFormat.format_duration(recap.seconds)
	%EggsLabel.text = tr("Eggs hatched: %s") % NumberFormat.format_compact(recap.eggs)
	%PrestigesLabel.visible = recap.prestiges > 0
	%PrestigesLabel.text = tr("Prestiges: %d (+ %s)") % [recap.prestiges, TreeTexts.format_points(recap.points)]
	%StreakLabel.visible = DataManager.get_upgrade_level("streak") > 0 and DataManager.streak > 0
	%StreakLabel.text = tr(STREAK_TEXT) % [
		NumberFormat.format_exact(DataManager.streak), NumberFormat.format_bonus(DataManager.get_streak_bonus()), GameConfig.streak_break_seconds / 60
	]
	%DustBox.visible = not recap.dust.is_empty()
	%DustTable.show_gain(recap.dust)
	%PetsTitle.text = "No pets kept." if recap.best_groups.is_empty() else "Best pets found:"
	for pet_group in recap.best_groups:
		var cell = PET_CELL_SCENE.instantiate()
		%PetGrid.add_child(cell)
		cell.setup(pet_group)
