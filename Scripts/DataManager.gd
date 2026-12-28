# DataManager.gd
# Copie locale de la partie, pour l'affichage. La vraie partie est sur le serveur : seul Backend.gd modifie ces données.
extends Node

# --- Signaux ---
signal inventory_updated
signal total_pet_count_changed(new_count)
signal equipped_pets_changed
signal gems_updated(new_gem_count)
signal team_presets_changed
signal upgrades_changed
signal index_status_changed
signal pity_changed(egg_name)
signal achievements_changed
signal dust_changed
signal relics_changed
signal prestige_changed
signal message_emitted(text)

# --- Constantes ---
# Statistiques que le jeu fait avancer tout seul entre deux réponses du serveur.
const ESTIMATED_STATS = ["total_coins_earned", "total_gems_earned", "time_played"]
const FIRST_PRESTIGE_NODE = Vector2i(1, 1)
# Gains possibles pour lancer le prestige automatique, en part des points déjà reçus depuis le dernier rebirth.
const AUTO_PRESTIGE_RATIOS = [0.25, 0.5, 1.0, 2.0]
const DEFAULT_AUTO_PRESTIGE_RATIO = 0.5
# Nom et couleur d'un type que le joueur n'a pas encore découvert.
const HIDDEN_TYPE_NAME = "???"
const HIDDEN_TYPE_COLOR = Color(0.55, 0.55, 0.6)

# --- Données de Progression du Joueur ---
var coins: float = 0.0
var gems: int = 0
var time_played: int = 0
var eggs_hatched: int = 0
var total_coins_earned: float = 0.0
var total_gems_earned: int = 0
var fusions: int = 0
var criticals: int = 0
var rarest_pet_ever_owned: Dictionary = {}

var player_inventory: Array[Dictionary] = []
var equipped_pets: Array[int] = []
var team_presets: Dictionary = {}
var new_slots: Dictionary = {}
var locked_kinds: Dictionary = {}
var can_lock_pets: bool = false

var discovered_pets: Dictionary = {}
var new_discoveries: Dictionary = {}
var auto_delete_filters: Dictionary = {}
var egg_index_status: Dictionary = {}
var pity: Dictionary = {}

# Paliers réclamés et paliers à réclamer, rangés {succès: nombre de paliers}. title : {achievement_id, tier}, ou vide.
var has_achievements: bool = false
var claimed_tiers: Dictionary = {}
var ready_tiers: Dictionary = {}
var title: Dictionary = {}

# Poussières rangées {type: quantité}, et niveaux des relics rangés {relic: niveau}.
var dust: Dictionary = {}
var relic_levels: Dictionary = {}

# Prestige : Coins gagnés depuis le dernier rebirth, points à dépenser, points reçus depuis le dernier rebirth, et nodes
# achetés rangés {Vector2i(étage, rang): true} (rang 0 : le mur de l'étage). comforts : ceux que le joueur a allumés.
var cycle_coins: float = 0.0
var prestige_points: int = 0
var received_points: int = 0
var prestige_nodes: Dictionary = {}
var prestiges: int = 0
var rebirths: int = 0
var comforts: Array = []

# Tout ce que l'équipe, les arbres, les rebirths, l'index, les succès et les relics donnent au joueur : calculé par le
# serveur et reçu avec chaque réponse (Bonuses dans server/app/rules.py).
var bonuses: Dictionary = {}
var luck_percent: int = 100
var can_set_luck: bool = false
var is_private: bool = false
var can_be_private: bool = false
var upgrade_levels: Dictionary = {}
var offline_hatch_target: String = ""

# --- État Interne ---
var _owned_counts: Dictionary = {}


# --- Messages ---

# 🔹 Envoie un court message à afficher au joueur.
func notify(text: String):
	message_emitted.emit(text)


# --- Partie Complète ---

