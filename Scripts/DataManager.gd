# DataManager.gd
# Copie locale de la partie, pour l'affichage. La vraie partie est sur le serveur : seul Backend.gd modifie ces données.
extends Node

# --- Signaux ---
signal inventory_updated
signal total_pet_count_changed(new_count)
signal equipped_pets_changed
signal gems_updated(new_gem_count)
signal upgrades_changed
signal index_status_changed
signal message_emitted(text)

# --- Données de Progression du Joueur ---
var coins: float = 0.0
var gems: int = 0
var time_played: int = 0
var eggs_hatched: int = 0
var total_coins_earned: float = 0.0
var total_gems_earned: int = 0
var rarest_pet_ever_owned: Dictionary = {}

var player_inventory: Array[Dictionary] = []
var equipped_pets: Array[int] = []
var max_equipped_pets: int = 0

var discovered_pets: Dictionary = {}
var discovered_pet_types: Array[String] = ["Classic"]
var auto_delete_filters: Dictionary = {}
var egg_index_status: Dictionary = {}

var permanent_luck_boost: float = 1.0
var upgrade_levels: Dictionary = {}
var offline_hatch_target: String = ""


# --- Messages ---

# 🔹 Envoie un court message à afficher au joueur.
func notify(text: String):
	message_emitted.emit(text)


# --- Partie Complète ---

# 🔹 Remplace toute la partie par l'état envoyé par le serveur, puis prévient l'interface.
func load_state(state: Dictionary):
	discovered_pets = {}
	discovered_pet_types = ["Classic"]
	for pet_name in state.discoveries:
		for type_name in state.discoveries[pet_name]:
			mark_discovered(pet_name, type_name)
	egg_index_status = state.index_rewards
	auto_delete_filters = state.auto_delete_filters
	offline_hatch_target = "" if state.offline_hatch_target == null else state.offline_hatch_target
	upgrade_levels = {}
	for upgrade_id in state.upgrades:
		upgrade_levels[upgrade_id] = int(state.upgrades[upgrade_id])
	recalculate_stats_from_upgrades()
	player_inventory = _create_pets(state.pets)
	player_inventory.sort_custom(func(a, b): return a.unique_id < b.unique_id)
	_set_team_ids(state.team)
	inventory_updated.emit()
	total_pet_count_changed.emit(player_inventory.size())
	equipped_pets_changed.emit()
	upgrades_changed.emit()
	index_status_changed.emit()


# --- Monnaies et Statistiques ---

# 🔹 Met à jour les monnaies et les statistiques, et prévient l'interface si le nombre de gems change.
func set_progress(progress: Dictionary):
	coins = progress.coins
	time_played = int(progress.time_played)
	eggs_hatched = int(progress.eggs_hatched)
	total_coins_earned = progress.total_coins_earned
	total_gems_earned = int(progress.total_gems_earned)
	if int(progress.gems) != gems:
		gems = int(progress.gems)
		gems_updated.emit(gems)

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
	if not removed_ids.is_empty():
		var id_set = {}
		for pet_id in removed_ids:
			id_set[int(pet_id)] = true
		player_inventory = player_inventory.filter(func(pet): return not id_set.has(pet.unique_id))
	player_inventory.append_array(_create_pets(added_pets))
	inventory_updated.emit()
	total_pet_count_changed.emit(player_inventory.size())

# 🔹 Crée les pets d'un inventaire rangé {espèce: {type: [numéros]}}. Les pets d'une même sorte partagent leurs stats.
func _create_pets(pets_by_kind: Dictionary) -> Array[Dictionary]:
	var pets: Array[Dictionary] = []
	for pet_name in pets_by_kind:
		for type_name in pets_by_kind[pet_name]:
			var type_info = GameConfig.get_type_by_name(type_name)
			var stats = GameConfig.calculate_final_stats(pet_name, type_info)
			for pet_id in pets_by_kind[pet_name][type_name]:
				pets.append({"unique_id": int(pet_id), "base_name": pet_name, "type": type_info, "stats": stats})
	return pets


# --- Équipe ---

# 🔹 Remplace l'équipe par une liste de numéros de pets, puis prévient l'interface.
func set_equipped_pets(pet_ids: Array):
	_set_team_ids(pet_ids)
	equipped_pets_changed.emit()

# 🔹 Range les numéros des pets équipés, sans prévenir l'interface.
func _set_team_ids(pet_ids: Array):
	equipped_pets = []
	for pet_id in pet_ids:
		equipped_pets.append(int(pet_id))


# --- Index ---

# 🔹 Enregistre un pet comme découvert.
func mark_discovered(pet_name: String, type_name: String):
	if not discovered_pets.has(pet_name):
		discovered_pets[pet_name] = {}
	discovered_pets[pet_name][type_name] = true
	if not type_name in discovered_pet_types:
		discovered_pet_types.append(type_name)

# 🔹 Indique si un pet a déjà été découvert dans un type donné.
func is_discovered(pet_name: String, type_name: String) -> bool:
	return discovered_pets.get(pet_name, {}).has(type_name)

# 🔹 Retourne le statut de la récompense d'index d'un œuf pour un type donné.
func get_index_status(egg_name: String, type_name: String) -> String:
	return egg_index_status.get(egg_name, {}).get(type_name, "not_completed")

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

# 🔹 Retourne les noms des types déjà découverts, triés par ordre de rareté.
func get_discovered_types() -> Array:
	var types_to_display = []
	for type_name in discovered_pet_types:
		if not GameConfig.get_type_by_name(type_name).is_empty():
			types_to_display.append(type_name)
	types_to_display.sort_custom(func(a, b): return GameConfig.get_type_by_name(a).order < GameConfig.get_type_by_name(b).order)
	return types_to_display

# 🔹 Pourcentage d'espèces découvertes par rapport au nombre total d'espèces.
func get_index_completion() -> float:
	if GameConfig.pet_definitions.size() == 0:
		return 0.0
	return (float(discovered_pets.size()) / float(GameConfig.pet_definitions.size())) * 100.0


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

# 🔹 Recalcule la taille d'équipe et la chance permanente (upgrades + récompenses d'index).
func recalculate_stats_from_upgrades():
	max_equipped_pets = GameConfig.base_team_size + int(_get_upgrade_bonus("team_slots"))
	permanent_luck_boost = 1.0 + _get_upgrade_bonus("permanent_luck") + get_index_luck_bonus()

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
	return GameConfig.gem_upgrades[upgrade_id].increase_per_level * get_upgrade_level(upgrade_id)


# --- Stats Dérivées ---

# 🔹 Multiplicateur total de chance (pets équipés × bonus permanent).
func get_total_luck_boost() -> float:
	return (1.0 + _sum_equipped_stat("LuckBoost", 1.0)) * permanent_luck_boost

# 🔹 Vitesse d'éclosion donnée par l'amélioration hatch_speed.
func get_total_speed_boost() -> float:
	return 1.0 + _get_upgrade_bonus("hatch_speed")

# 🔹 Multiplicateur de coins donné par l'amélioration coin_multiplier.
func get_coin_multiplier() -> float:
	return 1.0 + _get_upgrade_bonus("coin_multiplier")

# 🔹 Coins gagnés par seconde (CoinBoost des pets équipés × multiplicateur).
func get_coins_per_second() -> float:
	return (1.0 + _sum_equipped_stat("CoinBoost", 1.0)) * get_coin_multiplier()

# 🔹 Gems gagnées par seconde (somme des GemBoost des pets équipés).
func get_gems_per_second() -> float:
	return _sum_equipped_stat("GemBoost", 0.0)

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
