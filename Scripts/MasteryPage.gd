# MasteryPage.gd
# L'onglet de la maîtrise des œufs : ce qu'elle donne déjà en tout, puis une ligne par œuf.
extends VBoxContainer

# --- Constantes ---
const MasteryTier = preload("res://Scripts/MasteryTier.gd")
const ROW_SCENE = preload("res://Scenes/MasteryRow.tscn")

# --- État ---
var _rows: Array = []
var _is_waiting: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte le bouton, et suit ce qui se réclame.
func _ready():
	%ClaimAllButton.pressed.connect(_claim.bind(""))
	visibility_changed.connect(_refresh)
	DataManager.achievements_changed.connect(_refresh)


# --- Méthodes Internes ---

# 🔹 Met tout l'onglet à jour, s'il est visible. Ses lignes ne sont créées qu'à la première ouverture : il faut dessiner chaque œuf.
func _refresh():
	if not is_visible_in_tree():
		return
	if _rows.is_empty():
		_create_rows()
	var bonuses = DataManager.get_mastery_bonuses()
	%BonusLabel.text = "     ".join(bonuses.keys().map(func(effect): return MasteryTier.format_bonus(effect, bonuses[effect])))
	%ClaimAllButton.disabled = _is_waiting or DataManager.ready_mastery.is_empty()
	for row in _rows:
		row.refresh(_is_waiting)

# 🔹 Crée une ligne par œuf du jeu, dans l'ordre.
func _create_rows():
	for egg_def in GameConfig.egg_definitions:
		var row = ROW_SCENE.instantiate()
		%RowList.add_child(row)
		row.setup(egg_def)
		row.claim_requested.connect(_claim)
		_rows.append(row)

# 🔹 Réclame les bonus d'un œuf, ou de tous (vide), les boutons bloqués jusqu'à la réponse du serveur, puis annonce ce que le joueur
# gagne en plus.
func _claim(egg_name: String):
	if _is_waiting:
		return
	var old_bonuses = DataManager.get_mastery_bonuses()
	_is_waiting = true
	_refresh()
	var result = await Backend.claim_mastery(egg_name)
	_is_waiting = false
	_refresh()
	if not result.ok:
		return
	var bonuses = DataManager.get_mastery_bonuses()
	var raised = bonuses.keys().filter(func(effect): return bonuses[effect] > old_bonuses[effect])
	DataManager.notify(", ".join(raised.map(func(effect): return MasteryTier.format_bonus(effect, bonuses[effect] - old_bonuses[effect]))))
