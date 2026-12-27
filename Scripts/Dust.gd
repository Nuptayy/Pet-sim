# Dust.gd
# Calculs et textes sur la poussière des œufs, rangée partout {œuf: {type: quantité}}.
extends RefCounted

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const MAX_MESSAGE_LINES = 3


# --- Calculs ---

# 🔹 Ajoute de la poussière à un total.
static func add(total: Dictionary, gained: Dictionary):
	for egg_name in gained:
		var types = total.get_or_add(egg_name, {})
		for type_name in gained[egg_name]:
			types[type_name] = types.get(type_name, 0.0) + gained[egg_name][type_name]

# 🔹 Retourne la poussière que donneraient count pets identiques s'ils étaient supprimés, bonus compris.
static func get_deletion_gain(pet_name: String, type_name: String, count: int) -> Dictionary:
	var egg_name = GameConfig.get_pet_egg_name(pet_name)
	var amount = count * GameConfig.rarities[GameConfig.get_pet_rarity(pet_name)].dust * DataManager.get_relic_boost("dust")
	return {} if egg_name.is_empty() or amount == 0.0 else {egg_name: {type_name: amount}}


# --- Textes ---

# 🔹 Écrit de la poussière, une ligne par œuf : « 24 Basic Dust, 6 Golden, 1 Cosmic ».
static func format(dust: Dictionary) -> String:
	var lines = []
	for egg_name in dust:
		var parts = []
		for type_info in GameConfig.pet_types:
			if dust[egg_name].has(type_info.name):
				var dust_name = GameConfig.get_dust_name(egg_name, type_info.name) if parts.is_empty() else type_info.name
				parts.append("%s %s" % [NumberFormat.format_exact(dust[egg_name][type_info.name]), dust_name])
		lines.append(", ".join(parts))
	return "\n".join(lines)

# 🔹 Écrit le message qui annonce de la poussière reçue. Il monte vers le haut de l'écran : au-delà de quelques œufs, il est coupé.
static func format_message(dust: Dictionary) -> String:
	var lines = Array(format(dust).split("\n"))
	var message = "\n".join(lines.slice(0, MAX_MESSAGE_LINES).map(func(line): return "+ " + line))
	return message + ", …" if lines.size() > MAX_MESSAGE_LINES else message