# 🔹 Remplace toute la partie par l'état envoyé par le serveur, puis prévient l'interface. Au lancement
# (is_new_session), l'inventaire n'a aucun badge « NEW » ; ensuite, un pet arrivé entre deux états en a un.
func load_state(state: Dictionary, is_new_session: bool):
	bonuses = state.player.bonuses
	discovered_pets = {}
	new_discoveries = {}
	for pet_name in state.discoveries:
		for type_name in state.discoveries[pet_name]:
			mark_discovered(pet_name, type_name)
	var unseen_pets = state.get("new_discoveries", {})
	for pet_name in unseen_pets:
		for type_name in unseen_pets[pet_name]:
			mark_new_discovery(pet_name, type_name)
	team_presets = {}
	var saved_teams = state.get("team_presets", {})
	for preset in saved_teams:
		team_presets[int(preset)] = saved_teams[preset]
	can_lock_pets = state.has("locked_kinds")
	locked_kinds = {}
	var locked_pets = state.get("locked_kinds", {})
	for pet_name in locked_pets:
		for type_name in locked_pets[pet_name]:
			locked_kinds[get_kind_key(pet_name, type_name)] = true
	egg_index_status = state.index_rewards
	auto_delete_filters = state.auto_delete_filters
	can_set_luck = state.has("luck_percent")
	luck_percent = int(state.get("luck_percent", 100))
	can_be_private = state.has("private")
	is_private = state.get("private", false)
	pity = state.get("pity", {})
	has_achievements = state.has("achievements")
	claimed_tiers = _to_int_values(state.get("achievements", {}))
	title = _read_title(state.get("title"))
	relic_levels = _to_int_values(state.get("relics", {}))
	offline_hatch_target = "" if state.offline_hatch_target == null else state.offline_hatch_target
	upgrade_levels = _to_int_values(state.upgrades)
	prestige_nodes = {}
	for place in state.prestige_nodes:
		prestige_nodes[Vector2i(int(place[0]), int(place[1]))] = true
	prestiges = int(state.prestiges)
	rebirths = int(state.rebirths)
	comforts = state.comforts
	var owned_before = _owned_counts
	_owned_counts = {}
	player_inventory = _create_pets(state.pets)
	player_inventory.sort_custom(func(a, b): return a.unique_id < b.unique_id)
	if is_new_session:
		new_slots = {}
	else:
		_update_new_slots(owned_before)
	_set_team_ids(state.team)
	inventory_updated.emit()
	total_pet_count_changed.emit(player_inventory.size())
	equipped_pets_changed.emit()
	team_presets_changed.emit()
	upgrades_changed.emit()
	index_status_changed.emit()
	achievements_changed.emit()
	relics_changed.emit()
	prestige_changed.emit()
	for egg_name in pity:
		pity_changed.emit(egg_name)

# 🔹 Convertit en entiers les valeurs d'un dictionnaire reçu du serveur (les nombres d'un JSON sont tous décimaux).
func _to_int_values(values: Dictionary) -> Dictionary:
	var result = {}
	for key in values:
		result[key] = int(values[key])
	return result


# --- Monnaies et Statistiques ---

# 🔹 Met à jour les monnaies, les bonus et les statistiques, et prévient l'interface si les gems, la poussière ou les points de prestige changent.
func set_progress(progress: Dictionary):
	bonuses = progress.bonuses
	coins = progress.coins
	cycle_coins = progress.cycle_coins
	received_points = int(progress.received_points)
	time_played = int(progress.time_played)
	eggs_hatched = int(progress.eggs_hatched)
	total_coins_earned = progress.total_coins_earned
	total_gems_earned = int(progress.total_gems_earned)
	fusions = int(progress.get("fusions", 0))
	criticals = int(progress.get("criticals", 0))
	if int(progress.gems) != gems:
		gems = int(progress.gems)
		gems_updated.emit(gems)
	var new_dust = progress.get("dust", {})
	if new_dust != dust:
		dust = new_dust
		dust_changed.emit()
	if int(progress.prestige_points) != prestige_points:
		prestige_points = int(progress.prestige_points)
		prestige_changed.emit()

