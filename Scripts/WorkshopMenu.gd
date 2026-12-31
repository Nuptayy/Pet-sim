# WorkshopMenu.gd
# L'Atelier : la poussière du joueur, et les relics qu'il fabrique et améliore avec.
extends "res://Scripts/OverlayMenu.gd"

# --- Constantes ---
const ROW_SCENE = preload("res://Scenes/RelicRow.tscn")

# --- État ---
var _rows: Array = []
var _is_waiting: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Crée une ligne par relic, les relics sans fin à part, et suit la poussière du joueur.
func _ready():
	%CloseButton.pressed.connect(hide)
	%HelpLabel.text = tr("Every egg you hatch gives %d Classic Dust. A deleted pet gives dust of its type: the rarer the pet, the more you get.") % GameConfig.dust_per_egg
	for relic_id in GameConfig.relics:
		var row = ROW_SCENE.instantiate()
		var list = %EndlessList if GameConfig.is_relic_endless(relic_id) else %RelicList
		list.add_child(row)
		row.setup(relic_id)
		row.upgrade_requested.connect(_on_upgrade_requested)
		row.auto_toggled.connect(_on_auto_toggled)
		_rows.append(row)
	%EndlessTitle.visible = %EndlessList.get_child_count() > 0
	visibility_changed.connect(_on_visibility_changed)
	DataManager.dust_changed.connect(_refresh)
	DataManager.relics_changed.connect(_refresh)


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 À l'ouverture, met le menu à jour et prend le clavier (sans montrer de contour).
func _on_visibility_changed():
	if is_visible_in_tree():
		_refresh()
		%CloseButton.grab_focus(true)

# 🔹 Achète le niveau suivant d'une relic, ou tous ceux que le joueur peut payer, les boutons bloqués jusqu'à la réponse du serveur.
func _on_upgrade_requested(relic_id: String, to_max: bool):
	if _is_waiting:
		return
	var old_level = DataManager.get_relic_level(relic_id)
	_is_waiting = true
	_refresh()
	var result = await Backend.upgrade_relic(relic_id, to_max)
	_is_waiting = false
	_refresh()
	if result.ok:
		_announce(relic_id, old_level, int(result.level))

# 🔹 Coche ou décoche une relic pour l'achat automatique, le menu bloqué jusqu'à la réponse du serveur. S'il refuse, la case revient.
func _on_auto_toggled(relic_id: String, is_wanted: bool):
	_is_waiting = true
	_refresh()
	await Backend.set_relic_choice(relic_id, is_wanted)
	_is_waiting = false
	_refresh()


# --- Méthodes Internes ---

# 🔹 Met à jour la poussière et chaque relic, si le menu est visible.
func _refresh():
	if not is_visible_in_tree():
		return
	%DustTable.show_owned()
	for row in _rows:
		row.refresh(_is_waiting)

# 🔹 Annonce une relic fabriquée, ou passée à un autre type. Des niveaux se voient déjà sur sa ligne.
func _announce(relic_id: String, old_level: int, new_level: int):
	var relic_name = GameConfig.relics[relic_id].name
	var type_name = GameConfig.get_relic_type(relic_id, new_level)
	if old_level == 0:
		DataManager.notify(tr("Relic crafted: %s!") % relic_name)
	elif type_name != GameConfig.get_relic_type(relic_id, old_level):
		DataManager.notify(tr("%s is now %s!") % [relic_name, type_name])
