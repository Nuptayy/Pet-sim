# IndexSlot.gd
extends PanelContainer

# --- Constantes ---
const PetIconCache = preload("res://Scripts/PetIconCache.gd")
const SlotBadges = preload("res://Scripts/SlotBadges.gd")
const OtherPets = preload("res://Scripts/OtherPets.gd")
const SecretCopy = preload("res://Scripts/SecretCopy.gd")
const BORDER_WIDTH = 2
# Largeur du nom dans un profil : cinq cases par ligne. Un nom trop long passe à la ligne.
const OTHER_PLAYER_WIDTH = 148.0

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

# 🔹 Montre un pet d'un autre joueur : [espèce, type], et pour un secret, son numéro et le pseudo de celui qui l'a trouvé, à lire
# en passant la souris dessus. Un secret que le joueur n'a pas trouvé reste caché.
func setup_other_player_pet(pet: Array):
	pet_name_label.text = OtherPets.get_label(pet[0], pet[1])
	pet_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pet_name_label.custom_minimum_size.x = OTHER_PLAYER_WIDTH
	icon_rect.texture = OtherPets.get_icon(pet[0], pet[1])
	if pet.size() > 2:
		SlotBadges.add_number(icon_rect, int(pet[2]))
		tooltip_text = SecretCopy.get_finder_text(pet[3])

# 🔹 Montre dans l'index d'un autre joueur un secret que le joueur, lui, n'a pas trouvé : sa rareté, et rien d'autre.
func setup_hidden_secret(pet_name: String):
	pet_name_label.text = OtherPets.get_label(pet_name, GameConfig.BASE_TYPE)
	icon_rect.texture = OtherPets.get_icon(pet_name, GameConfig.BASE_TYPE)

# 🔹 Entoure la case de la couleur de la rareté du pet. Un secret porte aussi un tampon : il ne compte pas pour finir l'œuf.
func show_rarity(pet_name: String):
	var rarity_name = GameConfig.get_pet_rarity(pet_name)
	var style = get_theme_stylebox("panel").duplicate()
	if style is StyleBoxFlat:
		style.border_color = SlotBadges.get_frame_color(rarity_name)
		style.set_border_width_all(BORDER_WIDTH)
		add_theme_stylebox_override("panel", style)
	if GameConfig.is_secret_pet(pet_name):
		SlotBadges.add_rarity_stamp(self, rarity_name)

# 🔹 Affiche ou retire le badge d'un pet que le joueur n'a pas encore vu dans l'index.
func set_new_badge(is_shown: bool):
	SlotBadges.set_new_badge(self, is_shown)
