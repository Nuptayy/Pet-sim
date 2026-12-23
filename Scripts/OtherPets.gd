# OtherPets.gd
# Les pets d'un autre joueur, tels que le joueur les voit : un pet secret qu'il n'a pas trouvé lui-même garde son nom
# et son image cachés, mais montre sa rareté et son type.
extends RefCounted

# --- Constantes ---
const PetIconCache = preload("res://Scripts/PetIconCache.gd")
const UNKNOWN_PET_TEXTURE = preload("res://Assets/UI/unknown_pet.svg")


# --- Méthodes Publiques ---

# 🔹 Indique si un pet doit rester caché au joueur.
static func is_hidden(pet_name: String) -> bool:
	return GameConfig.is_secret_pet(pet_name) and not DataManager.discovered_pets.has(pet_name)

# 🔹 Retourne le nom affiché d'un pet : « Fox (Golden) », ou « ??? (Secret, Golden) » s'il est caché.
static func get_label(pet_name: String, type_name: String) -> String:
	if not is_hidden(pet_name):
		return GameConfig.get_pet_label(pet_name, type_name)
	var details = GameConfig.get_pet_rarity(pet_name)
	if type_name != GameConfig.BASE_TYPE:
		details += ", " + type_name
	return "??? (%s)" % details

# 🔹 Retourne la vignette d'un pet, ou un point d'interrogation s'il est caché.
static func get_icon(pet_name: String, type_name: String) -> Texture2D:
	if is_hidden(pet_name):
		return UNKNOWN_PET_TEXTURE
	return PetIconCache.get_icon(pet_name, GameConfig.get_type_by_name(type_name))
