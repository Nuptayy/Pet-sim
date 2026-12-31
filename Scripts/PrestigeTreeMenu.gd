# PrestigeTreeMenu.gd
# L'arbre de prestige, payé en points : des étages de nodes séparés par des murs, de bas en haut, et le rebirth tout en haut.
# Un node est rangé par sa place Vector2i(étage, rang), rang 0 pour le mur de l'étage.
extends "res://Scripts/OverlayMenu.gd"

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const Dust = preload("res://Scripts/Dust.gd")
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const TreeTexts = preload("res://Scripts/TreeTexts.gd")
const TreeNode = preload("res://Scripts/TreeNode.gd")
const NODE_SCENE = preload("res://Scenes/TreeNode.tscn")
const COLUMNS = 5
const CELL_SIZE = Vector2(170, 132)
const WALL_WIDTH = 330.0
# Place du rebirth : aucun étage n'a ce numéro.
const REBIRTH_PLACE = Vector2i.ZERO
# Conseil du bas de l'écran, sans puis avec l'arbre automatique.
const HINT = "Double-click a node to buy it: it's yours until your next rebirth. Tip: get all the Coins nodes, they speed you up the most."
const AUTO_HINT = "Tick a node to buy it first: it counts for all the nodes of its kind, in the whole tree. Double-click a node to buy it yourself."

# --- État ---
var _nodes: Dictionary = {}
# Paires de places reliées : [celle du bas, celle du haut].
var _links: Array = []
var _built_rebirths: int = -1
var _selected_place: Vector2i = DataManager.FIRST_PRESTIGE_NODE
var _is_waiting: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons, crée une case à cocher par confort, et suit les points et les nodes du joueur.
func _ready():
	%CloseButton.pressed.connect(hide)
	%Details.purchase_requested.connect(_on_purchase_requested)
	%Tree.draw.connect(_draw_links)
	for comfort_id in GameConfig.rebirth.comforts:
		_add_comfort(comfort_id)
	for gift in GameConfig.rebirth.gifts:
		_add_gift(gift)
	for ratio in DataManager.AUTO_PRESTIGE_RATIOS:
		%AutoPrestigeChoice.add_item(tr("From %s points") % NumberFormat.format_bonus(ratio))
	%AutoPrestigeChoice.item_selected.connect(_on_auto_prestige_ratio_selected)
	visibility_changed.connect(_on_visibility_changed)
	DataManager.prestige_changed.connect(_refresh)


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 À l'ouverture, met l'arbre à jour, montre le dernier étage ouvert et prend le clavier (sans montrer de contour).
func _on_visibility_changed():
	if not is_visible_in_tree():
		return
	_refresh()
	%CloseButton.grab_focus(true)
	await get_tree().process_frame
	_scroll_to_last_open_floor()

# 🔹 Montre la fiche d'un node.
func _select(place: Vector2i):
	_selected_place = place
	_refresh()

# 🔹 Achète le node choisi. Le rebirth demande d'abord une confirmation.
func _on_purchase_requested():
	if _selected_place == REBIRTH_PLACE:
		_ask_rebirth_confirmation()
	else:
		_run(Backend.buy_prestige_node.bind(_selected_place))

# 🔹 Allume ou éteint un confort. La case montre ensuite ce que le serveur a gardé.
func _on_comfort_toggled(is_on: bool, comfort_id: String):
	_run(Backend.set_comfort.bind(comfort_id, is_on))

# 🔹 Coche ou décoche les nodes du même effet pour l'arbre automatique, et montre la fiche de celui-ci : elle dit ce que ça change.
func _on_auto_box_pressed(place: Vector2i):
	_selected_place = place
	var effect = GameConfig.get_prestige_node(place.x, place.y).effect
	_run(Backend.set_tree_choice.bind(effect, not effect in DataManager.wanted_effects))

# 🔹 Retient à partir de quel gain le prestige automatique part, sur ce PC.
func _on_auto_prestige_ratio_selected(index: int):
	SaveManager.update_setting("gameplay/auto_prestige_ratio", DataManager.AUTO_PRESTIGE_RATIOS[index])


# --- Rebirth ---

