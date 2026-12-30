# IndexScreen.gd
extends "res://Scripts/OverlayMenu.gd"

# --- Constantes ---
const INDEX_SLOT_SCENE = preload("res://Scenes/IndexSlot.tscn")
const INDEX_REWARD_PANEL_SCENE = preload("res://Scenes/IndexRewardPanel.tscn")
const OtherPets = preload("res://Scripts/OtherPets.gd")
const NEW_MARK_TEXTURE = preload("res://Assets/UI/new_mark.svg")
const NEW_MARK_SIZE = 13.0
const PETS_PER_ROW = 6
const OWN_INDEX_TITLE = "Pet Index"

# --- Références aux Nœuds ---
@onready var tab_container: TabContainer = %IndexTabContainer
@onready var close_button: Button = %CloseButton

# --- État ---
# Index montré : celui d'un autre joueur, en lecture seule, ou vide pour celui du joueur.
var _visited_index: Dictionary = {}
var _new_slots: Dictionary = {}
var _opened_types: Dictionary = {}
var _seen_pets: Dictionary = {}


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les signaux de base du panneau.
func _ready():
	close_button.pressed.connect(hide)
	visibility_changed.connect(_on_visibility_changed)
	tree_exiting.connect(_end_visit)
	tab_container.tab_changed.connect(func(_tab): _on_tab_shown())
	tab_container.get_tab_bar().draw.connect(_draw_new_marks)

# 🔹 Fermer le jeu termine aussi la visite, tant que la requête peut encore partir.
func _notification(what: int):
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_end_visit()

# 🔹 Tab passe au type suivant, Maj+Tab au précédent (en boucle).
func _input(event: InputEvent):
	if not is_visible_in_tree() or not Backend.get_connection_trouble().is_empty():
		return
	var step = 0
	if event.is_action_pressed("Shift_Tab", false, true):
		step = -1
	elif event.is_action_pressed("Tab", false, true):
		step = 1
	var count = tab_container.get_tab_count()
	if step == 0 or count < 2:
		return
	tab_container.current_tab = posmod(tab_container.current_tab + step, count)
	get_viewport().set_input_as_handled()


# --- Méthodes Publiques ---

# 🔹 Ouvre l'index d'un autre joueur, rangé comme DataManager.get_own_index(), en lecture seule.
func show_player_index(pseudo: String, index: Dictionary):
	_visited_index = index
	%TitleLabel.text = tr("%s's Index") % pseudo
	show()

# 🔹 Indique si l'index montré est celui du joueur, et pas celui d'un autre.
func is_own_index() -> bool:
	return _visited_index.is_empty()

# 🔹 Construit ou reconstruit les onglets de l'index, en gardant celui qui est ouvert. Chacun se remplit quand il est montré :
# avec des centaines de pets, tout remplir d'un coup se sentirait.
func build_index():
	var previous_tab = tab_container.current_tab
	tab_container.set_block_signals(true)
	for child in tab_container.get_children():
		child.free()
	_new_slots.clear()
	# La partie a pu être rechargée depuis un survol que le serveur ne connaît pas encore.
	DataManager.forget_new_discoveries(_seen_pets)
	for type_name in DataManager.get_discovered_types(_get_index()):
		var scroll_container = ScrollContainer.new()
		scroll_container.name = type_name
		tab_container.add_child(scroll_container)
	if previous_tab >= 0 and previous_tab < tab_container.get_tab_count():
		tab_container.current_tab = previous_tab
	tab_container.set_block_signals(false)
	_on_tab_shown()


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Construit l'index quand il devient visible, et retient ce que le joueur y a vu quand il se ferme.
func _on_visibility_changed():
	if is_visible_in_tree():
		build_index()
	else:
		_end_visit()
		_visited_index = {}
		%TitleLabel.text = OWN_INDEX_TITLE

# 🔹 Remplit l'onglet affiché si c'est la première fois, note qu'il a été vu, et met à jour le nombre d'œufs finis.
func _on_tab_shown():
	var tab = tab_container.get_current_tab_control()
	var type_name = str(tab.name)
	if tab.get_child_count() == 0:
		_fill_tab(tab, type_name)
	_opened_types[type_name] = true
	var all_eggs = DataManager.get_finished_eggs(DataManager.get_all_types(), _get_index())
	var eggs_in_type = DataManager.get_finished_eggs([type_name], _get_index())
	%FinishedEggsLabel.text = tr("Finished eggs: %d / %d   (%s: %d / %d)") % [
		all_eggs.done, all_eggs.total, type_name, eggs_in_type.done, eggs_in_type.total
	]

# 🔹 Retire le badge d'un pet survolé, et le « ! » de l'onglet si c'était le dernier.
func _on_new_slot_hovered(type_name: String, pet_name: String):
	if not _new_slots.get(type_name, {}).has(pet_name):
		return
	_new_slots[type_name][pet_name].set_new_badge(false)
	_new_slots[type_name].erase(pet_name)
	_seen_pets.get_or_add(pet_name, []).append(type_name)
	DataManager.forget_new_discoveries({pet_name: [type_name]})
	tab_container.get_tab_bar().queue_redraw()

# 🔹 Réclame une récompense d'index auprès du backend, puis met à jour son bouton. Rien d'autre ne change : l'index garde sa hauteur.
func _on_claim_reward_requested(egg_name: String, type_name: String, reward_panel: Control):
	await Backend.claim_index_reward(egg_name, type_name)
	if is_instance_valid(reward_panel):
		reward_panel.refresh()
	tab_container.get_tab_bar().queue_redraw()


