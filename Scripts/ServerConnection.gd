# ServerConnection.gd
extends Node

# --- Constantes ---
const HttpConnection = preload("res://Scripts/HttpConnection.gd")
const ADDRESS_PATH = "res://server_address.json"
const LOCAL_ADDRESS = "http://127.0.0.1:8080"
const ACCOUNT_PATH = "user://account.json"
const RETRY_DELAYS = [0.5, 1.0, 2.0, 4.0, 8.0, 15.0]
const FAILURES_BEFORE_WARNING = 2
const SLOW_ANSWER_MS = 3000
const MAX_SESSION_RENEWALS = 3
const MAX_SERVER_ERRORS = 3
const MAX_MODEL_ATTEMPTS = 8
const JSON_HEADERS = ["Content-Type: application/json", "Accept: application/json"]
const UNAVAILABLE_STATUSES = [0, 429, 502, 503, 504]
const LOST_SESSION_ERRORS = ["invalid_refresh_token", "account_blocked"]

# --- État Interne ---
var _http: Node
# Deuxième connexion, pour la ligne ouverte : la question qui y attend ne doit pas retarder les autres requêtes.
var _line: Node
# Troisième connexion, pour les signes de vie : la question en attente, elle, ne bouge pas.
var _pulse_line: Node
var _address: String = ""
var _session_token: String = ""
var _login_id: String = ""
var _insists: bool = true
var _lost_session_error: String = ""
var _failures: int = 0
var _asked_at_ms: int = 0
var _retry_at_ms: int = 0


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Crée les connexions HTTP.
func _ready():
	_http = HttpConnection.new()
	add_child(_http)
	_line = HttpConnection.new()
	add_child(_line)
	_pulse_line = HttpConnection.new()
	add_child(_pulse_line)


# --- État de la Connexion ---

# 🔹 Retourne ce qui bloque la requête en cours (serveur injoignable ou lent), ou une chaîne vide si tout va bien.
func get_trouble() -> String:
	if _asked_at_ms == 0:
		return ""
	if _failures >= FAILURES_BEFORE_WARNING:
		var seconds_left = ceili((_retry_at_ms - Time.get_ticks_msec()) / 1000.0)
		if seconds_left > 0:
			return tr("Can't reach the server.\nTrying again in %d s.") % seconds_left
		return tr("Can't reach the server.\nTrying again...")
	if Time.get_ticks_msec() - _asked_at_ms > SLOW_ANSWER_MS:
		return tr("The server is taking a while to respond...")
	return ""

# 🔹 Relance tout de suite une requête qui attend son prochain essai.
func retry_now():
	_retry_at_ms = 0

# 🔹 Choisit si les requêtes sont répétées pendant une coupure. Sans insister, celle en cours fait un dernier essai puis abandonne.
func set_insisting(insists: bool):
	_insists = insists


# --- Configuration et Modèles ---

# 🔹 Retourne la configuration du jeu, en insistant jusqu'à ce que le serveur réponde, et suit un changement d'adresse.
func fetch_config() -> Dictionary:
	var addresses = _get_addresses()
	var attempt = 0
	_asked_at_ms = Time.get_ticks_msec()
	while true:
		_use_address(addresses[attempt % addresses.size()])
		var config = await _read_config()
		if not config.is_empty():
			config = await _follow_new_address(config)
		if not config.is_empty():
			_end_request()
			# À partir d'ici, cette fenêtre joue avec le compte enregistré, et plus avec sa session d'avant.
			_login_id = _get_login().get("login_id", "")
			_session_token = ""
			return config
		await _wait_before_retry(attempt)
		attempt += 1
	return {}

# 🔹 Télécharge un modèle 3D et retourne son contenu, vide en cas d'échec. Réessaie pendant une coupure ou si le serveur demande d'attendre.
func download_model(sha256: String) -> PackedByteArray:
	var content = PackedByteArray()
	for attempt in range(MAX_MODEL_ATTEMPTS):
		var answer = await _http.send(HTTPClient.METHOD_GET, "/v1/models/%s.glb" % sha256, PackedStringArray(), "", true)
		if answer.status == 200:
			content = answer.body
		if not answer.status in UNAVAILABLE_STATUSES:
			break
		_asked_at_ms = Time.get_ticks_msec()
		var refusal = _parse(answer.body)
		if refusal.has("retry_after"):
			await _wait(float(refusal.retry_after))
		else:
			await _wait_before_retry(attempt)
	_end_request()
	return content


