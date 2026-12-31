# StatsPage.gd
extends PanelContainer

# --- Signaux ---
signal back_pressed

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte le bouton retour, et met la page à jour à l'ouverture puis chaque seconde : le jeu continue derrière.
func _ready():
	%BackButton.pressed.connect(func(): back_pressed.emit())
	visibility_changed.connect(_refresh_if_visible)
	var timer = Timer.new()
	timer.autostart = true
	timer.timeout.connect(_refresh_if_visible)
	add_child(timer)


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Met à jour toutes les statistiques si la page est visible.
func _refresh_if_visible():
	if is_visible_in_tree():
		_update_all_stats()


# --- Méthodes Internes ---

# 🔹 Remplit tous les labels de la page avec l'état actuel du joueur.
func _update_all_stats():
	%TimePlayedLabel.text = NumberFormat.format_duration(DataManager.time_played)
	%EggsHatchedLabel.text = NumberFormat.format_exact(DataManager.eggs_hatched)
	%StreakLabel.text = NumberFormat.format_exact(DataManager.streak)
	%CurrentLuckLabel.text = NumberFormat.format_multiplier(DataManager.get_total_luck_boost()) + _get_setting_text(DataManager.luck_percent)
	%SecretLuckLabel.text = NumberFormat.format_multiplier(DataManager.get_secret_luck_boost())
	%TypeLuckLabel.text = NumberFormat.format_multiplier(DataManager.get_type_luck_boost()) + _get_setting_text(DataManager.type_luck_percent)
	%HatchSpeedLabel.text = NumberFormat.format_multiplier(DataManager.get_total_speed_boost())
	%CriticalChanceLabel.text = "%.1f%%" % (100.0 * DataManager.get_critical_chance())
	%TotalCoinsLabel.text = NumberFormat.format_compact(DataManager.total_coins_earned)
	%TotalGemsLabel.text = NumberFormat.format_compact(DataManager.total_gems_earned)
	%CoinsPerSecondLabel.text = "%s/s" % NumberFormat.format_gain(DataManager.get_coins_per_second())
	%GemsPerSecondLabel.text = "%s/s" % NumberFormat.format_gain(DataManager.get_gems_per_second())
	%DustBoostLabel.text = NumberFormat.format_multiplier(DataManager.get_dust_boost())
	%OfflineShareLabel.text = "%s%%" % NumberFormat.format_gain(100.0 * DataManager.get_offline_share())
	%PrestigesLabel.text = NumberFormat.format_exact(DataManager.prestiges)
	%RebirthsLabel.text = "%d / %d" % [DataManager.rebirths, GameConfig.rebirth.costs.size()]
	%IndexCompletionLabel.text = "%.2f%%" % DataManager.get_index_completion()
	var finished_eggs = DataManager.get_finished_eggs(DataManager.get_all_types())
	%FinishedEggsLabel.text = "%d / %d" % [finished_eggs.done, finished_eggs.total]
	%RarestPetLabel.text = _get_rarest_pet_text()
	%PlayerTitleLabel.text = "None" if DataManager.title.is_empty() else DataManager.get_title_text()

# 🔹 Rappelle, après une luck, la part que le joueur en utilise : « (réglée à 25%) ». Rien à 100 %, ou si le serveur n'a pas ce réglage.
func _get_setting_text(percent: int) -> String:
	return "  " + tr("(set to %d%%)") % percent if percent >= 0 and percent < 100 else ""

# 🔹 Retourne le texte décrivant le pet le plus rare jamais obtenu.
func _get_rarest_pet_text() -> String:
	var rarest_pet = DataManager.rarest_pet_ever_owned
	if rarest_pet.is_empty():
		return "None"
	var chance_text = NumberFormat.format_chance(GameConfig.get_combined_chance(rarest_pet))
	return "%s\n%s" % [GameConfig.get_pet_label(rarest_pet.base_name, rarest_pet.type.name), chance_text]
