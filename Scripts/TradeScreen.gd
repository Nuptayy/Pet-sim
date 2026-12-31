# TradeScreen.gd
# La fenêtre d'un trade : à gauche l'inventaire du joueur, au milieu ce que donne chacun, et en dessous les deux validations.
# Le serveur tient les comptes (server/app/trade.py) : la fenêtre lui envoie ce que le joueur choisit, et montre où en est l'autre.
extends "res://Scripts/OverlayMenu.gd"

# --- Constantes ---
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const TradePets = preload("res://Scripts/TradePets.gd")
const TradeTexts = preload("res://Scripts/TradeTexts.gd")
const CELL_SCENE = preload("res://Scenes/TradeCell.tscn")
const INVENTORY_SLOT_SIZE = 90.0
# Cases de l'inventaire créées à chaque image : toutes d'un coup, un gros inventaire figeait le jeu à l'ouverture.
const SLOTS_PER_FRAME = 40
# Comme MAX_PETS dans server/app/trade.py.
const MAX_PETS = 200
# Des clics rapprochés partent ensemble.
const SEND_DELAY = 0.15
# Quand l'autre change sa proposition, un clic déjà parti ne valide pas ce que le joueur n'a pas encore vu.
const CONFIRM_DELAY_MS = 1000
const CONFIRMED_COLOR = Color(0.45, 0.9, 0.5)
const WAITING_COLOR = Color(0.75, 0.75, 0.75)
const LOCKED_MESSAGE = "This pet is locked."
const TOO_MANY_MESSAGE = "At most %d pets per trade."
const HINT = "Pick your pets, then both of you confirm. You still get 5 seconds to change your mind."
const CHANGED = "%s changed their offer: take a good look before you confirm."
const COUNTDOWN = "Trade accepted! Changing a pet or cancelling a confirmation stops everything."
const SILENT = "Your connection isn't responding: nothing will be traded until it's back."

# --- État ---
var _trade_id: int = 0
# Inventaire du joueur (voir TradePets.gd), et la case de chaque groupe, dans le même ordre : les dernières ne sont pas encore créées
# juste après l'ouverture.
var _groups: Array = []
var _slots: Dictionary = {}
# Ce que donne le joueur : {clé du groupe: nombre de pets}, et la case de chacun.
var _given: Dictionary = {}
var _given_cells: Dictionary = {}
var _shown_received: Array = []
# Une proposition part vers le serveur, et une autre doit partir ensuite.
var _is_sending: bool = false
var _has_unsent_change: bool = false
var _is_confirming: bool = false
var _can_confirm_at_ms: int = 0
var _leave_dialog: ConfirmationDialog


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons, et suit le trade et l'inventaire.
func _ready():
	%SearchEdit.text_changed.connect(func(_text): _apply_search())
	%ConfirmButton.pressed.connect(_on_confirm_pressed)
	%LeaveButton.pressed.connect(close)
	DataManager.trade_changed.connect(_on_trade_changed)
	DataManager.inventory_updated.connect(_on_inventory_updated)

# 🔹 Tient le compte à rebours et les deux boutons à jour, et finit la liste des pets du joueur.
func _process(_delta: float):
	if visible:
		_update_buttons()
		_add_slots(SLOTS_PER_FRAME)


# --- Méthodes Publiques ---

# 🔹 Quitte le trade. S'il y a déjà des pets proposés, demande d'abord : un clic à côté ne doit pas tout annuler.
func close():
	if _given.is_empty() and _shown_received.is_empty():
		Backend.leave_trade()
		return
	if _leave_dialog != null:
		return
	_leave_dialog = ConfirmationDialog.new()
	_leave_dialog.title = "Leave the trade"
	_leave_dialog.dialog_text = tr("Leave the trade with %s?\nNobody loses any pets.") % DataManager.trade.partner
	add_child(_leave_dialog)
	_leave_dialog.confirmed.connect(Backend.leave_trade)
	_leave_dialog.canceled.connect(_forget_leave_dialog)
	_leave_dialog.popup_centered()


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Suit le trade : ouvre la fenêtre quand il commence, la ferme quand il se termine.
func _on_trade_changed():
	var trade = DataManager.trade
	if trade.is_empty():
		_forget_leave_dialog()
		hide()
		return
	if trade.id != _trade_id:
		_start(trade)
	if trade.received != _shown_received:
		_show_received(trade)
	if not _is_sending and _count_by_group(trade.given) != _given:
		# Un pet a disparu, ou une autre fenêtre du jeu a changé la proposition.
		_given = _count_by_group(trade.given)
		_show_given()
	_update_buttons()

# 🔹 L'inventaire a changé pendant le trade : refait la liste, et oublie les pets donnés qui n'y sont plus.
func _on_inventory_updated():
	if not visible:
		return
	_show_inventory(_slots.size())
	for key in _given.keys():
		_set_quantity(key, _given[key])

