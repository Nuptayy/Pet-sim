# MasteryTier.gd
# Un palier de la maîtrise d'un œuf : son bonus, et la barre à remplir pour l'avoir. Mêmes couleurs que les nodes des arbres : vert, il
# est à prendre ; doré, le joueur l'a.
extends VBoxContainer

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const Language = preload("res://Scripts/Language.gd")
const TreeNode = preload("res://Scripts/TreeNode.gd")
const BONUS_NAMES = {"coins": "Coins", "gems": "Gems", "prestige_points": "Prestige Points", "secret_luck": "Secret Luck"}
const LATER_COLOR = Color(1.0, 1.0, 1.0, 0.5)


# --- Méthodes Publiques ---

# 🔹 Écrit un bonus de la maîtrise : « +7% Coins ».
static func format_bonus(effect: String, value: float) -> String:
	return "%s %s" % [NumberFormat.format_bonus(value), Language.translate(BONUS_NAMES.get(effect, ""))]

# 🔹 Montre un palier {eggs, effect, value}. is_next : c'est le prochain à atteindre, et sa barre avance avec les œufs ouverts. Ceux
# d'après restent pâles.
func show_tier(tier: Dictionary, opened: int, is_claimed: bool, is_reached: bool, is_next: bool):
	var goal_text = NumberFormat.format_short(tier.eggs)
	var color = Color.WHITE
	if is_claimed:
		color = TreeNode.BORDERS[TreeNode.State.DONE]
	elif is_reached:
		color = TreeNode.BORDERS[TreeNode.State.AFFORDABLE]
	%BonusLabel.text = format_bonus(tier.effect, tier.value)
	%BonusLabel.add_theme_color_override("font_color", color)
	%ProgressBar.self_modulate = color
	%ProgressBar.value = opened / float(tier.eggs) if is_reached or is_next else 0.0
	%GoalLabel.text = "%s / %s" % [NumberFormat.format_exact(opened), goal_text] if is_next else tr("%s eggs") % goal_text
	%Check.visible = is_claimed
	modulate = Color.WHITE if is_reached or is_next else LATER_COLOR
