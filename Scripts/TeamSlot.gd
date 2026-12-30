# TeamSlot.gd
extends Button

# --- Signaux ---
signal slot_clicked(pet_instance)

# --- Constantes ---
const PetIconCache = preload("res://Scripts/PetIconCache.gd")
const SlotBadges = preload("res://Scripts/SlotBadges.gd")
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const SecretCopy = preload("res://Scripts/SecretCopy.gd")

# --- Références aux Nœuds ---
@onready var icon_rect: TextureRect = %PetIcon

# --- État ---
var _pet_instance


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte le clic sur le slot.
func _ready():
	pressed.connect(_on_pressed)


# --- Méthodes Publiques ---

# 🔹 Configure le slot avec les données d'un pet, entouré de la couleur de sa rareté, ou le met en état "vide".
func setup(pet_instance_or_null):
	_pet_instance = pet_instance_or_null
	tooltip_text = ""
	icon_rect.texture = null
	if not (_pet_instance is Dictionary) or not GameConfig.pet_definitions.has(_pet_instance.base_name):
		_pet_instance = null
		disabled = true
		return
	disabled = false
	var stats = DataManager.get_real_stats(_pet_instance)
	tooltip_text = "%s\nCoins +%s/s   Luck %s   Gems +%s/s" % [
		GameConfig.get_pet_label(_pet_instance.base_name, _pet_instance.type.name),
		NumberFormat.format_gain(stats.CoinBoost), NumberFormat.format_bonus(stats.LuckBoost), NumberFormat.format_gain(stats.GemBoost)
	]
	SlotBadges.set_frame(self, GameConfig.get_rarity_color(_pet_instance.base_name))
	icon_rect.texture = PetIconCache.get_icon(_pet_instance.base_name, _pet_instance.type)
	if not _pet_instance.copy.is_empty():
		tooltip_text += "\n%s" % SecretCopy.get_finder_text(_pet_instance.copy.finder)
		SlotBadges.add_number(self, _pet_instance.copy.number)


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Signale le clic avec le pet contenu dans le slot.
func _on_pressed():
	if _pet_instance is Dictionary:
		slot_clicked.emit(_pet_instance)
