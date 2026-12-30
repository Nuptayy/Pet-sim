# InventoryScreen.gd
extends PanelContainer

# --- Signaux ---
signal close_requested

# --- Constantes ---
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const Dust = preload("res://Scripts/Dust.gd")
const SecretCopy = preload("res://Scripts/SecretCopy.gd")
const PET_SLOT_SCENE = preload("res://Scenes/PetSlot.tscn")
const TEAM_SLOT_SCENE = preload("res://Scenes/TeamSlot.tscn")
const TEAM_SLOT_SIZE = Vector2(138, 138)
const PET_SLOT_WIDTH = 128
const PET_SLOT_H_SEP = 4
const NO_PET_ID = -1
const MAX_SLIDER_TICKS = 21
const EQUIP_BEST_STATS = ["CoinBoost", "LuckBoost", "GemBoost"]
const DEFAULT_EQUIP_BEST_STAT = "CoinBoost"
const LOCKED_MESSAGE = "This pet is locked."
const SECRET_MESSAGE = "Secret pets can't be deleted."
const SECRET_FUSION_QUESTION = "Fuse %d %s?\n%s will be gone forever.\nThe new pet gets a new number, under your name."

# --- Références aux Nœuds ---
@onready var main_area: MarginContainer = $MarginContainer
@onready var details_panel: PanelContainer = %DetailsPanel
@onready var pet_grid: GridContainer = %PetGrid
@onready var pet_grid_scroll: ScrollContainer = $MarginContainer/VBoxContainer/MainContent/PetGridScrollContainer
@onready var team_bar_container: FlowContainer = %TeamBarContainer
@onready var pet_holder: Node3D = %PetHolder
@onready var pet_count_label: Label = %PetCountLabel
@onready var pet_name_label: Label = %PetNameLabel
@onready var rarity_label: Label = %RarityLabel
@onready var chance_label: Label = %ChanceLabel
@onready var coin_boost_label: Label = %CoinBoostLabel
@onready var luck_boost_label: Label = %LuckBoostLabel
@onready var gem_boost_label: Label = %SpeedBoostLabel
@onready var equip_button: Button = %EquipButton
@onready var fuse_button: Button = %FuseButton
@onready var lock_button: Button = %LockButton
@onready var delete_button: Button = %DeleteButton
@onready var fuse_all_button: Button = %FuseAllButton
@onready var sort_by_button: Button = %SortByButton
@onready var search_bar: LineEdit = %SearchBar
@onready var team_presets_menu: ColorRect = %TeamPresetsMenu

# --- Nœuds Créés par le Script ---
var unequip_all_button: Button
var equip_best_button: Button
var mass_delete_button: Button
var mass_delete_bar: HBoxContainer
var mass_selection_label: Label
var mass_confirm_button: Button
var quantity_box: VBoxContainer
var quantity_edit: LineEdit
var quantity_max_label: Label
var quantity_slider: HSlider

# --- État ---
var _grouped_inventory: Array[Dictionary] = []
var _selected_group_key: String = ""
var _selected_equipped_id: int = NO_PET_ID
# Numéro de l'exemplaire montré dans les détails d'un secret ; 0 : le plus petit.
var _shown_number: int = 0
var _displayed_model_key: String = ""
# Le premier tri est celui du départ : les pets qui rapportent le plus de Coins.
var _sort_options = EQUIP_BEST_STATS + ["Rarity", "Count"]
var _current_sort_index = 0
var _search_text: String = ""
var _redraw_queued: bool = false
var _is_dirty: bool = true
var _slots_by_key: Dictionary = {}
var _mass_delete_mode: bool = false
var _mass_selection: Dictionary = {}
var _mass_active_key: String = ""
var _is_waiting: bool = false
var _was_opened: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons et les signaux de données, puis prépare le premier affichage.
func _ready():
	details_panel.visible = false
	_build_header_buttons()
	_build_mass_delete_bar()
	team_bar_container.alignment = FlowContainer.ALIGNMENT_CENTER
	pet_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	%CloseButton.pressed.connect(func(): close_requested.emit())
	equip_button.pressed.connect(_on_equip_pressed)
	fuse_button.pressed.connect(_on_fuse_pressed)
	lock_button.pressed.connect(_on_lock_pressed)
	delete_button.pressed.connect(_on_delete_pressed)
	%PreviousCopyButton.pressed.connect(_show_other_copy.bind(-1))
	%NextCopyButton.pressed.connect(_show_other_copy.bind(1))
	fuse_all_button.pressed.connect(_on_fuse_all_pressed)
	sort_by_button.pressed.connect(_on_sort_by_pressed)
	search_bar.text_changed.connect(_on_search_changed)
	DataManager.inventory_updated.connect(request_redraw)
	DataManager.equipped_pets_changed.connect(request_redraw)
	DataManager.upgrades_changed.connect(_on_upgrades_changed)
	DataManager.total_pet_count_changed.connect(_update_total_count)
	visibility_changed.connect(_on_visibility_changed)
	tree_exiting.connect(_forget_new_slots)
	pet_grid_scroll.resized.connect(_update_grid_columns)
	_update_grid_columns.call_deferred()
	_update_total_count(DataManager.player_inventory.size())
	request_redraw()

