# IndexRewardPanel.gd
extends VBoxContainer

# --- Signaux ---
signal claim_requested(egg_name, type_name)

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")

# --- État ---
var _egg_definition: Dictionary
var _type_name: String


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte le signal du bouton.
func _ready():
	%ClaimButton.pressed.connect(func(): claim_requested.emit(_egg_definition.name, _type_name))


# --- Méthodes Publiques ---

# 🔹 Configure le panneau avec les infos de récompense d'un œuf. shows_secret : un pet secret est visible à côté.
func setup(egg_def: Dictionary, type_name: String, shows_secret: bool):
	_egg_definition = egg_def
	_type_name = type_name
	%SecretHintLabel.visible = shows_secret
	refresh()

# 🔹 Met à jour la récompense et son bouton, avec un « ! » quand elle attend d'être réclamée.
func refresh():
	var status = DataManager.get_index_status(_egg_definition.name, _type_name)
	%ClaimBadge.visible = status == "ready_to_claim" and _egg_definition.rewards.has(_type_name)
	if not _egg_definition.rewards.has(_type_name):
		%RewardLabel.text = "Pas encore de récompense"
		%ClaimButton.text = "Fini" if DataManager.is_egg_finished(_egg_definition, _type_name) else "À compléter"
		%ClaimButton.disabled = true
		return
	%RewardLabel.text = "Récompense: %s" % _format_reward(_egg_definition.rewards[_type_name])
	match status:
		"ready_to_claim":
			%ClaimButton.text = "Réclamer"
			%ClaimButton.disabled = false
		"claimed":
			%ClaimButton.text = "Réclamé"
			%ClaimButton.disabled = true
		_:
			%ClaimButton.text = "À compléter"
			%ClaimButton.disabled = true


# --- Méthodes Internes ---

# 🔹 Retourne le texte lisible d'une récompense selon son type.
func _format_reward(reward: Dictionary) -> String:
	match reward.type:
		"gems":
			return "%s Gems" % NumberFormat.format_exact(reward.value)
		"coins":
			return "%s Coins" % NumberFormat.format_exact(reward.value)
		"permanent_luck":
			return "%s Luck permanente" % NumberFormat.format_bonus(reward.value)
		"type_luck":
			return "%s Type Luck" % NumberFormat.format_bonus(reward.value)
		"secret_luck":
			return "%s Secret Luck" % NumberFormat.format_bonus(reward.value)
	return "%s %s" % [reward.value, reward.type.capitalize()]
