# AchievementsMenu.gd
# Le menu des succès, et dans son deuxième onglet, la maîtrise des œufs (MasteryPage.gd).
extends "res://Scripts/OverlayMenu.gd"

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const SlotBadges = preload("res://Scripts/SlotBadges.gd")
const ROW_SCENE = preload("res://Scenes/AchievementRow.tscn")
const TAB_TITLES = ["Achievements", "Egg Mastery"]
const MASTERY_TAB = 1
const NO_TITLE_TEXT = "None"

# --- État ---
var _rows: Array = []
var _is_waiting: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Crée une ligne par succès (un seul palier : c'est un exploit), et suit leur avancée chaque seconde.
func _ready():
	for i in range(TAB_TITLES.size()):
		%Tabs.set_tab_title(i, TAB_TITLES[i])
	# Un serveur plus ancien ne connaît pas la maîtrise : le menu reste sans onglets.
	%Tabs.tabs_visible = not GameConfig.egg_mastery.is_empty()
	%Tabs.get_tab_bar().draw.connect(SlotBadges.draw_tab_marks.bind(%Tabs, has_new_mark))
	%CloseButton.pressed.connect(hide)
	%ClaimAllButton.pressed.connect(func(): _claim(Backend.claim_all_achievements))
	%TitleChoice.item_selected.connect(_on_title_selected)
	for achievement_id in GameConfig.achievements:
		var is_feat = GameConfig.achievements[achievement_id].tiers.size() == 1
		var row = ROW_SCENE.instantiate()
		(%FeatList if is_feat else %FamilyList).add_child(row)
		row.setup(achievement_id)
		row.claim_requested.connect(func(id): _claim(Backend.claim_achievement.bind(id)))
		_rows.append(row)
	visibility_changed.connect(_on_visibility_changed)
	DataManager.achievements_changed.connect(_refresh)
	var timer = Timer.new()
	timer.autostart = true
	timer.timeout.connect(_refresh_rows)
	add_child(timer)


# --- Méthodes Publiques ---

# 🔹 Indique si quelque chose est à réclamer dans un onglet.
func has_new_mark(tab: int) -> bool:
	return not (DataManager.ready_mastery if tab == MASTERY_TAB else DataManager.ready_tiers).is_empty()


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 À l'ouverture, met le menu à jour et prend le clavier (sans montrer de contour).
func _on_visibility_changed():
	if is_visible_in_tree():
		_refresh()
		%CloseButton.grab_focus(true)

# 🔹 Affiche le titre choisi dans la liste.
func _on_title_selected(index: int):
	await _run(Backend.set_title.bind(%TitleChoice.get_item_metadata(index)))


# --- Méthodes Internes ---

# 🔹 Réclame des récompenses, puis annonce ce que le joueur a reçu.
func _claim(request: Callable):
	var result = await _run(request)
	if result.ok:
		DataManager.notify("+ %s" % NumberFormat.format_reward(int(result.gems), result.permanent_luck))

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

# 🔹 Met à jour tout le menu, s'il est visible.
func _refresh():
	if not is_visible_in_tree():
		return
	%Tabs.get_tab_bar().queue_redraw()
	%ClaimAllButton.disabled = _is_waiting or DataManager.ready_tiers.is_empty()
	_refresh_titles()
	_refresh_rows()

# 🔹 Met à jour l'avancée de chaque succès, si le menu est visible.
func _refresh_rows():
	if is_visible_in_tree():
		for row in _rows:
			row.refresh(_is_waiting)

# 🔹 Remplit la liste des titres gagnés, rangés par succès, sur celui que le joueur affiche.
func _refresh_titles():
	%TitleChoice.disabled = _is_waiting
	# Reconstruire la liste pendant que le joueur la parcourt la refermerait.
	if %TitleChoice.get_popup().visible:
		return
	%TitleChoice.clear()
	_add_title(NO_TITLE_TEXT, {})
	for achievement_id in GameConfig.achievements:
		var tiers = GameConfig.achievements[achievement_id].tiers
		var claimed = mini(DataManager.get_claimed_tiers(achievement_id), tiers.size())
		if claimed > 0:
			%TitleChoice.add_separator(GameConfig.achievements[achievement_id].name)
		for i in range(claimed):
			_add_title(tiers[i].title, {"achievement_id": achievement_id, "tier": i + 1})

# 🔹 Ajoute un titre à la liste, et le sélectionne si c'est celui affiché.
func _add_title(text: String, title: Dictionary):
	%TitleChoice.add_item(text)
	var index = %TitleChoice.item_count - 1
	%TitleChoice.set_item_metadata(index, title)
	if title == DataManager.title:
		%TitleChoice.select(index)