# 🔹 Fait tourner le modèle 3D du pet affiché dans le panneau de détails.
func _process(delta: float):
	if details_panel.visible and pet_holder.get_child_count() > 0:
		pet_holder.rotate_y(delta * 0.5)


# --- Grille Adaptative ---

# 🔹 Recalcule le nombre de colonnes selon la largeur disponible.
func _update_grid_columns():
	var available_width = pet_grid_scroll.size.x
	if available_width <= 0:
		return
	pet_grid.columns = max(1, int(available_width / (PET_SLOT_WIDTH + PET_SLOT_H_SEP)))


# --- Reprise après une Mise à Jour ---

# 🔹 Retourne le tri et la recherche en cours.
func get_view() -> Dictionary:
	return {"sort": _sort_options[_current_sort_index], "search": search_bar.text}

# 🔹 Reprend un tri et une recherche.
func set_view(view: Dictionary):
	_current_sort_index = maxi(0, _sort_options.find(view.get("sort", "")))
	search_bar.text = view.get("search", "")
	_on_search_changed(search_bar.text)


# --- Affichage Principal ---

# 🔹 Demande un redessin, regroupé en fin de frame et reporté si l'écran est caché.
func request_redraw():
	if not is_visible_in_tree():
		_is_dirty = true
		return
	if _redraw_queued:
		return
	_redraw_queued = true
	redraw_inventory.call_deferred()

# 🔹 Reconstruit la grille des pets et la barre d'équipe, puis restaure la sélection.
func redraw_inventory():
	_redraw_queued = false
	if not is_visible_in_tree():
		_is_dirty = true
		return
	_is_dirty = false
	_group_inventory()
	_sort_grouped_inventory()
	PetVisuals.clear_children(pet_grid)
	_slots_by_key.clear()
	for pet_group in _get_filtered_groups():
		var slot = PET_SLOT_SCENE.instantiate()
		pet_grid.add_child(slot)
		slot.setup_grouped(pet_group)
		slot.show_rarity(pet_group.data.base_name)
		slot.pressed.connect(_on_slot_pressed.bind(pet_group.key))
		_slots_by_key[pet_group.key] = slot
		if DataManager.new_slots.has(pet_group.key):
			slot.set_new_badge(true)
			slot.mouse_entered.connect(_on_new_slot_hovered.bind(pet_group.key))
	_redraw_team_bar()
	_sync_mass_selection()
	_restore_selection()

# 🔹 Affiche les détails d'un groupe de pets non équipés. Des secrets se regardent un par un.
func display_pet_details(group_key: String):
	var pet_group = _get_group_from_key(group_key)
	if pet_group.is_empty():
		_hide_details_panel()
		return
	if group_key != _selected_group_key:
		_shown_number = 0
	_selected_group_key = group_key
	_selected_equipped_id = NO_PET_ID
	_show_details(_get_shown_pet(pet_group), pet_group.count, false)
	_show_copy_place(pet_group)

# 🔹 Affiche les détails d'un pet équipé (clic sur un slot d'équipe).
func display_equipped_pet(pet_instance: Dictionary):
	if _mass_delete_mode:
		return
	if pet_instance.is_empty() or not pet_instance.unique_id in DataManager.equipped_pets:
		_hide_details_panel()
		return
	_selected_equipped_id = pet_instance.unique_id
	_selected_group_key = ""
	_show_details(pet_instance, 1, true)

# 🔹 Réaffiche la sélection précédente si elle existe encore, sinon ferme les détails.
func _restore_selection():
	if _selected_equipped_id != NO_PET_ID and _selected_equipped_id in DataManager.equipped_pets:
		display_equipped_pet(DataManager.get_pet_by_id(_selected_equipped_id))
	elif not _get_group_from_key(_selected_group_key).is_empty():
		display_pet_details(_selected_group_key)
	else:
		_hide_details_panel()


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Ouvre les détails d'un groupe, ou le coche pour la suppression en mode Mass Delete.
func _on_slot_pressed(group_key: String):
	if _mass_delete_mode:
		_toggle_mass_selection(group_key)
	else:
		display_pet_details(group_key)

