# TradeRow.gd
# Un trade terminé, dans l'historique : avec qui, quand, ce que le joueur a donné et ce qu'il a reçu.
extends PanelContainer

# --- Constantes ---
const TradePets = preload("res://Scripts/TradePets.gd")
const SecretCopy = preload("res://Scripts/SecretCopy.gd")
const SLOT_SIZE = 84.0


# --- Méthodes Publiques ---

# 🔹 Montre un trade envoyé par le serveur {at, partner, given, received}.
func setup(trade: Dictionary):
	%TitleLabel.text = tr("With %s, %s") % [SecretCopy.get_player_text(trade.partner), SecretCopy.get_date_text(int(trade.at))]
	_show_pets(trade.given, tr("You gave"), %GivenLabel, %GivenPets)
	_show_pets(trade.received, tr("You got"), %ReceivedLabel, %ReceivedPets)


# --- Méthodes Internes ---

# 🔹 Montre les pets passés d'un côté à l'autre.
func _show_pets(rows: Array, title: String, label: Label, parent: Control):
	var groups = TradePets.read_rows(rows)
	label.text = tr("%s: nothing") % title if groups.is_empty() else "%s (%d)" % [title, TradePets.count_pets(groups)]
	for group in groups:
		TradePets.add_slot(parent, group, SLOT_SIZE)
