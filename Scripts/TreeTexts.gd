# TreeTexts.gd
# Icônes et textes des nodes du Gem Tree et de l'arbre de prestige, et des conforts donnés par les rebirths.
extends RefCounted

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const Language = preload("res://Scripts/Language.gd")
const UNKNOWN_ICON = preload("res://Assets/UI/unknown_pet.svg")
const ICON_PATH = "res://Assets/UI/tree/%s.svg"
const HIDDEN_NAME = "???"

# Icône de chaque amélioration du Gem Tree et de chaque effet de l'arbre de prestige.
const ICONS = {
	"hatch_max": "egg",
	"hatch_speed": "speed",
	"critical_hatch": "critical",
	"type_luck": "types",
	"permanent_luck": "luck",
	"secret_luck": "secret_luck",
	"team_slots": "team",
	"coin_multiplier": "coins",
	"gem_boost": "gems",
	"dust_boost": "dust",
	"inventory_slots": "inventory",
	"team_presets": "presets",
	"offline_rewards": "offline",
	"offline_time_limit": "clock",
	"streak": "streak",
	"lucky_eggs": "lucky_eggs",
	"mega_critical": "mega_critical",
	"lucky_fusion": "lucky_fusion",
	"collector": "collector",
	"coins": "coins",
	"gems": "gems",
	"luck": "luck",
	"types": "types",
	"dust": "dust",
	"speed": "speed",
	"offline": "offline",
	"kept_pets": "heart",
	"fusion": "fusion",
	"critical": "critical",
	"start_coins": "start_coins",
	"rebirth": "rebirth"
}

# Ce que comptent les améliorations qui ne donnent pas un pourcentage, au singulier et au pluriel.
const UPGRADE_UNITS = {
	"hatch_max": ["+%s egg", "+%s eggs"],
	"team_slots": ["+%s slot", "+%s slots"],
	"inventory_slots": ["+%s slot", "+%s slots"],
	"team_presets": ["+%s team", "+%s teams"],
	"offline_time_limit": ["+%s h", "+%s h"]
}

# Ce que donnent en ce moment les améliorations qui dépendent de ce que fait le joueur.
const STREAK_EFFECT = "Your streak: %s eggs, %s luck"
const COLLECTOR_EFFECT = "Pets found: %d, %s Coins"
const PER_PET = "%s per pet"
# Jusqu'où la luck aide un secret. « %s » : « 1 in 1.0M ».
const SECRET_LUCK_LIMIT = "Luck stops raising a secret's chance once it reaches %s per egg."

# Nom et explication de chaque effet de l'arbre de prestige, puis son nom au pluriel s'il change. « %s » : la valeur du node.
const EFFECTS = {
	"coins": ["Coins x%s", "Multiplies the Coins your team earns."],
	"gems": ["Gems x%s", "Multiplies the Gems your team earns."],
	"luck": ["Luck x%s", "Multiplies your luck."],
	"secret_luck": ["Secrets x%s", "Multiplies your chance of getting a secret pet."],
	"types": ["Type Luck x%s", "Multiplies your chance of getting each rare type."],
	"dust": ["Dust x%s", "Multiplies all the dust you get."],
	"speed": ["Speed x%s", "Hatches eggs faster."],
	"offline": ["Offline x%s", "Multiplies what you earn while the game is closed."],
	"hatch_max": ["+%s egg", "Hatches one more egg at a time.", "+%s eggs"],
	"kept_pets": ["Keep %s pet", "Keeps your best normal pets at every prestige. A rebirth keeps them too, but it resets this tree: your next prestige will take them.", "Keep %s pets"],
	"fusion": ["Fusion -%s pet", "A fusion needs one pet less.", "Fusion -%s pets"],
	"critical": ["Critical +%s%%", "Eggs are more likely to give their pet twice."],
	"start_coins": ["Start with %s", "Every run starts with these Coins. Your current run gets them too."]
}