# 🔹 Oublie les badges « NEW » si l'inventaire vient d'être montré, y compris en quittant la partie.
func _forget_new_slots():
	if _was_opened and not DataManager.new_slots.is_empty():
		DataManager.new_slots.clear()
		_is_dirty = true
	_was_opened = false

# 🔹 Le menu des équipes garde le clavier pour lui : Entrée ne doit pas déclencher un bouton caché derrière.
func _on_team_presets_menu_toggled():
	main_area.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if team_presets_menu.visible else Control.FOCUS_BEHAVIOR_INHERITED

# 🔹 Retire le badge « NEW » d'une case survolée.
func _on_new_slot_hovered(group_key: String):
	DataManager.new_slots.erase(group_key)
	if _slots_by_key.has(group_key):
		_slots_by_key[group_key].set_new_badge(false)

# 🔹 Déséquipe toute l'équipe d'un coup.
func _on_unequip_all_pressed():
	_selected_equipped_id = NO_PET_ID
	await Backend.unequip_all_pets()

# 🔹 Remplace l'équipe par les meilleurs pets selon le tri en cours (Coin Boost par défaut).
func _on_equip_best_pressed():
	var stat_name = _sort_options[_current_sort_index]
	if not stat_name in EQUIP_BEST_STATS:
		stat_name = DEFAULT_EQUIP_BEST_STAT
	_selected_equipped_id = NO_PET_ID
	equip_best_button.disabled = true
	await Backend.equip_best_pets(stat_name)
	equip_best_button.disabled = false

# 🔹 Équipe un pet du groupe sélectionné, ou déséquipe le pet d'équipe sélectionné.
func _on_equip_pressed():
	if _selected_equipped_id != NO_PET_ID:
		var pet_id = _selected_equipped_id
		var pet_instance = DataManager.get_pet_by_id(pet_id)
		_selected_equipped_id = NO_PET_ID
		if not pet_instance.is_empty():
			_selected_group_key = _make_group_key(pet_instance)
			_shown_number = pet_instance.copy.get("number", 0)
		await _act_on_selection(Backend.unequip_pet.bind(pet_id))
		return
	var pet_group = _get_group_from_key(_selected_group_key)
	if not pet_group.is_empty():
		await _act_on_selection(Backend.equip_pet.bind(_get_shown_pet(pet_group).unique_id))

# 🔹 Fusionne des pets du groupe sélectionné. Pour des secrets, demande avant : leurs numéros disparaissent, les derniers d'abord.
func _on_fuse_pressed():
	var pet_group = _get_group_from_key(_selected_group_key)
	if pet_group.is_empty():
		return
	var fuse = _act_on_selection.bind(Backend.fuse_pets.bind(pet_group.data.unique_id))
	if pet_group.data.copy.is_empty():
		await fuse.call()
		return
	var numbers = pet_group.pets.slice(-DataManager.get_fusion_cost()).map(func(pet): return pet.copy.number)
	_ask_confirmation("Fuse", tr(SECRET_FUSION_QUESTION) % [numbers.size(), _get_label(pet_group.data), SecretCopy.get_numbers_text(numbers)], fuse)

# 🔹 Montre un autre exemplaire du secret affiché : le suivant ou le précédent, en boucle.
func _show_other_copy(step: int):
	var pet_group = _get_group_from_key(_selected_group_key)
	if pet_group.is_empty():
		return
	var place = pet_group.pets.find(_get_shown_pet(pet_group))
	_shown_number = pet_group.pets[posmod(place + step, pet_group.pets.size())].copy.number
	display_pet_details(_selected_group_key)

# 🔹 Verrouille ou libère tous les pets de la sorte affichée.
func _on_lock_pressed():
	var pet_data = _get_selected_pet()
	if pet_data.is_empty():
		return
	var is_locked = DataManager.is_kind_locked(_make_group_key(pet_data))
	await _act_on_selection(Backend.set_pet_lock.bind(pet_data.base_name, pet_data.type.name, not is_locked))

# 🔹 Lance la fusion en cascade de tout l'inventaire.
func _on_fuse_all_pressed():
	fuse_all_button.disabled = true
	await Backend.fuse_all_pets()
	fuse_all_button.disabled = false