# 🔹 Retient le pet le plus rare jamais obtenu (null si le joueur n'en a encore aucun).
func set_rarest_pet(rarest_pet):
	rarest_pet_ever_owned = {}
	if rarest_pet != null and GameConfig.pet_definitions.has(rarest_pet[0]):
		rarest_pet_ever_owned = {"base_name": rarest_pet[0], "type": GameConfig.get_type_by_name(rarest_pet[1])}


# --- Inventaire ---

# 🔹 Retourne le nombre de places encore libres dans l'inventaire.
func get_free_inventory_space() -> int:
	return maxi(0, get_max_inventory_size() - player_inventory.size())

# 🔹 Retourne l'instance de pet correspondant à un identifiant, ou un dictionnaire vide.
func get_pet_by_id(pet_id: int) -> Dictionary:
	for pet in player_inventory:
		if pet.unique_id == pet_id:
			return pet
	return {}

# 🔹 Applique en une fois des retraits et des ajouts de pets, rangés {espèce: {type: [numéros]}}, avec un seul signal.
func apply_inventory_change(removed_ids: Array, added_pets: Dictionary):
	var owned_before = _owned_counts.duplicate()
	if not removed_ids.is_empty():
		var id_set = {}
		for pet_id in removed_ids:
			id_set[int(pet_id)] = true
		var kept: Array[Dictionary] = []
		for pet in player_inventory:
			if id_set.has(pet.unique_id):
				_owned_counts[get_kind_key(pet.base_name, pet.type.name)] -= 1
			else:
				kept.append(pet)
		player_inventory = kept
	player_inventory.append_array(_create_pets(added_pets))
	_update_new_slots(owned_before)
	inventory_updated.emit()
	total_pet_count_changed.emit(player_inventory.size())

# 🔹 Retourne la clé d'une sorte de pets (espèce + type). Le serveur interdit « _ » dans les noms.
func get_kind_key(pet_name: String, type_name: String) -> String:
	return "%s_%s" % [pet_name, type_name]

# 🔹 Retourne combien de pets d'une sorte le joueur possède, équipés compris.
func get_owned_count(kind_key: String) -> int:
	return _owned_counts.get(kind_key, 0)

# 🔹 Indique si tous les pets d'une sorte sont verrouillés : ni supprimés, ni fusionnés.
func is_kind_locked(kind_key: String) -> bool:
	return locked_kinds.has(kind_key)

# 🔹 Verrouille ou libère une sorte de pets, puis prévient l'interface.
func set_kind_locked(kind_key: String, is_locked: bool):
	if is_locked:
		locked_kinds[kind_key] = true
	else:
		locked_kinds.erase(kind_key)
	inventory_updated.emit()

# 🔹 Note les sortes de pets que le joueur n'avait pas avant (badge « NEW » de l'inventaire), et oublie celles qu'il n'a plus.
func _update_new_slots(owned_before: Dictionary):
	for kind_key in _owned_counts:
		if _owned_counts[kind_key] == 0:
			new_slots.erase(kind_key)
		elif owned_before.get(kind_key, 0) == 0:
			new_slots[kind_key] = true

# 🔹 Crée et compte les pets d'un inventaire rangé {espèce: {type: [numéros]}}. Les pets d'une même sorte partagent leurs stats.
func _create_pets(pets_by_kind: Dictionary) -> Array[Dictionary]:
	var pets: Array[Dictionary] = []
	for pet_name in pets_by_kind:
		for type_name in pets_by_kind[pet_name]:
			var type_info = GameConfig.get_type_by_name(type_name)
			var stats = GameConfig.calculate_final_stats(pet_name, type_info)
			var strength = GameConfig.get_secret_strength(pet_name, type_info)
			var kind_key = get_kind_key(pet_name, type_name)
			_owned_counts[kind_key] = _owned_counts.get(kind_key, 0) + pets_by_kind[pet_name][type_name].size()
			for pet_id in pets_by_kind[pet_name][type_name]:
				pets.append({"unique_id": int(pet_id), "base_name": pet_name, "type": type_info, "stats": stats, "strength": strength})
	return pets

