# Updater.gd
# Met à jour le jeu installé depuis les releases GitHub, jamais depuis le serveur du jeu : lui n'envoie pas de code.
# Chaque version est signée avec la clé du développeur (voir tools/make_release.gd) : tout autre fichier est refusé.
extends Node

# --- Constantes ---
const GameFiles = preload("res://Scripts/GameFiles.gd")
const UpdateKey = preload("res://Scripts/UpdateKey.gd")
const RELEASES_URL = "https://github.com/Nuptayy/Pet-sim/releases"
# Fichiers d'une release : l'annonce signée, le jeu seul, et l'exe complet que les joueurs téléchargent la première fois.
const RELEASE_FILE = "update.json"
const PACK_FILE = "update.pck"
const ZIP_FILE = "egg-opening-simulator-%s-windows.zip"
const MAX_RELEASE_FILE_BYTES = 64 * 1024
const SILENCE_TIMEOUT_MS = 15000
# Le téléchargement avance d'un morceau à chaque image : de gros morceaux, pour aller aussi vite que la connexion.
const CHUNK_BYTES = 1024 * 1024
const DISK_RESULTS = [HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN, HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR]
# Les échecs qui peuvent passer tout seuls. Un fichier refusé (signature, taille, contenu) n'en fait pas partie.
const TEMPORARY_ERRORS = ["unreachable", "not_writable"]

# Messages montrés quand la mise à jour échoue.
const ERROR_MESSAGES = {
	"unreachable": "GitHub isn't responding. Check your connection, then try again.",
	"not_published": "The new version isn't online yet. Try again in a few minutes.",
	"invalid": "The downloaded file isn't valid: it wasn't installed.",
	"not_writable": "Can't write to the game's folder. Check your free disk space, then try again."
}

# --- État Interne ---
var _request: HTTPRequest
var _answer: Dictionary = {}


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Prépare le téléchargement. Pas dans un autre fil : pour l'arrêter, Godot attendrait ce fil, et une connexion qui se tait sans se
# couper figerait le jeu.
func _ready():
	_request = HTTPRequest.new()
	_request.download_chunk_size = CHUNK_BYTES
	_request.request_completed.connect(func(result, status, _headers, body): _answer = {"result": result, "status": status, "body": body})
	add_child(_request)


# --- Méthodes Publiques ---

# 🔹 Installe la dernière version publiée, et retourne la raison de l'échec, ou une chaîne vide si le jeu peut être relancé.
# on_progress reçoit l'avancement du téléchargement, de 0 à 1.
func update(current_version: String, needed_version: String, on_progress: Callable) -> String:
	var answer = await _download("%s/latest/download/%s" % [RELEASES_URL, RELEASE_FILE], MAX_RELEASE_FILE_BYTES)
	if answer.status == 404:
		return "not_published"
	if answer.status != 200:
		return "unreachable"
	var release = read_release(answer.body, UpdateKey.PUBLIC_KEY)
	if release.is_empty():
		return "invalid"
	# Une version plus ancienne est refusée, même bien signée : elle pourrait ramener un défaut déjà corrigé.
	if not GameFiles.is_newer(release.version, current_version) or GameFiles.is_newer(needed_version, release.version):
		return "not_published"
	# Cette fenêtre sort déjà d'une mise à jour vers cette version : recommencer tournerait en rond.
	if release.version == GameFiles.get_updated_version():
		return "invalid"
	return await _install(release, on_progress)

# 🔹 Lit l'annonce d'une release {version, godot, pack, zip}, ou retourne un dictionnaire vide si sa signature n'est pas la bonne.
static func read_release(content: PackedByteArray, public_key: String) -> Dictionary:
	var parser = JSON.new()
	var key = CryptoKey.new()
	if parser.parse(content.get_string_from_utf8()) != OK or typeof(parser.data) != TYPE_DICTIONARY or public_key.is_empty() or key.load_from_string(public_key, true) != OK:
		return {}
	var text = str(parser.data.get("data", ""))
	var signature = Marshalls.base64_to_raw(str(parser.data.get("signature", "")))
	if signature.is_empty() or not Crypto.new().verify(HashingContext.HASH_SHA256, text.sha256_buffer(), signature, key):
		return {}
	return JSON.parse_string(text)


# --- Méthodes Internes ---