# 🔹 Supprime un seul exemplaire du groupe sélectionné, après confirmation si l'option est active.
func _on_delete_pressed():
	var pet_group = _get_group_from_key(_selected_group_key)
	if pet_group.is_empty():
		return
	var question = tr("Delete 1x %s?") % _get_label(pet_group.data)
	_ask_delete_confirmation(question, {_selected_group_key: 1}, _delete_one.bind(_selected_group_key))

# 🔹 Supprime la sélection du mode Mass Delete, après confirmation si l'option est active.
func _on_mass_delete_confirm_pressed():
	var pet_count = _get_mass_selection_total()
	if pet_count == 0:
		return
	_ask_delete_confirmation(tr_n("Delete %d pet?", "Delete %d pets?", pet_count) % pet_count, _mass_selection, _delete_mass_selection)

# 🔹 Applique la quantité choisie au slider au groupe actif.
func _on_quantity_slider_changed(new_value: float):
	_set_mass_quantity(_mass_active_key, int(new_value))

# 🔹 Valide la quantité saisie au clavier en quittant le champ.
func _on_quantity_typed(_new_text: String):
	quantity_edit.release_focus()

# 🔹 Applique la quantité saisie au clavier au groupe actif.
func _on_quantity_focus_exited():
	_set_mass_quantity(_mass_active_key, quantity_edit.text.to_int())

# 🔹 Met à jour le compteur de pets affiché dans l'en-tête.
func _update_total_count(new_count: int):
	pet_count_label.text = "%d / %d" % [new_count, DataManager.get_max_inventory_size()]

# 🔹 Rafraîchit le compteur et l'équipe quand une amélioration change leur taille.
func _on_upgrades_changed():
	_update_total_count(DataManager.player_inventory.size())
	request_redraw()

# 🔹 Redessine l'écran s'il a changé pendant qu'il était caché. En sortant, ferme les détails et oublie les badges « NEW ».
func _on_visibility_changed():
	if is_visible_in_tree():
		_was_opened = true
		if _is_dirty:
			request_redraw()
		return
	_set_mass_delete_mode(false)
	_hide_details_panel()
	team_presets_menu.hide()
	_forget_new_slots()

# 🔹 Passe au critère de tri suivant.
func _on_sort_by_pressed():
	_current_sort_index = (_current_sort_index + 1) % _sort_options.size()
	request_redraw()

# 🔹 Met à jour le filtre de recherche et redessine la grille.
func _on_search_changed(new_text: String):
	_search_text = new_text.strip_edges().to_lower()
	request_redraw()


# --- Construction de l'Interface ---

# 🔹 Ajoute les boutons Unequip All, Equip Best, Teams et Mass Delete dans l'en-tête.
func _build_header_buttons():
	var header = fuse_all_button.get_parent()
	unequip_all_button = Button.new()
	unequip_all_button.text = "Unequip All"
	unequip_all_button.pressed.connect(_on_unequip_all_pressed)
	header.add_child(unequip_all_button)
	equip_best_button = Button.new()
	equip_best_button.text = "Equip Best"
	equip_best_button.pressed.connect(_on_equip_best_pressed)
	header.add_child(equip_best_button)
	var teams_button = Button.new()
	teams_button.text = "Teams"
	teams_button.tooltip_text = "Save a team or load one"
	teams_button.visible = DataManager.get_max_team_presets() > 0
	teams_button.pressed.connect(team_presets_menu.show)
	team_presets_menu.visibility_changed.connect(_on_team_presets_menu_toggled)
	header.add_child(teams_button)
	mass_delete_button = Button.new()
	mass_delete_button.text = "Mass Delete"
	mass_delete_button.toggle_mode = true
	mass_delete_button.toggled.connect(_set_mass_delete_mode)
	header.add_child(mass_delete_button)

# 🔹 Crée la barre du mode Mass Delete (compteur, quantité, boutons) sous la recherche.
func _build_mass_delete_bar():
	mass_delete_bar = HBoxContainer.new()
	mass_delete_bar.visible = false
	mass_delete_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	mass_delete_bar.add_theme_constant_override("separation", 16)
	var content = search_bar.get_parent()
	content.add_child(mass_delete_bar)
	content.move_child(mass_delete_bar, search_bar.get_index() + 1)
	mass_selection_label = Label.new()
	mass_delete_bar.add_child(mass_selection_label)
	_build_quantity_box()
	mass_confirm_button = Button.new()
	mass_confirm_button.pressed.connect(_on_mass_delete_confirm_pressed)
	mass_delete_bar.add_child(mass_confirm_button)
	var cancel_button = Button.new()
	cancel_button.text = "Cancel"
	cancel_button.pressed.connect(_set_mass_delete_mode.bind(false))
	mass_delete_bar.add_child(cancel_button)