# 🔹 Retourne ce qu'un pet ajoute à l'équipe actuelle : ses stats, ou pour un secret, une part de celles du meilleur pet normal équipé.
func get_real_stats(pet: Dictionary) -> Dictionary:
	if pet.strength == 0.0:
		return pet.stats
	var best_stats = GameConfig.NO_STATS.duplicate()
	for pet_id in equipped_pets:
		var stats = get_pet_by_id(pet_id).get("stats", GameConfig.NO_STATS)
		for stat_name in best_stats:
			best_stats[stat_name] = maxf(best_stats[stat_name], pet.strength * stats[stat_name])
	return best_stats


# --- Équipe ---

# 🔹 Remplace l'équipe par une liste de numéros de pets, puis prévient l'interface.
func set_equipped_pets(pet_ids: Array):
	_set_team_ids(pet_ids)
	equipped_pets_changed.emit()

# 🔹 Retient l'équipe enregistrée dans un emplacement (liste de couples [espèce, type]), puis prévient l'interface.
func set_team_preset(preset: int, pets: Array):
	team_presets[preset] = pets
	team_presets_changed.emit()

# 🔹 Retourne le nombre d'équipes que le joueur peut enregistrer (base + amélioration team_presets).
func get_team_preset_count() -> int:
	return int(bonuses.team_presets)

# 🔹 Retourne le nombre d'équipes enregistrées possible une fois tous les emplacements achetés.
func get_max_team_presets() -> int:
	return GameConfig.base_team_presets + int(GameConfig.get_upgrade_bonus("team_presets", GameConfig.get_upgrade_max_level("team_presets")))

# 🔹 Range les numéros des pets équipés, sans prévenir l'interface.
func _set_team_ids(pet_ids: Array):
	equipped_pets = []
	for pet_id in pet_ids:
		equipped_pets.append(int(pet_id))


# --- Index ---
#
# Un index est rangé {pets: {espèce: {type: true}}, rewards: {œuf: {type: statut}}}. Les fonctions qui en prennent un
# servent aussi à l'index d'un autre joueur ; sans argument, c'est celui du joueur.

# 🔹 Retourne l'index du joueur.
func get_own_index() -> Dictionary:
	return {"pets": discovered_pets, "rewards": egg_index_status}

# 🔹 Enregistre un pet comme découvert.
func mark_discovered(pet_name: String, type_name: String):
	if not discovered_pets.has(pet_name):
		discovered_pets[pet_name] = {}
	discovered_pets[pet_name][type_name] = true

# 🔹 Signale un pet comme nouveau dans l'index, jusqu'à ce que le joueur l'y voie.
func mark_new_discovery(pet_name: String, type_name: String):
	new_discoveries.get_or_add(pet_name, {})[type_name] = true

# 🔹 Oublie des nouveautés que le joueur vient de voir dans l'index, rangées {espèce: [types]}.
func forget_new_discoveries(pets: Dictionary):
	for pet_name in pets:
		for type_name in pets[pet_name]:
			new_discoveries.get(pet_name, {}).erase(type_name)

# 🔹 Indique si le joueur n'a pas encore vu ce pet dans l'index.
func is_new_discovery(pet_name: String, type_name: String) -> bool:
	return new_discoveries.get(pet_name, {}).has(type_name)

# 🔹 Indique si un pet a déjà été découvert dans un type donné.
func is_discovered(pet_name: String, type_name: String, index: Dictionary = get_own_index()) -> bool:
	return index.pets.get(pet_name, {}).has(type_name)

# 🔹 Retourne le statut de la récompense d'index d'un œuf pour un type donné.
func get_index_status(egg_name: String, type_name: String, index: Dictionary = get_own_index()) -> String:
	return index.rewards.get(egg_name, {}).get(type_name, "not_completed")

# 🔹 Modifie le statut de la récompense d'index d'un œuf, puis prévient l'interface.
func set_index_status(egg_name: String, type_name: String, status: String):
	if not egg_index_status.has(egg_name):
		egg_index_status[egg_name] = {}
	egg_index_status[egg_name][type_name] = status
	index_status_changed.emit()

