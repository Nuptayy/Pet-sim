# GemTreeMenu.gd
# Le Gem Tree : les améliorations payées en Gems, un node par stat. Chaque node s'ouvre quand celui d'avant a assez de niveaux.
extends "res://Scripts/OverlayMenu.gd"

# --- Signaux ---
signal prestige_tree_requested

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const TreeTexts = preload("res://Scripts/TreeTexts.gd")
const TreeNode = preload("res://Scripts/TreeNode.gd")
const NODE_SCENE = preload("res://Scenes/TreeNode.tscn")
const CELL_SIZE = Vector2(190, 126)

# --- État ---
var _nodes: Dictionary = {}
var _selected_id: String = ""
var _is_waiting: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Place un node par amélioration, et suit les Gems, les niveaux et les points de prestige.
func _ready():
	%CloseButton.pressed.connect(hide)
	%PrestigeTreeButton.pressed.connect(func(): prestige_tree_requested.emit())
	%Details.purchase_requested.connect(_buy_selected)
	%Tree.draw.connect(_draw_links)
	var tree_size = Vector2.ZERO
	for upgrade_id in GameConfig.gem_upgrades:
		var node = NODE_SCENE.instantiate()
		%Tree.add_child(node)
		node.position = Vector2(GameConfig.gem_upgrades[upgrade_id].position) * CELL_SIZE
		node.pressed.connect(_select.bind(upgrade_id))
		node.purchase_requested.connect(_buy_selected)
		_nodes[upgrade_id] = node
		tree_size = tree_size.max(node.position + node.custom_minimum_size)
	%Tree.custom_minimum_size = tree_size
	_selected_id = GameConfig.gem_upgrades.keys()[0]
	visibility_changed.connect(_on_visibility_changed)
	DataManager.gems_updated.connect(func(_new_gem_count): _refresh())
	DataManager.upgrades_changed.connect(_refresh)
	DataManager.prestige_changed.connect(_refresh)


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 À l'ouverture, met l'arbre à jour et prend le clavier (sans montrer de contour).
func _on_visibility_changed():
	if is_visible_in_tree():
		_refresh()
		%CloseButton.grab_focus(true)

# 🔹 Montre la fiche d'un node.
func _select(upgrade_id: String):
	_selected_id = upgrade_id
	_refresh()

# 🔹 Achète un niveau du node choisi, le bouton bloqué jusqu'à la réponse du serveur.
func _buy_selected():
	if _is_waiting:
		return
	_is_waiting = true
	_refresh()
	await Backend.buy_upgrade(_selected_id)
	_is_waiting = false
	_refresh()


# --- Méthodes Internes ---

# 🔹 Met à jour les Gems, chaque node et la fiche, si le menu est visible.
func _refresh():
	if not is_visible_in_tree():
		return
	%GemsLabel.text = "%s Gems" % NumberFormat.format_exact(DataManager.gems)
	%PrestigeTreeButton.visible = DataManager.prestiges > 0
	%PrestigeBadge.visible = DataManager.has_affordable_node()
	for upgrade_id in _nodes:
		_refresh_node(upgrade_id)
	_refresh_details()
	%Tree.queue_redraw()

# 🔹 Met à jour un node : son niveau et son prix, ou ce qui l'ouvre.
func _refresh_node(upgrade_id: String):
	var node = _nodes[upgrade_id]
	var is_maxed = DataManager.is_upgrade_maxed(upgrade_id)
	var is_open = DataManager.is_upgrade_open(upgrade_id)
	var state = TreeNode.find_state(is_maxed, is_open, DataManager.gems >= DataManager.get_upgrade_cost(upgrade_id))
	if not _is_revealed(upgrade_id):
		state = TreeNode.State.HIDDEN
	var details = "MAX"
	if not is_open:
		var requires = GameConfig.gem_upgrades[upgrade_id].requires
		details = "%s %d" % [tr(GameConfig.gem_upgrades[requires.upgrade].name), requires.level]
	elif not is_maxed:
		details = "%d / %d  •  %s" % [
			DataManager.get_upgrade_level(upgrade_id), GameConfig.get_upgrade_max_level(upgrade_id),
			NumberFormat.format_short(DataManager.get_upgrade_cost(upgrade_id))
		]
	node.show_content(state, TreeTexts.get_icon(upgrade_id), GameConfig.gem_upgrades[upgrade_id].name, details)
	node.set_selected(upgrade_id == _selected_id)

# 🔹 Un node se révèle quand celui d'avant est ouvert : le joueur voit toujours où mène chaque branche.
func _is_revealed(upgrade_id: String) -> bool:
	var requires = GameConfig.gem_upgrades[upgrade_id].requires
	return DataManager.is_upgrade_open(upgrade_id) or DataManager.is_upgrade_open(requires.upgrade)

# 🔹 Remplit la fiche du node choisi.
func _refresh_details():
	if not _is_revealed(_selected_id):
		%Details.show_hidden()
		return
	var level = DataManager.get_upgrade_level(_selected_id)
	var is_maxed = DataManager.is_upgrade_maxed(_selected_id)
	var status = tr("Level %d / %d") % [level, GameConfig.get_upgrade_max_level(_selected_id)]
	var bonus_text = TreeTexts.get_upgrade_bonus_text(_selected_id, level)
	if not bonus_text.is_empty():
		status += "\n%s" % bonus_text
		if not is_maxed:
			status += "  →  %s" % TreeTexts.get_upgrade_bonus_text(_selected_id, level + 1)
	var effect_text = TreeTexts.get_current_effect_text(_selected_id)
	if not effect_text.is_empty():
		status += "\n%s" % effect_text
	var upgrade_def = GameConfig.gem_upgrades[_selected_id]
	%Details.show_node(TreeTexts.get_icon(_selected_id), upgrade_def.name, upgrade_def.description, status, TreeTexts.get_requirement_text(_selected_id))
	if is_maxed:
		%Details.show_purchase("Max level", false)
		return
	var cost = DataManager.get_upgrade_cost(_selected_id)
	var can_buy = DataManager.is_upgrade_open(_selected_id) and DataManager.gems >= cost and not _is_waiting
	%Details.show_purchase(tr("Upgrade: %s Gems") % NumberFormat.format_exact(cost), can_buy)

# 🔹 Relie chaque node à celui qui l'ouvre, en angles droits, de la couleur du node.
func _draw_links():
	var links = []
	for upgrade_id in _nodes:
		var requires = GameConfig.gem_upgrades[upgrade_id].requires
		if requires.is_empty():
			continue
		var from_node = _nodes[requires.upgrade]
		var to_node = _nodes[upgrade_id]
		var start = from_node.position + Vector2(from_node.size.x, from_node.size.y / 2.0)
		var end = to_node.position + Vector2(0.0, to_node.size.y / 2.0)
		var middle_x = (start.x + end.x) / 2.0
		links.append({"state": to_node.state, "points": [start, Vector2(middle_x, start.y), Vector2(middle_x, end.y), end]})
	TreeNode.draw_links(%Tree, links)
