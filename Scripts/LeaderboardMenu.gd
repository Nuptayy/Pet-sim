# LeaderboardMenu.gd
extends "res://Scripts/OverlayMenu.gd"

# --- Signaux ---
signal index_requested(pseudo, index)

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const OtherPets = preload("res://Scripts/OtherPets.gd")
const ROW_SCENE = preload("res://Scenes/PlayerRow.tscn")
const ONLINE_LIST = "online"
const ONLINE_DESCRIPTION = "Players who have the game open right now"
# Le serveur recalcule ses classements au plus toutes les 30 secondes. La liste des connectés suit les arrivées et les départs, et
# un profil ouvert suit le même rythme.
const REFRESH_INTERVAL = 30.0
const ONLINE_REFRESH_INTERVAL = 5.0
# Plus court qu'une seconde : le compte à rebours n'en saute aucune.
const COUNTDOWN_INTERVAL = 0.25
const PROFILE_ERRORS = {
	"unknown_player": "No player has this username.",
	"private_profile": "This player is in private mode."
}
const PROFILE_ERROR = "Couldn't open this profile, try again later."

# --- État ---
var _shown_list: String = ""
var _shown_answer: Dictionary = {}
var _is_opening_profile: bool = false
var _is_refreshing_profile: bool = false
# Le profil ouvert a pris le tour de la liste : elle se recharge dès qu'il se ferme.
var _is_list_late: bool = false
var _refresh_timer: Timer
# Heure de la remise à zéro du classement ouvert, sur l'horloge du jeu ; 0 : il n'est jamais remis à zéro.
var _resets_at_ms: int = 0


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Crée un bouton par classement, plus celui des joueurs connectés, et rafraîchit la liste ouverte.
func _ready():
	%CloseButton.pressed.connect(hide)
	%SearchButton.pressed.connect(_search)
	%SearchEdit.text_submitted.connect(func(_text): _search())
	%MyProfileButton.pressed.connect(_open_my_profile)
	%PlayerProfile.index_requested.connect(func(pseudo, index): index_requested.emit(pseudo, index))
	%PlayerProfile.visibility_changed.connect(_on_profile_toggled)
	var group = ButtonGroup.new()
	for leaderboard_id in GameConfig.leaderboards:
		_add_list_button(group, leaderboard_id, GameConfig.leaderboards[leaderboard_id].name)
	%ListButtons.add_child(HSeparator.new())
	_add_list_button(group, ONLINE_LIST, "Online players")
	visibility_changed.connect(_on_visibility_changed)
	_refresh_timer = Timer.new()
	_refresh_timer.timeout.connect(_refresh)
	add_child(_refresh_timer)
	var countdown_timer = Timer.new()
	countdown_timer.wait_time = COUNTDOWN_INTERVAL
	countdown_timer.autostart = true
	countdown_timer.timeout.connect(_update_countdown)
	add_child(countdown_timer)


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 À l'ouverture, montre le premier classement ou celui déjà choisi, et prend le clavier (sans montrer de contour).
func _on_visibility_changed():
	if not is_visible_in_tree():
		%PlayerProfile.hide()
		return
	%CloseButton.grab_focus(true)
	if _shown_list.is_empty():
		%ListButtons.get_child(0).button_pressed = true
	else:
		_refresh()

# 🔹 Change de liste.
func _on_list_chosen(is_pressed: bool, list_id: String):
	if not is_pressed:
		return
	_shown_list = list_id
	_start_refresh_timer()
	_clear_list()
	%DescriptionLabel.text = ONLINE_DESCRIPTION if list_id == ONLINE_LIST else GameConfig.leaderboards[list_id].description
	%StatusLabel.text = "One moment..."
	_refresh()

# 🔹 Un profil s'est ouvert par-dessus la liste, ou s'est fermé : il se rafraîchit à sa place, et elle se recharge à son retour si elle
# a attendu. Sinon, regarder vite beaucoup de profils redemanderait la liste à chaque fois, et le serveur finirait par refuser.
func _on_profile_toggled():
	_start_refresh_timer()
	if _is_list_late:
		_refresh()


# --- Listes ---

# 🔹 Ajoute le bouton d'une liste.
func _add_list_button(group: ButtonGroup, list_id: String, text: String):
	var button = Button.new()
	button.text = text
	button.toggle_mode = true
	button.button_group = group
	button.toggled.connect(_on_list_chosen.bind(list_id))
	%ListButtons.add_child(button)

# 🔹 Attend le prochain rafraîchissement, au rythme de ce qui est devant : un profil, ou la liste ouverte.
func _start_refresh_timer():
	_refresh_timer.start(ONLINE_REFRESH_INTERVAL if %PlayerProfile.visible or _shown_list == ONLINE_LIST else REFRESH_INTERVAL)

# 🔹 Demande la liste ouverte au serveur, si le menu est visible, ou le profil ouvert devant elle. Une réponse arrivée après un
# changement de liste est ignorée, et une réponse identique ne refait pas les lignes sous la souris du joueur.
func _refresh():
	if not is_visible_in_tree():
		return
	_is_list_late = %PlayerProfile.visible
	if _is_list_late:
		_refresh_profile()
		return
	var list_id = _shown_list
	var answer = await _request_list(list_id)
	if list_id != _shown_list:
		return
	if not answer.ok:
		%StatusLabel.text = "Couldn't load this list, try again later."
		_shown_answer = {}
		return
	if answer == _shown_answer:
		return
	_clear_list()
	_shown_answer = answer
	if list_id == ONLINE_LIST:
		_show_online_players(answer)
	else:
		_show_leaderboard(list_id, answer)

