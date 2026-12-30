# HatchingInfo.gd
# Ce qui s'affiche dans un coin pendant une ouverture : la série en cours (Streak), et l'annonce d'une ouverture chanceuse (Lucky Eggs).
extends Control

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const LUCKY_TEXT = "LUCKY EGGS!\nLuck x%s"
const STREAK_TEXT = "Streak: %s eggs\n%s luck"
const FULL_STREAK_TEXT = "Streak: %s eggs\n%s luck (max)"


# --- Méthodes Publiques ---

# 🔹 Met à jour l'affichage pour l'ouverture qui commence. Sans le node Streak, la série reste cachée.
func show_opening(is_lucky: bool):
	%LuckyLabel.visible = is_lucky
	%LuckyLabel.text = tr(LUCKY_TEXT) % NumberFormat.format_gain(GameConfig.lucky_luck)
	%StreakBox.visible = DataManager.get_upgrade_level("streak") > 0
	var text = FULL_STREAK_TEXT if DataManager.streak >= GameConfig.streak_full_eggs else STREAK_TEXT
	%StreakLabel.text = tr(text) % [NumberFormat.format_exact(DataManager.streak), NumberFormat.format_bonus(DataManager.get_streak_bonus())]
