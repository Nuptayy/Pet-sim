# AchievementRow.gd
extends PanelContainer

# --- Signaux ---
signal claim_requested(achievement_id)

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const FINISHED_COLOR = Color(1.0, 1.0, 1.0, 0.55)
const HIDDEN_TITLE = "???"

# --- État ---
var _achievement_id: String


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte le bouton de la ligne.
func _ready():
	%ClaimButton.pressed.connect(func(): claim_requested.emit(_achievement_id))


# --- Méthodes Publiques ---

# 🔹 Associe la ligne à un succès.
func setup(achievement_id: String):
	_achievement_id = achievement_id
	%NameLabel.text = GameConfig.achievements[achievement_id].name

# 🔹 Montre les récompenses qui attendent, sinon le palier en cours, sinon le dernier. is_waiting bloque le bouton.
func refresh(is_waiting: bool):
	var tiers = GameConfig.achievements[_achievement_id].tiers
	var claimed = mini(DataManager.get_claimed_tiers(_achievement_id), tiers.size())
	var ready_count = DataManager.ready_tiers.get(_achievement_id, 0) - claimed
	var is_ready = ready_count > 0
	var is_finished = claimed == tiers.size()
	var shown_tiers = tiers.slice(claimed, claimed + maxi(ready_count, 1)) if not is_finished else tiers.slice(-1)
	%TierLabel.visible = tiers.size() > 1
	%TierLabel.text = tr("Tiers: %d / %d") % [claimed, tiers.size()]
	_show_goal(shown_tiers.back().goal, is_ready or is_finished)
	%RewardLabel.text = _get_reward_text(shown_tiers)
	if shown_tiers.size() == 1:
		%TitleLabel.text = tr("Title: %s") % (HIDDEN_TITLE if _is_type_hidden() else shown_tiers[0].title)
	else:
		%TitleLabel.text = tr("%d titles") % shown_tiers.size()
	%ClaimButton.text = "Claimed" if is_finished else "Claim"
	%ClaimButton.disabled = is_waiting or not is_ready
	modulate = FINISHED_COLOR if is_finished else Color.WHITE


# --- Méthodes Internes ---

# 🔹 Écrit l'objectif d'un palier, et remplit sa barre. Un palier atteint reste plein, même si la statistique redescend.
func _show_goal(goal: int, is_reached: bool):
	var achievement = GameConfig.achievements[_achievement_id]
	var goal_text = _format_value(goal)
	var value = goal if is_reached else minf(DataManager.get_achievement_value(_achievement_id), goal)
	%DescriptionLabel.text = tr(achievement.description).replace(GameConfig.GOAL_MARK, goal_text)
	if _is_type_hidden():
		%DescriptionLabel.text = %DescriptionLabel.text.replace(achievement.type_name, DataManager.HIDDEN_TYPE_NAME)
	%ProgressBar.value = value / float(goal)
	%ProgressLabel.text = "%s / %s" % [_format_value(value), goal_text]

# 🔹 Indique si ce succès parle d'un type que le joueur n'a pas encore découvert : son nom et son titre restent cachés.
func _is_type_hidden() -> bool:
	var type_name = GameConfig.achievements[_achievement_id].type_name
	return not type_name.is_empty() and DataManager.get_type_label(type_name) == DataManager.HIDDEN_TYPE_NAME

# 🔹 Écrit une valeur de la statistique suivie : une durée en heures, sinon un nombre court.
func _format_value(value: float) -> String:
	if GameConfig.achievements[_achievement_id].stat == "time_played":
		return NumberFormat.format_hours(value)
	return NumberFormat.format_short(value)

# 🔹 Additionne les récompenses de plusieurs paliers dans un texte.
func _get_reward_text(tiers: Array) -> String:
	var gems = 0
	var luck = 0.0
	for tier in tiers:
		gems += tier.gems
		luck += tier.permanent_luck
	return NumberFormat.format_reward(gems, luck)
