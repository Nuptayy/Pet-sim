# IndexSlot.gd
extends PanelContainer

# --- Constantes ---
const PetIconCache = preload("res://Scripts/PetIconCache.gd")
const SlotBadges = preload("res://Scripts/SlotBadges.gd")
const OtherPets = preload("res://Scripts/OtherPets.gd")
const SECRET_BORDER_WIDTH = 2

# --- Références aux Nœuds ---
@onready var pet_name_label: Label = %PetNameLabel
@onready var icon_rect: TextureRect = %PetPreview


# --- Méthodes Publiques ---

# 🔹 Configure l'apparence du slot en fonction d'un pet, de son type et de son statut "découvert".
func setup(pet_name: String, type_info: Dictionary, is_discovered: bool):
	if is_discovered:
		pet_name_label.text = pet_name
		icon_rect.texture = PetIconCache.get_icon(pet_name, type_info)
		return
	pet_name_label.text = "???"
	icon_rect.texture = PetIconCache.get_icon(pet_name, {}, true)

# 🔹 Montre un pet d'un autre joueur, avec son type. Un secret que le joueur n'a pas trouvé reste caché.
func setup_other_player_pet(pet_name: String, type_name: String):
	pet_name_label.text = OtherPets.get_label(pet_name, type_name)
	icon_rect.texture = OtherPets.get_icon(pet_name, type_name)

# 🔹 Entoure la case d'un pet secret et la marque d'un tampon : il ne compte pas pour finir l'œuf.
func mark_as_secret():
	var color = GameConfig.get_secret_color()
	var style = get_theme_stylebox("panel").duplicate()
	if style is StyleBoxFlat:
		style.border_color = color
		style.set_border_width_all(SECRET_BORDER_WIDTH)
		add_theme_stylebox_override("panel", style)
	SlotBadges.add_secret_stamp(self, color)

# 🔹 Affiche ou retire le badge d'un pet que le joueur n'a pas encore vu dans l'index.
func set_new_badge(is_shown: bool):
	SlotBadges.set_new_badge(self, is_shown)