# 🔹 Crée le slider à crans de quantité, avec au-dessus son nombre modifiable au clavier.
func _build_quantity_box():
	quantity_box = VBoxContainer.new()
	quantity_box.custom_minimum_size = Vector2(360, 0)
	mass_delete_bar.add_child(quantity_box)
	var quantity_row = HBoxContainer.new()
	quantity_row.alignment = BoxContainer.ALIGNMENT_CENTER
	quantity_box.add_child(quantity_row)
	quantity_edit = LineEdit.new()
	quantity_edit.custom_minimum_size = Vector2(70, 0)
	quantity_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	quantity_edit.flat = true
	quantity_edit.select_all_on_focus = true
	quantity_edit.tooltip_text = "Click to type the amount"
	quantity_edit.text_submitted.connect(_on_quantity_typed)
	quantity_edit.focus_exited.connect(_on_quantity_focus_exited)
	quantity_row.add_child(quantity_edit)
	quantity_max_label = Label.new()
	quantity_row.add_child(quantity_max_label)
	quantity_slider = HSlider.new()
	quantity_slider.step = 1
	quantity_slider.ticks_on_borders = true
	quantity_slider.value_changed.connect(_on_quantity_slider_changed)
	quantity_box.add_child(quantity_slider)


# --- Mass Delete ---

# 🔹 Active ou quitte le mode Mass Delete, en vidant la sélection.
func _set_mass_delete_mode(enabled: bool):
	_mass_delete_mode = enabled
	mass_delete_button.set_pressed_no_signal(enabled)
	mass_delete_bar.visible = enabled
	_mass_active_key = ""
	for group_key in _mass_selection:
		if _slots_by_key.has(group_key):
			_slots_by_key[group_key].show_delete_mark(0)
	_mass_selection.clear()
	if enabled:
		_hide_details_panel()
	_refresh_mass_delete_bar()

# 🔹 Coche un groupe (tous ses exemplaires par défaut), ou le décoche s'il était déjà actif. Un groupe verrouillé ne se coche pas.
func _toggle_mass_selection(group_key: String):
	var pet_group = _get_group_from_key(group_key)
	if pet_group.is_empty():
		return
	if DataManager.is_kind_locked(group_key) or pet_group.data.strength > 0.0:
		DataManager.notify(tr(SECRET_MESSAGE) if pet_group.data.strength > 0.0 else tr(LOCKED_MESSAGE))
		return
	var quantity = _mass_selection.get(group_key, 0)
	var was_active = group_key == _mass_active_key
	_mass_active_key = group_key
	if quantity == 0:
		_set_mass_quantity(group_key, pet_group.count)
	elif was_active or pet_group.count == 1:
		_set_mass_quantity(group_key, 0)
	else:
		_refresh_mass_delete_bar()

# 🔹 Fixe la quantité à supprimer d'un groupe, bornée par le nombre possédé.
func _set_mass_quantity(group_key: String, quantity: int):
	var pet_group = _get_group_from_key(group_key)
	if pet_group.is_empty():
		return
	var clamped = clampi(quantity, 0, pet_group.count)
	if clamped == 0:
		_mass_selection.erase(group_key)
	else:
		_mass_selection[group_key] = clamped
	if _slots_by_key.has(group_key):
		_slots_by_key[group_key].show_delete_mark(clamped)
	_refresh_mass_delete_bar()

# 🔹 Réaligne la sélection sur l'inventaire actuel et remet les marques sur les slots.
func _sync_mass_selection():
	if DataManager.is_kind_locked(_mass_active_key):
		_mass_active_key = ""
	for group_key in _mass_selection.keys():
		var pet_group = _get_group_from_key(group_key)
		if pet_group.is_empty() or DataManager.is_kind_locked(group_key):
			_mass_selection.erase(group_key)
			continue
		_mass_selection[group_key] = mini(_mass_selection[group_key], pet_group.count)
		if _slots_by_key.has(group_key):
			_slots_by_key[group_key].show_delete_mark(_mass_selection[group_key])
	_refresh_mass_delete_bar()