# Ce qu'un rebirth donne pour toujours, sans rien à allumer : son nom et son explication. « %s » : sa valeur.
const GIFTS = {
	"hunt": ["Track a secret: pity x%s", "Choose a secret with the \"Track\" button on its egg: its pity builds up faster, so it drops more often."],
	"eggs": ["+%s eggs per hatch", "Hatches more eggs at a time, on top of both trees."],
	"team": ["+%s team slots", "Room for more pets in your team, on top of the Gem Tree slots."],
	"offline": ["Offline earnings: %s%%", "What your team earns while the game is closed, before the Prestige Tree."],
	"all_pets": ["Prestiges keep all your pets", "A prestige only takes your Coins now."]
}

# À la place de l'explication d'un node « Keep pets », juste avant puis après le rebirth qui permet de garder tous les pets.
const LAST_KEPT_PETS = "Keeps your best normal pets at every prestige and at your next rebirth. After it, your prestiges keep all your pets."
const USELESS_KEPT_PETS = "No longer useful: your prestiges already keep all your pets."

const COMFORTS = {
	"auto_equip": ["Auto Equip", "Equips your best pets for Coins after every hatch."],
	"auto_fuse": ["Auto Fuse", "Fuses your pets after every hatch, except secrets and the ones you locked."],
	"auto_relics": ["Auto Relics", "After every hatch, upgrades the relics ticked in the Workshop.\nEndless relics go last: they leave the others the dust they need."],
	"auto_prestige": ["Auto Prestige", "Prestiges on its own while the game is open, then carries on with the auto-hatch."],
	"auto_tree": ["Auto Tree", "Buys Prestige Tree nodes after every prestige: the next tier first, then the nodes you ticked.\nThe others wait until they cost next to nothing, unless the next tier or your rebirth needs them.\nOnce you can do your rebirth, it keeps the points for it."]
}

# Ce que l'arbre automatique fait d'un node : son mur, un effet coché, un effet décoché. « %d » : une part des points.
const AUTO_GATE = "After a prestige, Auto Tree buys this tier as soon as it can."
const AUTO_WANTED = "After a prestige, Auto Tree buys it as soon as it can."
const AUTO_WAITING = "After a prestige, Auto Tree buys it if it's under %d%% of your points, or if a tier or rebirth needs it."
const AUTO_BOX_TOOLTIP = "Ticked: bought after a prestige, as soon as possible.\nUnticked: bought once it costs next to nothing, or if the next tier or your rebirth needs it.\nCounts for all the nodes of this kind, in the whole tree, even after a rebirth."


# --- Icônes ---

# 🔹 Retourne l'icône d'une amélioration ou d'un effet. Un effet ajouté au serveur après cette version du jeu n'en a pas encore.
static func get_icon(id: String) -> Texture2D:
	return load(ICON_PATH % ICONS[id]) if ICONS.has(id) else UNKNOWN_ICON


# --- Gem Tree ---

# 🔹 Retourne l'explication d'une amélioration, déjà traduite. Celle de Secret Luck dit aussi jusqu'où elle sert, si le serveur l'envoie.
static func get_upgrade_description(upgrade_id: String) -> String:
	var description = Language.translate(GameConfig.gem_upgrades[upgrade_id].description)
	if upgrade_id == "secret_luck" and GameConfig.secret_best_chance > 0.0:
		description += "\n" + Language.translate(SECRET_LUCK_LIMIT) % NumberFormat.format_chance(GameConfig.secret_best_chance)
	return description

# 🔹 Écrit le bonus d'une amélioration à un niveau : « +3 eggs », « +75% ». Vide si elle ne donne pas de nombre.
static func get_upgrade_bonus_text(upgrade_id: String, level: int) -> String:
	var bonus = GameConfig.get_upgrade_bonus(upgrade_id, level)
	if GameConfig.get_upgrade_bonus(upgrade_id, GameConfig.get_upgrade_max_level(upgrade_id)) == 0.0:
		return ""
	if UPGRADE_UNITS.has(upgrade_id):
		return Language.translate_plural(UPGRADE_UNITS[upgrade_id][0], UPGRADE_UNITS[upgrade_id][1], int(bonus)) % int(bonus)
	return Language.translate(PER_PET) % NumberFormat.format_bonus(bonus) if upgrade_id == "collector" else NumberFormat.format_bonus(bonus)