# --- Requêtes de Jeu ---

# 🔹 Envoie une requête du joueur connecté, en insistant jusqu'à une vraie réponse, et retourne son contenu.
func play(method: int, path: String, body: Dictionary = {}) -> Dictionary:
	return await _with_session(func(): return _get_content(await _insist(method, path, body, _session_token)))


# --- Ligne Ouverte ---

# 🔹 Pose la question que le serveur garde en attente jusqu'à ce qu'il ait du nouveau (server/app/live.py), et retourne sa réponse.
# version : ce que le joueur voit déjà. Un seul essai, et jamais de renouvellement de session : deux à la fois passeraient pour un vol.
func listen(version: int, is_in_menu: bool) -> Dictionary:
	return _get_content(await _ask(HTTPClient.METHOD_POST, "/v1/live?in_menu=%s" % is_in_menu, {"version": version}, _session_token, true, _line))

# 🔹 Montre au serveur que ce jeu marche toujours, en plus de la question en attente. Un seul essai : le suivant arrive un instant après.
func send_pulse(is_in_menu: bool) -> Dictionary:
	return _get_content(await _ask(HTTPClient.METHOD_POST, "/v1/live/pulse?in_menu=%s" % is_in_menu, {}, _session_token, true, _pulse_line))

# 🔹 Abandonne la question en attente.
func stop_listening():
	_line.close()
	_pulse_line.close()


# --- Compte ---

# 🔹 Indique si ce PC garde une connexion pour le serveur en cours.
func has_saved_login() -> bool:
	return not _get_login().is_empty()

# 🔹 Retourne une seule fois la raison pour laquelle le serveur a refusé la connexion enregistrée.
func take_lost_session_error() -> String:
	var error = _lost_session_error
	_lost_session_error = ""
	return error

# 🔹 Crée un compte et connecte ce PC.
func register(pseudo: String, email: String, password: String) -> Dictionary:
	return _keep_new_login(await _ask_once(HTTPClient.METHOD_POST, "/v1/auth/register", {"pseudo": pseudo, "email": email, "password": password}))

# 🔹 Connecte ce PC à un compte existant.
func login(pseudo: String, password: String) -> Dictionary:
	return _keep_new_login(await _ask_once(HTTPClient.METHOD_POST, "/v1/auth/login", {"pseudo": pseudo, "password": password}))

# 🔹 Déconnecte ce PC, même si le serveur ne répond pas, et retourne sa réponse.
func logout() -> Dictionary:
	var result = {"ok": true}
	var login = _get_login()
	if login.get("login_id", "") == _login_id and not login.is_empty():
		result = await _ask_once(HTTPClient.METHOD_POST, "/v1/auth/logout", {"refresh_token": login.refresh_token})
	_forget_login()
	return result

# 🔹 Change le mot de passe ; le serveur déconnecte les autres appareils et donne de nouveaux jetons à celui-ci.
func change_password(old_password: String, new_password: String) -> Dictionary:
	var body = {"old_password": old_password, "new_password": new_password}
	return _keep_tokens(await _with_session(func(): return await _ask_once(HTTPClient.METHOD_POST, "/v1/account/password", body, _session_token)))

# 🔹 Supprime le compte et toute sa partie du serveur.
func delete_account(password: String) -> Dictionary:
	var result = await _with_session(func(): return await _ask_once(HTTPClient.METHOD_DELETE, "/v1/account", {"password": password}, _session_token))
	if result.ok:
		_forget_login()
	return result


# --- Envoi des Requêtes ---

