# OfflineRewardsScreen.gd
extends PanelContainer

# --- Signaux ---
signal rewards_claimed

# --- Constantes ---
const PET_CELL_SCENE = preload("res://Scenes/FoundPetCell.tscn")
const NumberFormat = preload("res://Scripts/NumberFormat.gd")


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte le bouton de réclamation.
func _ready():
	%ClaimButton.pressed.connect(_on_claim_pressed)


# --- Méthodes Publiques ---

# 🔹 Configure l'écran avec le résumé d'absence envoyé par le serveur (away_seconds : sa durée ; unpaid_seconds : ce qui dépasse la limite
# du joueur ; best_pets : liste de [espèce, type, nombre], du meilleur au moins bon). Un serveur plus ancien n'envoie que la durée payée
# (seconds), et des pets un par un.
func setup(summary: Dictionary):
	%AwayLabel.text = tr("Time away: %s") % NumberFormat.format_duration(summary.get("away_seconds", summary.seconds))
	%LimitLabel.visible = summary.get("unpaid_seconds", 0) > 0
	%LimitLabel.text = tr("Rewards stop after %s.") % NumberFormat.format_hours(DataManager.bonuses.offline_seconds)
	%CoinsLabel.text = tr("Coins earned: +%s") % NumberFormat.format_compact(summary.coins)
	%GemsLabel.text = tr("Gems earned: +%s") % NumberFormat.format_exact(summary.gems)
	%EggsLabel.text = tr("Eggs hatched: %s") % NumberFormat.format_exact(summary.eggs_hatched)
	var dust = summary.get("dust", {})
	%DustBox.visible = not dust.is_empty()
	%DustTable.show_gain(dust)
	%PetsBox.visible = not summary.best_pets.is_empty()
	for pet in summary.best_pets:
		var cell = PET_CELL_SCENE.instantiate()
		%PetGrid.add_child(cell)
		cell.setup({
			"key": DataManager.get_kind_key(pet[0], pet[1]),
			"data": {"base_name": pet[0], "type": GameConfig.get_type_by_name(pet[1])},
			"count": int(pet[2]) if pet.size() > 2 else 1
		})


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Ferme l'écran (les récompenses sont déjà créditées depuis le lancement) et prévient le LoadingScreen qu'il peut continuer.
func _on_claim_pressed():
	%ClaimButton.disabled = true
	rewards_claimed.emit()
	queue_free()