# 🔹 Rappelle ce que le rebirth remet à zéro, puis le fait si le joueur confirme.
func _ask_rebirth_confirmation():
	var dialog = ConfirmationDialog.new()
	dialog.title = "Rebirth %d" % (DataManager.rebirths + 1)
	dialog.dialog_text = _get_rebirth_question()
	dialog.ok_button_text = "Rebirth"
	add_child(dialog)
	dialog.confirmed.connect(_do_rebirth)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

# 🔹 Fait le rebirth, puis annonce ce qu'il débloque et la poussière des pets perdus. L'arbre se reconstruit avec un étage de plus, vu d'en bas.
func _do_rebirth():
	var unlocks = _get_rebirth_unlocks()
	var result = await _run(Backend.rebirth)
	if not result.ok:
		return
	_selected_place = DataManager.FIRST_PRESTIGE_NODE
	_refresh()
	DataManager.notify(Dust.add_line(tr("Rebirth %d!\n%s") % [DataManager.rebirths, ", ".join(unlocks)], result.dust))
	await get_tree().process_frame
	_scroll_to_last_open_floor()

# 🔹 Liste ce que le prochain rebirth multiplie pour toujours, puis ce qu'il débloque.
func _get_rebirth_gains() -> Array:
	return [
		tr("Coins x%s forever") % NumberFormat.format_gain(GameConfig.rebirth.coins),
		tr("Secrets x%s forever") % NumberFormat.format_gain(GameConfig.rebirth.secret_luck)
	] + _get_rebirth_unlocks()

# 🔹 Liste ce que le prochain rebirth débloque : un œuf, un étage de l'arbre, un confort ou un cadeau (les derniers n'ont pas tout).
func _get_rebirth_unlocks() -> Array:
	var rebirth_number = DataManager.rebirths + 1
	var unlocks = []
	for egg_def in GameConfig.egg_definitions:
		if egg_def.available and egg_def.rebirths == rebirth_number:
			unlocks.append(egg_def.name)
	var next_floor = GameConfig.prestige.start_floors + rebirth_number
	if next_floor <= GameConfig.prestige.floors.size():
		unlocks.append(tr("Tier %d of the tree") % (next_floor - 1))
	if rebirth_number <= GameConfig.rebirth.comforts.size():
		unlocks.append(tr(TreeTexts.COMFORTS.get(GameConfig.rebirth.comforts[rebirth_number - 1], [TreeTexts.HIDDEN_NAME])[0]))
	for gift in GameConfig.rebirth.gifts:
		if gift.rebirths == rebirth_number:
			unlocks.append(TreeTexts.get_gift_text(gift))
	return unlocks


# --- Conforts ---

# 🔹 Ajoute la case à cocher d'un confort.
func _add_comfort(comfort_id: String):
	var checkbox = CheckBox.new()
	checkbox.name = comfort_id
	checkbox.tooltip_text = TreeTexts.COMFORTS.get(comfort_id, ["", ""])[1]
	checkbox.toggled.connect(_on_comfort_toggled.bind(comfort_id))
	%ComfortList.add_child(checkbox)

# 🔹 Ajoute un cadeau des rebirths à la liste : rien à allumer, il se coche tout seul une fois reçu.
func _add_gift(gift: Dictionary):
	var checkbox = CheckBox.new()
	checkbox.name = gift.effect
	checkbox.tooltip_text = TreeTexts.GIFTS.get(gift.effect, ["", ""])[1]
	checkbox.disabled = true
	%ComfortList.add_child(checkbox)