# 🔹 Répète une requête tant que le serveur est injoignable ou occupé, puis retourne sa réponse.
# Une erreur interne du serveur (500) n'est répétée que quelques fois : elle peut revenir à chaque essai.
# is_useful, s'il est donné, est redemandé après chaque attente : la requête est abandonnée s'il retourne false.
func _insist(method: int, path: String, body: Dictionary, token: String, is_useful: Callable = Callable()) -> Dictionary:
	var attempt = 0
	_asked_at_ms = Time.get_ticks_msec()
	while true:
		var answer = await _ask(method, path, body, token, true)
		if answer.is_final or not _insists or (answer.status == 500 and attempt >= MAX_SERVER_ERRORS):
			_end_request()
			return answer
		if answer.content.has("retry_after"):
			await _wait(float(answer.content.retry_after))
		else:
			await _wait_before_retry(attempt)
			attempt += 1
		if is_useful.is_valid() and not is_useful.call():
			_end_request()
			return answer
	return {}

# 🔹 Envoie une seule fois une requête de compte : la répéter compterait comme un deuxième essai de mot de passe.
func _ask_once(method: int, path: String, body: Dictionary, token: String = "") -> Dictionary:
	_asked_at_ms = Time.get_ticks_msec()
	var answer = await _ask(method, path, body, token, false)
	_end_request()
	return _get_content(answer)

# 🔹 Exécute une requête avec la session du joueur, et la refait avec une autre session si le serveur refuse la première.
# « login_required » : il doit retaper son mot de passe. « login_changed » : une autre fenêtre du jeu a changé de compte.
func _with_session(request: Callable) -> Dictionary:
	var refused_token = ""
	for i in range(MAX_SESSION_RENEWALS):
		if _session_token.is_empty():
			var renewal = await _renew_session(refused_token)
			if not renewal.ok:
				return renewal
		var result = await request.call()
		if result.get("error", "") != "session_expired":
			return result
		refused_token = _session_token
		_session_token = ""
	return {"ok": false, "error": "server_error"}

# 🔹 Envoie une requête JSON et retourne {status, content, is_final} ; is_final est faux s'il faut réessayer plus tard.
func _ask(method: int, path: String, body: Dictionary, token: String, is_repeatable: bool, connection: Node = _http) -> Dictionary:
	var headers = PackedStringArray(JSON_HEADERS)
	headers.append("X-Client-Version: " + GameConfig.get_client_version())
	if not token.is_empty():
		headers.append("Authorization: Bearer " + token)
	var text = "" if body.is_empty() else JSON.stringify(body)
	var answer = await connection.send(method, path, headers, text, is_repeatable)
	var content = _parse(answer.body)
	# Toute réponse de l'API est un objet JSON. Le reste vient de Caddy (502 pendant un redémarrage),
	# d'une panne (500) ou d'un portail Wi-Fi : le serveur du jeu n'a pas répondu.
	var is_final = not content.is_empty() and answer.status not in UNAVAILABLE_STATUSES
	return {"status": answer.status, "content": content, "is_final": is_final}

# 🔹 Lit un objet JSON, ou retourne un dictionnaire vide si ce n'en est pas un.
func _parse(bytes: PackedByteArray) -> Dictionary:
	var parser = JSON.new()
	if bytes.is_empty() or parser.parse(bytes.get_string_from_utf8()) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		return {}
	return parser.data

# 🔹 Retourne le contenu d'une réponse, avec « ok » et « error » toujours présents en cas d'échec.
func _get_content(answer: Dictionary) -> Dictionary:
	var content: Dictionary = answer.content
	if typeof(content.get("ok")) == TYPE_BOOL and (content.ok or content.has("error")):
		return content
	return {"ok": false, "error": "server_error" if answer.is_final or answer.status == 500 else "unreachable"}

# 🔹 Attend avant le prochain essai, de plus en plus longtemps.
func _wait_before_retry(attempt: int):
	_failures = attempt + 1
	await _wait(RETRY_DELAYS[mini(attempt, RETRY_DELAYS.size() - 1)])

# 🔹 Attend une durée en secondes, ou moins si le joueur demande à réessayer tout de suite.
func _wait(seconds: float):
	_retry_at_ms = Time.get_ticks_msec() + int(seconds * 1000.0)
	while _insists and Time.get_ticks_msec() < _retry_at_ms:
		await get_tree().process_frame

# 🔹 Note que la requête en cours est terminée.
func _end_request():
	_asked_at_ms = 0
	_failures = 0