# 🔹 Donne un pet, ou l'enlève s'il est déjà donné.
func _on_slot_pressed(key: String):
	if _given.has(key):
		_set_quantity(key, 0)
	elif DataManager.is_kind_locked(_find_group(key).kind_key):
		DataManager.notify(tr(LOCKED_MESSAGE))
	else:
		_set_quantity(key, 1)

# 🔹 Valide les deux propositions, ou change d'avis. Une quantité encore en train d'être écrite compte d'abord : si elle change la
# proposition, ce clic ne valide rien, et le joueur valide ensuite ce qu'il voit.
func _on_confirm_pressed():
	get_viewport().gui_release_focus()
	if not _is_sending:
		_set_confirmed(not DataManager.trade.is_confirmed)

# 🔹 Le joueur efface une quantité : le trade ne doit pas se faire avec l'ancienne pendant qu'il écrit la nouvelle.
func _cancel_confirmation():
	while _is_confirming:
		await get_tree().process_frame
	if DataManager.trade.get("is_confirmed", false):
		_set_confirmed(false)

# 🔹 Envoie au serveur la validation du joueur, ou son changement d'avis, le bouton bloqué jusqu'à la réponse.
func _set_confirmed(is_confirmed: bool):
	if _is_confirming:
		return
	_is_confirming = true
	_update_buttons()
	await Backend.confirm_trade(is_confirmed)
	_is_confirming = false

# 🔹 Retire la question posée avant de quitter.
func _forget_leave_dialog():
	if _leave_dialog != null:
		_leave_dialog.queue_free()
		_leave_dialog = null


# --- Affichage ---

# 🔹 Prépare la fenêtre pour un nouveau trade.
func _start(trade: Dictionary):
	_trade_id = trade.id
	_given = {}
	_shown_received = []
	_has_unsent_change = false
	_can_confirm_at_ms = 0
	%HeaderLabel.text = tr("Trade with %s") % trade.partner
	%StatusLabel.text = HINT
	%SearchEdit.text = ""
	PetVisuals.clear_children(%ReceivedPets)
	show()
	# Le clavier ne garde aucun bouton du jeu, derrière.
	get_viewport().gui_release_focus()
	_show_inventory(SLOTS_PER_FRAME)
	_show_given()
	%ReceivedTitle.text = tr("%s gives") % trade.partner

# 🔹 Refait la liste des pets du joueur, avec ses premières cases : autant qu'avant, elle reste où le joueur l'a fait défiler.
func _show_inventory(slot_count: int):
	_groups = TradePets.get_inventory_groups()
	_slots.clear()
	PetVisuals.clear_children(%InventoryPets)
	_add_slots(slot_count)

# 🔹 Ajoute les cases suivantes de la liste.
func _add_slots(count: int):
	for group in _groups.slice(_slots.size(), _slots.size() + count):
		var slot = TradePets.add_slot(%InventoryPets, group, INVENTORY_SLOT_SIZE)
		slot.pressed.connect(_on_slot_pressed.bind(group.key))
		slot.show_given_mark(_given.get(group.key, 0))
		slot.visible = TradePets.matches(group, %SearchEdit.text)
		_slots[group.key] = slot

# 🔹 Montre seulement les pets qui correspondent à la recherche.
func _apply_search():
	for group in _groups.slice(0, _slots.size()):
		_slots[group.key].visible = TradePets.matches(group, %SearchEdit.text)

# 🔹 Montre ce que donne le joueur, sans refaire les cases déjà là : celle sous la souris reste en place.
func _show_given():
	for key in _given_cells.keys():
		if not _given.has(key):
			_given_cells[key].queue_free()
			%GivenPets.remove_child(_given_cells[key])
			_given_cells.erase(key)
	for key in _given:
		if not _given_cells.has(key):
			_given_cells[key] = CELL_SCENE.instantiate()
			%GivenPets.add_child(_given_cells[key])
			_given_cells[key].setup_own(_find_group(key))
			_given_cells[key].quantity_requested.connect(func(quantity): _set_quantity(key, quantity))
			_given_cells[key].quantity_cleared.connect(_cancel_confirmation)
		_given_cells[key].show_quantity(_given[key])
	for key in _slots:
		_slots[key].show_given_mark(_given.get(key, 0))
	%GivenTitle.text = "You give" if _given.is_empty() else tr("You give (%d)") % _get_given_count()

# 🔹 Montre ce que donne l'autre joueur. S'il vient de le changer, le dit, et laisse le temps de le voir avant de pouvoir valider.
func _show_received(trade: Dictionary):
	var groups = TradePets.read_rows(trade.received)
	_shown_received = trade.received
	PetVisuals.clear_children(%ReceivedPets)
	for group in groups:
		var cell = CELL_SCENE.instantiate()
		%ReceivedPets.add_child(cell)
		cell.setup(group)
	%ReceivedTitle.text = tr("%s gives") % trade.partner
	if not groups.is_empty():
		%ReceivedTitle.text += " (%d)" % TradePets.count_pets(groups)
	%StatusLabel.text = tr(CHANGED) % trade.partner
	_can_confirm_at_ms = Time.get_ticks_msec() + CONFIRM_DELAY_MS

