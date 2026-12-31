# GameConfig.gd
extends Node

# --- Constantes ---
const ModelLibrary = preload("res://Scripts/ModelLibrary.gd")
const GameFiles = preload("res://Scripts/GameFiles.gd")
const REQUIRED_SECTIONS = {
	"constants": TYPE_DICTIONARY,
	"rarities": TYPE_ARRAY,
	"pet_types": TYPE_ARRAY,
	"pets": TYPE_DICTIONARY,
	"eggs": TYPE_ARRAY,
	"upgrades": TYPE_DICTIONARY,
	"prestige": TYPE_DICTIONARY,
	"rebirth": TYPE_DICTIONARY
}
const BASE_TYPE = "Classic"
# Un pet secret n'a pas de stats à lui : voir get_secret_strength.
const NO_STATS = {"CoinBoost": 0.0, "LuckBoost": 0.0, "GemBoost": 0.0}
# Remplacé par l'objectif du palier dans la description d'un succès.
const GOAL_MARK = "{goal}"
const AUTO_HATCH_RECAP_MIN_SECONDS = 60.0
const AUTO_HATCH_RECAP_MAX_KINDS = 10
# Les effets visuels restent dans le jeu : le serveur n'envoie que des données, jamais de shader.
const TYPE_SHADERS = {
	"Golden": "res://Shaders/golden_effect.gdshader",
	"Rainbow": "res://Shaders/rainbow_effect.gdshader",
	"Glitch": "res://Shaders/glitch_effect.gdshader",
	"Cosmic": "res://Shaders/cosmic_effect.gdshader"
}
# Couleur de chaque type dans les textes et les cadres. Un type inconnu du jeu est en blanc.
const TYPE_COLORS = {
	"Golden": Color("ffcc33"),
	"Rainbow": Color("ff8ad8"),
	"Glitch": Color("5dff6e"),
	"Cosmic": Color("b58cff")
}

# --- Définitions Reçues du Serveur ---
var version: int = 0
var min_client_version: String = "0.0.0"
var rarities: Dictionary = {}
var pet_types: Array[Dictionary] = []
var pet_definitions: Dictionary = {}
var egg_definitions: Array[Dictionary] = []
var gem_upgrades: Dictionary = {}
var prestige: Dictionary = {}
var rebirth: Dictionary = {}
var achievements: Dictionary = {}
# Paliers de la maîtrise des œufs, du plus petit au plus grand, les mêmes pour chaque œuf : {eggs, effect, value}.
var egg_mastery: Array = []
var relics: Dictionary = {}
var leaderboards: Dictionary = {}
var models: Dictionary = {}

# --- Réglages Reçus du Serveur ---
var base_team_presets: int = 0
var dust_per_egg: int = 0
var hatch_cycle_seconds: float = 1.0
var min_offline_seconds: int = 0
# Première rareté des pets secrets, leur force à cette rareté, et ce qu'ajoute chaque rareté ou type au-dessus.
var secret_rarity: String = ""
var secret_power: float = 0.0
var secret_power_step: float = 0.0
# Chance, en %, au-delà de laquelle la luck n'aide plus un secret. 0 : le serveur ne la dit pas.
var secret_best_chance: float = 0.0
# Streak : œufs à ouvrir d'affilée pour avoir tout son bonus, et pause qui remet la série à zéro. Lucky Eggs : ce qui multiplie la luck
# d'une ouverture chanceuse.
var streak_full_eggs: int = 1
var streak_break_seconds: int = 0
var lucky_luck: float = 1.0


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
	_read_prestige(config.prestige)
	_read_rebirth(config.rebirth)
	_read_achievements(config.get("achievements", {}))
	_read_egg_mastery(config.get("egg_mastery", []))
	_read_relics(config.get("relics", {}))
	# Rangés {statistique: {name, description}}, dans l'ordre d'affichage (aucun avec un serveur plus ancien).
	leaderboards = config.get("leaderboards", {})
	return true

