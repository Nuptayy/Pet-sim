# GameConfig.gd
extends Node

# --- Constantes ---
const ModelLibrary = preload("res://Scripts/ModelLibrary.gd")
const REQUIRED_SECTIONS = {
	"constants": TYPE_DICTIONARY,
	"rarities": TYPE_ARRAY,
	"pet_types": TYPE_ARRAY,
	"pets": TYPE_DICTIONARY,
	"eggs": TYPE_ARRAY,
	"upgrades": TYPE_DICTIONARY
}
const BASE_TYPE = "Classic"
const SECRET_RARITY = "Secret"
# Remplacé par l'objectif du palier dans la description d'un succès.
const GOAL_MARK = "{goal}"
const AUTO_HATCH_RECAP_MIN_SECONDS = 60.0
const AUTO_HATCH_RECAP_MAX_KINDS = 10
# Les effets visuels restent dans le jeu : le serveur n'envoie que des données, jamais de shader.
const TYPE_SHADERS = {
	"Golden": "res://Shaders/golden_effect.gdshader",
	"Rainbow": "res://Shaders/rainbow_effect.gdshader",
	"Glitch": "res://Shaders/glitch_effect.gdshader",
	"Virus": "res://Shaders/virus_effect.gdshader"
}
# Couleur de chaque type dans les textes et les cadres. Un type inconnu du jeu est en blanc.
const TYPE_COLORS = {
	"Golden": Color("ffcc33"),
	"Rainbow": Color("ff8ad8"),
	"Glitch": Color("5dff6e"),
	"Virus": Color("4fd8ff")
}

# --- Définitions Reçues du Serveur ---
var version: int = 0
var min_client_version: String = "0.0.0"
var rarities: Dictionary = {}
var pet_types: Array[Dictionary] = []
var pet_definitions: Dictionary = {}
var egg_definitions: Array[Dictionary] = []
var gem_upgrades: Dictionary = {}
var achievements: Dictionary = {}
var relics: Dictionary = {}
var leaderboards: Dictionary = {}
var models: Dictionary = {}

# --- Réglages Reçus du Serveur ---
var fusion_required_amount: int = 0
var base_inventory_size: int = 0
var base_team_size: int = 0
var base_team_presets: int = 0
var base_hatch_max: int = 0
var dust_per_egg: int = 0
var hatch_cycle_seconds: float = 1.0
var min_offline_seconds: int = 0


# --- Lecture de la Configuration ---

# 🔹 Remplace toutes les définitions par celles du serveur, et retourne false si elles sont incomplètes.
func apply(config: Dictionary) -> bool:
	for section in REQUIRED_SECTIONS:
		if typeof(config.get(section)) != REQUIRED_SECTIONS[section]:
			return false
	version = int(config.config_version)
	models = config.get("models", {})
	_read_constants(config.constants)
	_read_rarities(config.rarities)
	_read_pet_types(config.pet_types)
	_read_pets(config.pets)
	_read_eggs(config.eggs)
	_read_upgrades(config.upgrades)
	_read_achievements(config.get("achievements", {}))
	_read_relics(config.get("relics", {}))
	# Rangés {statistique: {name, description}}, dans l'ordre d'affichage (aucun avec un serveur plus ancien).
	leaderboards = config.get("leaderboards", {})
	return true

# 🔹 Indique si cette version du jeu est trop ancienne pour le serveur, et retient celle qu'il demande.
func is_client_outdated(config: Dictionary) -> bool:
	min_client_version = str(config.get("min_client_version", "0.0.0"))
	var needed = min_client_version.split(".")
	var current = get_client_version().split(".")
	for i in range(needed.size()):
		var current_part = current[i].to_int() if i < current.size() else 0
		if current_part != needed[i].to_int():
			return current_part < needed[i].to_int()
	return false

# 🔹 Retourne la version du jeu, écrite dans les réglages du projet.
func get_client_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))

