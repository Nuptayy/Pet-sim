# Backend.gd
# Tout ce que le jeu demande au serveur : la connexion, la partie et chaque action du joueur.
# Le serveur décide (prix, tirages, gains) ; sa réponse est ensuite recopiée dans DataManager pour l'affichage.
extends Node

# --- Signaux ---
signal _turn_ended

# --- Constantes ---
const ServerConnection = preload("res://Scripts/ServerConnection.gd")
const ModelLibrary = preload("res://Scripts/ModelLibrary.gd")
const PetIconCache = preload("res://Scripts/PetIconCache.gd")
const Dust = preload("res://Scripts/Dust.gd")
const Activity = preload("res://Scripts/Activity.gd")
const GameFiles = preload("res://Scripts/GameFiles.gd")
const TradeTexts = preload("res://Scripts/TradeTexts.gd")
const CONNECTION_OVERLAY_SCENE = preload("res://Scenes/ConnectionOverlay.tscn")
const BOOT_SCENE_PATH = "res://Scenes/Boot.tscn"
const LOGIN_SCENE_PATH = "res://Scenes/LoginScreen.tscn"
const HEARTBEAT_INTERVAL_MS = 60000
const EARLY_HEARTBEAT_INTERVAL_MS = 5000
const QUIT_TIMEOUT_MS = 1500
# Attente avant de rouvrir la ligne avec le serveur, si elle s'est coupée.
const LINE_RETRY_MS = 500
# Pendant le compte à rebours d'un trade : attente entre deux signes de vie, et silence à partir duquel le serveur ne répond plus.
const PULSE_SECONDS = 0.1
const LINE_SILENCE_MS = 1000
# Temps laissé au joueur entre l'annonce d'une nouvelle version et le redémarrage. Plus court que min_offline_seconds : le serveur
# paie ce temps en entier.
const UPDATE_NOTICE_SECONDS = 60
const UPDATE_MESSAGE = "A new version of the game is out!\nThe game restarts in %d s, then puts you back where you were."
const MANUAL_UPDATE_MESSAGE = "A new version of the game is out!\nThe game stops in %d s so you can install it."
const MAX_HATCH_ATTEMPTS = 5
const MAX_DELETED_PETS = 5000

# Messages montrés pour les erreurs du serveur. Les autres viennent d'un bouton cliqué trop tard : rien à dire.
const ERROR_MESSAGES = {
	"inventory_full": "Inventory full!",
	"not_enough_coins": "Not enough Coins!",
	"not_enough_gems": "Not enough Gems!",
	"not_enough_dust": "Not enough dust!",
	"team_full": "Team full!",
	"team_locked": "Your team is locked while eggs are hatching.",
	"no_pets": "No pets to equip.",
	"nothing_equipped": "Your team is empty.",
	"nothing_to_fuse": "Nothing to fuse.",
	"pet_locked": "This pet is locked.",
	"egg_unavailable": "This egg is no longer for sale.",
	"egg_locked": "This egg opens with a rebirth.",
	"needs_normal_pet": "Keep a slot for a normal pet: your secrets need one.",
	"not_enough_points": "Not enough prestige points!",
	"nothing_to_gain": "No points to earn yet.",
	"server_error": "Server error, try again later."
}

# --- État Interne ---
var _server: Node
var _is_playing: bool = false
var _is_quitting: bool = false
var _is_busy: bool = false
var _is_acting: bool = false
var _revision: int = 0
var _progress: Dictionary = {}
var _answered_at_ms: int = 0
var _offline_summary: Dictionary = {}
# Heure du redémarrage annoncé au joueur, sur l'horloge du jeu ; 0 : aucune nouvelle version.
var _restarts_at_ms: int = 0
# Change à chaque fois que la ligne avec le serveur s'ouvre ou se ferme : celle d'avant s'arrête d'elle-même.
var _line_number: int = 0
var _is_listening: bool = false
var _is_pulsing: bool = false
# Au menu principal, le joueur ne verrait pas une invitation.
var _is_in_menu: bool = true
var _line_answered_at_ms: int = 0


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Crée la connexion au serveur, l'écran de coupure et le timer d'une seconde.
func _ready():
	get_tree().auto_accept_quit = false
	_server = ServerConnection.new()
	add_child(_server)
	add_child(CONNECTION_OVERLAY_SCENE.instantiate())
	var timer = Timer.new()
	timer.autostart = true
	timer.timeout.connect(_on_one_second_tick)
	add_child(timer)

# 🔹 Ferme le jeu proprement quand le joueur clique sur la croix de la fenêtre.
func _notification(what: int):
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit()


# --- Lancement et Fermeture ---

# 🔹 Charge la configuration du serveur, et télécharge les modèles 3D manquants. on_step reçoit le texte de chaque étape.
func connect_to_server(on_step: Callable) -> Dictionary:
	_is_playing = false
	await _take_turn()
	var result = await _load_config(on_step)
	_end_turn()
	return result

# 🔹 Charge la partie du joueur connecté. « login_required » : il doit d'abord se connecter.
func load_game() -> Dictionary:
	await _take_turn()
	var result = await _load_state(true)
	_is_playing = result.ok
	_end_turn()
	if result.ok:
		_open_line()
	return result

