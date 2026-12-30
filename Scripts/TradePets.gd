# TradePets.gd
# Les pets d'un trade, rangés pour l'affichage en groupes : {key, kind_key, data, count, is_equipped, pets}. Les pets normaux d'une
# même sorte vont ensemble ; chaque secret est seul, avec son numéro. Toujours du plus rare au moins rare. Les pets d'un autre
# joueur montrent leur vrai nom, même un secret jamais trouvé : chacun doit savoir ce qu'il reçoit.
extends RefCounted

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const Language = preload("res://Scripts/Language.gd")
const SecretCopy = preload("res://Scripts/SecretCopy.gd")
const SlotBadges = preload("res://Scripts/SlotBadges.gd")
const PET_SLOT_SCENE = preload("res://Scenes/PetSlot.tscn")


# --- Méthodes Publiques ---

# 🔹 Range l'inventaire du joueur, pets équipés compris. Dans un groupe, ils sont à la fin : ils partent en dernier.
static func get_inventory_groups() -> Array:
	var groups = {}
	for pet in DataManager.player_inventory:
		var kind_key = DataManager.get_kind_key(pet.base_name, pet.type.name)
		var key = kind_key if pet.copy.is_empty() else "%s_%d" % [kind_key, pet.copy.number]
		var group = groups.get_or_add(key, {"key": key, "kind_key": kind_key, "data": pet, "count": 0, "is_equipped": true, "pets": []})
		group.count += 1
		if pet.unique_id in DataManager.equipped_pets:
			group.pets.append(pet)
		else:
			group.pets.push_front(pet)
			group.is_equipped = false
	return _sort(groups.values())

# 🔹 Range des pets envoyés par le serveur : [espèce, type, quantité], et pour un secret, son numéro et celui qui l'a trouvé.
static func read_rows(rows: Array) -> Array:
	var groups = []
	for row in rows:
		var type_info = GameConfig.get_type_by_name(row[1])
		if type_info.is_empty() or not GameConfig.pet_definitions.has(row[0]):
			continue
		var copy = {"number": int(row[3]), "finder": row[4]} if row.size() > 3 else {}
		var pet = {"base_name": row[0], "type": type_info, "copy": copy}
		groups.append({"key": "", "kind_key": "", "data": pet, "count": int(row[2]), "is_equipped": false})
	return _sort(groups)

# 🔹 Ajoute la case d'un groupe : vignette, cadre de rareté, nombre, et sa description en passant la souris dessus.
static func add_slot(parent: Control, group: Dictionary, size: float) -> Button:
	var slot = PET_SLOT_SCENE.instantiate()
	slot.custom_minimum_size = Vector2(size, size)
	slot.focus_mode = Control.FOCUS_NONE
	parent.add_child(slot)
	var pet = {"base_name": group.data.base_name, "type": group.data.type, "copy": group.data.copy}
	slot.setup_grouped({"key": group.kind_key, "data": pet, "count": group.count})
	slot.show_rarity(pet.base_name)
	slot.tooltip_text = get_description(pet)
	if group.is_equipped:
		SlotBadges.add_equipped_badge(slot)
		slot.tooltip_text += "\n" + Language.translate("Equipped: if you give it, it leaves your team.")
	return slot

# 🔹 Compte les pets de plusieurs groupes.
static func count_pets(groups: Array) -> int:
	return groups.reduce(func(total, group): return total + group.count, 0)

# 🔹 Indique si un groupe correspond à une recherche : chacun de ses mots est dans le nom, le type ou la rareté.
static func matches(group: Dictionary, search_text: String) -> bool:
	var description = " ".join([group.data.base_name, group.data.type.name, GameConfig.get_pet_rarity(group.data.base_name)]).to_lower()
	return Array(search_text.to_lower().split(" ", false)).all(func(word): return description.contains(word))

# 🔹 Décrit un pet : son nom, sa rareté et sa chance, ce qu'il apporte, et pour un secret, son numéro et celui qui l'a trouvé.
static func get_description(pet: Dictionary) -> String:
	var lines = [GameConfig.get_pet_label(pet.base_name, pet.type.name)]
	lines.append("%s, %s" % [GameConfig.get_pet_rarity(pet.base_name), NumberFormat.format_chance(GameConfig.get_combined_chance(pet))])
	var strength = GameConfig.get_secret_strength(pet.base_name, pet.type)
	if strength > 0.0:
		lines.append(Language.translate("Power: %d%% of the best normal pet in the team") % roundi(100.0 * strength))
	else:
		var stats = GameConfig.calculate_final_stats(pet.base_name, pet.type)
		lines.append("Coins +%s/s   Luck %s   Gems +%s/s" % [
			NumberFormat.format_gain(stats.CoinBoost), NumberFormat.format_bonus(stats.LuckBoost), NumberFormat.format_gain(stats.GemBoost)
		])
	if not pet.copy.is_empty():
		lines.append(Language.translate("%s, discovered by %s") % [SecretCopy.get_number_text(pet.copy.number), SecretCopy.get_player_text(pet.copy.finder)])
	return "\n".join(lines)


# --- Méthodes Internes ---

# 🔹 Trie des groupes du plus rare au moins rare. Les exemplaires d'un même secret se suivent dans l'ordre de leurs numéros.
static func _sort(groups: Array) -> Array:
	groups.sort_custom(func(a, b):
		var chances = [GameConfig.get_combined_chance(a.data), GameConfig.get_combined_chance(b.data)]
		if chances[0] != chances[1]:
			return chances[0] < chances[1]
		var names = [GameConfig.get_pet_label(a.data.base_name, a.data.type.name), GameConfig.get_pet_label(b.data.base_name, b.data.type.name)]
		if names[0] != names[1]:
			return names[0] < names[1]
		return a.data.copy.get("number", 0) < b.data.copy.get("number", 0))
	return groups