# 🔹 Met à jour le compteur, le bouton de suppression et le slider du groupe actif.
func _refresh_mass_delete_bar():
	var total = _get_mass_selection_total()
	mass_selection_label.text = tr("Selected pets: %d") % total
	mass_confirm_button.text = tr("Delete (%d)") % total
	mass_confirm_button.disabled = total == 0
	var active_group = _get_group_from_key(_mass_active_key)
	quantity_box.visible = not active_group.is_empty() and active_group.count > 1
	if not quantity_box.visible:
		return
	var quantity = _mass_selection.get(_mass_active_key, 0)
	quantity_slider.set_value_no_signal(0)
	quantity_slider.max_value = active_group.count
	quantity_slider.tick_count = mini(active_group.count + 1, MAX_SLIDER_TICKS)
	quantity_slider.set_value_no_signal(quantity)
	quantity_edit.text = str(quantity)
	quantity_max_label.text = "/ %d  %s" % [active_group.count, _get_label(active_group.data)]

# 🔹 Retourne le nombre total de pets cochés pour la suppression.
func _get_mass_selection_total() -> int:
	var total = 0
	for quantity in _mass_selection.values():
		total += quantity
	return total

# 🔹 Retourne les identifiants des pets non équipés correspondant à la sélection.
func _collect_mass_delete_ids() -> Array:
	var remaining = _mass_selection.duplicate()
	var ids_to_remove = []
	for pet_instance in DataManager.player_inventory:
		if pet_instance.unique_id in DataManager.equipped_pets:
			continue
		var group_key = _make_group_key(pet_instance)
		if remaining.get(group_key, 0) > 0:
			remaining[group_key] -= 1
			ids_to_remove.append(pet_instance.unique_id)
	return ids_to_remove

# 🔹 Supprime les pets cochés puis quitte le mode Mass Delete.
func _delete_mass_selection():
	var ids_to_remove = _collect_mass_delete_ids()
	_set_mass_delete_mode(false)
	if not ids_to_remove.is_empty():
		await Backend.delete_pets(ids_to_remove)


# --- UI Interne ---

# 🔹 Demande une confirmation avant une suppression (quantities : {clé de groupe: nombre de pets}), sauf si l'option est désactivée.
func _ask_delete_confirmation(question: String, quantities: Dictionary, on_confirmed: Callable):
	if not SaveManager.load_setting("gameplay/confirm_delete", true):
		on_confirmed.call()
		return
	_ask_confirmation("Delete", question + _get_dust_text(quantities), on_confirmed)

# 🔹 Ouvre une fenêtre de confirmation, qui se supprime une fois fermée.
func _ask_confirmation(title: String, question: String, on_confirmed: Callable):
	var dialog = ConfirmationDialog.new()
	dialog.title = title
	dialog.dialog_text = question
	add_child(dialog)
	dialog.confirmed.connect(on_confirmed)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

# 🔹 Annonce la poussière que donnerait une suppression (rien avec un serveur plus ancien).
func _get_dust_text(quantities: Dictionary) -> String:
	var gained_dust = {}
	for group_key in quantities:
		var pet_data = _get_group_from_key(group_key).data
		Dust.add(gained_dust, Dust.get_deletion_gain(pet_data.base_name, pet_data.type.name, quantities[group_key]))
	return "" if gained_dust.is_empty() else "\n" + tr("You will get %s.") % Dust.format(gained_dust)

# 🔹 Reconstruit la barre d'équipe avec un slot par place disponible.
func _redraw_team_bar():
	unequip_all_button.disabled = DataManager.equipped_pets.is_empty()
	PetVisuals.clear_children(team_bar_container)
	for i in range(DataManager.get_team_size()):
		var slot = TEAM_SLOT_SCENE.instantiate()
		team_bar_container.add_child(slot)
		slot.custom_minimum_size = TEAM_SLOT_SIZE
		var pet_instance = {}
		if i < DataManager.equipped_pets.size():
			pet_instance = DataManager.get_pet_by_id(DataManager.equipped_pets[i])
		if pet_instance.is_empty():
			slot.setup(null)
		else:
			slot.setup(pet_instance)
			slot.slot_clicked.connect(display_equipped_pet)