# 🔹 Enregistre les options et ferme le jeu, après avoir dit au revoir au serveur (sans attendre longtemps).
func quit():
	if _is_quitting:
		get_tree().quit()
		return
	_is_quitting = true
	SaveManager.save_options()
	if _is_playing and get_connection_trouble().is_empty():
		# Une image plus tard : les écrans ont aussi des choses à envoyer quand le jeu se ferme, et l'au revoir passe en dernier.
		await get_tree().process_frame
		_say_goodbye()
	# Même hors d'une partie : la requête en cours peut apporter de nouveaux jetons de connexion.
	var deadline = Time.get_ticks_msec() + QUIT_TIMEOUT_MS
	while _is_busy and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	get_tree().quit()

# 🔹 Retourne ce qui empêche de jouer, à montrer par-dessus le jeu : une coupure, ou une nouvelle version. Vide si tout va bien.
func get_connection_trouble() -> String:
	if not is_update_pending():
		return _server.get_trouble()
	var message = UPDATE_MESSAGE if GameFiles.is_installed_game() else MANUAL_UPDATE_MESSAGE
	return tr(message) % ceili(maxi(0, _restarts_at_ms - Time.get_ticks_msec()) / 1000.0)

# 🔹 Indique si une nouvelle version est sortie pendant la partie : le jeu va redémarrer.
func is_update_pending() -> bool:
	return _restarts_at_ms > 0

# 🔹 Relance tout de suite la requête en attente, ou redémarre sans attendre la fin du compte à rebours.
func retry_now():
	if is_update_pending():
		_leave_game(BOOT_SCENE_PATH)
	else:
		_server.retry_now()

# 🔹 Retourne une seule fois le résumé de l'absence payée par le serveur (vide s'il n'y a rien à montrer).
func take_offline_summary() -> Dictionary:
	var summary = _offline_summary
	_offline_summary = {}
	return summary

# 🔹 Prévient le serveur que le joueur a vu le résumé d'une absence : il ne sera plus renvoyé.
func mark_offline_summary_seen(summary: Dictionary):
	await _take_turn()
	await _look("/v1/offline/seen", {"seconds": int(summary.seconds)})
	_end_turn()


# --- Compte ---

# 🔹 Indique si ce PC garde une connexion enregistrée.
func has_saved_login() -> bool:
	return _server.has_saved_login()

# 🔹 Retourne une seule fois la raison d'une déconnexion décidée par le serveur (vide sinon).
func take_lost_session_error() -> String:
	return _server.take_lost_session_error()

# 🔹 Connecte le joueur à son compte.
func login(pseudo: String, password: String) -> Dictionary:
	return await _in_turn(_server.login.bind(pseudo, password))

# 🔹 Crée un compte et connecte le joueur.
func register(pseudo: String, email: String, password: String) -> Dictionary:
	return await _in_turn(_server.register.bind(pseudo, email, password))

# 🔹 Retourne le pseudo du joueur connecté, tel qu'il l'a écrit à l'inscription.
func get_account() -> Dictionary:
	return _check_login(await _in_turn(_server.play.bind(HTTPClient.METHOD_GET, "/v1/account")))

# 🔹 Change le mot de passe du joueur connecté.
func change_password(old_password: String, new_password: String) -> Dictionary:
	return _check_login(await _in_turn(_server.change_password.bind(old_password, new_password)))

# 🔹 Supprime le compte du joueur, puis revient à l'écran de connexion.
func delete_account(password: String) -> Dictionary:
	var result = await _in_turn(_server.delete_account.bind(password))
	if result.ok:
		_leave_game(LOGIN_SCENE_PATH)
	return _check_login(result)

# 🔹 Dit au revoir au serveur, déconnecte ce PC, puis revient à l'écran de connexion. Un seul essai : une coupure ne bloque pas le départ.
func logout():
	_server.set_insisting(false)
	await _say_goodbye()
	var result = await _in_turn(_server.logout)
	_server.set_insisting(true)
	_leave_game(BOOT_SCENE_PATH if result.get("error", "") == "client_outdated" else LOGIN_SCENE_PATH)

# 🔹 Quitte la partie si la connexion de ce PC n'est plus la bonne, ou annonce une nouvelle version du jeu, puis retourne le résultat.
func _check_login(result: Dictionary) -> Dictionary:
	var error = result.get("error", "")
	if error == "login_required":
		_leave_game(LOGIN_SCENE_PATH)
	elif error == "client_outdated" and _is_playing:
		_announce_update()
	elif error in ["login_changed", "client_outdated"] and not is_update_pending():
		_leave_game(BOOT_SCENE_PATH)
	return result


# --- Nouvelle Version ---

# 🔹 Une nouvelle version est sortie pendant la partie : le serveur refuse maintenant celle-ci. Retient ce que fait le joueur, et lui
# laisse le temps de le voir avant de redémarrer.
func _announce_update():
	_remember_activity(true)
	_is_playing = false
	_restarts_at_ms = Time.get_ticks_msec() + UPDATE_NOTICE_SECONDS * 1000