# 🔹 Met à jour les conforts : allumé, éteint, ou le rebirth qui le débloque.
func _refresh_comforts():
	for i in range(GameConfig.rebirth.comforts.size()):
		var comfort_id = GameConfig.rebirth.comforts[i]
		var checkbox = %ComfortList.get_node(comfort_id)
		var is_unlocked = DataManager.is_comfort_unlocked(comfort_id)
		checkbox.text = tr(TreeTexts.COMFORTS.get(comfort_id, [TreeTexts.HIDDEN_NAME])[0])
		if not is_unlocked:
			checkbox.text += "  (rebirth %d)" % (i + 1)
		checkbox.disabled = not is_unlocked or _is_waiting
		checkbox.set_pressed_no_signal(comfort_id in DataManager.comforts)
	for gift in GameConfig.rebirth.gifts:
		var checkbox = %ComfortList.get_node(gift.effect)
		var is_received = gift.rebirths <= DataManager.rebirths
		checkbox.text = TreeTexts.get_gift_text(gift)
		if not is_received:
			checkbox.text += "  (rebirth %d)" % gift.rebirths
		checkbox.set_pressed_no_signal(is_received)
	%AutoPrestigeChoice.visible = "auto_prestige" in DataManager.comforts
	%AutoPrestigeChoice.select(DataManager.AUTO_PRESTIGE_RATIOS.find(DataManager.get_auto_prestige_ratio()))


# 🔹 Écrit ce qu'un rebirth fait perdre. Les pets gardés par l'arbre le passent, mais l'arbre, lui, repart de zéro : le prestige
# suivant les prend, sauf si ce rebirth permet de tous les garder.
func _get_rebirth_question() -> String:
	var lines = [tr("Your Prestige Tree, your points, your Coins and your normal pets start over from zero.")]
	var kept_pets = int(DataManager.bonuses.kept_pets)
	if kept_pets > 0 and DataManager.does_next_rebirth_keep_pets():
		lines.append(tr("The normal pets your tree keeps come with you."))
	elif kept_pets == 1:
		lines.append(tr("Your best normal pet comes with you, until your next prestige."))
	elif kept_pets > 1:
		lines.append(tr("Your %d best normal pets come with you, until your next prestige.") % kept_pets)
	lines.append(tr("Everything else stays. Do the rebirth?"))
	return "\n".join(lines)


# --- Construction de l'Arbre ---

# 🔹 Place les étages que le joueur peut ouvrir, de bas en haut. Le tronc d'un étage est son mur ; celui du premier étage est
# le premier node de l'arbre, à acheter avant tous les autres.
func _build():
	PetVisuals.clear_children(%Tree)
	_nodes.clear()
	_links.clear()
	_built_rebirths = DataManager.rebirths
	var rows = []
	for floor_number in range(1, DataManager.get_reachable_floors() + 1):
		var last_rank = GameConfig.prestige.floors[floor_number - 1].size() - 1
		var trunk_rank = 1 if floor_number == 1 else 0
		rows.append([Vector2i(floor_number, trunk_rank)])
		for first_rank in range(trunk_rank + 1, last_rank + 1, COLUMNS):
			var ranks = range(first_rank, mini(first_rank + COLUMNS, last_rank + 1))
			rows.append(ranks.map(func(rank): return Vector2i(floor_number, rank)))
	if DataManager.get_rebirth_cost() >= 0:
		rows.append([REBIRTH_PLACE])
	%Tree.custom_minimum_size = Vector2(COLUMNS, rows.size()) * CELL_SIZE
	for i in range(rows.size()):
		_add_row(rows[i], (rows.size() - 1 - i) * CELL_SIZE.y)
		if i > 0:
			_link_rows(rows[i - 1], rows[i])

# 🔹 Ajoute une ligne de nodes, centrée. Un mur est plus large.
func _add_row(places: Array, y: float):
	for i in range(places.size()):
		var node = NODE_SCENE.instantiate()
		if places[i].y == 0:
			node.custom_minimum_size.x = WALL_WIDTH
		%Tree.add_child(node)
		var center_x = %Tree.custom_minimum_size.x / 2.0 + (i - (places.size() - 1) / 2.0) * CELL_SIZE.x
		node.position = Vector2(center_x - node.custom_minimum_size.x / 2.0, y + (CELL_SIZE.y - node.custom_minimum_size.y) / 2.0)
		node.pressed.connect(_select.bind(places[i]))
		node.purchase_requested.connect(_on_purchase_requested)
		node.auto_box_pressed.connect(_on_auto_box_pressed.bind(places[i]))
		_nodes[places[i]] = node

