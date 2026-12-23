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
signal message_emitted(text)

# --- Constantes ---
# Statistiques que le jeu fait avancer tout seul entre deux réponses du serveur.
const ESTIMATED_STATS = ["total_coins_earned", "total_gems_earned", "time_played"]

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
var max_equipped_pets: int = 0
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

# Poussières rangées {œuf: {type: quantité}}, et niveaux des relics rangés {relic: niveau}.
var dust: Dictionary = {}
var relic_levels: Dictionary = {}

var permanent_luck_boost: float = 1.0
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
	recalculate_stats_from_upgrades()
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

# 🔹 Convertit en entiers les valeurs d'un dictionnaire reçu du serveur (les nombres d'un JSON sont tous décimaux).
func _to_int_values(values: Dictionary) -> Dictionary:
	var result = {}
	for key in values:
		result[key] = int(values[key])
	return result


# --- Monnaies et Statistiques ---

# 🔹 Met à jour les monnaies et les statistiques, et prévient l'interface si le nombre de gems ou la poussière change.
func set_progress(progress: Dictionary):
	coins = progress.coins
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
			var kind_key = get_kind_key(pet_name, type_name)
			_owned_counts[kind_key] = _owned_counts.get(kind_key, 0) + pets_by_kind[pet_name][type_name].size()
			for pet_id in pets_by_kind[pet_name][type_name]:
				pets.append({"unique_id": int(pet_id), "base_name": pet_name, "type": type_info, "stats": stats})
	return pets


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
	return GameConfig.base_team_presets + int(_get_upgrade_bonus("team_presets"))

# 🔹 Retourne le nombre d'équipes enregistrées possible une fois tous les emplacements achetés.
func get_max_team_presets() -> int:
	var upgrade_def = GameConfig.gem_upgrades.get("team_presets", {"max_level": 0, "increase_per_level": 0})
	return GameConfig.base_team_presets + int(upgrade_def.max_level * upgrade_def.increase_per_level)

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

# 🔹 Indique si au moins une récompense d'index attend d'être réclamée.
func has_index_reward_to_claim() -> bool:
	for egg_def in GameConfig.egg_definitions:
		for type_name in egg_def.rewards:
			if get_index_status(egg_def.name, type_name) == "ready_to_claim":
				return true
	return false

# 🔹 Retourne les noms de tous les types du jeu.
func get_all_types() -> Array:
	return GameConfig.pet_types.map(func(type_info): return type_info.name)

# 🔹 Retourne les noms des types déjà découverts, triés par ordre de rareté. Le type de base y est toujours.
func get_discovered_types(index: Dictionary = get_own_index()) -> Array:
	return get_all_types().filter(func(type_name):
		return type_name == GameConfig.BASE_TYPE or index.pets.values().any(func(types): return types.has(type_name)))

# 🔹 Pourcentage d'espèces découvertes, dans n'importe quel type. Les pets secrets ne comptent pas.
func get_index_completion(index: Dictionary = get_own_index()) -> float:
	var total = 0
	var found = 0
	for egg_def in GameConfig.egg_definitions:
		for pet_in_egg in egg_def.pets:
			if not pet_in_egg.name in egg_def.secret_pets:
				total += 1
				found += int(index.pets.has(pet_in_egg.name))
	return 0.0 if total == 0 else 100.0 * found / total

# 🔹 Indique si un œuf est fini dans un type : tous ses pets non secrets sont découverts, qu'il ait une récompense ou non.
# Une récompense débloquée le reste, même si l'œuf reçoit un nouveau pet plus tard.
func is_egg_finished(egg_def: Dictionary, type_name: String, index: Dictionary = get_own_index()) -> bool:
	if get_index_status(egg_def.name, type_name, index) != "not_completed":
		return true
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

# 🔹 Note des paliers comme réclamés, et recalcule la chance qu'ils ont pu donner.
func set_claimed_tiers(tiers: Dictionary):
	claimed_tiers.merge(_to_int_values(tiers), true)
	recalculate_stats_from_upgrades()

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

# 🔹 Additionne la chance permanente des paliers réclamés.
func get_achievement_luck_bonus() -> float:
	var total_bonus = 0.0
	for achievement_id in claimed_tiers:
		for tier in GameConfig.achievements[achievement_id].tiers.slice(0, claimed_tiers[achievement_id]):
			total_bonus += tier.permanent_luck
	return total_bonus

# 🔹 Lit le titre envoyé par le serveur : null devient un dictionnaire vide.
func _read_title(new_title) -> Dictionary:
	return {} if new_title == null else {"achievement_id": new_title.achievement_id, "tier": int(new_title.tier)}


# --- Poussières et Relics ---

# 🔹 Retourne combien le joueur a de poussière d'un œuf, dans un type.
func get_dust(egg_name: String, type_name: String) -> float:
	return dust.get(egg_name, {}).get(type_name, 0.0)

# 🔹 Retourne le niveau d'une relic (0 : pas encore fabriquée).
func get_relic_level(relic_id: String) -> int:
	return relic_levels.get(relic_id, 0)