# 🔹 Retient ce que fait le joueur, pour l'y remettre après le rechargement. Hors d'une partie, il n'y a rien à reprendre.
# is_refused : le serveur n'a pas fait la dernière action, donc une ouverture demandée est à refaire.
func _remember_activity(is_refused: bool):
	var scene = get_tree().current_scene
	var activity = scene.get_activity() if scene != null and scene.has_method("get_activity") else {}
	if not is_refused:
		activity.erase("hatch")
	Activity.remember(activity)

# 🔹 Le serveur a de nouveaux réglages : recharge le jeu, puis remet le joueur où il était.
func _reload_game():
	_remember_activity(false)
	_leave_game(BOOT_SCENE_PATH)


# --- Actions du Joueur ---

# 🔹 Ouvre des œufs et retourne les pets tirés, un par œuf (count : 2 pour un œuf critique). on_opened, s'il est donné, reçoit l'ouverture
# dès qu'elle est faite, même si de nouveaux réglages du serveur obligent ensuite à recharger le jeu.
func hatch(egg_name: String, count: int, on_opened: Callable = Callable()) -> Dictionary:
	var result = {}
	var on_done = func(answer):
		if on_opened.is_valid():
			on_opened.call({"pets": _group_by_egg(answer.pets, answer.get("secret_pets", [])), "dust": answer.get("dust", {})})
	for i in range(MAX_HATCH_ATTEMPTS):
		result = await _act("/v1/hatch", {"egg_name": egg_name, "count": count}, _apply_hatch.bind(egg_name), on_done)
		if result.get("error", "") != "too_fast":
			break
		await get_tree().create_timer(GameConfig.hatch_cycle_seconds / DataManager.get_total_speed_boost()).timeout
	if result.ok:
		result.pets = _group_by_egg(result.pets, result.get("secret_pets", []))
	return result

# 🔹 Range les pets d'une ouverture par œuf. Le double donné par un œuf critique suit toujours l'original. numbers : numéros
# d'exemplaire, pour un secret.
func _group_by_egg(pets: Array, secret_pets: Array) -> Array:
	var hatched_eggs = []
	for pet in pets:
		if pet.get("critical", false):
			hatched_eggs.back().count += 1
		else:
			hatched_eggs.append({
				"base_name": pet.species,
				"type": GameConfig.get_type_by_name(pet.type),
				"to_be_deleted": pet.pet_id == null,
				"count": 1,
				"numbers": []
			})
		for line in secret_pets:
			if line[0] == pet.pet_id:
				hatched_eggs.back().numbers.append(int(line[1]))
	return hatched_eggs

# 🔹 Équipe un pet.
func equip_pet(pet_id: int) -> Dictionary:
	return await _act("/v1/team/equip", {"pet_id": pet_id}, _apply_team)

# 🔹 Déséquipe un pet.
func unequip_pet(pet_id: int) -> Dictionary:
	return await _act("/v1/team/unequip", {"pet_id": pet_id}, _apply_team)

# 🔹 Déséquipe tous les pets de l'équipe.
func unequip_all_pets() -> Dictionary:
	return await _act("/v1/team/unequip-all", {}, _apply_team)

# 🔹 Remplace l'équipe par les meilleurs pets pour une stat (CoinBoost, LuckBoost, GemBoost).
func equip_best_pets(stat_name: String) -> Dictionary:
	return await _act("/v1/team/equip-best", {"stat_name": stat_name}, _apply_team)

# 🔹 Enregistre l'équipe actuelle dans un emplacement.
func save_team_preset(preset: int) -> Dictionary:
	return await _act("/v1/team/presets/save", {"preset": preset}, _apply_team_preset)

# 🔹 Remplace l'équipe par une équipe enregistrée, et dit s'il manque des pets.
func load_team_preset(preset: int) -> Dictionary:
	var result = await _act("/v1/team/presets/load", {"preset": preset}, _apply_team)
	if result.ok and result.missing > 0:
		DataManager.notify(tr("Pets missing from your inventory: %d") % result.missing)
	return result

# 🔹 Verrouille ou libère tous les pets d'une sorte, y compris ceux que le joueur aura plus tard.
func set_pet_lock(pet_name: String, type_name: String, is_locked: bool) -> Dictionary:
	return await _act("/v1/pets/lock", {"species": pet_name, "type_name": type_name, "locked": is_locked}, _apply_lock)

# 🔹 Fusionne des pets identiques à partir de l'un d'eux.
func fuse_pets(base_pet_id: int) -> Dictionary:
	return await _act("/v1/pets/fuse", {"pet_id": base_pet_id}, _apply_wanted_fusion)

# 🔹 Fusionne en cascade tous les pets non équipés.
func fuse_all_pets() -> Dictionary:
	return await _act("/v1/pets/fuse-all", {}, _apply_wanted_fusion)

# 🔹 Supprime des pets de l'inventaire, en plusieurs requêtes s'il y en a beaucoup, puis annonce la poussière reçue.
func delete_pets(pet_ids: Array) -> Dictionary:
	var result = {"ok": true}
	var gained_dust = {}
	for start in range(0, pet_ids.size(), MAX_DELETED_PETS):
		result = await _act("/v1/pets/delete", {"pet_ids": pet_ids.slice(start, start + MAX_DELETED_PETS)}, _apply_deletion)
		if not result.ok:
			break
		Dust.add(gained_dust, result.get("dust", {}))
	if not gained_dust.is_empty():
		DataManager.notify("+ %s" % Dust.format(gained_dust))
	return result

