# HttpConnection.gd
extends Node

# --- Constantes ---
const CONNECT_TIMEOUT_MS = 8000
const SILENCE_TIMEOUT_MS = 15000
const MAX_BODY_BYTES = 16 * 1024 * 1024

# --- État Interne ---
var _client: HTTPClient = HTTPClient.new()
var _host: String = ""
var _port: int = -1
var _uses_tls: bool = true
# La requête en attente a été abandonnée avec close.
var _is_abandoned: bool = false


# --- Méthodes Publiques ---

# 🔹 Indique si une adresse est utilisable : « https://nom[:port] », ou « http:// » pour un serveur lancé sur ce PC.
static func is_valid_address(address: String) -> bool:
	var parts = _split_address(address)
	return not parts.is_empty() and (parts.uses_tls or parts.host in ["127.0.0.1", "localhost"])

# 🔹 Choisit le serveur des prochaines requêtes et ferme la connexion précédente.
func set_address(address: String):
	var parts = _split_address(address)
	_client.close()
	_host = parts.host
	_port = parts.port
	_uses_tls = parts.uses_tls

# 🔹 Envoie une requête et retourne {status, body} ; status vaut 0 sans réponse complète du serveur.
# La connexion reste ouverte d'une requête à l'autre, pour ne pas refaire l'échange TLS à chaque œuf.
# is_repeatable : la requête peut partir deux fois sans risque, si le serveur a fermé la connexion entre-temps.
func send(method: int, path: String, headers: PackedStringArray, body: String, is_repeatable: bool) -> Dictionary:
	_is_abandoned = false
	_client.poll()
	var is_reused = is_repeatable and _client.get_status() == HTTPClient.STATUS_CONNECTED
	if not is_reused:
		_client.close()
	var answer = await _exchange(method, path, headers, body)
	if answer.status == 0 and is_reused and not _is_abandoned:
		answer = await _exchange(method, path, headers, body)
	return answer

# 🔹 Ferme la connexion : la requête en attente s'arrête tout de suite, sans réponse.
func close():
	_is_abandoned = true
	_client.close()


# --- Méthodes Internes ---

# 🔹 Découpe une adresse en nom, port et chiffrement, ou retourne un dictionnaire vide si elle est mal formée.
static func _split_address(address: String) -> Dictionary:
	var pattern = RegEx.create_from_string("^(https?)://([A-Za-z0-9.-]+)(?::([0-9]{1,5}))?$")
	var found = pattern.search(address)
	if found == null:
		return {}
	var port_text = found.get_string(3)
	return {
		"host": found.get_string(2),
		"port": port_text.to_int() if not port_text.is_empty() else -1,
		"uses_tls": found.get_string(1) == "https"
	}

# 🔹 Envoie une requête sur la connexion ouverte (ou une nouvelle) et lit toute la réponse.
func _exchange(method: int, path: String, headers: PackedStringArray, body: String) -> Dictionary:
	if not await _open():
		return {"status": 0, "body": PackedByteArray()}
	if _client.request(method, path, headers, body) != OK:
		return _give_up()
	var deadline = Time.get_ticks_msec() + SILENCE_TIMEOUT_MS
	while _client.get_status() == HTTPClient.STATUS_REQUESTING:
		if Time.get_ticks_msec() > deadline:
			return _give_up()
		await get_tree().process_frame
		_client.poll()
	if not _client.has_response():
		return _give_up()
	var status = _client.get_response_code()
	var expected_size = _client.get_response_body_length()
	var content = PackedByteArray()
	deadline = Time.get_ticks_msec() + SILENCE_TIMEOUT_MS
	while _client.get_status() == HTTPClient.STATUS_BODY:
		_client.poll()
		var chunk = _client.read_response_body_chunk()
		if not chunk.is_empty():
			content.append_array(chunk)
			deadline = Time.get_ticks_msec() + SILENCE_TIMEOUT_MS
			if content.size() > MAX_BODY_BYTES:
				return _give_up()
			continue
		if Time.get_ticks_msec() > deadline:
			return _give_up()
		await get_tree().process_frame
	# Une connexion coupée au milieu de la réponse ne doit pas passer pour une réponse courte.
	if _client.get_status() != HTTPClient.STATUS_CONNECTED or (expected_size >= 0 and content.size() != expected_size):
		return _give_up()
	return {"status": status, "body": content}

# 🔹 Ouvre la connexion si elle ne l'est pas déjà, et retourne false si le serveur ne répond pas.
func _open() -> bool:
	if _client.get_status() == HTTPClient.STATUS_CONNECTED:
		return true
	_client.close()
	if _client.connect_to_host(_host, _port, TLSOptions.client() if _uses_tls else null) != OK:
		_client.close()
		return false
	var deadline = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	while Time.get_ticks_msec() <= deadline:
		_client.poll()
		var status = _client.get_status()
		if status == HTTPClient.STATUS_CONNECTED:
			return true
		if status != HTTPClient.STATUS_RESOLVING and status != HTTPClient.STATUS_CONNECTING:
			break
		await get_tree().process_frame
	_client.close()
	return false

# 🔹 Ferme une connexion devenue inutilisable et retourne l'absence de réponse.
func _give_up() -> Dictionary:
	_client.close()
	return {"status": 0, "body": PackedByteArray()}
