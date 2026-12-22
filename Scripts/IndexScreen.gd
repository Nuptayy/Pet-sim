# IndexScreen.gd
extends PanelContainer

# --- Signaux ---
signal close_requested

# --- Constantes ---
const INDEX_SLOT_SCENE = preload("res://Scenes/IndexSlot.tscn")
const INDEX_REWARD_PANEL_SCENE = preload("res://Scenes/IndexRewardPanel.tscn")
const NEW_MARK_TEXTURE = preload("res://Assets/UI/new_mark.svg")
const NEW_MARK_WIDTH = 14
const PETS_PER_ROW = 6

# --- Références aux Nœuds ---
@onready var tab_container: TabContainer = %IndexTabContainer
@onready var close_button: Button = %CloseButton

# --- État ---
var _new_slots: Dictionary = {}
var _opened_types: Dictionary = {}
var _seen_pets: Dictionary = {}


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les signaux de base du panneau.
func _ready():
	close_button.pressed.connect(func(): close_requested.emit())
	visibility_changed.connect(_on_visibility_changed)
	tree_exiting.connect(_end_visit)
	tab_container.tab_changed.connect(func(_tab): _on_tab_shown())

# 🔹 Fermer le jeu termine aussi la visite, tant que la requête peut encore partir.
func _notification(what: int):
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_end_visit()

# 🔹 Tab passe au type suivant, Maj+Tab au précédent (en boucle).
func _input(event: InputEvent):
	if not is_visible_in_tree() or get_tree().paused or not Backend.get_connection_trouble().is_empty():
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

# 🔹 Construit ou reconstruit l'affichage complet de l'index, en gardant l'onglet ouvert.
func build_index():
	var previous_tab = tab_container.current_tab
	tab_container.set_block_signals(true)
	for child in tab_container.get_children():
		child.free()
	_new_slots.clear()
	# La partie a pu être rechargée depuis un survol que le serveur ne connaît pas encore.
	DataManager.forget_new_discoveries(_seen_pets)
	for type_name in DataManager.get_discovered_types():
		_create_tab_for_type(type_name)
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

# 🔹 Note que l'onglet affiché a été vu, et met à jour le nombre d'œufs finis.
func _on_tab_shown():
	var type_name = str(tab_container.get_current_tab_control().name)
	_opened_types[type_name] = true
	var all_eggs = DataManager.get_finished_eggs(DataManager.get_all_types())
	var eggs_in_type = DataManager.get_finished_eggs([type_name])
	%FinishedEggsLabel.text = "Œufs finis : %d / %d" % [all_eggs.done, all_eggs.total]
	if eggs_in_type.total > 0:
		%FinishedEggsLabel.text += "   (%s : %d / %d)" % [type_name, eggs_in_type.done, eggs_in_type.total]

# 🔹 Retire le badge d'un pet survolé, et le « ! » de l'onglet si c'était le dernier.
func _on_new_slot_hovered(type_name: String, pet_name: String):
	if not _new_slots.get(type_name, {}).has(pet_name):
		return
	_new_slots[type_name][pet_name].set_new_badge(false)
	_new_slots[type_name].erase(pet_name)
	_seen_pets.get_or_add(pet_name, []).append(type_name)
	DataManager.forget_new_discoveries({pet_name: [type_name]})
	_update_tab_mark(tab_container.get_node(type_name))

# 🔹 Réclame une récompense d'index auprès du backend, puis rafraîchit l'affichage.
func _on_claim_reward_requested(egg_name: String, type_name: String):
	await Backend.claim_index_reward(egg_name, type_name)
	if is_visible_in_tree():
		build_index()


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

# 🔹 Affiche un « ! » rouge sur l'onglet d'un type qui contient au moins une nouveauté.
func _update_tab_mark(tab: Control):
	var index = tab_container.get_tab_idx_from_control(tab)
	tab_container.set_tab_icon_max_width(index, NEW_MARK_WIDTH)
	tab_container.set_tab_icon(index, null if _new_slots.get(str(tab.name), {}).is_empty() else NEW_MARK_TEXTURE)


# --- Méthodes Internes de Construction de l'UI ---

# 🔹 Crée un onglet complet pour un type de pet spécifique (ex: "Golden").
func _create_tab_for_type(type_name: String):
	var scroll_container = ScrollContainer.new()
	scroll_container.name = type_name
	tab_container.add_child(scroll_container)
	var content_vbox = VBoxContainer.new()
	content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_container.add_child(content_vbox)
	for egg_def in GameConfig.egg_definitions:
		if content_vbox.get_child_count() > 0:
			content_vbox.add_child(HSeparator.new())
		_add_egg_section_to_tab(content_vbox, egg_def, type_name)
	_update_tab_mark(scroll_container)

# 🔹 Ajoute une section d'œuf (titre, grille de pets, récompense) à un onglet.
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
		# Un pet secret reste caché tant que le joueur ne l'a trouvé dans aucun type.
		if is_secret and not DataManager.discovered_pets.has(pet_name):
			continue
		var slot = INDEX_SLOT_SCENE.instantiate()
		pet_grid.add_child(slot)
		slot.setup(pet_name, type_info, DataManager.is_discovered(pet_name, type_name))
		if is_secret:
			slot.mark_as_secret()
			shows_secret = true
		if DataManager.is_new_discovery(pet_name, type_name):
			slot.set_new_badge(true)
			slot.mouse_entered.connect(_on_new_slot_hovered.bind(type_name, pet_name))
			_new_slots.get_or_add(type_name, {})[pet_name] = slot
	if not egg_def.rewards.has(type_name):
		return
	var right_vbox = VBoxContainer.new()
	right_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	main_hbox.add_child(right_vbox)
	var reward_panel = INDEX_REWARD_PANEL_SCENE.instantiate()
	right_vbox.add_child(reward_panel)
	reward_panel.setup(egg_def.name, type_name, shows_secret)
	reward_panel.claim_requested.connect(_on_claim_reward_requested)