# 🔹 Achète un niveau d'une amélioration du Gem Tree.
func buy_upgrade(upgrade_id: String) -> Dictionary:
	return await _act("/v1/upgrades/buy", {"upgrade_id": upgrade_id}, _apply_upgrade)

# 🔹 Fabrique une relic, ou lui ajoute un niveau, avec de la poussière. to_max : tous les niveaux que le joueur peut payer.
func upgrade_relic(relic_id: String, to_max: bool) -> Dictionary:
	return await _act("/v1/relics/upgrade", {"relic_id": relic_id, "to_max": true} if to_max else {"relic_id": relic_id},
		func(answer): DataManager.set_relic_level(answer.relic_id, int(answer.level)))

# 🔹 Échange les Coins et les pets normaux contre des points de prestige. on_done : comme dans _act.
func prestige(on_done: Callable = Callable()) -> Dictionary:
	return await _act("/v1/prestige", {}, Callable(), on_done)

# 🔹 Achète un node de l'arbre de prestige (étage, rang ; rang 0 : le mur de l'étage).
func buy_prestige_node(place: Vector2i) -> Dictionary:
	return await _act("/v1/prestige/node", {"floor": place.x, "rank": place.y},
		func(_answer): DataManager.add_prestige_node(place))

# 🔹 Remet aussi l'arbre de prestige à zéro, contre des bonus pour toujours.
func rebirth() -> Dictionary:
	return await _act("/v1/rebirth", {}, Callable())

# 🔹 Allume ou éteint un confort donné par un rebirth.
func set_comfort(comfort_id: String, is_on: bool) -> Dictionary:
	return await _act("/v1/settings/comfort", {"comfort_id": comfort_id, "enabled": is_on},
		func(answer): DataManager.set_comforts(answer.comforts))

# 🔹 Choisit si l'arbre automatique prend dès que possible les nodes d'un effet, à tous les étages.
func set_tree_choice(effect: String, is_wanted: bool) -> Dictionary:
	return await _act("/v1/settings/tree", {"effect": effect, "wanted": is_wanted},
		func(answer): DataManager.set_wanted_effects(answer.wanted_effects))

# 🔹 Choisit si une relic s'achète toute seule.
func set_relic_choice(relic_id: String, is_wanted: bool) -> Dictionary:
	return await _act("/v1/settings/relic", {"relic_id": relic_id, "wanted": is_wanted},
		func(answer): DataManager.set_wanted_relics(answer.wanted_relics))

# 🔹 Réclame une récompense d'index.
func claim_index_reward(egg_name: String, type_name: String) -> Dictionary:
	return await _act("/v1/index/claim", {"egg_name": egg_name, "type_name": type_name}, _apply_index_reward)

# 🔹 Réclame les récompenses d'un succès : tous ses paliers atteints.
func claim_achievement(achievement_id: String) -> Dictionary:
	return await _act("/v1/achievements/claim", {"achievement_id": achievement_id}, _apply_claimed_tiers)

# 🔹 Réclame les récompenses de tous les succès.
func claim_all_achievements() -> Dictionary:
	return await _act("/v1/achievements/claim-all", {}, _apply_claimed_tiers)

# 🔹 Réclame les bonus de maîtrise d'un œuf, ou de tous (vide) : tous ses paliers atteints.
func claim_mastery(egg_name: String) -> Dictionary:
	return await _act("/v1/mastery/claim", {"egg_name": null if egg_name.is_empty() else egg_name}, _apply_claimed_mastery)

# 🔹 Choisit le titre affiché par le joueur : {achievement_id, tier}, ou vide pour aucun.
func set_title(title: Dictionary) -> Dictionary:
	return await _act("/v1/settings/title", {"title": null if title.is_empty() else title},
		func(answer): DataManager.set_title(answer.title))

# 🔹 Retient que le joueur a vu des nouveautés de l'index, rangées {espèce: [types]} : leur badge ne reviendra plus.
func mark_index_seen(pets: Dictionary):
	DataManager.forget_new_discoveries(pets)
	await _take_turn()
	await _look("/v1/index/seen", {"pets": pets})
	# Une partie rechargée pendant l'attente a pu remettre ces nouveautés.
	DataManager.forget_new_discoveries(pets)
	_end_turn()

# 🔹 Remplace les filtres d'auto-delete d'un œuf (pet -> liste de types).
func set_auto_delete_filters(egg_name: String, filters: Dictionary) -> Dictionary:
	return await _act("/v1/settings/auto-delete", {"egg_name": egg_name, "filters": filters},
		func(_answer): DataManager.auto_delete_filters[egg_name] = filters)

# 🔹 Définit l'œuf ouvert pendant que le jeu est fermé.
func set_offline_hatch_target(egg_name: String) -> Dictionary:
	return await _act("/v1/settings/offline-target", {"egg_name": egg_name},
		func(_answer): DataManager.offline_hatch_target = egg_name)