# 🔹 Remplit le panneau de détails pour un pet (groupe non équipé ou pet d'équipe).
func _show_details(pet_data: Dictionary, count_owned: int, is_equipped: bool):
	details_panel.visible = true
	var rarity_name = GameConfig.get_pet_rarity(pet_data.base_name)
	var count_text = tr("Equipped") if is_equipped else "x%d" % count_owned
	pet_name_label.text = "%s [%s]" % [_get_label(pet_data), count_text]
	rarity_label.text = rarity_name
	rarity_label.add_theme_color_override("font_color", GameConfig.rarities[rarity_name].color)
	chance_label.text = "(%s)" % NumberFormat.format_chance(GameConfig.get_combined_chance(pet_data))
	_show_copy(pet_data.copy)
	var is_secret = pet_data.strength > 0.0
	var stats = DataManager.get_real_stats(pet_data)
	%StrengthLabel.visible = is_secret
	%StrengthLabel.text = tr("Power: %d%% of the best\nnormal pet in your team") % roundi(100.0 * pet_data.strength)
	coin_boost_label.text = tr("Coins: +%s/s") % NumberFormat.format_gain(stats.CoinBoost)
	luck_boost_label.text = tr("Luck: %s") % NumberFormat.format_bonus(stats.LuckBoost)
	gem_boost_label.text = tr("Gems: +%s/s") % NumberFormat.format_gain(stats.GemBoost)
	var is_locked = DataManager.is_kind_locked(_make_group_key(pet_data))
	_update_equip_button_state(is_equipped)
	_update_fuse_button_state(pet_data, count_owned, is_equipped, is_locked)
	lock_button.visible = DataManager.can_lock_pets
	lock_button.disabled = false
	lock_button.text = "Unlock" if is_locked else "Lock"
	delete_button.text = "Delete (locked)" if is_locked else "Delete"
	delete_button.visible = not is_secret
	delete_button.disabled = is_equipped or is_locked
	if _is_waiting:
		_block_action_buttons()
	_update_details_model(pet_data)

# 🔹 Affiche le numéro d'un secret, qui l'a trouvé et quand. Un pet normal (copy vide) n'a rien de tout ça.
func _show_copy(copy: Dictionary):
	%CopyBox.visible = not copy.is_empty()
	%PreviousCopyButton.visible = false
	%NextCopyButton.visible = false
	if not copy.is_empty():
		%CopyLabel.text = SecretCopy.get_number_text(copy.number)
		%FinderLabel.text = "%s\n%s" % [SecretCopy.get_finder_text(copy.finder), SecretCopy.get_date_text(copy.found_at)]

# 🔹 Si le joueur a plusieurs exemplaires du secret affiché, dit lequel est montré et permet de passer aux autres.
func _show_copy_place(pet_group: Dictionary):
	if pet_group.pets.size() < 2:
		return
	%CopyLabel.text += "  (%d/%d)" % [pet_group.pets.find(_get_shown_pet(pet_group)) + 1, pet_group.pets.size()]
	%PreviousCopyButton.visible = true
	%NextCopyButton.visible = true

# 🔹 Règle le bouton Equip / Unequip selon la sélection et les places libres.
func _update_equip_button_state(is_equipped: bool):
	if is_equipped:
		equip_button.text = "Unequip"
		equip_button.disabled = false
		return
	equip_button.text = "Equip"
	equip_button.disabled = DataManager.equipped_pets.size() >= DataManager.get_team_size()

# 🔹 Règle le bouton de fusion selon le nombre de pets possédés, le type suivant et le verrou.
func _update_fuse_button_state(pet_data: Dictionary, count_owned: int, is_equipped: bool, is_locked: bool):
	fuse_button.visible = not is_equipped
	if is_equipped:
		return
	if GameConfig.get_type_by_order(pet_data.type.order + 1).is_empty():
		fuse_button.text = "Max Type"
		fuse_button.disabled = true
		return
	if is_locked:
		fuse_button.text = "Fuse (locked)"
		fuse_button.disabled = true
		return
	fuse_button.text = tr("Fuse: %d/%d") % [count_owned, DataManager.get_fusion_cost()]
	fuse_button.disabled = count_owned < DataManager.get_fusion_cost()

# 🔹 Affiche le modèle 3D du pet sélectionné, sans le recréer s'il est déjà affiché.
func _update_details_model(pet_data: Dictionary):
	var model_key = _make_group_key(pet_data)
	if model_key == _displayed_model_key and pet_holder.get_child_count() > 0:
		return
	_displayed_model_key = model_key
	PetVisuals.clear_children(pet_holder)
	pet_holder.add_child(PetVisuals.create_pet_model(pet_data.base_name, pet_data.type, PetVisuals.RENDER_LAYER_PET_PREVIEW))

# 🔹 Cache le panneau de détails et oublie la sélection.
func _hide_details_panel():
	details_panel.visible = false
	_selected_group_key = ""
	_selected_equipped_id = NO_PET_ID
	equip_button.text = "Equip"
	equip_button.disabled = true
	fuse_button.visible = false


# --- Groupement et Utilitaires ---

# 🔹 Retourne la clé de groupe (espèce + type) d'un pet.
func _make_group_key(pet_data: Dictionary) -> String:
	return DataManager.get_kind_key(pet_data.base_name, pet_data.type.name)