# 🔹 Vide la liste, la ligne du joueur sous la liste et le compte à rebours.
func _clear_list():
	PetVisuals.clear_children(%RowList)
	PetVisuals.clear_children(%MyRow)
	_shown_answer = {}
	_resets_at_ms = 0
	_update_countdown()

# 🔹 Envoie la demande qui correspond à une liste.
func _request_list(list_id: String) -> Dictionary:
	if list_id == ONLINE_LIST:
		return await Backend.get_online_players()
	return await Backend.get_leaderboard(list_id)

# 🔹 Affiche les premiers d'un classement. Le joueur a sa ligne encadrée dans la liste, ou en dessous s'il n'est pas parmi eux.
func _show_leaderboard(leaderboard_id: String, answer: Dictionary):
	for entry in answer.entries:
		_add_score_row(%RowList, leaderboard_id, entry, answer.me != null and answer.me.rank == entry.rank, true)
	if answer.get("resets_in") != null:
		_resets_at_ms = Time.get_ticks_msec() + int(answer.resets_in * 1000.0)
		_update_countdown()
	if answer.me == null:
		%StatusLabel.text = "You're not on this leaderboard yet."
		return
	var rank = int(answer.me.rank)
	if rank <= answer.entries.size():
		%StatusLabel.text = tr("Your rank: #%d of %s") % [rank, NumberFormat.format_exact(answer.players)]
		return
	_add_score_row(%MyRow, leaderboard_id, answer.me, true, false)
	%StatusLabel.text = tr("Ranked players: %s") % NumberFormat.format_exact(answer.players)

# 🔹 Ajoute la ligne d'un joueur classé. is_listed : il est parmi les premiers, sa place exacte se montre.
func _add_score_row(parent: Node, leaderboard_id: String, entry: Dictionary, is_me: bool, is_listed: bool):
	var row = _add_row(parent, entry, is_me)
	row.show_score(int(entry.rank), _format_value(leaderboard_id, entry.value), is_listed)
	if leaderboard_id == "rarest_pet":
		row.show_pet(entry.value[0], entry.value[1])

# 🔹 Affiche le temps qui reste avant la remise à zéro du classement ouvert, et le recharge à ce moment-là.
func _update_countdown():
	%CountdownLabel.visible = _resets_at_ms > 0
	if _resets_at_ms == 0:
		return
	var seconds_left = maxi(0, ceili((_resets_at_ms - Time.get_ticks_msec()) / 1000.0))
	%CountdownLabel.text = tr("Resets in %s") % NumberFormat.format_countdown(seconds_left)
	if seconds_left == 0:
		_resets_at_ms = 0
		_refresh()

# 🔹 Affiche les joueurs connectés. Ceux en mode privé sont seulement comptés.
func _show_online_players(answer: Dictionary):
	for player in answer.players:
		_add_row(%RowList, player, false)
	%StatusLabel.text = tr("Online players: %d") % int(answer.total)
	if answer.private > 0:
		%StatusLabel.text += "   " + tr("(%d in private mode)") % int(answer.private)

# 🔹 Ajoute la ligne d'un joueur : un clic ouvre son profil.
func _add_row(parent: Node, player: Dictionary, is_me: bool) -> Button:
	var row = ROW_SCENE.instantiate()
	parent.add_child(row)
	row.setup(player, is_me)
	row.pressed.connect(_open_profile.bind(player.pseudo))
	return row

# 🔹 Écrit le résultat d'un joueur dans un classement.
func _format_value(leaderboard_id: String, value) -> String:
	match leaderboard_id:
		"rarest_pet":
			var pet_data = {"base_name": value[0], "type": GameConfig.get_type_by_name(value[1])}
			var chance_text = NumberFormat.format_chance(GameConfig.get_combined_chance(pet_data))
			return "%s, %s" % [OtherPets.get_label(value[0], value[1]), chance_text]
		"time_played":
			return NumberFormat.format_hours(value)
		"coins_per_second":
			return "%s /s" % NumberFormat.format_short(value)
	return NumberFormat.format_exact(value)


# --- Profils ---

# 🔹 Ouvre le profil du joueur dont le pseudo est écrit dans la recherche.
func _search():
	var pseudo = %SearchEdit.text.strip_edges()
	if not pseudo.is_empty():
		_open_profile(pseudo)

# 🔹 Ouvre le profil du joueur, tel que les autres le voient.
func _open_my_profile():
	var account = await Backend.get_account()
	if account.ok:
		_open_profile(account.pseudo)

# 🔹 Demande un profil au serveur et l'affiche, ou explique pourquoi il ne s'ouvre pas.
func _open_profile(pseudo: String):
	if _is_opening_profile:
		return
	_is_opening_profile = true
	var answer = await Backend.get_player_profile(pseudo)
	_is_opening_profile = false
	if not is_visible_in_tree():
		return
	if answer.ok:
		%PlayerProfile.open(answer.profile)
	else:
		DataManager.notify(tr(PROFILE_ERRORS.get(answer.error, PROFILE_ERROR)))

# 🔹 Met à jour le profil ouvert. S'il ne peut plus se montrer (mode privé, compte supprimé), le ferme et dit pourquoi ; après une
# simple panne, garde les derniers chiffres reçus. Une seule demande à la fois, même si le serveur ne répond plus.
func _refresh_profile():
	if _is_refreshing_profile:
		return
	_is_refreshing_profile = true
	var pseudo = %PlayerProfile.get_pseudo()
	var answer = await Backend.get_player_profile(pseudo)
	_is_refreshing_profile = false
	if not %PlayerProfile.is_visible_in_tree() or %PlayerProfile.get_pseudo() != pseudo:
		return
	if answer.ok:
		%PlayerProfile.update(answer.profile)
	elif PROFILE_ERRORS.has(answer.error):
		%PlayerProfile.hide()
		DataManager.notify(tr(PROFILE_ERRORS[answer.error]))