# 🔹 Choisit la part de ses bonus de luck que le joueur utilise, de 0 à 100 %.
func set_luck_percent(percent: int) -> Dictionary:
	return await _act("/v1/settings/luck", {"percent": percent},
		func(answer): DataManager.luck_percent = int(answer.luck_percent))

# 🔹 Pareil pour ses bonus de Type Luck, la chance des types rares.
func set_type_luck_percent(percent: int) -> Dictionary:
	return await _act("/v1/settings/type-luck", {"percent": percent},
		func(answer): DataManager.type_luck_percent = int(answer.type_luck_percent))

# 🔹 Choisit le secret à traquer : son pity monte plus vite (vide : aucun).
func set_hunted_secret(pet_name: String) -> Dictionary:
	return await _act("/v1/settings/hunt", {"species": null if pet_name.is_empty() else pet_name},
		func(answer): DataManager.set_hunted_secret(answer.hunted_secret))

# 🔹 Ouvre ou ferme le profil et l'index du joueur aux autres joueurs.
func set_private_mode(is_on: bool) -> Dictionary:
	return await _act("/v1/settings/private", {"private": is_on},
		func(answer): DataManager.is_private = answer.private)


# --- Autres Joueurs ---

# 🔹 Retourne les premiers d'un classement (entries) et la place du joueur (me : null s'il n'est pas classé).
func get_leaderboard(leaderboard_id: String) -> Dictionary:
	return await _browse(HTTPClient.METHOD_POST, "/v1/leaderboards", {"leaderboard": leaderboard_id})

# 🔹 Retourne les joueurs connectés en ce moment. Ceux en mode privé sont seulement comptés.
func get_online_players() -> Dictionary:
	return await _browse(HTTPClient.METHOD_GET, "/v1/players/online")

# 🔹 Retourne le profil d'un joueur, avec son index.
func get_player_profile(pseudo: String) -> Dictionary:
	return await _browse(HTTPClient.METHOD_POST, "/v1/players/profile", {"pseudo": pseudo})

# 🔹 Envoie une lecture sur les autres joueurs : elle ne change rien à la partie, donc pas à sa révision.
func _browse(method: int, path: String, body: Dictionary = {}) -> Dictionary:
	var answer = _check_login(await _in_turn(_server.play.bind(method, path, body)))
	if _is_config_outdated(answer) and _is_playing:
		_reload_game()
		return {"ok": false, "error": "config_changed"}
	return answer


# --- Trades ---

# 🔹 Propose un trade à un joueur connecté.
func invite_to_trade(pseudo: String) -> Dictionary:
	var answer = await _negotiate("/v1/trade/invite", {"pseudo": pseudo})
	if answer.ok and DataManager.trade.is_empty():
		DataManager.notify(tr(TradeTexts.INVITE_SENT) % pseudo)
	return answer

# 🔹 Accepte ou refuse l'invitation d'un joueur.
func answer_trade_invite(pseudo: String, is_accepted: bool) -> Dictionary:
	return await _negotiate("/v1/trade/answer", {"pseudo": pseudo, "accept": is_accepted})

# 🔹 Remplace tout ce que le joueur propose dans son trade.
func offer_pets(pet_ids: Array) -> Dictionary:
	return await _negotiate("/v1/trade/offer", {"trade_id": DataManager.trade.id, "pet_ids": pet_ids})

# 🔹 Valide le trade tel qu'il est affiché, ou change d'avis.
func confirm_trade(is_confirmed: bool) -> Dictionary:
	var trade = DataManager.trade
	return await _negotiate("/v1/trade/confirm", {"trade_id": trade.id, "version": trade.version, "confirmed": is_confirmed})

# 🔹 Quitte le trade en cours, ou retire l'invitation envoyée.
func leave_trade() -> Dictionary:
	DataManager.forget_trade()
	return await _negotiate("/v1/trade/leave")

# 🔹 Retourne une page de l'historique des trades, à partir du plus récent, ou de ceux d'avant un trade déjà reçu.
func get_trade_history(before_id: int = 0) -> Dictionary:
	return await _browse(HTTPClient.METHOD_POST, "/v1/trade/history", {"before": null if before_id == 0 else before_id})

# 🔹 Envoie une étape d'un trade, montre ce qu'elle change, et un message si elle est refusée.
func _negotiate(path: String, body: Dictionary = {}) -> Dictionary:
	var answer = await _browse(HTTPClient.METHOD_POST, path, body)
	if answer.has("live"):
		_show_live(answer.live)
	if not answer.ok and TradeTexts.ERRORS.has(answer.error):
		DataManager.notify(tr(TradeTexts.ERRORS[answer.error]))
	return answer


# --- Ligne Ouverte ---

