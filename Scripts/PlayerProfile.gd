# PlayerProfile.gd
extends "res://Scripts/OverlayMenu.gd"

# --- Signaux ---
signal index_requested(pseudo, index)

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const OtherPets = preload("res://Scripts/OtherPets.gd")
const PET_CELL_SCENE = preload("res://Scenes/IndexSlot.tscn")
# L'équipe tient dans l'écran sur trois lignes au plus : au-delà de 15 pets, les lignes s'allongent.
const PETS_PER_ROW = 5
const MAX_TEAM_ROWS = 3

# --- État ---
var _pseudo: String
var _index: Dictionary = {}
var _shown_team: Array = []


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons.
func _ready():
	%CloseProfileButton.pressed.connect(hide)
	%IndexButton.pressed.connect(func(): index_requested.emit(_pseudo, _index))
	%TradeButton.pressed.connect(func(): Backend.invite_to_trade(_pseudo))
	DataManager.trade_changed.connect(_update_trade_button)


# --- Méthodes Publiques ---

# 🔹 Affiche le profil d'un joueur envoyé par le serveur, et prend le clavier (sans montrer de contour).
func open(profile: Dictionary):
	_pseudo = profile.pseudo
	%ProfilePseudoLabel.text = _pseudo
	PetVisuals.clear_children(%TeamPets)
	update(profile)
	show()
	%CloseProfileButton.grab_focus(true)

# 🔹 Retourne le pseudo du joueur montré.
func get_pseudo() -> String:
	return _pseudo

# 🔹 Montre les chiffres reçus du serveur, sans rien prendre au clavier : le profil est peut-être déjà ouvert.
func update(profile: Dictionary):
	_index = {"pets": {}, "rewards": profile.index_rewards}
	for pet_name in profile.discoveries:
		for type_name in profile.discoveries[pet_name]:
			_index.pets.get_or_add(pet_name, {})[type_name] = true
	%OnlineLabel.visible = profile.online
	%ProfileTitleLabel.text = GameConfig.get_title_text(profile.title)
	%ProfileTitleLabel.visible = not %ProfileTitleLabel.text.is_empty()
	%PrivateLabel.visible = profile.private
	%TradeButton.visible = profile.online and not profile.get("is_me", true) and DataManager.live_version > 0
	_update_trade_button()
	_show_stats(profile)
	_show_team(profile)


# --- Méthodes Internes ---

# 🔹 Une seule invitation à la fois : le bouton attend la réponse à celle qui est partie, comme dans le menu des trades.
func _update_trade_button():
	%TradeButton.disabled = not DataManager.sent_trade_invite.is_empty()

# 🔹 Remplit les statistiques du profil.
func _show_stats(profile: Dictionary):
	%LuckLabel.text = NumberFormat.format_multiplier(profile.luck)
	%ProfileCoinsLabel.text = NumberFormat.format_exact(profile.coins)
	%ProfileCoinsPerSecondLabel.text = "%s /s" % NumberFormat.format_short(profile.coins_per_second)
	%ProfileGemsLabel.text = NumberFormat.format_exact(profile.gems)
	%ProfileEggsLabel.text = NumberFormat.format_exact(profile.eggs_hatched)
	%ProfileTimeLabel.text = NumberFormat.format_hours(profile.time_played)
	%ProfileRarestLabel.text = "None" if profile.rarest_pet == null else _get_pet_text(profile.rarest_pet)
	var finished_eggs = DataManager.get_finished_eggs(DataManager.get_all_types(), _index)
	%ProfileIndexLabel.text = tr("%.2f%%, finished eggs: %d / %d") % [
		DataManager.get_index_completion(_index), finished_eggs.done, finished_eggs.total
	]

# 🔹 Décrit un pet [espèce, type] : son nom et sa chance.
func _get_pet_text(pet: Array) -> String:
	var pet_data = {"base_name": pet[0], "type": GameConfig.get_type_by_name(pet[1])}
	return "%s, %s" % [OtherPets.get_label(pet[0], pet[1]), NumberFormat.format_chance(GameConfig.get_combined_chance(pet_data))]

# 🔹 Affiche les pets équipés. La même équipe ne refait pas les cases sous la souris.
func _show_team(profile: Dictionary):
	%TeamTitleLabel.text = tr("Team (%d / %d)") % [profile.team.size(), int(profile.team_size)]
	if profile.team == _shown_team and %TeamPets.get_child_count() == _shown_team.size():
		return
	_shown_team = profile.team
	PetVisuals.clear_children(%TeamPets)
	var cell_width = 0.0
	for pet in profile.team:
		var cell = PET_CELL_SCENE.instantiate()
		%TeamPets.add_child(cell)
		cell.setup_other_player_pet(pet)
		cell_width = maxf(cell_width, cell.get_combined_minimum_size().x)
	var pets_per_row = maxi(PETS_PER_ROW, ceili(profile.team.size() / float(MAX_TEAM_ROWS)))
	%TeamPets.custom_minimum_size.x = pets_per_row * (cell_width + %TeamPets.get_theme_constant("h_separation"))
