# Dust.gd
# Calculs et textes sur la poussière, rangée partout {type: quantité}.
extends RefCounted

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")


# --- Calculs ---

# 🔹 Ajoute de la poussière à un total.
static func add(total: Dictionary, gained: Dictionary):
	for type_name in gained:
		total[type_name] = total.get(type_name, 0.0) + gained[type_name]

# 🔹 Retourne la poussière que donneraient count pets identiques s'ils étaient supprimés, bonus compris.
static func get_deletion_gain(pet_name: String, type_name: String, count: int) -> Dictionary:
	var amount = count * GameConfig.rarities[GameConfig.get_pet_rarity(pet_name)].dust * DataManager.get_dust_boost()
	return {} if amount == 0.0 or GameConfig.get_pet_egg_name(pet_name).is_empty() else {type_name: amount}


# --- Textes ---

# 🔹 Ajoute à un message la poussière gagnée, sur sa propre ligne. Sans poussière, il reste tel quel.
static func add_line(message: String, gained: Dictionary) -> String:
	return message if gained.is_empty() else "%s\n+ %s" % [message, format(gained)]

# 🔹 Écrit de la poussière : « 24 Classic Dust, 6 Golden, 1 Cosmic ».
static func format(dust: Dictionary) -> String:
	var parts = []
	for type_info in GameConfig.pet_types:
		if dust.has(type_info.name):
			var dust_name = "%s Dust" % type_info.name if parts.is_empty() else type_info.name
			parts.append("%s %s" % [NumberFormat.format_exact(dust[type_info.name]), dust_name])
	return ", ".join(parts)