# 🔹 Garde une question en attente auprès du serveur tant que la partie dure : il y répond dès qu'un autre joueur fait quelque chose
# (server/app/live.py). Il voit aussi par là que le jeu est toujours ouvert.
func _open_line():
	_close_line()
	var number = _line_number
	DataManager.reset_live()
	while _is_listening:
		await get_tree().process_frame
	if number != _line_number:
		return
	_is_listening = true
	while _is_playing and number == _line_number:
		var answer = await _server.listen(DataManager.live_version, _is_in_menu)
		if not _is_playing or number != _line_number:
			break
		if answer.ok and not _is_config_outdated(answer):
			_line_answered_at_ms = Time.get_ticks_msec()
			_show_live(answer.live)
			continue
		# Session à renouveler, nouveaux réglages ou nouvelle version : c'est la connexion principale qui sait quoi faire.
		if not _is_busy and (answer.ok or answer.error in ["session_expired", "client_outdated"]):
			_beat()
		await _wait_on_line(number)
	_is_listening = false

# 🔹 Retient si le joueur est au menu principal ou dans le jeu, et le dit tout de suite au serveur : les autres ne peuvent lui
# proposer un trade que dans le jeu. Si ce signe se perd, les questions suivantes le lui apprennent en quelques secondes.
func set_in_menu(is_in_menu: bool):
	if is_in_menu == _is_in_menu:
		return
	_is_in_menu = is_in_menu
	while _is_pulsing:
		await get_tree().process_frame
	if _is_playing and is_in_menu == _is_in_menu:
		_is_pulsing = true
		await _server.send_pulse(is_in_menu)
		_is_pulsing = false

# 🔹 Indique si le serveur ne répond plus sur la ligne pendant le compte à rebours d'un trade. Hors de là, il se tait jusqu'à 10 s.
func is_line_silent() -> bool:
	return Time.get_ticks_msec() - _line_answered_at_ms > LINE_SILENCE_MS

# 🔹 Pendant le compte à rebours d'un trade, envoie sans arrêt des signes de vie au serveur : il voit en une demi-seconde un jeu figé
# ou sans réseau. Un premier part dès le début du trade, pour que la connexion soit déjà ouverte.
func _send_pulses():
	if _is_pulsing:
		return
	_is_pulsing = true
	var is_first = true
	while _is_playing and not DataManager.trade.is_empty():
		if not is_first and DataManager.trade.ends_at_ms == 0:
			await get_tree().process_frame
			continue
		is_first = false
		if (await _server.send_pulse(_is_in_menu)).ok:
			_line_answered_at_ms = Time.get_ticks_msec()
		await get_tree().create_timer(PULSE_SECONDS).timeout
	_is_pulsing = false

# 🔹 Ferme la ligne : la partie s'arrête.
func _close_line():
	_line_number += 1
	_server.stop_listening()

# 🔹 Attend avant de rouvrir une ligne coupée, sauf si elle n'est plus la bonne.
func _wait_on_line(number: int):
	var deadline = Time.get_ticks_msec() + LINE_RETRY_MS
	while number == _line_number and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame

# 🔹 Montre où en sont les invitations et le trade du joueur. Recharge la partie si son inventaire n'est plus celui affiché.
func _show_live(view: Dictionary):
	var had_trade = not DataManager.trade.is_empty()
	var notice = DataManager.set_live(view)
	_send_pulses()
	if notice.has("kind"):
		DataManager.notify(TradeTexts.get_notice_text(notice))
		if notice.kind in TradeTexts.INVENTORY_CHANGED:
			_refresh_state()
	elif had_trade and DataManager.trade.is_empty():
		DataManager.notify(tr(TradeTexts.INTERRUPTED))

# 🔹 Recharge toute la partie : le serveur l'a changée sans que le jeu le demande.
func _refresh_state():
	await _take_turn()
	if _is_playing:
		var result = await _load_state()
		if not result.ok and _is_playing:
			_reload_game()
	_end_turn()


# --- Réponses des Actions ---

# 🔹 Ajoute les pets d'une ouverture, sauf ceux que le serveur a supprimés automatiquement (sans numéro), puis recopie ce que les conforts ont fait : fusions, équipe et relics.
func _apply_hatch(answer: Dictionary, egg_name: String):
	var added = {}
	for pet in answer.pets:
		if pet.pet_id != null:
			added.get_or_add(pet.species, {}).get_or_add(pet.type, []).append(pet.pet_id)
	DataManager.apply_inventory_change([], added, answer.get("secret_pets", []))
	_apply_discoveries(answer)
	if answer.has("opened"):
		DataManager.opened_eggs[egg_name] = int(answer.opened)
	if answer.has("fusion"):
		_apply_fusion(answer.fusion)
	if answer.has("team"):
		_apply_team(answer)
	for relic_id in answer.get("relics", {}):
		DataManager.set_relic_level(relic_id, int(answer.relics[relic_id]))

# 🔹 Remplace l'équipe par celle du serveur.
func _apply_team(answer: Dictionary):
	DataManager.set_equipped_pets(answer.team)

# 🔹 Retient l'équipe que le serveur vient d'enregistrer.
func _apply_team_preset(answer: Dictionary):
	DataManager.set_team_preset(int(answer.preset), answer.pets)

# 🔹 Retient le verrou d'une sorte de pets.
func _apply_lock(answer: Dictionary):
	DataManager.set_kind_locked(DataManager.get_kind_key(answer.species, answer.type_name), answer.locked)

