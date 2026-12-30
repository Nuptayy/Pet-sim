# TradeMenu.gd
# Le menu des trades : les joueurs connectés à qui en proposer un, et tous ceux que le joueur a faits.
extends "res://Scripts/OverlayMenu.gd"

# --- Constantes ---
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const TradeTexts = preload("res://Scripts/TradeTexts.gd")
const PLAYER_ROW_SCENE = preload("res://Scenes/PlayerRow.tscn")
const TRADE_ROW_SCENE = preload("res://Scenes/TradeRow.tscn")
const TAB_TITLES = ["Online players", "History"]
const HISTORY_TAB = 1
const REFRESH_INTERVAL = 5.0
const ERROR_TEXT = "Couldn't load this list, try again later."

# --- État ---
var _shown_players: Array = []
var _last_trade_id: int = 0
var _is_loading_history: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons, et rafraîchit la liste des joueurs tant que le menu est ouvert.
func _ready():
	for i in range(TAB_TITLES.size()):
		%Tabs.set_tab_title(i, TAB_TITLES[i])
	%CloseButton.pressed.connect(hide)
	%CancelInviteButton.pressed.connect(func(): Backend.leave_trade())
	%MoreButton.pressed.connect(_load_history)
	%Tabs.tab_changed.connect(func(_tab): _refresh())
	visibility_changed.connect(_on_visibility_changed)
	DataManager.trade_changed.connect(_update_invite)
	var timer = Timer.new()
	timer.wait_time = REFRESH_INTERVAL
	timer.autostart = true
	timer.timeout.connect(_load_players)
	add_child(timer)

# 🔹 Tient à jour le temps qui reste à l'autre joueur pour répondre.
func _process(_delta: float):
	if is_visible_in_tree() and not DataManager.sent_trade_invite.is_empty():
		_show_players_text()


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 À l'ouverture, recharge l'onglet affiché et prend le clavier (sans montrer de contour).
func _on_visibility_changed():
	if is_visible_in_tree():
		%CloseButton.grab_focus(true)
		_refresh()

# 🔹 Recharge l'onglet affiché. L'historique repart du trade le plus récent.
func _refresh():
	if not is_visible_in_tree():
		return
	if %Tabs.current_tab == HISTORY_TAB:
		_last_trade_id = 0
		_load_history()
	else:
		_load_players()

# 🔹 Une invitation est partie, ou a eu sa réponse : bloque ou libère les boutons.
func _update_invite():
	var has_sent = not DataManager.sent_trade_invite.is_empty()
	%CancelInviteButton.visible = has_sent
	for row in %PlayerList.get_children():
		row.get_node("InviteButton").disabled = has_sent
	_show_players_text()


# --- Joueurs Connectés ---

# 🔹 Demande la liste des joueurs connectés. Identique à celle affichée, elle ne refait pas les lignes sous la souris.
func _load_players():
	if not is_visible_in_tree() or %Tabs.current_tab == HISTORY_TAB:
		return
	var answer = await Backend.get_online_players()
	if not answer.ok:
		%PlayersLabel.text = ERROR_TEXT
		return
	var players = answer.players.filter(func(player): return not player.get("is_me", false))
	if players != _shown_players or %PlayerList.get_child_count() != players.size():
		_shown_players = players
		PetVisuals.clear_children(%PlayerList)
		for player in players:
			_add_player(player)
	_update_invite()

# 🔹 Ajoute la ligne d'un joueur, avec le bouton pour lui proposer un trade.
func _add_player(player: Dictionary):
	var line = HBoxContainer.new()
	%PlayerList.add_child(line)
	var row = PLAYER_ROW_SCENE.instantiate()
	line.add_child(row)
	row.setup(player)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.focus_mode = Control.FOCUS_NONE
	var button = Button.new()
	button.name = "InviteButton"
	button.text = "Invite to trade"
	button.pressed.connect(func(): Backend.invite_to_trade(player.pseudo))
	line.add_child(button)

# 🔹 Sous la liste : l'invitation qui attend sa réponse, ou pourquoi la liste est vide.
func _show_players_text():
	var invite = DataManager.sent_trade_invite
	if not invite.is_empty():
		%PlayersLabel.text = tr("%s has %d s left to answer your invite.") % [invite.pseudo, TradeTexts.get_seconds_left(invite.ends_at_ms)]
	elif _shown_players.is_empty():
		%PlayersLabel.text = "No other player is online right now."
	else:
		%PlayersLabel.text = "Players in private mode aren't listed."


# --- Historique ---

# 🔹 Demande la suite de l'historique, du plus récent au plus ancien, et l'ajoute sous ce qui est affiché.
func _load_history():
	if _is_loading_history:
		return
	_is_loading_history = true
	var before_id = _last_trade_id
	var answer = await Backend.get_trade_history(before_id)
	_is_loading_history = false
	if before_id != _last_trade_id:
		# L'historique est reparti du début entre-temps : cette page est la suite d'une liste qui n'est plus là.
		_load_history()
		return
	if not answer.ok:
		%HistoryLabel.text = ERROR_TEXT
		return
	if _last_trade_id == 0:
		PetVisuals.clear_children(%HistoryList)
	for trade in answer.trades:
		var row = TRADE_ROW_SCENE.instantiate()
		%HistoryList.add_child(row)
		row.setup(trade)
		_last_trade_id = int(trade.id)
	%MoreButton.visible = answer.has_more
	%HistoryLabel.text = "All your trades, newest first" if %HistoryList.get_child_count() > 0 else "You haven't made any trades yet."
