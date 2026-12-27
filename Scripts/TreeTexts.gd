# TreeTexts.gd
# Icônes et textes des nodes du Gem Tree et de l'arbre de prestige, et des conforts donnés par les rebirths.
extends RefCounted

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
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

# Ce que comptent les améliorations qui ne donnent pas un pourcentage.
const UPGRADE_UNITS = {
	"hatch_max": "+%d œufs",
	"team_slots": "+%d places",
	"inventory_slots": "+%d places",
	"team_presets": "+%d équipes",
	"offline_time_limit": "+%d h"
}

# Nom et explication de chaque effet de l'arbre de prestige. « %s » : la valeur du node.
const EFFECTS = {
	"coins": ["Coins x%s", "Multiplie les Coins gagnés par ton équipe."],
	"gems": ["Gems x%s", "Multiplie les Gems gagnées par ton équipe."],
	"luck": ["Luck x%s", "Multiplie ta luck."],
	"secret_luck": ["Secrets x%s", "Multiplie la chance d'avoir un pet secret."],
	"types": ["Types rares x%s", "Multiplie la chance de chaque type rare."],
	"dust": ["Poussière x%s", "Multiplie toute la poussière gagnée."],
	"speed": ["Vitesse x%s", "Ouvre les œufs plus vite."],
	"offline": ["Hors ligne x%s", "Multiplie les gains quand le jeu est fermé."],
	"hatch_max": ["+%s œuf", "Ouvre un œuf de plus à la fois."],
	"kept_pets": ["Garde %s pet", "Garde tes meilleurs pets normaux à chaque prestige et à chaque rebirth."],
	"fusion": ["Fusion -%s pet", "Il faut un pet de moins pour une fusion."],
	"critical": ["Critique +%s%%", "Plus de chance qu'un œuf donne son pet en double."],
	"start_coins": ["Départ %s", "Chaque run commence avec ces Coins. Ton run actuel les reçoit aussi."]
}

const COMFORTS = {
	"auto_equip": ["Équipe automatique", "Équipe tes meilleurs pets en Coins après chaque ouverture."],
	"auto_fuse": ["Fusion automatique", "Fusionne tes pets après chaque ouverture, sauf les secrets et ceux que tu as verrouillés."],
	"auto_relics": ["Relics automatiques", "Améliore tes relics dès que tu as assez de poussière."],
	"auto_prestige": ["Prestige automatique", "Fait un prestige tout seul quand le jeu est ouvert, puis continue l'auto-hatch."]
}


# --- Icônes ---

# 🔹 Retourne l'icône d'une amélioration ou d'un effet. Un effet ajouté au serveur après cette version du jeu n'en a pas encore.
static func get_icon(id: String) -> Texture2D:
	return load(ICON_PATH % ICONS[id]) if ICONS.has(id) else UNKNOWN_ICON


# --- Gem Tree ---

# 🔹 Écrit le bonus d'une amélioration à un niveau : « +3 œufs », « +75% ». Vide si elle ne donne pas de nombre.
static func get_upgrade_bonus_text(upgrade_id: String, level: int) -> String:
	var bonus = GameConfig.get_upgrade_bonus(upgrade_id, level)
	if GameConfig.get_upgrade_bonus(upgrade_id, GameConfig.get_upgrade_max_level(upgrade_id)) == 0.0:
		return ""
	if UPGRADE_UNITS.has(upgrade_id):
		return UPGRADE_UNITS[upgrade_id] % int(bonus)
	return NumberFormat.format_bonus(bonus)

# 🔹 Écrit ce qui ouvre une amélioration : « Demande Hatch Max niveau 3 ». Vide si elle est déjà ouverte.
static func get_requirement_text(upgrade_id: String) -> String:
	if DataManager.is_upgrade_open(upgrade_id):
		return ""
	var requires = GameConfig.gem_upgrades[upgrade_id].requires
	return "Demande %s niveau %d" % [GameConfig.gem_upgrades[requires.upgrade].name, requires.level]


# --- Arbre de Prestige ---

# 🔹 Écrit l'effet d'un node de prestige : « Coins x2 », « +1 œuf ».
static func get_effect_name(node: Dictionary) -> String:
	if not EFFECTS.has(node.effect):
		return HIDDEN_NAME
	var text = EFFECTS[node.effect][0] % _format_value(node)
	return text if node.value <= 1.0 or node.effect not in ["hatch_max", "kept_pets", "fusion"] else text + "s"

# 🔹 Retourne l'explication d'un node de prestige.
static func get_effect_description(node: Dictionary) -> String:
	return EFFECTS[node.effect][1] if EFFECTS.has(node.effect) else ""

# 🔹 Écrit des points : « 1 point », « 10K points ».
static func format_points(points: int) -> String:
	return "%s point%s" % [NumberFormat.format_short(points), "s" if points > 1 else ""]

# 🔹 Écrit la valeur d'un node, sans zéro inutile.
static func _format_value(node: Dictionary) -> String:
	if node.effect == "critical":
		return str(roundi(100.0 * node.value))
	return NumberFormat.format_gain(node.value)