# 🔹 Indique si au moins une récompense d'index attend d'être réclamée, dans un type ou dans n'importe lequel (vide).
func has_index_reward_to_claim(wanted_type: String = "") -> bool:
	for egg_def in GameConfig.egg_definitions:
		for type_name in egg_def.rewards:
			if wanted_type in ["", type_name] and get_index_status(egg_def.name, type_name) == "ready_to_claim":
				return true
	return false

# 🔹 Retourne les noms de tous les types du jeu.
func get_all_types() -> Array:
	return GameConfig.pet_types.map(func(type_info): return type_info.name)

# 🔹 Retourne les noms des types déjà découverts, triés par ordre de rareté. Le type de base y est toujours.
func get_discovered_types(index: Dictionary = get_own_index()) -> Array:
	return get_all_types().filter(func(type_name):
		return type_name == GameConfig.BASE_TYPE or index.pets.values().any(func(types): return types.has(type_name)))

# 🔹 Retourne le nom d'un type, ou « ??? » tant que le joueur n'en a eu aucun pet : il reste caché partout, comme son onglet dans l'index.
func get_type_label(type_name: String) -> String:
	return type_name if type_name in get_discovered_types() else HIDDEN_TYPE_NAME

# 🔹 Retourne la couleur d'un type, ou du gris tant qu'il est caché.
func get_type_label_color(type_name: String) -> Color:
	return GameConfig.get_type_color(type_name) if type_name in get_discovered_types() else HIDDEN_TYPE_COLOR

# 🔹 Pourcentage de l'index complété : chaque pet compte une fois par type. Les pets secrets ne comptent pas.
func get_index_completion(index: Dictionary = get_own_index()) -> float:
	var total = 0
	var found = 0
	for egg_def in GameConfig.egg_definitions:
		for pet_in_egg in egg_def.pets:
			if pet_in_egg.name in egg_def.secret_pets:
				continue
			for type_name in get_all_types():
				total += 1
				found += int(is_discovered(pet_in_egg.name, type_name, index))
	return 0.0 if total == 0 else 100.0 * found / total

# 🔹 Indique si un œuf est fini dans un type : tous ses pets non secrets sont découverts, qu'il ait une récompense ou non. Une
# récompense débloquée le reste si l'œuf reçoit un nouveau pet, mais il n'est plus fini.
func is_egg_finished(egg_def: Dictionary, type_name: String, index: Dictionary = get_own_index()) -> bool:
	return egg_def.pets.all(func(pet): return pet.name in egg_def.secret_pets or is_discovered(pet.name, type_name, index))

# 🔹 Compte les œufs finis {done, total} dans des types. Chaque œuf compte une fois par type, même sans récompense.
func get_finished_eggs(type_names: Array, index: Dictionary = get_own_index()) -> Dictionary:
	var count = {"done": 0, "total": 0}
	for egg_def in GameConfig.egg_definitions:
		for type_name in type_names:
			count.total += 1
			count.done += int(is_egg_finished(egg_def, type_name, index))
	return count


# --- Jauges des Pets Rares ---

# 🔹 Retourne les jauges d'un œuf, rangées {espèce: {fill, boost}} (vide si le serveur n'en a pas).
func get_egg_pity(egg_name: String) -> Dictionary:
	return pity.get(egg_name, {})

# 🔹 Remplace les jauges d'un œuf, puis prévient l'interface.
func set_egg_pity(egg_name: String, gauges: Dictionary):
	pity[egg_name] = gauges
	pity_changed.emit(egg_name)


# --- Succès et Titres ---

# 🔹 Retourne le nombre de paliers d'un succès dont le joueur a pris la récompense.
func get_claimed_tiers(achievement_id: String) -> int:
	return claimed_tiers.get(achievement_id, 0)

# 🔹 Note des paliers comme réclamés.
func set_claimed_tiers(tiers: Dictionary):
	claimed_tiers.merge(_to_int_values(tiers), true)