# 🔹 Relie deux lignes : un tronc à toute la ligne, sinon chaque node à celui de la même colonne.
func _link_rows(low_row: Array, high_row: Array):
	if low_row.size() == 1:
		_links.append_array(high_row.map(func(place): return [low_row[0], place]))
	elif high_row.size() == 1:
		_links.append_array(low_row.map(func(place): return [place, high_row[0]]))
	else:
		for i in range(mini(low_row.size(), high_row.size())):
			_links.append([low_row[i], high_row[i]])

# 🔹 Descend ou monte la vue jusqu'au dernier étage ouvert.
func _scroll_to_last_open_floor():
	var last_floor = 1
	while DataManager.is_floor_open(last_floor + 1):
		last_floor += 1
	var places = _nodes.keys().filter(func(place): return place.x == last_floor)
	var middle_y = places.reduce(func(total, place): return total + _nodes[place].position.y, 0.0) / places.size()
	%Scroll.scroll_vertical = int(middle_y + (CELL_SIZE.y - %Scroll.size.y) / 2.0)


# --- Mise à Jour ---

# 🔹 Envoie une demande au serveur, les boutons bloqués jusqu'à la réponse.
func _run(request: Callable) -> Dictionary:
	if _is_waiting:
		return {"ok": false}
	_is_waiting = true
	_refresh()
	var result = await request.call()
	_is_waiting = false
	_refresh()
	return result

# 🔹 Met à jour tout le menu, s'il est visible. Un rebirth ajoute un étage : l'arbre est reconstruit.
func _refresh():
	if not is_visible_in_tree():
		return
	if _built_rebirths != DataManager.rebirths:
		_build()
	%PointsLabel.text = TreeTexts.format_points(DataManager.prestige_points)
	%RebirthsLabel.text = tr("Rebirths: %d / %d") % [DataManager.rebirths, GameConfig.rebirth.costs.size()]
	%HintLabel.text = AUTO_HINT if DataManager.is_tree_automatic() else HINT
	for place in _nodes:
		_refresh_node(place)
	_refresh_details()
	_refresh_comforts()
	%Tree.queue_redraw()

# 🔹 Met à jour un node : son effet et son prix.
func _refresh_node(place: Vector2i):
	var node = _nodes[place]
	node.set_selected(place == _selected_place)
	if place == REBIRTH_PLACE:
		var rebirth_cost = DataManager.get_rebirth_cost()
		var rebirth_state = TreeNode.find_state(false, DataManager.can_rebirth(), DataManager.prestige_points >= rebirth_cost)
		node.show_content(rebirth_state, TreeTexts.get_icon("rebirth"), "Rebirth %d" % (DataManager.rebirths + 1), _get_price_text(place, rebirth_cost))
		return
	var node_def = GameConfig.get_prestige_node(place.x, place.y)
	var is_bought = DataManager.prestige_nodes.has(place)
	var state = TreeNode.find_state(is_bought, DataManager.can_buy_prestige_node(place), DataManager.prestige_points >= node_def.cost)
	if not _is_revealed(place):
		state = TreeNode.State.HIDDEN
	var title = TreeTexts.get_effect_name(node_def)
	if place.y == 0:
		title = tr("Tier %d: %s") % [place.x - 1, title]
	node.show_content(state, TreeTexts.get_icon(node_def.effect), title, "Bought" if is_bought else _get_price_text(place, int(node_def.cost)))
	node.show_auto_box(DataManager.is_tree_automatic() and place.y > 0 and _is_revealed(place), node_def.effect in DataManager.wanted_effects, TreeTexts.AUTO_BOX_TOOLTIP)

# 🔹 Écrit le prix d'un node. Un mur ou un rebirth qui attend encore des nodes dit aussi combien, et combien le joueur en a.
func _get_price_text(place: Vector2i, cost: int) -> String:
	var price = TreeTexts.format_points(cost)
	if place.y > 0 or DataManager.is_floor_done(_get_floor_below(place)):
		return price
	var needed_nodes = GameConfig.prestige.nodes_per_gate
	return tr("%s, after %d nodes (%d / %d)") % [price, needed_nodes, DataManager.count_floor_nodes(_get_floor_below(place)), needed_nodes]