# 🔹 Remplace les pets fusionnés par ceux obtenus.
func _apply_fusion(answer: Dictionary):
	DataManager.apply_inventory_change(answer.removed, answer.added, answer.get("secret_pets", []))
	_apply_discoveries(answer)

# 🔹 Une fusion demandée par le joueur : annonce aussi celles qui ont sauté un type (Lucky Fusion).
func _apply_wanted_fusion(answer: Dictionary):
	_apply_fusion(answer)
	if answer.get("lucky_fusions", 0) == 0:
		return
	if answer.fusions == 1:
		var pet_name = answer.added.keys()[0]
		DataManager.notify(tr("Lucky fusion: %s!") % GameConfig.get_pet_label(pet_name, answer.added[pet_name].keys()[0]))
	else:
		DataManager.notify(tr("Lucky fusions: %d out of %d!") % [answer.lucky_fusions, answer.fusions])

# 🔹 Retire les pets supprimés.
func _apply_deletion(answer: Dictionary):
	DataManager.apply_inventory_change(answer.removed, {})

# 🔹 Enregistre le nouveau niveau d'une amélioration.
func _apply_upgrade(answer: Dictionary):
	DataManager.set_upgrade_level(answer.upgrade_id, int(answer.level))

# 🔹 Note une récompense d'index comme réclamée.
func _apply_index_reward(answer: Dictionary):
	DataManager.set_index_status(answer.egg_name, answer.type_name, "claimed")

# 🔹 Note des paliers de succès comme réclamés.
func _apply_claimed_tiers(answer: Dictionary):
	DataManager.set_claimed_tiers(answer.claimed)

# 🔹 Note des paliers de maîtrise comme réclamés.
func _apply_claimed_mastery(answer: Dictionary):
	DataManager.set_claimed_mastery(answer.claimed)

# 🔹 Note les pets découverts et les récompenses d'index devenues prêtes.
func _apply_discoveries(answer: Dictionary):
	for discovery in answer.discoveries:
		DataManager.mark_discovered(discovery[0], discovery[1])
		DataManager.mark_new_discovery(discovery[0], discovery[1])
	for reward in answer.index_ready:
		DataManager.set_index_status(reward[0], reward[1], "ready_to_claim")


# --- Échanges avec le Serveur ---

# 🔹 Envoie une action, recopie son effet dans DataManager avec apply_answer, et montre un message si elle est refusée. Sans apply_answer, l'action change presque tout (prestige, rebirth) : la partie est rechargée en entier.
# on_done, s'il est donné, reçoit la réponse d'une action faite, avant tout le reste.
func _act(path: String, body: Dictionary, apply_answer: Callable, on_done: Callable = Callable()) -> Dictionary:
	await _take_turn()
	if not _is_playing:
		_end_turn()
		return {"ok": false, "error": "not_playing"}
	# Le même numéro repart avec chaque nouvel essai : si la réponse s'est perdue, l'action n'est faite qu'une fois.
	body["request_id"] = Crypto.new().generate_random_bytes(16).hex_encode()
	_is_acting = true
	var answer = await _server.play(HTTPClient.METHOD_POST, path, body)
	if answer.ok and on_done.is_valid():
		on_done.call(answer)
	await _settle(answer, 1 if answer.ok else 0, apply_answer)
	_is_acting = false
	_end_turn()
	if not _is_playing:
		return {"ok": false, "error": "not_playing"}
	if not answer.ok and ERROR_MESSAGES.has(answer.error):
		DataManager.notify(tr(ERROR_MESSAGES[answer.error]))
	return answer

# 🔹 Envoie une requête qui ne change pas la partie : seul le temps écoulé est payé.
func _look(path: String, body: Dictionary = {}):
	if _is_playing:
		await _settle(await _server.play(HTTPClient.METHOD_POST, path, body), 0)

# 🔹 Signe de vie : les gains restent des gains en ligne, et les compteurs reviennent à jour.
func _beat():
	await _take_turn()
	await _look("/v1/heartbeat")
	_end_turn()

# 🔹 Le joueur s'en va : le serveur paie ses dernières secondes et ne le montre plus en ligne. Plus rien ne part ensuite : une
# requête de plus le remettrait en ligne. La ligne ne se coupe qu'après : avant, elle ferait croire à un plantage.
func _say_goodbye():
	_line_number += 1
	await _take_turn()
	await _look("/v1/leave")
	_is_playing = false
	_server.stop_listening()
	_end_turn()

# 🔹 Range une réponse. Si la révision n'avance pas de revision_step, la partie a changé sans nous (absence
# payée, autre appareil) : elle est rechargée en entier au lieu d'appliquer seulement l'effet de l'action.
func _settle(answer: Dictionary, revision_step: int, apply_answer: Callable = Callable()):
	_check_login(answer)
	if not _is_playing or not answer.has("revision"):
		return
	if _is_config_outdated(answer):
		_reload_game()
		return
	var is_in_step = int(answer.revision) == _revision + revision_step
	var changes_everything = revision_step > 0 and not apply_answer.is_valid()
	_revision = int(answer.revision)
	if not is_in_step or changes_everything:
		var result = await _load_state()
		if not result.ok:
			_reload_game()
		return
	if answer.ok and apply_answer.is_valid():
		# Les nouveaux bonus d'abord : les écrans que cette action redessine les lisent.
		DataManager.bonuses = answer.player.bonuses
		apply_answer.call(answer)
	_keep_progress(answer.player)