# 🔹 Remplace les récompenses à réclamer par celles du serveur, et annonce au joueur les succès qu'il vient de terminer.
func set_ready_tiers(tiers: Dictionary):
	var known_tiers = ready_tiers
	ready_tiers = _to_int_values(tiers)
	if ready_tiers == known_tiers:
		return
	var new_ids = ready_tiers.keys().filter(func(id): return ready_tiers[id] > maxi(known_tiers.get(id, 0), get_claimed_tiers(id)))
	if new_ids.size() == 1:
		notify("Succès terminé : %s !" % GameConfig.achievements[new_ids[0]].name)
	elif new_ids.size() > 1:
		notify("%d succès terminés !" % new_ids.size())
	achievements_changed.emit()

# 🔹 Indique si les gains affichés terminent un palier que le serveur n'a pas encore confirmé.
func has_unconfirmed_tier() -> bool:
	for achievement_id in GameConfig.achievements:
		var achievement = GameConfig.achievements[achievement_id]
		var reached = maxi(get_claimed_tiers(achievement_id), ready_tiers.get(achievement_id, 0))
		if achievement.stat in ESTIMATED_STATS and reached < achievement.tiers.size() and get(achievement.stat) >= achievement.tiers[reached].goal:
			return true
	return false

# 🔹 Retient le titre affiché par le joueur (null : aucun), puis prévient l'interface.
func set_title(new_title):
	title = _read_title(new_title)
	achievements_changed.emit()

# 🔹 Retourne le texte du titre affiché par le joueur, ou une chaîne vide.
func get_title_text() -> String:
	return GameConfig.get_title_text(title)

# 🔹 Retourne la valeur actuelle de ce que compte un succès, comme _statistics sur le serveur.
func get_achievement_value(achievement_id: String) -> float:
	var achievement = GameConfig.achievements[achievement_id]
	match achievement.stat:
		"rarest_odds":
			return _get_rarest_odds()
		"upgrade_levels":
			return upgrade_levels.values().reduce(func(total, level): return total + level, 0)
		"secret_species":
			return GameConfig.egg_definitions.reduce(func(total, egg_def): return total + egg_def.secret_pets.filter(func(pet_name): return discovered_pets.has(pet_name)).size(), 0)
		"discoveries":
			var type_names = []
			for pet_name in discovered_pets:
				type_names.append_array(discovered_pets[pet_name].keys())
			return _count_types(type_names, achievement.type_name)
		"equipped":
			var pets = equipped_pets.map(get_pet_by_id).filter(func(pet): return not pet.is_empty())
			return _count_types(pets.map(func(pet): return pet.type.name), achievement.type_name)
		"eggs_hatched", "total_coins_earned", "total_gems_earned", "time_played", "fusions", "criticals":
			return get(achievement.stat)
	return 0.0

# 🔹 Retourne la rareté du pet le plus rare découvert, écrite « 1 chance sur N ». Un type à 0 % ne s'obtient que par fusion : il ne compte pas.
func _get_rarest_odds() -> float:
	var best_odds = 0.0
	for pet_name in discovered_pets:
		for type_name in discovered_pets[pet_name]:
			var chance = GameConfig.get_combined_chance({"base_name": pet_name, "type": GameConfig.get_type_by_name(type_name)})
			if chance > 0.0:
				best_odds = maxf(best_odds, roundf(100.0 / chance))
	return best_odds

# 🔹 Compte les types au moins aussi rares qu'un type donné (chaîne vide : tous).
func _count_types(type_names: Array, lowest_type: String) -> int:
	var lowest_order = 0 if lowest_type.is_empty() else GameConfig.get_type_by_name(lowest_type).order
	return type_names.filter(func(type_name): return GameConfig.get_type_by_name(type_name).order >= lowest_order).size()

# 🔹 Lit le titre envoyé par le serveur : null devient un dictionnaire vide.
func _read_title(new_title) -> Dictionary:
	return {} if new_title == null else {"achievement_id": new_title.achievement_id, "tier": int(new_title.tier)}


# --- Poussières et Relics ---

# 🔹 Retourne combien le joueur a de poussière d'un type.
func get_dust(type_name: String) -> float:
	return dust.get(type_name, 0.0)

