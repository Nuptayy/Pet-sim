# AccountMessages.gd
extends RefCounted

# --- Constantes ---
const MESSAGES = {
	"invalid_credentials": "Pseudo ou mot de passe incorrect.",
	"wrong_password": "Mot de passe incorrect.",
	"account_blocked": "Ce compte est bloqué.",
	"invalid_refresh_token": "Ta connexion a expiré, reconnecte-toi.",
	"invalid_pseudo": "Pseudo refusé : 3 à 20 caractères, lettres sans accent, chiffres, « _ » ou « - ».",
	"invalid_email": "Cette adresse e-mail n'est pas valide.",
	"invalid_password": "Mot de passe refusé : 8 à 128 caractères.",
	"password_too_weak": "Mot de passe trop facile à deviner, choisis-en un autre.",
	"pseudo_or_email_taken": "Ce pseudo ou cette adresse e-mail est déjà utilisé.",
	"registrations_closed": "Les inscriptions sont fermées pour le moment.",
	"too_many_attempts": "Trop d'essais.",
	"rate_limited": "Trop de demandes.",
	"server_busy": "Le serveur est occupé.",
	"unreachable": "Le serveur ne répond pas. Vérifie ta connexion, puis réessaie."
}
const UNKNOWN_ERROR = "Le serveur a un problème. Réessaie dans un moment."


# --- Formatage ---

# 🔹 Retourne le texte à montrer pour un échec, avec l'attente demandée par le serveur s'il y en a une.
static func get_text(result: Dictionary) -> String:
	var text = MESSAGES.get(result.error, UNKNOWN_ERROR)
	if not result.has("retry_after"):
		return text
	var seconds = int(result.retry_after)
	if seconds < 60:
		return "%s Réessaie dans %d s." % [text, seconds]
	return "%s Réessaie dans %d min." % [text, ceili(seconds / 60.0)]