# 🔹 Lit les réglages généraux. Les nombres d'un JSON sont tous décimaux : les entiers sont convertis ici.
func _read_constants(constants: Dictionary):
	fusion_required_amount = int(constants.fusion_required_amount)
	base_inventory_size = int(constants.base_inventory_size)
	base_team_size = int(constants.base_team_size)
	base_team_presets = int(constants.get("base_team_presets", 0))
	base_hatch_max = int(constants.base_hatch_max)
	dust_per_egg = int(constants.get("dust_per_egg", 0))
	hatch_cycle_seconds = float(constants.hatch_cycle_seconds)
	min_offline_seconds = int(constants.min_offline_seconds)

# 🔹 Lit les raretés (couleur, ordre, seuil de chance, et poussière d'un pet supprimé).
func _read_rarities(entries: Array):
	rarities = {}
	for entry in entries:
		rarities[entry.name] = {
			"color": Color.from_string(entry.color, Color.WHITE),
			"order": int(entry.order),
			"chance_below": INF if entry.chance_below == null else float(entry.chance_below),
			"dust": int(entry.get("dust", 0))
		}

# 🔹 Lit les types de pets et leur associe l'effet visuel du jeu.
func _read_pet_types(entries: Array):
	pet_types = []
	for entry in entries:
		pet_types.append({
			"name": entry.name,
			"order": int(entry.order),
			"chance": float(entry.chance),
			"stat_multiplier": float(entry.stat_multiplier),
			"shader": TYPE_SHADERS.get(entry.name, "")
		})

# 🔹 Lit les espèces de pets.
func _read_pets(entries: Dictionary):
	pet_definitions = {}
	for pet_name in entries:
		pet_definitions[pet_name] = {
			"base_stats": entries[pet_name].base_stats,
			"model": _read_model_id(entries[pet_name].model)
		}

# 🔹 Lit les œufs, leurs pets et leurs récompenses d'index.
func _read_eggs(entries: Array):
	egg_definitions = []
	for entry in entries:
		egg_definitions.append({
			"name": entry.name,
			"cost": int(entry.cost),
			"model": _read_model_id(entry.model),
			"available": entry.get("available", true),
			"dust": entry.get("dust", ""),
			"pets": entry.pets,
			"secret_pets": entry.secret_pets,
			"rewards": entry.rewards
		})

# 🔹 Lit les améliorations achetables avec des gems.
func _read_upgrades(entries: Dictionary):
	gem_upgrades = {}
	for upgrade_id in entries:
		var upgrade_def = entries[upgrade_id].duplicate()
		upgrade_def.base_cost = int(upgrade_def.base_cost)
		upgrade_def.max_level = int(upgrade_def.max_level)
		gem_upgrades[upgrade_id] = upgrade_def

# 🔹 Lit les succès et leurs paliers (aucun avec un serveur plus ancien).
func _read_achievements(entries: Dictionary):
	achievements = {}
	for achievement_id in entries:
		var entry = entries[achievement_id]
		achievements[achievement_id] = {
			"name": entry.name,
			"description": entry.description,
			"stat": entry.stat,
			"type_name": "" if entry.type_name == null else entry.type_name,
			"tiers": entry.tiers.map(func(tier): return {
				"goal": int(tier.goal),
				"gems": int(tier.gems),
				"permanent_luck": float(tier.permanent_luck),
				"title": tier.title
			})
		}

# 🔹 Lit les relics, fabriquées avec la poussière des œufs (aucune avec un serveur plus ancien).
func _read_relics(entries: Dictionary):
	relics = {}
	for relic_id in entries:
		var relic = entries[relic_id].duplicate()
		relic.base_cost = int(relic.base_cost)
		relic.levels_per_type = int(relic.levels_per_type)
		relics[relic_id] = relic

# 🔹 Retourne l'identifiant d'un modèle 3D, ou une chaîne vide pour le modèle de remplacement.
func _read_model_id(model_id) -> String:
	return "" if model_id == null else str(model_id)


# --- Accès aux Définitions ---