# 🔹 Écrit ce qu'une amélioration achetée donne en ce moment, si cela dépend de ce que fait le joueur. Vide pour les autres.
static func get_current_effect_text(upgrade_id: String) -> String:
	if DataManager.get_upgrade_level(upgrade_id) == 0:
		return ""
	match upgrade_id:
		"streak":
			return Language.translate(STREAK_EFFECT) % [NumberFormat.format_exact(DataManager.streak), NumberFormat.format_bonus(DataManager.get_streak_bonus())]
		"collector":
			return Language.translate(COLLECTOR_EFFECT) % [DataManager.count_discoveries(), NumberFormat.format_bonus(DataManager.get_collector_bonus())]
	return ""

# 🔹 Écrit ce qui ouvre une amélioration : « Needs Hatch Max level 3 ». Vide si elle est déjà ouverte.
static func get_requirement_text(upgrade_id: String) -> String:
	if DataManager.is_upgrade_open(upgrade_id):
		return ""
	var requires = GameConfig.gem_upgrades[upgrade_id].requires
	return Language.translate("Needs %s level %d") % [Language.translate(GameConfig.gem_upgrades[requires.upgrade].name), requires.level]


# --- Arbre de Prestige ---

# 🔹 Écrit l'effet d'un node de prestige : « Coins x2 », « +1 egg ».
static func get_effect_name(node: Dictionary) -> String:
	if not EFFECTS.has(node.effect):
		return HIDDEN_NAME
	var texts = EFFECTS[node.effect]
	var text = Language.translate(texts[0]) if texts.size() < 3 else Language.translate_plural(texts[0], texts[2], int(node.value))
	return text % _format_value(node)

# 🔹 Retourne l'explication d'un node de prestige, à montrer telle quelle : Godot la traduit.
static func get_effect_description(node: Dictionary) -> String:
	if node.effect == "kept_pets" and DataManager.bonuses.get("keeps_all_pets", false):
		return USELESS_KEPT_PETS
	if node.effect == "kept_pets" and DataManager.does_next_rebirth_keep_pets():
		return LAST_KEPT_PETS
	return EFFECTS[node.effect][1] if EFFECTS.has(node.effect) else ""

# 🔹 Écrit un cadeau des rebirths : « Offline earnings: 40% ».
static func get_gift_text(gift: Dictionary) -> String:
	if not GIFTS.has(gift.effect):
		return HIDDEN_NAME
	var text = Language.translate(GIFTS[gift.effect][0])
	return text % NumberFormat.format_gain(100.0 * gift.value if gift.effect == "offline" else gift.value) if "%s" in text else text

# 🔹 Écrit ce que l'arbre automatique fera d'un node. Vide s'il est éteint, ou si le node est déjà acheté.
static func get_auto_text(place: Vector2i) -> String:
	if not DataManager.is_tree_automatic() or DataManager.prestige_nodes.has(place):
		return ""
	if place.y == 0:
		return Language.translate(AUTO_GATE)
	if GameConfig.get_prestige_node(place.x, place.y).effect in DataManager.wanted_effects:
		return Language.translate(AUTO_WANTED)
	return Language.translate(AUTO_WAITING) % roundi(100.0 * GameConfig.prestige.wait_share)

# 🔹 Annonce les nodes que l'arbre automatique vient d'acheter.
static func get_auto_purchase_text(node_count: int) -> String:
	return Language.translate_plural("Auto Tree: %d node bought", "Auto Tree: %d nodes bought", node_count) % node_count

# 🔹 Écrit des points : « 1 point », « 10K points ».
static func format_points(points: int) -> String:
	return Language.translate_plural("%s point", "%s points", points) % NumberFormat.format_short(points)

# 🔹 Écrit la valeur d'un node, sans zéro inutile.
static func _format_value(node: Dictionary) -> String:
	if node.effect == "critical":
		return str(roundi(100.0 * node.value))
	return NumberFormat.format_gain(node.value)
