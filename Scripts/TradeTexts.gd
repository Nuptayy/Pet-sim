# TradeTexts.gd
# Textes des trades : ce que le serveur refuse (server/app/trade.py), et ce qui arrive au trade ou à une invitation.
extends RefCounted

# --- Constantes ---
const Language = preload("res://Scripts/Language.gd")
const DONE = "done"
const ERRORS = {
	"unknown_player": "This player doesn't exist.",
	"private_profile": "This player is in private mode.",
	"player_offline": "This player isn't in the game right now.",
	"player_busy": "This player is already trading.",
	"player_refused": "This player just declined: wait a bit.",
	"too_many_invites": "Too many invites in a row: wait a minute.",
	"invite_over": "This invite is no longer valid.",
	"trade_changed": "The offer just changed: check it before you confirm.",
	"pets_unavailable": "One of these pets is no longer available.",
	"inventory_full": "Not enough room in your inventory for this trade!"
}
const NOTICES = {
	DONE: "Trade with %s complete!",
	"left": "%s left the trade.",
	"lost": "%s lost their connection: the trade is cancelled.",
	"silent": "The connection with %s dropped: you both need to confirm again.",
	"your_pets_unavailable": "Nothing was traded with %s: one of your pets is no longer available.",
	"their_pets_unavailable": "Nothing was traded: one of %s's pets is no longer available.",
	"your_inventory_full": "Nothing was traded with %s: not enough room in your inventory.",
	"their_inventory_full": "Nothing was traded: not enough room in %s's inventory.",
	"refused": "%s doesn't want to trade right now.",
	"no_answer": "%s didn't answer.",
	"offline": "%s is no longer in the game.",
	"busy": "%s is already in another trade."
}
# L'échange est fait, ou une autre fenêtre du jeu a changé l'inventaire du joueur : celui qu'il a sous les yeux n'est plus le bon.
const INVENTORY_CHANGED = [DONE, "your_pets_unavailable", "your_inventory_full"]
const INVITE_SENT = "Invite sent to %s."
const INTERRUPTED = "The connection dropped: the trade is cancelled."
const DEFAULT_NOTICE = "The trade with %s is over."


# --- Méthodes Publiques ---

# 🔹 Retourne le texte d'un message du serveur {kind, pseudo}.
static func get_notice_text(notice: Dictionary) -> String:
	return Language.translate(NOTICES.get(notice.kind, DEFAULT_NOTICE)) % notice.pseudo

# 🔹 Retourne les secondes qui restent avant une heure de l'horloge du jeu, arrondies vers le haut.
static func get_seconds_left(ends_at_ms: int) -> int:
	return maxi(0, ceili((ends_at_ms - Time.get_ticks_msec()) / 1000.0))