# --- Nouveautés ---

# 🔹 Fin de visite : les badges des onglets ouverts ne reviendront plus. Un onglet jamais ouvert garde les siens.
func _end_visit():
	for type_name in _opened_types:
		for pet_name in _new_slots.get(type_name, {}):
			_seen_pets.get_or_add(pet_name, []).append(type_name)
	_opened_types.clear()
	_new_slots.clear()
	if not _seen_pets.is_empty():
		Backend.mark_index_seen(_seen_pets)
		_seen_pets = {}

# 🔹 Dessine un « ! » rouge dans le coin des onglets qui contiennent une nouveauté ou une récompense à réclamer. Dessiné par-dessus,
# il ne change jamais la taille des onglets.
func _draw_new_marks():
	var tab_bar = tab_container.get_tab_bar()
	for i in range(tab_container.get_tab_count()):
		if has_new_mark(i):
			var tab_rect = tab_bar.get_tab_rect(i)
			var corner = Vector2(tab_rect.end.x - NEW_MARK_SIZE, tab_rect.position.y)
			tab_bar.draw_texture_rect(NEW_MARK_TEXTURE, Rect2(corner, Vector2(NEW_MARK_SIZE, NEW_MARK_SIZE)), false)

# 🔹 Indique si un onglet contient une nouveauté ou une récompense à réclamer, même s'il n'est pas encore rempli.
func has_new_mark(tab: int) -> bool:
	if not is_own_index():
		return false
	var type_name = str(tab_container.get_tab_control(tab).name)
	return DataManager.has_index_reward_to_claim(type_name) or DataManager.new_discoveries.values().any(func(types): return types.has(type_name))


# --- Méthodes Internes de Construction de l'UI ---

# 🔹 Retourne l'index montré.
func _get_index() -> Dictionary:
	return DataManager.get_own_index() if _visited_index.is_empty() else _visited_index

# 🔹 Indique si un pet secret a sa case dans un onglet : seulement si le propriétaire de l'index l'a trouvé, dans n'importe
# quel type. Chez un autre joueur, un secret que le joueur ne connaît pas ne se montre que dans les types trouvés.
func _is_secret_shown(pet_name: String, type_name: String) -> bool:
	if OtherPets.is_hidden(pet_name):
		return DataManager.is_discovered(pet_name, type_name, _get_index())
	return _get_index().pets.has(pet_name)

# 🔹 Remplit l'onglet d'un type de pet (ex: "Golden").
func _fill_tab(scroll_container: ScrollContainer, type_name: String):
	var content_vbox = VBoxContainer.new()
	content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_container.add_child(content_vbox)
	for egg_def in GameConfig.egg_definitions:
		if content_vbox.get_child_count() > 0:
			content_vbox.add_child(HSeparator.new())
		_add_egg_section_to_tab(content_vbox, egg_def, type_name)

# 🔹 Ajoute une section d'œuf (titre, grille de pets, récompense) à un onglet. Pas de récompense chez un autre joueur.
func _add_egg_section_to_tab(parent_vbox: VBoxContainer, egg_def: Dictionary, type_name: String):
	var main_hbox = HBoxContainer.new()
	main_hbox.add_theme_constant_override("separation", 20)
	parent_vbox.add_child(main_hbox)
	var left_vbox = VBoxContainer.new()
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_hbox.add_child(left_vbox)
	var egg_title = Label.new()
	egg_title.text = egg_def.name
	egg_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	egg_title.add_theme_font_size_override("font_size", 24)
	left_vbox.add_child(egg_title)
	var pet_grid = GridContainer.new()
	pet_grid.columns = PETS_PER_ROW
	left_vbox.add_child(pet_grid)
	var type_info = GameConfig.get_type_by_name(type_name)
	var shows_secret = false
	for pet_info_in_egg in egg_def.pets:
		var pet_name = pet_info_in_egg.name
		var is_secret = pet_name in egg_def.secret_pets
		if is_secret and not _is_secret_shown(pet_name, type_name):
			continue
		var slot = INDEX_SLOT_SCENE.instantiate()
		pet_grid.add_child(slot)
		if OtherPets.is_hidden(pet_name):
			slot.setup_other_player_pet(pet_name, GameConfig.BASE_TYPE)
		else:
			slot.setup(pet_name, type_info, DataManager.is_discovered(pet_name, type_name, _get_index()))
		if is_secret:
			slot.mark_as_secret()
			shows_secret = true
		if _visited_index.is_empty() and DataManager.is_new_discovery(pet_name, type_name):
			slot.set_new_badge(true)
			slot.mouse_entered.connect(_on_new_slot_hovered.bind(type_name, pet_name))
			_new_slots.get_or_add(type_name, {})[pet_name] = slot
	if not _visited_index.is_empty():
		return
	var right_vbox = VBoxContainer.new()
	right_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	main_hbox.add_child(right_vbox)
	var reward_panel = INDEX_REWARD_PANEL_SCENE.instantiate()
	right_vbox.add_child(reward_panel)
	reward_panel.setup(egg_def, type_name, shows_secret)
	reward_panel.claim_requested.connect(_on_claim_reward_requested.bind(reward_panel))
