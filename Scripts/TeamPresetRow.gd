# TeamPresetRow.gd
extends HBoxContainer

# --- Signaux ---
signal load_requested(preset)
signal save_requested(preset)
signal purchase_requested

# --- Constantes ---
const PetIconCache = preload("res://Scripts/PetIconCache.gd")
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const TreeTexts = preload("res://Scripts/TreeTexts.gd")
const ICON_SIZE = Vector2(48, 48)
const MISSING_PET_COLOR = Color(1.0, 1.0, 1.0, 0.25)

# --- État ---
var _preset: int = 0
var _displayed_pets: Array = []


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons de la ligne.
func _ready():
	%LoadButton.pressed.connect(func(): load_requested.emit(_preset))
	%SaveButton.pressed.connect(func(): save_requested.emit(_preset))
	%BuyButton.pressed.connect(func(): purchase_requested.emit())


# --- Méthodes Publiques ---

# 🔹 Associe la ligne à un emplacement d'équipe.
func setup(preset: int):
	_preset = preset
	%NameLabel.text = tr("Team %d") % preset

# 🔹 Affiche l'équipe enregistrée. Les pets que le joueur n'a plus sont pâles. is_waiting bloque les boutons.
func show_team(is_waiting: bool):
	var pets = _get_pets_with_presence()
	_show_pets(pets)
	%StatusLabel.text = "Empty" if pets.is_empty() else ""
	%LoadButton.show()
	%LoadButton.disabled = is_waiting or not pets.any(func(pet): return pet.is_owned)
	%SaveButton.show()
	%SaveButton.disabled = is_waiting or DataManager.equipped_pets.is_empty()
	%BuyButton.hide()

# 🔹 Affiche un emplacement pas encore acheté. Seul le premier de la liste est en vente.
func show_locked(is_for_sale: bool, is_waiting: bool):
	_show_pets([])
	%StatusLabel.text = "" if is_for_sale else "Locked"
	%LoadButton.hide()
	%SaveButton.hide()
	%BuyButton.visible = is_for_sale
	if is_for_sale:
		var cost = DataManager.get_upgrade_cost("team_presets")
		var requirement = TreeTexts.get_requirement_text("team_presets")
		%BuyButton.text = tr("Buy: %s Gems") % NumberFormat.format_exact(cost) if requirement.is_empty() else requirement
		%BuyButton.disabled = is_waiting or DataManager.gems < cost or not requirement.is_empty()


# --- Méthodes Internes ---

# 🔹 Retourne les pets de l'équipe enregistrée, avec leur présence dans l'inventaire.
func _get_pets_with_presence() -> Array:
	var used = {}
	var pets = []
	for pet in DataManager.team_presets.get(_preset, []):
		var key = DataManager.get_kind_key(pet[0], pet[1])
		used[key] = used.get(key, 0) + 1
		pets.append({"base_name": pet[0], "type_name": pet[1], "is_owned": used[key] <= DataManager.get_owned_count(key)})
	return pets

# 🔹 Affiche une vignette par pet, sans rien recréer si l'équipe n'a pas changé.
func _show_pets(pets: Array):
	if pets == _displayed_pets:
		return
	_displayed_pets = pets
	for child in %PetIcons.get_children():
		child.queue_free()
	for pet in pets:
		var icon = TextureRect.new()
		icon.custom_minimum_size = ICON_SIZE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = PetIconCache.get_icon(pet.base_name, GameConfig.get_type_by_name(pet.type_name))
		icon.tooltip_text = GameConfig.get_pet_label(pet.base_name, pet.type_name)
		if not pet.is_owned:
			icon.modulate = MISSING_PET_COLOR
			icon.tooltip_text += "\n" + tr("No longer in your inventory")
		%PetIcons.add_child(icon)