# 🔹 Retourne l'étage juste en dessous d'un mur, ou du rebirth.
func _get_floor_below(place: Vector2i) -> int:
	return DataManager.get_reachable_floors() if place == REBIRTH_PLACE else place.x - 1

# 🔹 Un mur se révèle quand l'étage d'avant est ouvert, et les nodes d'un étage quand son mur est acheté.
func _is_revealed(place: Vector2i) -> bool:
	return place == REBIRTH_PLACE or DataManager.is_floor_open(maxi(1, place.x - 1) if place.y == 0 else place.x)

# 🔹 Remplit la fiche du node choisi.
func _refresh_details():
	if _selected_place == REBIRTH_PLACE and DataManager.get_rebirth_cost() < 0:
		_selected_place = DataManager.FIRST_PRESTIGE_NODE
	if not _is_revealed(_selected_place):
		%Details.show_hidden()
		return
	if _selected_place == REBIRTH_PLACE:
		var description = "Resets your Prestige Tree, points, Coins and normal pets. In return:"
		%Details.show_node(TreeTexts.get_icon("rebirth"), "Rebirth %d" % (DataManager.rebirths + 1), description, "\n".join(_get_rebirth_gains()), _get_requirement_text(_selected_place))
		_show_price("Rebirth", DataManager.get_rebirth_cost(), DataManager.can_rebirth())
		return
	var node_def = GameConfig.get_prestige_node(_selected_place.x, _selected_place.y)
	var title = TreeTexts.get_effect_name(node_def)
	var status = TreeTexts.get_auto_text(_selected_place)
	if _selected_place.y == 0:
		status = (tr("Tier %d: it opens the %d nodes above") % [_selected_place.x - 1, GameConfig.prestige.floors[_selected_place.x - 1].size() - 1] + "\n" + status).strip_edges()
	%Details.show_node(TreeTexts.get_icon(node_def.effect), title, TreeTexts.get_effect_description(node_def), status, _get_requirement_text(_selected_place))
	if DataManager.prestige_nodes.has(_selected_place):
		%Details.show_purchase("Bought", false)
	else:
		_show_price("Buy", int(node_def.cost), DataManager.can_buy_prestige_node(_selected_place))

# 🔹 Écrit un prix en points sur le bouton de la fiche.
func _show_price(action: String, cost: int, can_buy: bool):
	%Details.show_purchase(tr("%s: %s") % [tr(action), TreeTexts.format_points(cost)], can_buy and DataManager.prestige_points >= cost and not _is_waiting)

# 🔹 Explique ce qu'il manque pour ouvrir un node, ou rien s'il est ouvert ou déjà acheté.
func _get_requirement_text(place: Vector2i) -> String:
	var is_rebirth = place == REBIRTH_PLACE
	if DataManager.prestige_nodes.has(place) or (DataManager.can_rebirth() if is_rebirth else DataManager.can_buy_prestige_node(place)):
		return ""
	if place.y > 0:
		return tr("Buy the first node first, at the very bottom")
	var low_floor = _get_floor_below(place)
	return tr("First, get %d of the %d nodes right below (you have %d)") % [GameConfig.prestige.nodes_per_gate, GameConfig.prestige.floors[low_floor - 1].size() - 1, DataManager.count_floor_nodes(low_floor)]

# 🔹 Relie les nodes en angles droits, de la couleur de celui du haut. Vers un mur encore fermé, seuls les liens des nodes achetés
# sont dorés : on voit ce qu'il manque.
func _draw_links():
	var links = []
	for link in _links:
		var low_node = _nodes[link[0]]
		var high_node = _nodes[link[1]]
		var state = TreeNode.State.DONE if link[1].y == 0 and low_node.state == TreeNode.State.DONE else high_node.state
		var start = low_node.position + Vector2(low_node.size.x / 2.0, 0.0)
		var end = high_node.position + Vector2(high_node.size.x / 2.0, high_node.size.y)
		var middle_y = (start.y + end.y) / 2.0
		links.append({"state": state, "points": [start, Vector2(start.x, middle_y), Vector2(end.x, middle_y), end]})
	TreeNode.draw_links(%Tree, links)