# 🔹 Télécharge une version et la met à la place de celle-ci : le jeu seul, ou aussi le moteur si la version de Godot a changé.
func _install(release: Dictionary, on_progress: Callable) -> String:
	var exe_path = OS.get_executable_path()
	var pack_path = GameFiles.get_pack_path(exe_path)
	var new_pack_path = GameFiles.get_new_path(pack_path)
	var paths: Array[String] = [pack_path]
	var error = ""
	if release.godot == GameFiles.get_engine_version():
		error = await _fetch(release.version, PACK_FILE, release.pack, new_pack_path, on_progress)
	else:
		paths = [exe_path, pack_path]
		var zip_path = GameFiles.get_new_path(exe_path.get_basename() + ".zip")
		error = await _fetch(release.version, ZIP_FILE % release.version, release.zip, zip_path, on_progress)
		if error.is_empty() and not _unzip_game(zip_path, GameFiles.get_new_path(exe_path), new_pack_path):
			error = "not_writable"
		DirAccess.remove_absolute(zip_path)
	if error.is_empty() and not await GameFiles.replace_files(paths, release.version):
		error = "not_writable"
	return error

# 🔹 Télécharge un fichier d'une release et vérifie son contenu. Retourne la raison de l'échec, ou une chaîne vide.
func _fetch(version: String, file_name: String, announced: Dictionary, path: String, on_progress: Callable) -> String:
	var answer = await _download("%s/download/v%s/%s" % [RELEASES_URL, version, file_name], int(announced.size), path, on_progress)
	var error = ""
	if answer.result in DISK_RESULTS:
		error = "not_writable"
	elif answer.status != 200:
		error = "unreachable"
	elif answer.result == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
		error = "invalid"
	else:
		# Vide si le fichier reçu ne peut pas être lu : un antivirus peut le bloquer, ce n'est pas un mauvais fichier.
		var digest = FileAccess.get_sha256(path)
		if digest != announced.sha256:
			error = "not_writable" if digest.is_empty() and _request.get_downloaded_bytes() > 0 else "invalid"
	if not error.is_empty():
		DirAccess.remove_absolute(path)
	return error

# 🔹 Télécharge une adresse, en mémoire ou dans un fichier, et retourne {result, status, body} ; status vaut 0 si GitHub ne répond pas ou se tait trop longtemps.
func _download(url: String, max_bytes: int, path: String = "", on_progress: Callable = Callable()) -> Dictionary:
	_answer = {}
	_request.download_file = path
	_request.body_size_limit = max_bytes
	if _request.request(url) != OK:
		return {"result": HTTPRequest.RESULT_REQUEST_FAILED, "status": 0, "body": PackedByteArray()}
	var received = 0
	var deadline = Time.get_ticks_msec() + SILENCE_TIMEOUT_MS
	while _answer.is_empty():
		await get_tree().process_frame
		if _request.get_downloaded_bytes() != received:
			received = _request.get_downloaded_bytes()
			deadline = Time.get_ticks_msec() + SILENCE_TIMEOUT_MS
			if on_progress.is_valid():
				on_progress.call(received / float(max_bytes))
		elif Time.get_ticks_msec() > deadline:
			_request.cancel_request()
			return {"result": HTTPRequest.RESULT_TIMEOUT, "status": 0, "body": PackedByteArray()}
	# Une réponse trop grosse garde son code : une page d'erreur de GitHub est une panne, un fichier trop gros est refusé.
	if not _answer.result in [HTTPRequest.RESULT_SUCCESS, HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED]:
		_answer.status = 0
	return _answer

# 🔹 Sort l'exe complet d'un zip téléchargé, et le coupe en deux fichiers : le moteur et le jeu.
func _unzip_game(zip_path: String, engine_path: String, pack_path: String) -> bool:
	var reader = ZIPReader.new()
	if reader.open(zip_path) != OK:
		return false
	var full_path = engine_path + GameFiles.NEW_SUFFIX
	var file = FileAccess.open(full_path, FileAccess.WRITE)
	var is_written = file != null and file.store_buffer(reader.read_file(GameFiles.GAME_NAME + ".exe"))
	reader.close()
	if file != null:
		file.close()
	var is_ready = is_written and GameFiles.split(full_path, engine_path, pack_path)
	DirAccess.remove_absolute(full_path)
	return is_ready
