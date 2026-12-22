# PityGauge.gd
extends HBoxContainer


# --- Méthodes Publiques ---

# 🔹 Affiche la jauge d'un pet rare : son remplissage, et par combien elle multiplie la chance de l'obtenir.
# Un pet jamais trouvé garde son nom caché, comme dans l'index.
func setup(pet_name: String, is_secret: bool, gauge: Dictionary):
	var is_known = DataManager.discovered_pets.has(pet_name)
	%NameLabel.text = pet_name if is_known else "??? (%s)" % GameConfig.get_pet_rarity(pet_name)
	if is_secret:
		%NameLabel.add_theme_color_override("font_color", GameConfig.get_secret_color())
	%FillBar.value = gauge.fill
	%ValueLabel.text = "%.1f%%  (chance x%.1f)" % [100.0 * gauge.fill, gauge.boost]