# --- Connexion Enregistrée ---
# Un seul fichier pour toutes les fenêtres du jeu, relu à chaque fois : une autre fenêtre a pu renouveler la session
# ou changer de compte. login_id change à chaque connexion : une fenêtre ne joue jamais avec le compte d'une autre.
# En JSON et non en ConfigFile, qui peut exécuter du code caché dans le fichier.

# 🔹 Retrouve une session : celle qu'une autre fenêtre vient d'ouvrir, sinon une nouvelle demandée au serveur.
func _renew_session(refused_token: String) -> Dictionary:
	var login = _get_login()
	var refusal = _check_same_login(login)
	if not refusal.is_empty():
		return refusal
	if not login.session_token in ["", refused_token]:
		_session_token = login.session_token
		return {"ok": true}
	# Un ancien jeton renvoyé trop tard passe pour un vol : inutile d'insister si une autre fenêtre a déjà réussi.
	var is_unchanged = func(): return _get_login() == login
	var result = _get_content(await _insist(HTTPClient.METHOD_POST, "/v1/auth/refresh", {"refresh_token": login.refresh_token}, "", is_unchanged))
	if not result.ok and not is_unchanged.call():
		return await _renew_session(refused_token)
	refusal = _check_same_login(_get_login())
	if not refusal.is_empty():
		return refusal
	if not result.ok and result.error in LOST_SESSION_ERRORS:
		_lost_session_error = result.error
		_forget_login()
		return {"ok": false, "error": "login_required"}
	return _keep_tokens(result)

# 🔹 Retourne une erreur si la connexion enregistrée n'est plus celle de cette fenêtre, ou un dictionnaire vide.
func _check_same_login(login: Dictionary) -> Dictionary:
	if login.is_empty():
		return {"ok": false, "error": "login_required"}
	return {} if login.login_id == _login_id else {"ok": false, "error": "login_changed"}

# 🔹 Enregistre les jetons d'un joueur qui vient de taper son mot de passe, à la place de la connexion précédente.
func _keep_new_login(result: Dictionary) -> Dictionary:
	if result.ok:
		_login_id = Crypto.new().generate_random_bytes(16).hex_encode()
	return _keep_tokens(result, true)

# 🔹 Enregistre les jetons d'une réponse réussie, puis retourne la réponse sans eux. La connexion d'un autre compte n'est remplacée que si replaces_login est vrai.
func _keep_tokens(result: Dictionary, replaces_login: bool = false) -> Dictionary:
	if not result.ok:
		return result
	_session_token = result.session_token
	var account = _load_account()
	if replaces_login or account.logins.get(_address, {}).get("login_id", _login_id) == _login_id:
		account.logins[_address] = {"login_id": _login_id, "refresh_token": result.refresh_token, "session_token": result.session_token}
		_save_account(account)
	return {"ok": true}

# 🔹 Retourne la connexion gardée pour le serveur en cours {login_id, refresh_token, session_token}, ou un dictionnaire vide.
func _get_login() -> Dictionary:
	return _load_account().logins.get(_address, {})

# 🔹 Oublie la connexion de ce PC à ce serveur, sauf si une autre fenêtre l'a déjà remplacée.
func _forget_login():
	_session_token = ""
	var account = _load_account()
	if account.logins.get(_address, {}).get("login_id", "") == _login_id:
		account.logins.erase(_address)
		_save_account(account)

# 🔹 Lit le fichier des connexions : logins (adresse -> connexion) et move (déménagement du serveur {from, to}).
# Tout ce qui n'a pas la forme attendue est ignoré.
func _load_account() -> Dictionary:
	var stored = _parse(FileAccess.get_file_as_bytes(ACCOUNT_PATH)) if FileAccess.file_exists(ACCOUNT_PATH) else {}
	var account = {"logins": {}, "move": {"from": "", "to": ""}}
	var logins = stored.get("logins")
	if logins is Dictionary:
		for address in logins:
			if _has_texts(logins[address], ["login_id", "refresh_token", "session_token"]):
				account.logins[address] = logins[address]
	if _has_texts(stored.get("move"), ["from", "to"]):
		account.move = stored.move
	return account

# 🔹 Indique si une valeur lue est un dictionnaire qui contient un texte pour chaque clé.
func _has_texts(value, keys: Array) -> bool:
	return value is Dictionary and keys.all(func(key): return value.get(key) is String)

