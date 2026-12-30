# TradeInvite.gd
# L'invitation d'un autre joueur, dans un coin de l'écran : elle ne gêne pas ce que fait le joueur, et disparaît toute seule.
extends PanelContainer

# --- Constantes ---
const TradeTexts = preload("res://Scripts/TradeTexts.gd")


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons et suit les invitations.
func _ready():
	%AcceptButton.pressed.connect(_answer.bind(true))
	%RefuseButton.pressed.connect(_answer.bind(false))
	DataManager.trade_changed.connect(_refresh)
	_refresh()

# 🔹 Tient à jour le temps qui reste pour répondre.
func _process(_delta: float):
	if visible:
		%RefuseButton.text = tr("Decline (%d)") % TradeTexts.get_seconds_left(DataManager.trade_invites[0].ends_at_ms)


# --- Méthodes Internes ---

# 🔹 Montre la première invitation, s'il y en a une.
func _refresh():
	visible = not DataManager.trade_invites.is_empty()
	if not visible:
		return
	%InviteLabel.text = tr("%s wants to trade with you") % DataManager.trade_invites[0].pseudo
	var others = DataManager.trade_invites.size() - 1
	if others > 0:
		%InviteLabel.text += "\n" + tr("(%d more after this one)") % others

# 🔹 Répond à l'invitation affichée. Ses boutons attendent la réponse du serveur : un double-clic répondrait aussi à la suivante.
func _answer(is_accepted: bool):
	%AcceptButton.disabled = true
	%RefuseButton.disabled = true
	await Backend.answer_trade_invite(DataManager.trade_invites[0].pseudo, is_accepted)
	%AcceptButton.disabled = false
	%RefuseButton.disabled = false
