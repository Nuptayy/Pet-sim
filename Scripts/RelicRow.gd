# RelicRow.gd
extends PanelContainer

# --- Signaux ---
signal upgrade_requested(relic_id, to_max)
signal auto_toggled(relic_id, is_wanted)

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const SlotBadges = preload("res://Scripts/SlotBadges.gd")
const UNKNOWN_ICON = preload("res://Assets/UI/unknown_pet.svg")
const ICON_PATH = "res://Assets/UI/relics/%s.svg"
const BONUS_NAMES = {"coins": "Coins", "gems": "Gems", "luck": "Luck", "types": "Type Luck", "secret_luck": "Secret Luck", "dust": "Dust"}
const NOT_CRAFTED_COLOR = Color(0.35, 0.35, 0.35)
const TOO_EXPENSIVE_COLOR = Color(1.0, 0.5, 0.45)
const AUTO_TOOLTIP = "Ticked: Auto Relics upgrades it after each hatch, if you have enough dust.\nUnticked: only you can upgrade it."
const ENDLESS_AUTO_TOOLTIP = "Ticked: Auto Relics upgrades it after each hatch, with the dust your other ticked relics no longer need.\nUnticked: only you can upgrade it."

# --- État ---
var _relic_id: String


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons et la case de la ligne.
func _ready():
	%UpgradeButton.pressed.connect(func(): upgrade_requested.emit(_relic_id, false))
	%MaxButton.pressed.connect(func(): upgrade_requested.emit(_relic_id, true))
	%AutoCheckBox.toggled.connect(func(is_on): auto_toggled.emit(_relic_id, is_on))


# --- Méthodes Publiques ---

# 🔹 Associe la ligne à une relic. Une relic ajoutée au serveur après cette version du jeu n'a pas encore son icône.
func setup(relic_id: String):
	_relic_id = relic_id
	%DescriptionLabel.text = GameConfig.relics[relic_id].description
	var icon_path = ICON_PATH % relic_id
	%Icon.texture = load(icon_path) if ResourceLoader.exists(icon_path) else UNKNOWN_ICON
	%AutoCheckBox.tooltip_text = ENDLESS_AUTO_TOOLTIP if GameConfig.is_relic_endless(relic_id) else AUTO_TOOLTIP

# 🔹 Met à jour le type, le niveau, le bonus et le prix du niveau suivant. is_waiting bloque les boutons.
func refresh(is_waiting: bool):
	var relic = GameConfig.relics[_relic_id]
	var level = DataManager.get_relic_level(_relic_id)
	var type_name = GameConfig.get_relic_type(_relic_id, level)
	if GameConfig.is_relic_endless(_relic_id):
		# La couleur de sa poussière, que le joueur n'a peut-être pas encore découverte.
		%NameLabel.text = relic.name
		%NameLabel.add_theme_color_override("font_color", DataManager.get_type_label_color(type_name))
	else:
		%NameLabel.text = GameConfig.get_pet_label(relic.name, type_name)
		%NameLabel.add_theme_color_override("font_color", GameConfig.get_type_color(type_name))
	%LevelLabel.text = _get_level_text(level)
	%Icon.self_modulate = Color.WHITE if level > 0 else NOT_CRAFTED_COLOR
	SlotBadges.set_frame(%Icon, GameConfig.get_type_color(type_name) if level > 0 else NOT_CRAFTED_COLOR)
	%BonusLabel.text = "%s %s" % [NumberFormat.format_bonus(GameConfig.get_relic_bonus(_relic_id, level)), tr(BONUS_NAMES.get(relic.bonus, ""))]
	var is_maxed = GameConfig.is_relic_maxed(_relic_id, level)
	%NextBox.visible = not is_maxed
	%MaxButton.visible = not is_maxed
	_show_auto_box(is_maxed, is_waiting)
	if is_maxed:
		%NextBonusLabel.text = "Max level"
		%UpgradeButton.text = "MAX"
		%UpgradeButton.disabled = true
		return
	_show_next_level(level, is_waiting)


# --- Méthodes Internes ---

# 🔹 Écrit le niveau d'une relic, sur son maximum si elle en a un.
func _get_level_text(level: int) -> String:
	if level == 0:
		return tr("Not crafted yet")
	if GameConfig.is_relic_endless(_relic_id):
		return tr("Level %d") % level
	var max_level = GameConfig.get_relic_max_level(_relic_id)
	return tr("Level %d / %d") % [mini(level, max_level), max_level]

# 🔹 Montre la case « Auto », si les relics s'achètent toutes seules. Au niveau maximum, il n'en reste que la place : les colonnes ne
# bougent pas. En attendant le serveur, elle garde ce que le joueur vient de choisir.
func _show_auto_box(is_maxed: bool, is_waiting: bool):
	%AutoBox.visible = DataManager.can_choose_relics()
	%AutoCheckBox.visible = not is_maxed
	%AutoCheckBox.disabled = is_waiting
	if %AutoBox.visible and not is_waiting:
		%AutoCheckBox.set_pressed_no_signal(_relic_id in DataManager.wanted_relics)

# 🔹 Affiche le bonus et le prix du niveau suivant, et ce que le joueur a de cette poussière. Son type reste caché tant qu'il ne l'a pas découvert.
func _show_next_level(level: int, is_waiting: bool):
	var dust_type = GameConfig.get_relic_dust_type(_relic_id, level)
	var cost = GameConfig.get_relic_cost(_relic_id, level)
	var owned = DataManager.get_dust(dust_type)
	%NextBonusLabel.text = tr("Next level: %s") % NumberFormat.format_bonus(GameConfig.get_relic_bonus(_relic_id, level + 1))
	%CostLabel.text = "%s %s Dust" % [NumberFormat.format_exact(cost), DataManager.get_type_label(dust_type)]
	%CostLabel.add_theme_color_override("font_color", DataManager.get_type_label_color(dust_type))
	%OwnedLabel.text = tr("You have %s") % NumberFormat.format_exact(owned)
	%OwnedLabel.add_theme_color_override("font_color", TOO_EXPENSIVE_COLOR if owned < cost else Color.WHITE)
	if level == 0:
		%UpgradeButton.text = "Craft"
	elif dust_type != GameConfig.get_relic_type(_relic_id, level):
		%UpgradeButton.text = "Evolve"
	else:
		%UpgradeButton.text = "Upgrade"
	%UpgradeButton.disabled = is_waiting or owned < cost
	var affordable_levels = DataManager.count_affordable_levels(_relic_id)
	%MaxButton.text = "Max (+%d)" % affordable_levels if affordable_levels > 0 else "Max"
	%MaxButton.disabled = is_waiting or affordable_levels == 0