# 🔹 Indique si cette version du jeu est trop ancienne pour le serveur, et retient celle qu'il demande.
func is_client_outdated(config: Dictionary) -> bool:
	min_client_version = str(config.get("min_client_version", "0.0.0"))
	return GameFiles.is_newer(min_client_version, get_client_version())

# 🔹 Retourne la version du jeu, écrite dans les réglages du projet.
func get_client_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))

# 🔹 Lit les réglages généraux. Les nombres d'un JSON sont tous décimaux : les entiers sont convertis ici.
func _read_constants(constants: Dictionary):
	base_team_presets = int(constants.get("base_team_presets", 0))
	dust_per_egg = int(constants.get("dust_per_egg", 0))
	hatch_cycle_seconds = float(constants.hatch_cycle_seconds)
	min_offline_seconds = int(constants.min_offline_seconds)
	secret_rarity = constants.secret_rarity
	secret_power = float(constants.secret_power)
	secret_power_step = float(constants.secret_power_step)
	secret_best_chance = float(constants.get("secret_best_chance", 0.0))
	streak_full_eggs = int(constants.get("streak_full_eggs", 1))
	streak_break_seconds = int(constants.get("streak_break_seconds", 0))
	lucky_luck = float(constants.get("lucky_luck", 1.0))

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

# 🔹 Lit les espèces de pets. Celles des secrets n'ont pas de stats.
func _read_pets(entries: Dictionary):
	pet_definitions = {}
	for pet_name in entries:
		pet_definitions[pet_name] = {
			"base_stats": NO_STATS if entries[pet_name].base_stats == null else entries[pet_name].base_stats,
			"model": _read_model_id(entries[pet_name].model)
		}

# 🔹 Lit les œufs, leurs pets et leurs récompenses d'index. rebirths : ceux qu'il faut avoir faits pour ouvrir l'œuf.
func _read_eggs(entries: Array):
	egg_definitions = []
	for entry in entries:
		egg_definitions.append({
			"name": entry.name,
			"cost": int(entry.cost),
			"model": _read_model_id(entry.model),
			"available": entry.get("available", true),
			"rebirths": int(entry.rebirths),
			"pets": entry.pets,
			"secret_pets": entry.secret_pets,
			"rewards": entry.rewards
		})

# 🔹 Lit les nodes du Gem Tree : leur place (colonne, ligne), le niveau d'un autre node qui les ouvre, et le prix de chaque niveau.
func _read_upgrades(entries: Dictionary):
	gem_upgrades = {}
	for upgrade_id in entries:
		var entry = entries[upgrade_id]
		gem_upgrades[upgrade_id] = {
			"name": entry.name,
			"description": entry.description,
			"position": Vector2i(int(entry.position[0]), int(entry.position[1])),
			"requires": {} if entry.requires == null else {"upgrade": entry.requires.upgrade, "level": int(entry.requires.level)},
			"costs": entry.costs.map(func(cost): return int(cost)),
			"increase_per_level": entry.increase_per_level
		}

# 🔹 Lit l'arbre de prestige. Un étage est la liste de ses nodes {effect, value, cost}, son mur en premier : le rang d'un node est sa place dans cette liste.
# wait_share : part des points que coûte au plus un node décoché quand l'arbre automatique l'achète.
func _read_prestige(entry: Dictionary):
	prestige = {
		"first_coins": float(entry.first_coins),
		"first_points": int(entry.first_points),
		"start_floors": int(entry.start_floors),
		"nodes_per_gate": int(entry.nodes_per_gate),
		"wait_share": float(entry.get("auto", {}).get("wait_share", 0.0)),
		"floors": entry.floors.map(func(floor_def): return [floor_def.gate] + floor_def.nodes)
	}

