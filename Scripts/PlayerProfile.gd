# PlayerProfile.gd
extends ColorRect

# --- Signaux ---
signal index_requested(pseudo, index)

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const OtherPets = preload("res://Scripts/OtherPets.gd")
const PET_CELL_SCENE = preload("res://Scenes/IndexSlot.tscn")

# --- État ---
var _pseudo: String
var _index: Dictionary = {}


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons.
func _ready():
	%CloseProfileButton.pressed.connect(hide)
	%IndexButton.pressed.connect(func(): index_requested.emit(_pseudo, _index))


# --- Méthodes Publiques ---

# 🔹 Affiche le profil d'un joueur envoyé par le serveur, et prend le clavier s'il est libre (sans montrer de contour).
func open(profile: Dictionary, takes_keyboard: bool):
	_pseudo = profile.pseudo
	_index = {"pets": {}, "rewards": profile.index_rewards}
	for pet_name in profile.discoveries:
		for type_name in profile.discoveries[pet_name]:
			_index.pets.get_or_add(pet_name, {})[type_name] = true
	%ProfilePseudoLabel.text = _pseudo
	%OnlineLabel.visible = profile.online
	%ProfileTitleLabel.text = GameConfig.get_title_text(profile.title)
	%ProfileTitleLabel.visible = not %ProfileTitleLabel.text.is_empty()
	%PrivateLabel.visible = profile.private
	_show_stats(profile)
	_show_team(profile)
	show()
	if takes_keyboard:
		%CloseProfileButton.grab_focus(true)


# --- Méthodes Internes ---

# 🔹 Remplit les statistiques du profil.
func _show_stats(profile: Dictionary):
	%LuckLabel.text = "x%s" % NumberFormat.format_short(profile.luck) if profile.luck >= 1000.0 else "x%.2f" % profile.luck
	%ProfileCoinsLabel.text = NumberFormat.format_exact(profile.coins)
	%ProfileCoinsPerSecondLabel.text = "%s /s" % NumberFormat.format_short(profile.coins_per_second)
	%ProfileGemsLabel.text = NumberFormat.format_exact(profile.gems)
	%ProfileEggsLabel.text = NumberFormat.format_exact(profile.eggs_hatched)
	%ProfileTimeLabel.text = NumberFormat.format_hours(profile.time_played)
	%ProfileRarestLabel.text = "Aucun" if profile.rarest_pet == null else _get_pet_text(profile.rarest_pet)
	var finished_eggs = DataManager.get_finished_eggs(DataManager.get_all_types(), _index)
	%ProfileIndexLabel.text = "%.2f%%, œufs finis : %d / %d" % [
		DataManager.get_index_completion(_index), finished_eggs.done, finished_eggs.total
	]

# 🔹 Décrit un pet [espèce, type] : son nom et sa chance.
func _get_pet_text(pet: Array) -> String:
	var pet_data = {"base_name": pet[0], "type": GameConfig.get_type_by_name(pet[1])}
	return "%s, %s" % [OtherPets.get_label(pet[0], pet[1]), NumberFormat.format_chance(GameConfig.get_combined_chance(pet_data))]

# 🔹 Affiche les pets équipés.
func _show_team(profile: Dictionary):
	%TeamTitleLabel.text = "Équipe (%d / %d)" % [profile.team.size(), int(profile.team_size)]
	PetVisuals.clear_children(%TeamPets)
	for pet in profile.team:
		var cell = PET_CELL_SCENE.instantiate()
		%TeamPets.add_child(cell)
		cell.setup_other_player_pet(pet[0], pet[1])