# 🔹 Retourne la définition d'un œuf à partir de son nom, ou un dictionnaire vide.
func get_egg_definition(egg_name: String) -> Dictionary:
	for egg_def in egg_definitions:
		if egg_def.name == egg_name:
			return egg_def
	return {}

# 🔹 Retourne le modèle 3D d'une espèce de pet.
func get_pet_model(pet_name: String) -> PackedScene:
	return ModelLibrary.get_pet_model(pet_definitions[pet_name].model)

# 🔹 Retourne la scène 3D d'un œuf.
func get_egg_scene(egg_name: String) -> PackedScene:
	return ModelLibrary.get_egg_scene(get_egg_definition(egg_name).get("model", ""))

# 🔹 Retourne les infos d'un type de pet à partir de son nom, ou un dictionnaire vide.
func get_type_by_name(type_name: String) -> Dictionary:
	for type_info in pet_types:
		if type_info.name == type_name:
			return type_info
	return {}

# 🔹 Retourne les infos d'un type de pet à partir de son ordre, ou un dictionnaire vide.
func get_type_by_order(type_order: int) -> Dictionary:
	for type_info in pet_types:
		if type_info.order == type_order:
			return type_info
	return {}

# 🔹 Retourne la couleur d'un type de pet.
func get_type_color(type_name: String) -> Color:
	return TYPE_COLORS.get(type_name, Color.WHITE)

# 🔹 Retourne le nom affiché d'un pet, avec son type entre parenthèses s'il est spécial : « Fox », « Fox (Golden) ».
func get_pet_label(pet_name: String, type_name: String) -> String:
	return pet_name if type_name == BASE_TYPE else "%s (%s)" % [pet_name, type_name]

# 🔹 Retourne le nom d'une poussière, une par œuf et par type : « Basic Dust », « Golden Basic Dust ».
func get_dust_name(egg_name: String, type_name: String) -> String:
	var dust_name = get_egg_definition(egg_name).get("dust", "")
	return dust_name if type_name == BASE_TYPE else "%s %s" % [type_name, dust_name]

# 🔹 Indique si une espèce est un pet secret d'un œuf : elle reste cachée tant que le joueur ne l'a pas trouvée.
func is_secret_pet(pet_name: String) -> bool:
	return egg_definitions.any(func(egg_def): return pet_name in egg_def.secret_pets)

# 🔹 Retourne le texte d'un titre {achievement_id, tier}, ou une chaîne vide s'il n'y en a pas.
func get_title_text(title) -> String:
	if title == null or title.is_empty():
		return ""
	return achievements[title.achievement_id].tiers[int(title.tier) - 1].title

# 🔹 Retourne la couleur des pets secrets de l'index.
func get_secret_color() -> Color:
	return rarities.get(SECRET_RARITY, {}).get("color", Color.WHITE)

# 🔹 Retourne la rareté qui correspond à une chance de base, en pourcentage.
func get_rarity_for_chance(chance: float) -> String:
	var best_name = rarities.keys()[0]
	for rarity_name in rarities:
		var rarity_def = rarities[rarity_name]
		if chance < rarity_def.chance_below and rarity_def.order > rarities[best_name].order:
			best_name = rarity_name
	return best_name

# 🔹 Retourne la rareté d'une espèce de pet, déduite de sa chance de base dans son œuf.
func get_pet_rarity(pet_name: String) -> String:
	return get_rarity_for_chance(get_pet_base_chance(pet_name))

# 🔹 Retourne la couleur de la rareté d'une espèce de pet.
func get_rarity_color(pet_name: String) -> Color:
	return rarities[get_pet_rarity(pet_name)].color

# 🔹 Retourne l'ordre de rareté d'une espèce de pet.
func get_rarity_order(pet_name: String) -> int:
	return rarities[get_pet_rarity(pet_name)].order


# --- Calculs sur les Définitions ---

# 🔹 Retourne le nom de l'œuf d'origine d'un pet, ou une chaîne vide s'il n'est plus dans aucun œuf.
func get_pet_egg_name(pet_name: String) -> String:
	for egg_def in egg_definitions:
		if egg_def.pets.any(func(pet_in_egg): return pet_in_egg.name == pet_name):
			return egg_def.name
	return ""