# 🔹 Modifie le niveau d'une relic, puis prévient l'interface.
func set_relic_level(relic_id: String, new_level: int):
	relic_levels[relic_id] = new_level
	relics_changed.emit()

# 🔹 Multiplicateur donné par les relics qui ont ce bonus (coins, gems, types ou dust).
func get_relic_boost(bonus: String) -> float:
	var boost = 1.0
	for relic_id in GameConfig.relics:
		if GameConfig.relics[relic_id].bonus == bonus:
			boost += GameConfig.get_relic_bonus(relic_id, get_relic_level(relic_id))
	return boost


# --- Améliorations ---

# 🔹 Retourne le niveau actuel d'une amélioration.
func get_upgrade_level(upgrade_id: String) -> int:
	return upgrade_levels.get(upgrade_id, 0)

# 🔹 Retourne le coût du prochain niveau d'une amélioration.
func get_upgrade_cost(upgrade_id: String) -> int:
	return GameConfig.get_upgrade_cost(upgrade_id, get_upgrade_level(upgrade_id))

# 🔹 Modifie le niveau d'une amélioration, recalcule les stats et prévient l'interface.
func set_upgrade_level(upgrade_id: String, new_level: int):
	upgrade_levels[upgrade_id] = new_level
	recalculate_stats_from_upgrades()
	upgrades_changed.emit()

# 🔹 Recalcule la taille d'équipe et la chance permanente (upgrades + récompenses d'index + succès).
func recalculate_stats_from_upgrades():
	max_equipped_pets = GameConfig.base_team_size + int(_get_upgrade_bonus("team_slots"))
	permanent_luck_boost = 1.0 + _get_upgrade_bonus("permanent_luck") + get_index_luck_bonus() + get_achievement_luck_bonus()

# 🔹 Additionne les bonus de chance permanente des récompenses d'index déjà réclamées.
func get_index_luck_bonus() -> float:
	var total_bonus = 0.0
	for egg_def in GameConfig.egg_definitions:
		for type_name in egg_def.rewards:
			var reward = egg_def.rewards[type_name]
			if reward.type == "permanent_luck" and get_index_status(egg_def.name, type_name) == "claimed":
				total_bonus += reward.value
	return total_bonus

# 🔹 Retourne le bonus total donné par une amélioration à son niveau actuel.
func _get_upgrade_bonus(upgrade_id: String) -> float:
	return GameConfig.gem_upgrades.get(upgrade_id, {}).get("increase_per_level", 0) * get_upgrade_level(upgrade_id)


# --- Stats Dérivées ---

# 🔹 Multiplicateur de chance utilisé pour ouvrir les œufs, d'après le réglage du joueur.
func get_total_luck_boost() -> float:
	return get_luck_boost_at(luck_percent)

# 🔹 Multiplicateur de chance (pets équipés × bonus permanent) si le joueur utilise percent % de ses bonus.
func get_luck_boost_at(percent: int) -> float:
	var full_boost = (1.0 + _sum_equipped_stat("LuckBoost", 1.0)) * permanent_luck_boost
	return 1.0 + (full_boost - 1.0) * percent / 100.0

# 🔹 Vitesse d'éclosion donnée par l'amélioration hatch_speed.
func get_total_speed_boost() -> float:
	return 1.0 + _get_upgrade_bonus("hatch_speed")

# 🔹 Chance qu'un œuf donne son pet en double, entre 0 et 1 (amélioration critical_hatch).
func get_critical_chance() -> float:
	return _get_upgrade_bonus("critical_hatch")

# 🔹 Multiplicateur de coins donné par l'amélioration coin_multiplier.
func get_coin_multiplier() -> float:
	return 1.0 + _get_upgrade_bonus("coin_multiplier")

# 🔹 Coins gagnés par seconde (CoinBoost des pets équipés × multiplicateur × relics).
func get_coins_per_second() -> float:
	return (1.0 + _sum_equipped_stat("CoinBoost", 1.0)) * get_coin_multiplier() * get_relic_boost("coins")

# 🔹 Gems gagnées par seconde (somme des GemBoost des pets équipés × relics).
func get_gems_per_second() -> float:
	return _sum_equipped_stat("GemBoost", 0.0) * get_relic_boost("gems")

# 🔹 Taille maximale de l'inventaire (base + amélioration inventory_slots).
func get_max_inventory_size() -> int:
	return GameConfig.base_inventory_size + int(_get_upgrade_bonus("inventory_slots"))

# 🔹 Nombre maximal d'œufs ouverts en une fois (base + amélioration hatch_max).
func get_hatch_max() -> int:
	return GameConfig.base_hatch_max + int(_get_upgrade_bonus("hatch_max"))

# 🔹 Additionne une stat des pets équipés, en retirant une valeur neutre à chacun.
func _sum_equipped_stat(stat_name: String, neutral_value: float) -> float:
	var total = 0.0
	for pet_id in equipped_pets:
		var pet = get_pet_by_id(pet_id)
		if not pet.is_empty():
			total += pet.stats[stat_name] - neutral_value
	return total