# 🔹 Retourne le nom affiché d'un pet.
func _get_label(pet_data: Dictionary) -> String:
	return GameConfig.get_pet_label(pet_data.base_name, pet_data.type.name)

# 🔹 Regroupe les pets non équipés par espèce et par type. pets : un seul pet, ils sont tous pareils ; ou tous les exemplaires d'un
# secret, du plus petit numéro au plus grand. data : le premier.
func _group_inventory():
	_grouped_inventory.clear()
	var temp_groups = {}
	for pet_instance in DataManager.player_inventory:
		if pet_instance.unique_id in DataManager.equipped_pets:
			continue
		var key = _make_group_key(pet_instance)
		if not temp_groups.has(key):
			temp_groups[key] = {
				"key": key,
				"rarity_order": GameConfig.get_rarity_order(pet_instance.base_name),
				"count": 0,
				"pets": [pet_instance]
			}
		elif not pet_instance.copy.is_empty():
			temp_groups[key].pets.append(pet_instance)
		temp_groups[key].count += 1
	for group in temp_groups.values():
		group.pets.sort_custom(func(a, b): return a.copy.number < b.copy.number)
		group.data = group.pets[0]
		_grouped_inventory.append(group)

# 🔹 Trie les groupes selon le critère choisi et met à jour le texte du bouton de tri.
func _sort_grouped_inventory():
	var sort_by = _sort_options[_current_sort_index]
	sort_by_button.text = tr("Sort by: %s") % tr(sort_by.capitalize())
	equip_best_button.tooltip_text = tr("Equips your best pets by %s") % tr((sort_by if sort_by in EQUIP_BEST_STATS else DEFAULT_EQUIP_BEST_STAT).capitalize())
	_grouped_inventory.sort_custom(func(a, b):
		match sort_by:
			"Rarity":
				return GameConfig.get_combined_chance(a.data) < GameConfig.get_combined_chance(b.data)
			"CoinBoost", "LuckBoost", "GemBoost":
				# Les secrets d'abord, du plus fort au plus faible : ils valent toujours plus que le pet normal qu'ils suivent.
				if a.data.strength != b.data.strength:
					return a.data.strength > b.data.strength
				return a.data.stats[sort_by] > b.data.stats[sort_by]
			"Count":
				return a.count > b.count
		return false)

# 🔹 Retourne les groupes qui correspondent au texte de recherche (espèce ou type).
func _get_filtered_groups() -> Array[Dictionary]:
	if _search_text.is_empty():
		return _grouped_inventory
	var filtered: Array[Dictionary] = []
	for group in _grouped_inventory:
		if group.data.base_name.to_lower().contains(_search_text) or group.data.type.name.to_lower().contains(_search_text):
			filtered.append(group)
	return filtered

# 🔹 Retourne le groupe correspondant à une clé, ou un dictionnaire vide.
func _get_group_from_key(key: String) -> Dictionary:
	for group in _grouped_inventory:
		if group.key == key:
			return group
	return {}

# 🔹 Retourne le pet montré dans les détails d'un groupe : l'exemplaire choisi d'un secret. S'il vient de partir, celui d'après.
func _get_shown_pet(pet_group: Dictionary) -> Dictionary:
	for pet in pet_group.pets:
		if pet.copy.get("number", 0) >= _shown_number:
			return pet
	return pet_group.pets.back()

# 🔹 Retourne le pet affiché dans le panneau de détails, ou un dictionnaire vide.
func _get_selected_pet() -> Dictionary:
	if _selected_equipped_id != NO_PET_ID:
		return DataManager.get_pet_by_id(_selected_equipped_id)
	return _get_group_from_key(_selected_group_key).get("data", {})

# 🔹 Supprime un seul exemplaire non équipé d'un groupe.
func _delete_one(group_key: String):
	var pet_group = _get_group_from_key(group_key)
	if pet_group.is_empty():
		return
	await _act_on_selection(Backend.delete_pets.bind([pet_group.data.unique_id]))

# 🔹 Envoie une action sur le pet affiché. Ses boutons sont bloqués jusqu'au redessin qui suit la réponse : un deuxième clic viserait le même pet.
func _act_on_selection(action: Callable):
	if _is_waiting:
		return
	_is_waiting = true
	_block_action_buttons()
	await action.call()
	_is_waiting = false
	request_redraw()

# 🔹 Bloque les boutons du panneau de détails.
func _block_action_buttons():
	for button in [equip_button, fuse_button, lock_button, delete_button]:
		button.disabled = true
