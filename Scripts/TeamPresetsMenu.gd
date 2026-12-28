# TeamPresetsMenu.gd
extends "res://Scripts/OverlayMenu.gd"

# --- Constantes ---
const ROW_SCENE = preload("res://Scenes/TeamPresetRow.tscn")

# --- État ---
var _is_waiting: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Crée une ligne par emplacement, même verrouillé, et suit tout ce qui change leur contenu.
func _ready():
	%CloseButton.pressed.connect(hide)
	for preset in range(1, DataManager.get_max_team_presets() + 1):
		var row = ROW_SCENE.instantiate()
		%RowList.add_child(row)
		row.setup(preset)
		row.load_requested.connect(_on_load_requested)
		row.save_requested.connect(_on_save_requested)
		row.purchase_requested.connect(_run.bind(Backend.buy_upgrade.bind("team_presets")))
	visibility_changed.connect(_on_visibility_changed)
	DataManager.team_presets_changed.connect(_refresh)
	DataManager.equipped_pets_changed.connect(_refresh)
	DataManager.inventory_updated.connect(_refresh)
	DataManager.upgrades_changed.connect(_refresh)
	DataManager.gems_updated.connect(func(_new_gem_count): _refresh())


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 À l'ouverture, met les lignes à jour et prend le clavier (sans montrer de contour).
func _on_visibility_changed():
	if is_visible_in_tree():
		_refresh()
		%CloseButton.grab_focus(true)

# 🔹 Équipe une équipe enregistrée, puis ferme le menu pour la montrer.
func _on_load_requested(preset: int):
	var result = await _run(Backend.load_team_preset.bind(preset))
	if result.ok:
		hide()

# 🔹 Enregistre l'équipe actuelle, après confirmation si une autre équipe est déjà à cette place.
func _on_save_requested(preset: int):
	if not DataManager.team_presets.has(preset):
		_run(Backend.save_team_preset.bind(preset))
		return
	var dialog = ConfirmationDialog.new()
	dialog.title = "Enregistrer"
	dialog.dialog_text = "Remplacer l'équipe %d par ton équipe actuelle ?" % preset
	dialog.cancel_button_text = "Annuler"
	add_child(dialog)
	dialog.confirmed.connect(func(): _run(Backend.save_team_preset.bind(preset)))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()


# --- Méthodes Internes ---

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

# 🔹 Met à jour toutes les lignes, si le menu est visible.
func _refresh():
	if not is_visible_in_tree():
		return
	var unlocked_count = DataManager.get_team_preset_count()
	for i in range(%RowList.get_child_count()):
		var row = %RowList.get_child(i)
		if i < unlocked_count:
			row.show_team(_is_waiting)
		else:
			row.show_locked(i == unlocked_count, _is_waiting)
