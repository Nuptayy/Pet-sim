# Activity.gd
# Ce que faisait le joueur quand le jeu a dû se recharger ou se mettre à jour, pour l'y remettre juste après. Aussi écrit sur
# le disque : une mise à jour ferme le jeu et en ouvre un autre.
extends RefCounted

# --- Constantes ---
const PATH = "user://activity.json"
# Au-delà, le joueur est parti entre-temps : il repart du menu principal.
const MAX_AGE_SECONDS = 600.0

# --- État Partagé ---
static var _current: Dictionary = {}


# --- Méthodes Publiques ---

# 🔹 Retient ce que fait le joueur, décrit par get_activity dans main.gd (vide : il n'est pas en partie).
static func remember(activity: Dictionary):
	_current = activity
	if activity.is_empty():
		return
	var file = FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		# Sans trier les clés : le récap d'un auto-hatch garde l'ordre de ses pets.
		file.store_string(JSON.stringify({"saved_at": Time.get_unix_time_from_system(), "activity": activity}, "", false))

# 🔹 Au lancement, relit ce qu'a laissé la fenêtre d'avant si elle vient de se mettre à jour. Sinon, l'oublie.
static func read_previous_window(is_updated: bool):
	if not FileAccess.file_exists(PATH):
		return
	var saved = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	DirAccess.remove_absolute(PATH)
	if is_updated and saved is Dictionary and Time.get_unix_time_from_system() - saved.get("saved_at", 0.0) < MAX_AGE_SECONDS:
		_current = saved.get("activity", {})

# 🔹 Retourne ce que faisait le joueur (vide : rien à reprendre).
static func get_current() -> Dictionary:
	return _current

# 🔹 Oublie ce que faisait le joueur : il vient d'y être remis, ou n'est plus connecté.
static func forget():
	_current = {}
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
