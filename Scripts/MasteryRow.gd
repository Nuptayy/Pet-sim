# MasteryRow.gd
# La maîtrise d'un œuf : combien le joueur en a ouvert, et ses paliers.
extends PanelContainer

# --- Signaux ---
signal claim_requested(egg_name)

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const PetIconCache = preload("res://Scripts/PetIconCache.gd")
const TIER_SCENE = preload("res://Scenes/MasteryTier.tscn")
const DIMMED_COLOR = Color(1.0, 1.0, 1.0, 0.55)

# --- État ---
var _egg_definition: Dictionary = {}


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte le bouton de la ligne.
func _ready():
	%ClaimButton.pressed.connect(func(): claim_requested.emit(_egg_definition.name))


# --- Méthodes Publiques ---

# 🔹 Associe la ligne à un œuf, avec une case par palier.
func setup(egg_definition: Dictionary):
	_egg_definition = egg_definition
	%Icon.texture = PetIconCache.get_egg_icon(egg_definition.name)
	%NameLabel.text = egg_definition.name
	for tier in GameConfig.egg_mastery:
		%Tiers.add_child(TIER_SCENE.instantiate())

# 🔹 Met à jour le nombre d'œufs ouverts et chaque palier. is_waiting bloque le bouton. Un œuf que le joueur ne peut pas encore ouvrir
# montre le rebirth qui l'ouvre.
func refresh(is_waiting: bool):
	var opened = DataManager.opened_eggs.get(_egg_definition.name, 0)
	var claimed = DataManager.get_claimed_mastery(_egg_definition.name)
	var reached = DataManager.ready_mastery.get(_egg_definition.name, claimed)
	var is_locked = _egg_definition.rebirths > DataManager.rebirths
	var is_finished = claimed >= GameConfig.egg_mastery.size()
	%OpenedLabel.text = tr("Eggs hatched: %s") % NumberFormat.format_exact(opened)
	if is_locked:
		%OpenedLabel.text = tr("Opens at rebirth %d") % _egg_definition.rebirths
	for i in range(GameConfig.egg_mastery.size()):
		%Tiers.get_child(i).show_tier(GameConfig.egg_mastery[i], opened, i < claimed, i < reached, i == reached)
	%ClaimButton.text = "Claimed" if is_finished else "Claim"
	%ClaimButton.disabled = is_waiting or reached == claimed
	modulate = DIMMED_COLOR if is_locked or is_finished else Color.WHITE