# 🔹 Écrit le fichier des connexions.
func _save_account(account: Dictionary):
	var file = FileAccess.open(ACCOUNT_PATH, FileAccess.WRITE)
	if file == null or not file.store_string(JSON.stringify(account, "\t")):
		printerr("Connexion non enregistrée : écriture impossible dans ", ACCOUNT_PATH)


# --- Adresse du Serveur ---

# 🔹 Retourne les adresses à essayer : celle de « --server=... », sinon celle du jeu, précédée de la nouvelle si le serveur a déménagé.
func _get_addresses() -> Array[String]:
	var forced = _get_forced_address()
	if not forced.is_empty():
		return [forced]
	var home = _get_home_address()
	var new_address = _get_known_move(home)
	if new_address.is_empty():
		return [home]
	return [new_address, home]

# 🔹 Retourne l'adresse donnée au lancement avec « --server=... » (pour les tests), ou une chaîne vide.
func _get_forced_address() -> String:
	for argument in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if argument.begins_with("--server=") and HttpConnection.is_valid_address(argument.trim_prefix("--server=")):
			return argument.trim_prefix("--server=")
	return ""

# 🔹 Retourne l'adresse livrée avec le jeu, ou celle d'un serveur lancé sur ce PC s'il n'y en a pas.
func _get_home_address() -> String:
	var address = str(_parse(FileAccess.get_file_as_bytes(ADDRESS_PATH)).get("address", "")) if FileAccess.file_exists(ADDRESS_PATH) else ""
	return address if HttpConnection.is_valid_address(address) else LOCAL_ADDRESS

# 🔹 Dirige les prochaines requêtes vers une adresse.
func _use_address(address: String):
	if address != _address:
		_session_token = ""
	_address = address
	_http.set_address(address)
	_line.set_address(address)
	_pulse_line.set_address(address)

# 🔹 Demande la configuration au serveur en cours, et retourne un dictionnaire vide s'il ne la donne pas.
func _read_config() -> Dictionary:
	var answer = await _ask(HTTPClient.METHOD_GET, "/v1/config", {}, "", true)
	return answer.content if answer.status == 200 and answer.content.has("config_version") else {}

# 🔹 Passe à la nouvelle adresse annoncée par le serveur si elle répond, avec la connexion du joueur, et retourne la configuration à utiliser.
# Retourne un dictionnaire vide s'il faut attendre : après un déménagement, l'ancien serveur n'a plus la partie à jour.
func _follow_new_address(config: Dictionary) -> Dictionary:
	if not _get_forced_address().is_empty():
		return config
	var home = _get_home_address()
	var old_address = _address
	var known_move = _get_known_move(home)
	var new_address = str(config.get("server_url")) if config.get("server_url") != null else ""
	if new_address.is_empty() or new_address == old_address or not HttpConnection.is_valid_address(new_address):
		if old_address == home and new_address.is_empty() and not known_move.is_empty():
			_remember_move(home, "", known_move, home)
		return config
	var has_moved_before = old_address == home and not known_move.is_empty()
	_use_address(new_address)
	var new_config = await _read_config()
	if new_config.is_empty():
		_use_address(old_address)
		return {} if has_moved_before else config
	_remember_move(home, new_address, known_move if has_moved_before else old_address, new_address)
	return new_config

# 🔹 Retourne l'adresse où le serveur a déménagé depuis celle livrée avec le jeu, ou une chaîne vide.
func _get_known_move(home: String) -> String:
	var move = _load_account().move
	return move.to if move.from == home and HttpConnection.is_valid_address(move.to) else ""

# 🔹 Retient la nouvelle adresse du serveur (vide pour revenir à celle du jeu), et y déplace la connexion du joueur s'il n'en a pas déjà une.
func _remember_move(home: String, new_address: String, login_from: String, login_to: String):
	var account = _load_account()
	account.move = {"from": home, "to": "" if new_address == home else new_address}
	if login_from != login_to and account.logins.has(login_from):
		if not account.logins.has(login_to):
			account.logins[login_to] = account.logins[login_from]
		account.logins.erase(login_from)
	_save_account(account)