# 🔹 Demande la configuration, puis les modèles 3D qui manquent sur ce PC.
func _load_config(on_step: Callable) -> Dictionary:
	on_step.call(tr("Connecting to the server..."))
	var config = await _server.fetch_config()
	if GameConfig.is_client_outdated(config):
		return {"ok": false, "error": "client_outdated"}
	if not GameConfig.apply(config):
		return {"ok": false, "error": "server_error"}
	PetIconCache.clear()
	var missing = ModelLibrary.prepare(GameConfig.models)
	for i in range(missing.size()):
		on_step.call(tr("Downloading 3D models (%d/%d)...") % [i + 1, missing.size()])
		var sha256 = GameConfig.models[missing[i]].sha256
		# Un modèle qui manque n'empêche pas de jouer : le modèle de remplacement s'affiche.
		if not ModelLibrary.store(missing[i], GameConfig.models[missing[i]], await _server.download_model(sha256)):
			printerr("Modèle 3D non téléchargé : ", missing[i])
	return {"ok": true}

# 🔹 Demande la partie complète et remplace celle affichée. is_new_session : le joueur vient de lancer le jeu.
func _load_state(is_new_session: bool = false) -> Dictionary:
	var state = await _server.play(HTTPClient.METHOD_GET, "/v1/state")
	if not state.ok:
		return state
	if _is_config_outdated(state):
		return {"ok": false, "error": "config_changed"}
	_revision = int(state.revision)
	DataManager.load_state(state, is_new_session)
	_keep_progress(state.player)
	_offline_summary = {} if state.offline_summary == null else state.offline_summary
	return {"ok": true}

# 🔹 Indique si le serveur utilise une autre configuration que celle chargée au lancement.
func _is_config_outdated(answer: Dictionary) -> bool:
	return int(answer.get("config_version", GameConfig.version)) != GameConfig.version

# 🔹 Quitte la partie pour un écran de lancement. Celui de Boot installe la nouvelle version s'il y en a une.
func _leave_game(scene_path: String):
	_is_playing = false
	_restarts_at_ms = 0
	_close_line()
	get_tree().change_scene_to_file(scene_path)


# --- Tour de Parole ---

# 🔹 Attend la fin de l'échange en cours : une seule requête à la fois, pour que les révisions se suivent.
func _take_turn():
	while _is_busy:
		await _turn_ended
	_is_busy = true

# 🔹 Laisse passer la requête suivante.
func _end_turn():
	_is_busy = false
	_turn_ended.emit()

# 🔹 Exécute une requête à son tour et retourne son résultat.
func _in_turn(request: Callable):
	await _take_turn()
	var result = await request.call()
	_end_turn()
	return result


# --- Gains Affichés ---

# 🔹 Garde les compteurs du serveur, point de départ des gains affichés jusqu'à la prochaine réponse.
func _keep_progress(progress: Dictionary):
	_progress = progress
	_answered_at_ms = Time.get_ticks_msec()
	DataManager.set_progress(progress)
	DataManager.set_rarest_pet(progress.rarest_pet)
	DataManager.set_ready_tiers(progress.get("ready_achievements", {}))
	DataManager.set_ready_mastery(progress.get("ready_mastery", {}))

# 🔹 Chaque seconde : fait avancer les gains affichés, et envoie un signe de vie si le jeu n'a rien demandé depuis une minute.
# Bien plus tôt si ces gains terminent un succès : le joueur n'attend pas pour réclamer sa récompense.
func _on_one_second_tick():
	if is_update_pending() and Time.get_ticks_msec() >= _restarts_at_ms:
		_leave_game(BOOT_SCENE_PATH)
	if not _is_playing:
		return
	# Pendant une action, les gains attendent la réponse : le serveur a peut-être déjà changé l'équipe.
	if not _is_acting:
		_show_estimated_progress()
	var interval = EARLY_HEARTBEAT_INTERVAL_MS if DataManager.has_unconfirmed_tier() else HEARTBEAT_INTERVAL_MS
	if not _is_busy and Time.get_ticks_msec() - _answered_at_ms >= interval:
		_beat()

# 🔹 Affiche les gains depuis la dernière réponse du serveur. Il paie aussi min_offline_seconds en entier avant de compter une absence,
# donc le vrai total n'est pas plus petit, même après une coupure (sauf si une autre fenêtre du jeu a changé l'équipe).
func _show_estimated_progress():
	var elapsed = minf((Time.get_ticks_msec() - _answered_at_ms) / 1000.0, GameConfig.min_offline_seconds)
	var earned_coins = DataManager.get_coins_per_second() * elapsed
	var earned_gems = floori(DataManager.get_gems_per_second() * elapsed)
	var estimate = _progress.duplicate()
	estimate.coins += earned_coins
	estimate.total_coins_earned += earned_coins
	estimate.cycle_coins += earned_coins
	estimate.gems += earned_gems
	estimate.total_gems_earned += earned_gems
	estimate.time_played += elapsed
	DataManager.set_progress(estimate)