# 🔹 Met à jour les deux boutons : qui a validé, et le compte à rebours quand les deux l'ont fait.
func _update_buttons():
	var trade = DataManager.trade
	if trade.is_empty():
		return
	var is_counting = trade.ends_at_ms > 0
	var seconds_left = TradeTexts.get_seconds_left(trade.ends_at_ms)
	var countdown = tr("Trading in %d s") % seconds_left if seconds_left > 0 else tr("Trading...")
	var is_empty = _given.is_empty() and trade.received.is_empty()
	var is_changing = _is_sending or Time.get_ticks_msec() < _can_confirm_at_ms
	%ConfirmButton.disabled = _is_confirming or (not trade.is_confirmed and (is_empty or is_changing))
	if trade.is_confirmed:
		_show_button(%ConfirmButton, tr("%s (click to cancel)") % (countdown if is_counting else tr("You confirmed")), CONFIRMED_COLOR)
	else:
		_show_button(%ConfirmButton, "Confirm", Color.WHITE)
	if is_counting:
		_show_button(%PartnerButton, countdown, CONFIRMED_COLOR)
		%StatusLabel.text = SILENT if Backend.is_line_silent() else COUNTDOWN
		return
	if trade.is_partner_confirmed:
		_show_button(%PartnerButton, tr("%s confirmed") % trade.partner, CONFIRMED_COLOR)
	else:
		_show_button(%PartnerButton, tr("%s hasn't confirmed yet") % trade.partner, WAITING_COLOR)
	if %StatusLabel.text in [COUNTDOWN, SILENT]:
		%StatusLabel.text = HINT

# 🔹 Change le texte et la couleur d'un bouton, seulement s'il dit autre chose : cette fonction passe à chaque image.
func _show_button(button: Button, text: String, color: Color):
	if button.text == text:
		return
	button.text = text
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(color_name, color)
	button.add_theme_color_override("font_disabled_color", color if button == %PartnerButton else Color(color, 0.5))


# --- Proposition du Joueur ---

# 🔹 Change le nombre de pets donnés d'un groupe (0 : aucun), sans dépasser ce que le joueur possède ni la limite d'un trade.
func _set_quantity(key: String, quantity: int):
	var group = _find_group(key)
	var others = _get_given_count() - _given.get(key, 0)
	if quantity > MAX_PETS - others:
		DataManager.notify(tr(TOO_MANY_MESSAGE) % MAX_PETS)
	var allowed = clampi(quantity, 0, mini(group.get("count", 0), MAX_PETS - others))
	if allowed == _given.get(key, 0):
		_show_given()
		return
	if allowed == 0:
		_given.erase(key)
	else:
		_given[key] = allowed
	_show_given()
	_send_given()

# 🔹 Envoie la proposition au serveur, puis de nouveau si elle a changé entre-temps. S'il la refuse, reprend la sienne.
func _send_given():
	_has_unsent_change = true
	if _is_sending:
		return
	_is_sending = true
	while _has_unsent_change and not DataManager.trade.is_empty():
		await get_tree().create_timer(SEND_DELAY).timeout
		if DataManager.trade.is_empty():
			break
		_has_unsent_change = false
		await Backend.offer_pets(_get_given_ids())
	_is_sending = false
	_has_unsent_change = false
	_on_trade_changed()

# 🔹 Retourne les numéros des pets que donne le joueur.
func _get_given_ids() -> Array:
	var pet_ids = []
	for key in _given:
		pet_ids.append_array(_find_group(key).get("pets", []).slice(0, _given[key]).map(func(pet): return pet.unique_id))
	return pet_ids

# 🔹 Compte des pets du joueur par groupe, à partir de leurs numéros.
func _count_by_group(pet_ids: Array) -> Dictionary:
	var counts = {}
	var wanted_ids = {}
	for pet_id in pet_ids:
		wanted_ids[pet_id] = true
	for group in _groups:
		var count = group.pets.filter(func(pet): return wanted_ids.has(pet.unique_id)).size()
		if count > 0:
			counts[group.key] = count
	return counts

# 🔹 Retourne le nombre de pets que donne le joueur.
func _get_given_count() -> int:
	return _given.values().reduce(func(total, quantity): return total + quantity, 0)

# 🔹 Retourne un groupe de l'inventaire, ou un dictionnaire vide s'il n'y est plus.
func _find_group(key: String) -> Dictionary:
	for group in _groups:
		if group.key == key:
			return group
	return {}
