# AccountMessages.gd
extends RefCounted

# --- Constantes ---
const Language = preload("res://Scripts/Language.gd")
const MESSAGES = {
	"invalid_credentials": "Wrong username or password.",
	"wrong_password": "Wrong password.",
	"account_blocked": "This account is blocked.",
	"invalid_refresh_token": "Your session has expired, log in again.",
	"invalid_pseudo": "Invalid username: 3 to 20 characters, letters without accents, digits, _ or -.",
	"invalid_email": "This email address isn't valid.",
	"invalid_password": "Invalid password: 8 to 128 characters.",
	"password_too_weak": "This password is too easy to guess, pick another one.",
	"pseudo_or_email_taken": "This username or email address is already taken.",
	"registrations_closed": "Sign-ups are closed for now.",
	"too_many_attempts": "Too many attempts.",
	"rate_limited": "Too many requests.",
	"server_busy": "The server is busy.",
	"unreachable": "The server isn't responding. Check your connection, then try again."
}
const UNKNOWN_ERROR = "The server has a problem. Try again in a moment."


# --- Formatage ---

# 🔹 Retourne le texte à montrer pour un échec, avec l'attente demandée par le serveur s'il y en a une.
static func get_text(result: Dictionary) -> String:
	var text = Language.translate(MESSAGES.get(result.error, UNKNOWN_ERROR))
	if not result.has("retry_after"):
		return text
	var seconds = int(result.retry_after)
	if seconds < 60:
		return Language.translate("%s Try again in %d s.") % [text, seconds]
	return Language.translate("%s Try again in %d min.") % [text, ceili(seconds / 60.0)]