# 🔹 Retourne la chance de base d'un pet dans son œuf d'origine, en pourcentage.
func get_pet_base_chance(pet_name: String) -> float:
	for egg_def in egg_definitions:
		for pet_in_egg in egg_def.pets:
			if pet_in_egg.name == pet_name:
				return pet_in_egg.chance
	return 100.0

# 🔹 Retourne la chance combinée (espèce × type) d'obtenir ce pet, en pourcentage.
func get_combined_chance(pet_data: Dictionary) -> float:
	if pet_data.is_empty():
		return 100.0
	var base_pet_chance = get_pet_base_chance(pet_data.base_name)
	if pet_data.type.name == BASE_TYPE:
		return base_pet_chance
	return base_pet_chance * pet_data.type.chance / 100.0

# 🔹 Calcule les stats finales d'un pet selon son espèce et son type.
func calculate_final_stats(pet_base_name: String, pet_type_info: Dictionary) -> Dictionary:
	var final_stats = pet_definitions[pet_base_name].base_stats.duplicate()
	for stat_name in final_stats:
		final_stats[stat_name] *= pet_type_info.stat_multiplier
	return final_stats

# 🔹 Calcule le coût d'une amélioration pour passer au niveau suivant, ou -1 si elle est inconnue.
func get_upgrade_cost(upgrade_id: String, current_level: int) -> int:
	if not gem_upgrades.has(upgrade_id):
		return -1
	var upgrade_def = gem_upgrades[upgrade_id]
	match upgrade_def.cost_formula:
		"exponential":
			return int(upgrade_def.base_cost * pow(upgrade_def.cost_increase_factor, current_level))
		"polynomial":
			return upgrade_def.base_cost + int(pow(current_level, upgrade_def.cost_exponent) * upgrade_def.cost_multiplier)
		"static":
			return upgrade_def.base_cost
	return -1

# 🔹 Indique si une amélioration a atteint son niveau maximal.
func is_upgrade_maxed(upgrade_id: String, current_level: int) -> bool:
	var max_level = gem_upgrades[upgrade_id].max_level
	return max_level != -1 and current_level >= max_level


# --- Relics ---
#
# level : niveaux déjà achetés, tous types compris (0 : pas encore fabriquée). Une relic passe au type suivant tous les
# levels_per_type niveaux. Mêmes calculs que la classe Relic du serveur.

# 🔹 Retourne le niveau maximum d'une relic.
func get_relic_max_level(relic_id: String) -> int:
	return relics[relic_id].levels_per_type * relics[relic_id].increase_per_level.size()

# 🔹 Retourne le type d'une relic. Tant qu'elle n'est pas fabriquée, c'est le type de base.
func get_relic_type(relic_id: String, level: int) -> String:
	return get_relic_dust_type(relic_id, clampi(level, 1, get_relic_max_level(relic_id)) - 1)

# 🔹 Retourne le type de la poussière qui paie le niveau suivant d'une relic.
func get_relic_dust_type(relic_id: String, level: int) -> String:
	return pet_types[level / relics[relic_id].levels_per_type].name

# 🔹 Retourne le prix du niveau suivant d'une relic, en poussière de son œuf.
func get_relic_cost(relic_id: String, level: int) -> int:
	var relic = relics[relic_id]
	return int(relic.base_cost * pow(relic.cost_increase_factor, level % relic.levels_per_type))

# 🔹 Retourne le bonus donné par tous les niveaux d'une relic (0.05 pour +5 %).
func get_relic_bonus(relic_id: String, level: int) -> float:
	var relic = relics[relic_id]
	var total_bonus = 0.0
	for i in range(relic.increase_per_level.size()):
		total_bonus += relic.increase_per_level[pet_types[i].name] * clampi(level - i * relic.levels_per_type, 0, relic.levels_per_type)
	return total_bonus