# 🔹 Lit les rebirths : le prix de chacun en points, ce qu'ils multiplient pour toujours, le confort que donne chacun des premiers, et
# les autres cadeaux {rebirths, effect, value}, à partir d'un certain nombre de rebirths.
func _read_rebirth(entry: Dictionary):
	rebirth = {
		"costs": entry.costs.map(func(cost): return int(cost)),
		"coins": float(entry.coins),
		"secret_luck": float(entry.secret_luck),
		"comforts": entry.comforts,
		"gifts": entry.get("gifts", []).map(func(gift): return {"rebirths": int(gift.rebirths), "effect": gift.effect, "value": float(gift.value)})
	}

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

# 🔹 Lit les paliers de la maîtrise des œufs (aucun avec un serveur plus ancien).
func _read_egg_mastery(entries: Array):
	egg_mastery = entries.map(func(tier): return {"eggs": int(tier.eggs), "effect": tier.effect, "value": float(tier.value)})

# 🔹 Lit les relics, fabriquées avec de la poussière. levels_per_type : 0 pour une relic sans fin.
func _read_relics(entries: Dictionary):
	relics = {}
	for relic_id in entries:
		var relic = entries[relic_id].duplicate()
		relic.levels_per_type = 0 if relic.levels_per_type == null else int(relic.levels_per_type)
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

# 🔹 Indique si une espèce est un pet secret d'un œuf : elle reste cachée tant que le joueur ne l'a pas trouvée.
func is_secret_pet(pet_name: String) -> bool:
	return egg_definitions.any(func(egg_def): return pet_name in egg_def.secret_pets)

# 🔹 Retourne le texte d'un titre {achievement_id, tier}, ou une chaîne vide s'il n'y en a pas.
func get_title_text(title) -> String:
	if title == null or title.is_empty():
		return ""
	return achievements[title.achievement_id].tiers[int(title.tier) - 1].title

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

# 🔹 Calcule ce qu'un pet normal ajoute à l'équipe selon son espèce et son type (rien pour un secret).
func calculate_final_stats(pet_base_name: String, pet_type_info: Dictionary) -> Dictionary:
	var final_stats = pet_definitions[pet_base_name].base_stats.duplicate()
	for stat_name in final_stats:
		final_stats[stat_name] *= pet_type_info.stat_multiplier
	return final_stats

# 🔹 Retourne la force d'un pet secret : la part du meilleur pet normal de l'équipe qu'il ajoute (1.5 pour 150 %), plus grande à chaque rareté et à chaque type. 0 pour un pet normal. Même calcul que strength sur le serveur.
func get_secret_strength(pet_base_name: String, pet_type_info: Dictionary) -> float:
	if not is_secret_pet(pet_base_name):
		return 0.0
	var rarity_steps = maxi(0, get_rarity_order(pet_base_name) - rarities[secret_rarity].order)
	return secret_power + secret_power_step * (rarity_steps + pet_type_info.order)

# 🔹 Indique si un pet {base_name, type} est meilleur qu'un autre : les secrets d'abord, du plus fort au plus faible, puis les pets
# normaux, de celui qui rapporte le plus de Coins à celui qui en rapporte le moins. À égalité, le plus rare. Même ordre que best_rank
# sur le serveur.
func is_better_pet(pet: Dictionary, other: Dictionary) -> bool:
	return _rate_pet(pet) > _rate_pet(other)

# 🔹 Note un pet pour le comparer à un autre : sa force (0 pour un pet normal), ses Coins, puis sa rareté.
func _rate_pet(pet: Dictionary) -> Array:
	return [get_secret_strength(pet.base_name, pet.type), calculate_final_stats(pet.base_name, pet.type).CoinBoost, -get_combined_chance(pet)]


# --- Gem Tree ---

# 🔹 Retourne le nombre de niveaux d'une amélioration.
func get_upgrade_max_level(upgrade_id: String) -> int:
	return gem_upgrades[upgrade_id].costs.size()