# 🔹 Retourne le niveau d'une relic (0 : pas encore fabriquée).
func get_relic_level(relic_id: String) -> int:
	return relic_levels.get(relic_id, 0)

# 🔹 Modifie le niveau d'une relic, puis prévient l'interface.
func set_relic_level(relic_id: String, new_level: int):
	relic_levels[relic_id] = new_level
	relics_changed.emit()


# --- Gem Tree ---

# 🔹 Retourne le niveau actuel d'une amélioration.
func get_upgrade_level(upgrade_id: String) -> int:
	return upgrade_levels.get(upgrade_id, 0)

# 🔹 Retourne le coût du prochain niveau d'une amélioration, ou -1 si elle est au maximum.
func get_upgrade_cost(upgrade_id: String) -> int:
	return -1 if is_upgrade_maxed(upgrade_id) else GameConfig.gem_upgrades[upgrade_id].costs[get_upgrade_level(upgrade_id)]

# 🔹 Indique si une amélioration a atteint son niveau maximal.
func is_upgrade_maxed(upgrade_id: String) -> bool:
	return get_upgrade_level(upgrade_id) >= GameConfig.get_upgrade_max_level(upgrade_id)

# 🔹 Indique si le node d'avant a le niveau demandé. Une amélioration déjà achetée reste ouverte.
func is_upgrade_open(upgrade_id: String) -> bool:
	var requires = GameConfig.gem_upgrades[upgrade_id].requires
	return requires.is_empty() or get_upgrade_level(upgrade_id) > 0 or get_upgrade_level(requires.upgrade) >= requires.level

# 🔹 Modifie le niveau d'une amélioration et prévient l'interface.
func set_upgrade_level(upgrade_id: String, new_level: int):
	upgrade_levels[upgrade_id] = new_level
	upgrades_changed.emit()


# --- Prestige et Rebirth ---
#
# Mêmes règles que le serveur (can_buy_node et can_rebirth dans server/app/rules.py), pour montrer ce qui s'achète.

# 🔹 Retourne les points que donnerait un prestige maintenant.
func get_pending_points() -> int:
	return maxi(0, GameConfig.get_prestige_points(cycle_coins) - received_points)

# 🔹 Indique si un œuf est en vente et ouvert par les rebirths du joueur.
func is_egg_open(egg_def: Dictionary) -> bool:
	return egg_def.available and egg_def.rebirths <= rebirths

# 🔹 Retourne le nombre d'étages que les rebirths du joueur lui permettent d'ouvrir.
func get_reachable_floors() -> int:
	return mini(GameConfig.prestige.start_floors + rebirths, GameConfig.prestige.floors.size())

# 🔹 Indique si un étage est ouvert : son mur est acheté (le premier étage n'en a pas).
func is_floor_open(floor_number: int) -> bool:
	return floor_number <= get_reachable_floors() and (floor_number == 1 or prestige_nodes.has(Vector2i(floor_number, 0)))

# 🔹 Compte les nodes achetés dans un étage, sans son mur.
func count_floor_nodes(floor_number: int) -> int:
	return prestige_nodes.keys().filter(func(place): return place.x == floor_number and place.y > 0).size()

# 🔹 Indique si un étage a assez de nodes pour passer au mur suivant.
func is_floor_done(floor_number: int) -> bool:
	return is_floor_open(floor_number) and count_floor_nodes(floor_number) >= GameConfig.prestige.nodes_per_gate

# 🔹 Indique si un node peut s'acheter, sans regarder son prix. Le premier node de l'arbre passe avant tous les autres.
func can_buy_prestige_node(place: Vector2i) -> bool:
	if prestige_nodes.has(place):
		return false
	if not prestige_nodes.has(FIRST_PRESTIGE_NODE):
		return place == FIRST_PRESTIGE_NODE
	if place.y == 0:
		return place.x <= get_reachable_floors() and is_floor_done(place.x - 1)
	return is_floor_open(place.x)

