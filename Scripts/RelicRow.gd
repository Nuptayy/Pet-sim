# RelicRow.gd
extends PanelContainer

# --- Signaux ---
signal upgrade_requested(relic_id)

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const SlotBadges = preload("res://Scripts/SlotBadges.gd")
const UNKNOWN_ICON = preload("res://Assets/UI/unknown_pet.svg")
const ICON_PATH = "res://Assets/UI/relics/%s.svg"
const BONUS_NAMES = {"coins": "Coins", "gems": "Gems", "types": "types rares", "dust": "poussière"}
const NOT_CRAFTED_COLOR = Color(0.35, 0.35, 0.35)
const TOO_EXPENSIVE_COLOR = Color(1.0, 0.5, 0.45)

# --- État ---
var _relic_id: String


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte le bouton de la ligne.
func _ready():
	%UpgradeButton.pressed.connect(func(): upgrade_requested.emit(_relic_id))


# --- Méthodes Publiques ---

# 🔹 Associe la ligne à une relic. Une relic ajoutée au serveur après cette version du jeu n'a pas encore son icône.
func setup(relic_id: String):
	_relic_id = relic_id
	%DescriptionLabel.text = GameConfig.relics[relic_id].description
	var icon_path = ICON_PATH % relic_id
	%Icon.texture = load(icon_path) if ResourceLoader.exists(icon_path) else UNKNOWN_ICON

# 🔹 Met à jour le type, le niveau, le bonus et le prix du niveau suivant. is_waiting bloque le bouton.
func refresh(is_waiting: bool):
	var relic = GameConfig.relics[_relic_id]
	var max_level = GameConfig.get_relic_max_level(_relic_id)
	var level = mini(DataManager.get_relic_level(_relic_id), max_level)
	var type_name = GameConfig.get_relic_type(_relic_id, level)
	var type_color = GameConfig.get_type_color(type_name) if level > 0 else NOT_CRAFTED_COLOR
	%NameLabel.text = GameConfig.get_pet_label(relic.name, type_name)
	%NameLabel.add_theme_color_override("font_color", GameConfig.get_type_color(type_name))
	%LevelLabel.text = "Niveau %d / %d" % [level, max_level] if level > 0 else "Pas encore fabriquée"
	%Icon.self_modulate = Color.WHITE if level > 0 else NOT_CRAFTED_COLOR
	SlotBadges.set_frame(%Icon, type_color)
	%BonusLabel.text = "%s %s" % [NumberFormat.format_bonus(GameConfig.get_relic_bonus(_relic_id, level)), BONUS_NAMES.get(relic.bonus, "")]
	%NextBox.visible = level < max_level
	if level == max_level:
		%NextBonusLabel.text = "Niveau maximum"
		%UpgradeButton.text = "MAX"
		%UpgradeButton.disabled = true
		return
	_show_next_level(level, is_waiting)


# --- Méthodes Internes ---

# 🔹 Affiche le bonus et le prix du niveau suivant, et ce que le joueur a de cette poussière. Son type reste caché tant qu'il ne l'a pas découvert.
func _show_next_level(level: int, is_waiting: bool):
	var dust_type = GameConfig.get_relic_dust_type(_relic_id, level)
	var cost = GameConfig.get_relic_cost(_relic_id, level)
	var owned = DataManager.get_dust(dust_type)
	%NextBonusLabel.text = "Niveau suivant : %s" % NumberFormat.format_bonus(GameConfig.get_relic_bonus(_relic_id, level + 1))
	%CostLabel.text = "%s %s Dust" % [NumberFormat.format_exact(cost), DataManager.get_type_label(dust_type)]
	%CostLabel.add_theme_color_override("font_color", DataManager.get_type_label_color(dust_type))
	%OwnedLabel.text = "Tu en as %s" % NumberFormat.format_exact(owned)
	%OwnedLabel.add_theme_color_override("font_color", TOO_EXPENSIVE_COLOR if owned < cost else Color.WHITE)
	if level == 0:
		%UpgradeButton.text = "Fabriquer"
	elif dust_type != GameConfig.get_relic_type(_relic_id, level):
		%UpgradeButton.text = "Évoluer"
	else:
		%UpgradeButton.text = "Améliorer"
	%UpgradeButton.disabled = is_waiting or owned < cost
