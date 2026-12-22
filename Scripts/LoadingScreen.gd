# LoadingScreen.gd
extends Control

# --- Constantes ---
const OFFLINE_REWARDS_SCREEN = preload("res://Scenes/OfflineRewardsScreen.tscn")


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Montre une seule fois le résumé de l'absence payée par le serveur, puis lance le jeu.
func _ready():
	var summary = Backend.take_offline_summary()
	if summary.is_empty():
		_proceed_to_game()
		return
	_show_results_screen(summary)


# --- Méthodes Internes ---

# 🔹 Affiche l'écran des récompenses et attend que le joueur le ferme.
func _show_results_screen(summary: Dictionary):
	var screen = OFFLINE_REWARDS_SCREEN.instantiate()
	add_child(screen)
	screen.setup(summary)
	await screen.rewards_claimed
	Backend.mark_offline_summary_seen(summary)
	_proceed_to_game()

# 🔹 Lance la scène de jeu principale.
func _proceed_to_game():
	get_tree().change_scene_to_file("res://Scenes/Main.tscn")
