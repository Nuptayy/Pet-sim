# WorkshopMenu.gd
# L'Atelier : la poussière du joueur, et les relics qu'il fabrique et améliore avec.
extends "res://Scripts/OverlayMenu.gd"

# --- Constantes ---
const ROW_SCENE = preload("res://Scenes/RelicRow.tscn")

# --- État ---
var _rows: Array = []
var _is_waiting: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Crée une ligne par relic, et suit la poussière du joueur.
func _ready():
	%CloseButton.pressed.connect(hide)
	%HelpLabel.text = "Chaque œuf ouvert donne %d Classic Dust. Un pet supprimé donne de la poussière de son type : plus il est rare, plus il en donne." % GameConfig.dust_per_egg
	for relic_id in GameConfig.relics:
		var row = ROW_SCENE.instantiate()
		%RelicList.add_child(row)
		row.setup(relic_id)
		row.upgrade_requested.connect(_on_upgrade_requested)
		_rows.append(row)
	visibility_changed.connect(_on_visibility_changed)
	DataManager.dust_changed.connect(_refresh)
	DataManager.relics_changed.connect(_refresh)


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 À l'ouverture, met le menu à jour et prend le clavier (sans montrer de contour).
func _on_visibility_changed():
	if is_visible_in_tree():
		_refresh()
		%CloseButton.grab_focus(true)

# 🔹 Achète le niveau suivant d'une relic, les boutons bloqués jusqu'à la réponse du serveur.
func _on_upgrade_requested(relic_id: String):
	if _is_waiting:
		return
	var old_level = DataManager.get_relic_level(relic_id)
	_is_waiting = true
	_refresh()
	var result = await Backend.upgrade_relic(relic_id)
	_is_waiting = false
	_refresh()
	if result.ok:
		_announce(relic_id, old_level, int(result.level))


# --- Méthodes Internes ---

# 🔹 Met à jour la poussière et chaque relic, si le menu est visible.
func _refresh():
	if not is_visible_in_tree():
		return
	%DustTable.show_owned()
	for row in _rows:
		row.refresh(_is_waiting)

# 🔹 Annonce une relic fabriquée, ou passée au type suivant. Un simple niveau se voit déjà sur sa ligne.
func _announce(relic_id: String, old_level: int, new_level: int):
	var relic_name = GameConfig.relics[relic_id].name
	var type_name = GameConfig.get_relic_type(relic_id, new_level)
	if old_level == 0:
		DataManager.notify("Relic fabriquée : %s !" % relic_name)
	elif type_name != GameConfig.get_relic_type(relic_id, old_level):
		DataManager.notify("%s devient %s !" % [relic_name, type_name])