# 🔹 Indique si les points du joueur suffisent pour au moins un node.
func has_affordable_node() -> bool:
	for floor_number in range(1, get_reachable_floors() + 1):
		for rank in range(GameConfig.prestige.floors[floor_number - 1].size()):
			var place = Vector2i(floor_number, rank)
			if can_buy_prestige_node(place) and GameConfig.get_prestige_node(floor_number, rank).cost <= prestige_points:
				return true
	return false

# 🔹 Retourne le prix du prochain rebirth en points, ou -1 s'ils sont tous faits.
func get_rebirth_cost() -> int:
	return GameConfig.rebirth.costs[rebirths] if rebirths < GameConfig.rebirth.costs.size() else -1

# 🔹 Indique si le prochain rebirth peut se faire, sans regarder son prix : c'est le mur tout en haut de l'arbre.
func can_rebirth() -> bool:
	return get_rebirth_cost() >= 0 and is_floor_done(get_reachable_floors())

# 🔹 Note un node comme acheté, et prévient l'interface.
func add_prestige_node(place: Vector2i):
	prestige_nodes[place] = true
	prestige_changed.emit()

# 🔹 Indique si un confort est débloqué : chaque rebirth en donne un, dans l'ordre.
func is_comfort_unlocked(comfort_id: String) -> bool:
	return comfort_id in GameConfig.rebirth.comforts.slice(0, rebirths)

# 🔹 Retient les conforts allumés, et prévient l'interface.
func set_comforts(new_comforts: Array):
	comforts = new_comforts
	prestige_changed.emit()

# 🔹 Retourne le gain choisi par le joueur pour lancer le prestige automatique.
func get_auto_prestige_ratio() -> float:
	var ratio = SaveManager.load_setting("gameplay/auto_prestige_ratio", DEFAULT_AUTO_PRESTIGE_RATIO)
	return ratio if ratio in AUTO_PRESTIGE_RATIOS else DEFAULT_AUTO_PRESTIGE_RATIO

# 🔹 Indique si le prestige automatique doit partir : il est allumé, et rapporte assez. Le premier du cycle part dès le premier palier de points.
func is_auto_prestige_ready() -> bool:
	return "auto_prestige" in comforts and get_pending_points() >= maxf(GameConfig.prestige.first_points, received_points * get_auto_prestige_ratio())


# --- Bonus du Joueur ---

# 🔹 Multiplicateur de chance utilisé pour ouvrir les œufs, d'après le réglage du joueur.
func get_total_luck_boost() -> float:
	return bonuses.luck

# 🔹 Multiplicateur de chance si le joueur utilise percent % de ses bonus.
func get_luck_boost_at(percent: int) -> float:
	return 1.0 + (bonuses.full_luck - 1.0) * percent / 100.0

# 🔹 Multiplicateur de la chance des pets secrets, à part des autres.
func get_secret_luck_boost() -> float:
	return bonuses.secret_luck

# 🔹 Vitesse d'éclosion.
func get_total_speed_boost() -> float:
	return bonuses.speed

# 🔹 Chance qu'un œuf donne son pet en double, entre 0 et 1.
func get_critical_chance() -> float:
	return bonuses.critical_chance

# 🔹 Coins gagnés par seconde.
func get_coins_per_second() -> float:
	return bonuses.coins_per_second

# 🔹 Gems gagnées par seconde.
func get_gems_per_second() -> float:
	return bonuses.gems_per_second

# 🔹 Multiplicateur de toute la poussière gagnée.
func get_dust_boost() -> float:
	return bonuses.dust

# 🔹 Nombre de pets à réunir pour une fusion.
func get_fusion_cost() -> int:
	return int(bonuses.fusion_cost)

# 🔹 Nombre de places dans l'équipe.
func get_team_size() -> int:
	return int(bonuses.team_size)

# 🔹 Taille maximale de l'inventaire.
func get_max_inventory_size() -> int:
	return int(bonuses.inventory_size)

# 🔹 Nombre maximal d'œufs ouverts en une fois.
func get_hatch_max() -> int:
	return int(bonuses.hatch_max)