# 🔹 Retourne le bonus donné par tous les niveaux achetés d'une amélioration : chaque niveau donne pareil, ou a son propre bonus.
func get_upgrade_bonus(upgrade_id: String, level: int) -> float:
	var increase = gem_upgrades[upgrade_id].increase_per_level
	if increase is Array:
		return increase.slice(0, level).reduce(func(total, bonus): return total + bonus, 0.0)
	return increase * level


# --- Prestige et Rebirth ---

# 🔹 Retourne les points de prestige mérités en tout pour des Coins gagnés depuis le dernier rebirth. boost : multiplicateur du joueur. Même calcul que prestige_points sur le serveur.
func get_prestige_points(earned_coins: float, boost: float) -> int:
	if earned_coins < prestige.first_coins:
		return 0
	return floori(prestige.first_points * sqrt(earned_coins / prestige.first_coins) * boost + 1e-9)

# 🔹 Retourne les Coins à gagner en tout, depuis le dernier rebirth, pour mériter un nombre de points avec un multiplicateur.
func get_prestige_coins(points: int, boost: float) -> float:
	return prestige.first_coins * maxf(1.0, pow(points / (prestige.first_points * boost), 2.0))

# 🔹 Retourne un node de l'arbre de prestige : étage à partir de 1 ; rang à partir de 1, ou 0 pour le mur de l'étage.
func get_prestige_node(floor_number: int, rank: int) -> Dictionary:
	return prestige.floors[floor_number - 1][rank]


# --- Relics ---
#
# level : niveaux déjà achetés, tous types compris (0 : pas encore fabriquée). Une relic passe au type suivant tous les
# levels_per_type niveaux. Une relic sans fin garde le même : une seule poussière la paie, et son prix monte toujours. Mêmes calculs
# que la classe Relic du serveur.

# 🔹 Indique si une relic n'a pas de dernier niveau.
func is_relic_endless(relic_id: String) -> bool:
	return relics[relic_id].levels_per_type == 0

# 🔹 Retourne le niveau maximum d'une relic qui évolue.
func get_relic_max_level(relic_id: String) -> int:
	return relics[relic_id].levels_per_type * relics[relic_id].increase_per_level.size()

# 🔹 Indique si une relic n'a plus de niveau à acheter.
func is_relic_maxed(relic_id: String, level: int) -> bool:
	return not is_relic_endless(relic_id) and level >= get_relic_max_level(relic_id)

# 🔹 Retourne le type d'une relic. Tant qu'elle n'est pas fabriquée, c'est celui de son premier niveau.
func get_relic_type(relic_id: String, level: int) -> String:
	var last_level = level if is_relic_endless(relic_id) else mini(level, get_relic_max_level(relic_id))
	return get_relic_dust_type(relic_id, maxi(last_level, 1) - 1)

# 🔹 Retourne le type de la poussière qui paie le niveau suivant d'une relic.
func get_relic_dust_type(relic_id: String, level: int) -> String:
	var type_names = relics[relic_id].increase_per_level.keys()
	return type_names[0] if is_relic_endless(relic_id) else type_names[level / relics[relic_id].levels_per_type]

# 🔹 Retourne le prix du niveau suivant d'une relic, en poussière : un nombre entier, mais parfois trop grand pour un int.
func get_relic_cost(relic_id: String, level: int) -> float:
	var relic = relics[relic_id]
	return floorf(relic.base_cost * pow(relic.cost_increase_factor, level if is_relic_endless(relic_id) else level % relic.levels_per_type))

# 🔹 Retourne le bonus donné par tous les niveaux d'une relic (0.05 pour +5 %).
func get_relic_bonus(relic_id: String, level: int) -> float:
	var relic = relics[relic_id]
	if is_relic_endless(relic_id):
		return level * relic.increase_per_level.values()[0]
	var total_bonus = 0.0
	for i in range(relic.increase_per_level.size()):
		total_bonus += relic.increase_per_level[pet_types[i].name] * clampi(level - i * relic.levels_per_type, 0, relic.levels_per_type)
	return total_bonus
