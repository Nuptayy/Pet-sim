# OfflineRewardsScreen.gd
extends PanelContainer

# --- Signaux ---
signal rewards_claimed

# --- Constantes ---
const PET_SLOT_SCENE = preload("res://Scenes/PetSlot.tscn")
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const PET_SECTION_TITLE_PATH = "MarginContainer/VBoxContainer/Label"


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte le bouton de réclamation.
func _ready():
	%ClaimButton.pressed.connect(_on_claim_pressed)


# --- Méthodes Publiques ---

# 🔹 Configure l'écran avec le résumé d'absence envoyé par le serveur (best_pets : liste de couples [espèce, type]).
func setup(summary: Dictionary):
	%CoinsLabel.text = "Pièces gagnées : +%s" % NumberFormat.format_compact(summary.coins)
	%GemsLabel.text = "Gemmes gagnées : +%d" % summary.gems
	%EggsLabel.text = "Œufs ouverts : %d" % summary.eggs_hatched
	var dust = summary.get("dust", {})
	%DustBox.visible = not dust.is_empty()
	%DustTable.show_gain(dust)
	if summary.best_pets.is_empty():
		var pet_section_title = get_node_or_null(PET_SECTION_TITLE_PATH)
		if pet_section_title:
			pet_section_title.hide()
		%PetDisplayBox.hide()
		return
	for pet in summary.best_pets:
		var slot = PET_SLOT_SCENE.instantiate()
		%PetDisplayBox.add_child(slot)
		slot.setup({"base_name": pet[0], "type": GameConfig.get_type_by_name(pet[1])})
		slot.focus_mode = Control.FOCUS_NONE
		slot.tooltip_text = ""


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Ferme l'écran (les récompenses sont déjà créditées depuis le lancement) et prévient le LoadingScreen qu'il peut continuer.
func _on_claim_pressed():
	%ClaimButton.disabled = true
	rewards_claimed.emit()
	queue_free()
