# main.gd
extends Node

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const Activity = preload("res://Scripts/Activity.gd")
const OverlayMenu = preload("res://Scripts/OverlayMenu.gd")
const AUTO_HATCH_RECAP_SCENE = preload("res://Scenes/AutoHatchRecap.tscn")
const TOAST_VISIBLE_DURATION = 1.5
const TOAST_SECONDS_PER_LETTER = 0.045
const TOAST_BACKGROUND = Color(0.0, 0.0, 0.0, 0.8)
const TOAST_BOTTOM = 130.0
const RESUMED_MESSAGE = "Update complete: you're back where you left off."
const RECAP_NAME = "AutoHatchRecap"
const TOAST_FADE_DURATION = 0.5

# --- Références aux Nœuds ---
@onready var hatching_screen: PanelContainer = %HatchingScreen
@onready var inventory_screen: PanelContainer = %InventoryScreen
@onready var index_screen: ColorRect = %IndexScreen
@onready var gem_tree_menu = %GemTreeMenu
@onready var achievements_menu = %AchievementsMenu
@onready var leaderboard_menu = %LeaderboardMenu
@onready var workshop_menu = %WorkshopMenu
@onready var prestige_menu = %PrestigeMenu
@onready var prestige_tree_menu = %PrestigeTreeMenu
@onready var trade_menu = %TradeMenu
@onready var trade_screen = %TradeScreen
@onready var pause_menu = %PauseMenu
@onready var hatching_logic: Node = %HatchingLogic
@onready var hatching_animation_scene: Node3D = %HatchingAnimation
@onready var hatching_info: Control = %HatchingInfo
@onready var coins_label: Label = %HatchingScreen.find_child("CoinsLabel", true)
@onready var gems_label: Label = %HatchingScreen.find_child("GemsLabel", true)
@onready var index_notification_badge = %HatchingScreen.find_child("NotificationBadge", true)

# --- État Interne ---
var _toast_label: Label
var _toast_tween: Tween
var _toast_frame: int = -1
var _is_changing_language: bool = false
# Ce qui était ouvert au premier clic d'un double-clic.
var _clicked_screens: Array = []


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Initialise la scène principale, connecte tous les systèmes et définit l'état de départ.
func _ready():
	hatching_logic.NumberOfEggMax = DataManager.get_hatch_max()
	hatching_logic.camera = hatching_animation_scene.get_node("Camera3D")
	hatching_logic.egg_grid_container = hatching_animation_scene.get_node("EggGridContainer")
	hatching_logic.viewport_container = get_viewport()
	pause_menu.continue_game.connect(toggle_pause_menu)
	pause_menu.return_to_main_menu.connect(on_return_to_main_menu)
	hatching_screen.hatch_requested.connect(on_hatch_requested)
	hatching_screen.auto_delete_requested.connect(_open_auto_delete)
	inventory_screen.close_requested.connect(func(): set_game_state("hatching"))
	hatching_screen.get_node("%InventoryButton").pressed.connect(_toggle_inventory)
	hatching_screen.get_node("%GemTreeButton").pressed.connect(_open_menu.bind(gem_tree_menu))
	hatching_screen.get_node("%PrestigeButton").pressed.connect(_open_menu.bind(prestige_menu))
	gem_tree_menu.prestige_tree_requested.connect(prestige_tree_menu.show)
	prestige_menu.prestige_tree_requested.connect(prestige_tree_menu.show)
	hatching_screen.get_node("%IndexButton").pressed.connect(_open_menu.bind(index_screen))
	hatching_screen.get_node("%AchievementsButton").pressed.connect(_open_menu.bind(achievements_menu))
	hatching_screen.get_node("%TradeButton").pressed.connect(_open_menu.bind(trade_menu))
	hatching_screen.get_node("%LeaderboardButton").pressed.connect(_open_menu.bind(leaderboard_menu))
	hatching_screen.get_node("%LeaderboardButton").visible = not GameConfig.leaderboards.is_empty()
	hatching_screen.get_node("%WorkshopButton").pressed.connect(_open_menu.bind(workshop_menu))
	hatching_screen.get_node("%WorkshopButton").visible = not GameConfig.relics.is_empty()
	leaderboard_menu.index_requested.connect(index_screen.show_player_index)
	hatching_logic.animation_started.connect(func(): set_game_state("animating"))
	hatching_logic.opening_shown.connect(hatching_info.show_opening)
	hatching_logic.animation_finished.connect(func(): set_game_state("hatching"))
	hatching_logic.auto_hatch_ended.connect(_show_auto_hatch_recap)
	pause_menu.get_node("OptionsMenu").graphic_settings_changed.connect(apply_quality_setting)
	pause_menu.get_node("OptionsMenu").language_changed.connect(_on_language_changed)
	DataManager.gems_updated.connect(_update_hud_gems)
	DataManager.upgrades_changed.connect(_on_upgrades_changed)
	DataManager.prestige_changed.connect(_on_upgrades_changed)
	DataManager.index_status_changed.connect(_update_index_button_notification)
	DataManager.achievements_changed.connect(_update_achievements_button)
	DataManager.message_emitted.connect(_show_toast)
	DataManager.trade_changed.connect(_update_trade_button)
	trade_screen.visibility_changed.connect(_on_trade_screen_toggled)
	_create_toast()
	_update_hud_coins()
	_update_hud_gems(DataManager.gems)
	_update_index_button_notification()
	_update_achievements_button()
	_update_trade_button()
	apply_quality_setting(SaveManager.load_setting("display/quality_index", 2))
	_on_upgrades_changed()
	set_game_state("hatching")
	var timer = Timer.new()
	timer.autostart = true
	timer.timeout.connect(_on_one_second_tick)
	add_child(timer)
	if not Activity.get_current().is_empty():
		_resume(Activity.get_current())
		Activity.forget()
	Backend.set_in_menu(false)
	# Un trade commencé pendant que le joueur était au menu principal.
	DataManager.trade_changed.emit()

# 🔹 Met à jour les éléments de l'UI qui changent à chaque frame, comme le compteur de pièces.
func _process(_delta: float):
	_update_hud_coins()

# 🔹 Gère les entrées clavier globales du joueur (menu, inventaire, raccourcis), sauf pendant une coupure du serveur.
func _input(event: InputEvent):
	if _is_stray_click(event):
		get_viewport().set_input_as_handled()
		return
	if not Backend.get_connection_trouble().is_empty():
		return
	if event.is_action_pressed("pause"):
		_go_back()
		return
	# Une lettre écrite dans une recherche n'est pas un raccourci.
	if pause_menu.visible or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if event.is_action_pressed("toggle_inventory"):
		_toggle_inventory()
		return
	if event.is_action_pressed("toggle_auto") and hatching_logic.auto_hatch_enabled:
		hatching_logic.auto_hatch_enabled = false
		return
	if not hatching_screen.visible:
		return
	var selected_egg = hatching_screen.get_selected_egg_name()
	if selected_egg.is_empty():
		return
	if event.is_action_pressed("hatch_one"):
		on_hatch_requested(selected_egg, 1)
	elif event.is_action_pressed("hatch_max"):
		on_hatch_requested(selected_egg, hatching_logic.NumberOfEggMax)
	elif event.is_action_pressed("toggle_auto"):
		on_hatch_requested(selected_egg, -1)


# --- Reprise après une Mise à Jour ---

# 🔹 Décrit ce que fait le joueur : l'inventaire, les menus ouverts et l'ouverture en cours. Backend le demande quand le jeu doit se
# recharger ou se mettre à jour, et _resume l'y remet ensuite.
func get_activity() -> Dictionary:
	var is_auto_hatching = hatching_logic.auto_hatch_enabled
	var is_recap_open = $UILayer.has_node(RECAP_NAME)
	return {
		"inventory": inventory_screen.get_view() if inventory_screen.visible else null,
		"menus": _get_reopenable_menus().filter(func(menu): return menu.visible).map(func(menu): return str(menu.name)),
		"auto_delete_egg": hatching_screen.auto_delete_menu.current_egg_name if hatching_screen.auto_delete_menu.is_visible_in_tree() else "",
		"pause_page": pause_menu.get_open_page(),
		"auto_session": hatching_logic.get_auto_session() if is_auto_hatching or is_recap_open else {},
		"is_auto_hatching": is_auto_hatching,
		"hatch": hatching_logic.get_requested_hatch()
	}

# 🔹 Remet le joueur où il était. Une activité écrite par une version plus ancienne du jeu peut ne pas tout contenir.
func _resume(activity: Dictionary):
	if activity.get("inventory") != null:
		set_game_state("inventory")
		inventory_screen.set_view(activity.inventory)
	for menu in _get_reopenable_menus():
		if str(menu.name) in activity.get("menus", []):
			menu.show()
	if not GameConfig.get_egg_definition(activity.get("auto_delete_egg", "")).is_empty():
		hatching_screen.auto_delete_menu.open_for_egg(activity.auto_delete_egg)
	if not activity.get("auto_session", {}).is_empty():
		hatching_logic.resume_auto_session(activity.auto_session, activity.is_auto_hatching)
	elif not activity.get("hatch", {}).is_empty():
		on_hatch_requested(activity.hatch.egg, int(activity.hatch.count))
	if not activity.get("pause_page", "").is_empty():
		toggle_pause_menu()
		pause_menu.open_page(activity.pause_page)
	if not activity.get("is_new_language", false):
		DataManager.notify(tr(RESUMED_MESSAGE))

# 🔹 Retourne les menus qui se rouvrent tels quels. L'index d'un autre joueur s'ouvre depuis son profil : le menu des classements suffit.
func _get_reopenable_menus() -> Array:
	var menus = [gem_tree_menu, prestige_menu, prestige_tree_menu, workshop_menu, achievements_menu, trade_menu, leaderboard_menu]
	return menus + [index_screen] if index_screen.is_own_index() else menus


# --- Gestion de l'État du Jeu et du Menu ---

# 🔹 Change l'état visuel du jeu en affichant/cachant les écrans appropriés.
func set_game_state(state_name: String):
	for screen in [hatching_screen, inventory_screen, hatching_animation_scene, hatching_info]:
		if not is_instance_valid(screen):
			continue
		screen.visible = false
		if screen is Control:
			screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	match state_name:
		"hatching":
			hatching_screen.visible = true
			hatching_screen.mouse_filter = Control.MOUSE_FILTER_STOP
			set_subviewport_rendering(hatching_screen, true)
			set_subviewport_rendering(inventory_screen, false)
		"inventory":
			inventory_screen.visible = true
			inventory_screen.mouse_filter = Control.MOUSE_FILTER_STOP
			set_subviewport_rendering(hatching_screen, false)
			set_subviewport_rendering(inventory_screen, true)
		"animating":
			hatching_animation_scene.visible = true
			hatching_info.visible = true
			set_subviewport_rendering(hatching_screen, false)
			set_subviewport_rendering(inventory_screen, false)

# 🔹 Échap ferme ce qui est ouvert devant : une page du menu d'Échap, un menu, puis l'inventaire. Devant les œufs ou pendant une
# ouverture, il n'y a rien à fermer : il ouvre le menu d'Échap.
func _go_back():
	var open_menus = _get_open_menus()
	if pause_menu.visible:
		pause_menu.go_back()
	elif not open_menus.is_empty():
		open_menus.back().close()
	elif inventory_screen.visible:
		set_game_state("hatching")
	else:
		toggle_pause_menu()

# 🔹 Ouvre ou ferme le menu d'Échap par-dessus le jeu, qui continue. Le clavier n'agit plus sur les écrans de derrière.
func toggle_pause_menu():
	var is_open = not pause_menu.visible
	pause_menu.set_open(is_open)
	get_viewport().gui_release_focus()
	_update_keyboard()

# 🔹 Rend le clavier aux écrans du jeu, ou le leur retire tant que le menu d'Échap ou un trade est ouvert par-dessus.
func _update_keyboard():
	for screen in $UILayer.get_children():
		screen.set_process_input(not pause_menu.visible and not trade_screen.visible)

# 🔹 Gère le retour au menu principal depuis le menu d'Échap. L'invitation envoyée est retirée : le joueur n'y verrait pas le trade.
func on_return_to_main_menu():
	if not DataManager.sent_trade_invite.is_empty():
		Backend.leave_trade()
	# Libérée tout de suite : une animation en cours continuerait sinon une image de plus, hors de la scène.
	hatching_logic.free()
	SaveManager.save_options()
	get_tree().change_scene_to_file("res://Scenes/Main_menu.tscn")

# 🔹 Ouvre ou ferme l'inventaire, sauf pendant une éclosion ou derrière un menu.
func _toggle_inventory():
	if hatching_logic.is_hatching or hatching_logic.auto_hatch_enabled:
		return
	if inventory_screen.visible:
		set_game_state("hatching")
	elif _get_open_menus().is_empty():
		set_game_state("inventory")

# 🔹 Ouvre un menu par-dessus les œufs, sauf si une éclosion vient d'être demandée : elle se jouerait derrière.
func _open_menu(menu: Control):
	if not hatching_logic.is_hatching and not hatching_logic.auto_hatch_enabled:
		menu.show()

# 🔹 Ouvre l'auto-delete d'un œuf, avec la même règle que les autres menus.
func _open_auto_delete(egg_name: String):
	if not hatching_logic.is_hatching and not hatching_logic.auto_hatch_enabled:
		hatching_screen.auto_delete_menu.open_for_egg(egg_name)

# 🔹 Retourne les menus ouverts, de celui du fond à celui de devant : les nœuds d'un groupe sont dans l'ordre où ils se dessinent.
func _get_open_menus() -> Array:
	return get_tree().get_nodes_in_group(OverlayMenu.GROUP).filter(func(menu): return menu.is_visible_in_tree())

# 🔹 Indique si c'est le deuxième clic d'un double-clic dont le premier vient d'ouvrir ou de fermer un écran. Il tomberait sur ce qui
# est apparu dessous, sans que le joueur l'ait visé : un node de l'arbre, par exemple, qui s'achète d'un double-clic.
func _is_stray_click(event: InputEvent) -> bool:
	if not event is InputEventMouseButton or not event.pressed:
		return false
	var screens = _get_open_menus() + [inventory_screen.visible]
	if not event.double_click:
		_clicked_screens = screens
	return screens != _clicked_screens


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Reçoit et transmet les demandes d'éclosion au système de logique, sauf si un menu est ouvert par-dessus les œufs.
func on_hatch_requested(egg_name: String, count: int):
	if hatching_logic.is_hatching or not _get_open_menus().is_empty():
		return
	hatching_logic.on_hatch_requested(egg_name, count)

# 🔹 Montre le récap d'un auto-hatch par-dessus tous les écrans. Une fois fermé, il est perdu.
# Si le menu d'Échap est ouvert, il garde le clavier et le récap attend derrière.
func _show_auto_hatch_recap(recap: Dictionary):
	var recap_screen = AUTO_HATCH_RECAP_SCENE.instantiate()
	recap_screen.name = RECAP_NAME
	$UILayer.add_child(recap_screen)
	recap_screen.setup(recap)
	_update_keyboard()
	if not pause_menu.visible and not trade_screen.visible:
		get_viewport().gui_release_focus()

# 🔹 Met à jour les éléments de jeu qui dépendent du Gem Tree, de l'arbre de prestige et des rebirths.
func _on_upgrades_changed():
	hatching_logic.NumberOfEggMax = DataManager.get_hatch_max()
	hatching_screen.setup(hatching_logic)
	hatching_screen.get_node("%GemTreeBadge").visible = DataManager.has_affordable_node()

# 🔹 Fait le prestige automatique s'il est prêt, sauf pendant un trade : il ferait disparaître les pets proposés. Pendant un
# auto-hatch, HatchingLogic s'en charge entre deux ouvertures.
func _on_one_second_tick():
	if not hatching_logic.auto_hatch_enabled and not trade_screen.visible:
		hatching_logic.prestige_if_ready()

# 🔹 Le joueur vient de changer de langue : refait tous les écrans, et le remet où il était. L'ouverture qui se joue est déjà faite, et
# celle que le serveur prépare arrive d'abord, comme un prestige automatique : ils comptent aussi dans le récap.
func _on_language_changed():
	if _is_changing_language:
		return
	_is_changing_language = true
	while is_instance_valid(hatching_logic) and (hatching_logic.is_waiting_for_eggs or hatching_logic.is_prestiging):
		await get_tree().process_frame
	if not is_instance_valid(hatching_logic) or not is_inside_tree() or Backend.is_update_pending():
		return # le joueur est parti au menu principal, ou le jeu va se recharger : il a déjà retenu où le remettre
	Activity.remember(get_activity().merged({"hatch": {}, "is_new_language": true}, true))
	hatching_logic.free()
	get_tree().reload_current_scene()

# 🔹 Un trade commence ou se termine. Il s'ouvre devant tout le reste, et arrête l'auto-hatch : son récap attend derrière.
func _on_trade_screen_toggled():
	if trade_screen.visible:
		hatching_logic.auto_hatch_enabled = false
		trade_menu.hide()
		if pause_menu.visible:
			toggle_pause_menu()
	_update_keyboard()


# --- Fonctions de Mise à Jour de l'UI et des Paramètres ---

# 🔹 Met à jour le label affichant le nombre de pièces du joueur.
func _update_hud_coins():
	if is_instance_valid(coins_label):
		coins_label.text = tr("Coins: %s") % NumberFormat.format_compact(DataManager.coins)

# 🔹 Met à jour le label affichant le nombre de gemmes du joueur.
func _update_hud_gems(new_total: int):
	if is_instance_valid(gems_label):
		gems_label.text = tr("Gems: %s") % NumberFormat.format_compact(new_total)

# 🔹 Applique les préréglages de qualité graphique au monde 3D.
func apply_quality_setting(index: int):
	var world_3d = get_viewport().world_3d
	if not world_3d:
		return
	var env: Environment = world_3d.environment
	if not env:
		return
	match index:
		0:
			env.ssao_enabled = false
			env.ssil_enabled = false
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		1:
			env.ssao_enabled = true
			env.ssil_enabled = false
			get_viewport().msaa_3d = Viewport.MSAA_2X
		2:
			env.ssao_enabled = true
			env.ssil_enabled = true
			get_viewport().msaa_3d = Viewport.MSAA_4X

# 🔹 Active ou désactive le rendu des SubViewports d'un nœud parent pour optimiser les performances. Même actif, un aperçu hors de l'écran (bas de la liste des œufs) n'est pas rendu.
func set_subviewport_rendering(parent_node: Node, is_enabled: bool):
	if not parent_node:
		return
	var update_mode = SubViewport.UPDATE_WHEN_VISIBLE if is_enabled else SubViewport.UPDATE_DISABLED
	for viewport in parent_node.find_children("*", "SubViewport", true, false):
		viewport.set_update_mode(update_mode)

# 🔹 Affiche ou cache la notification sur le bouton de l'Index.
func _update_index_button_notification():
	index_notification_badge.visible = DataManager.has_index_reward_to_claim()

# 🔹 Affiche la notification du bouton des succès si une récompense attend, dans l'un ou l'autre de ses onglets.
func _update_achievements_button():
	hatching_screen.get_node("%AchievementsBadge").visible = not (DataManager.ready_tiers.is_empty() and DataManager.ready_mastery.is_empty())


# 🔹 Montre le bouton des trades dès que le serveur en parle, avec un « ! » si une invitation attend.
func _update_trade_button():
	hatching_screen.get_node("%TradeButton").visible = DataManager.live_version > 0
	hatching_screen.get_node("%TradeBadge").visible = not DataManager.trade_invites.is_empty()


# --- Messages au Joueur ---

# 🔹 Crée le label qui affiche les messages courts en haut de l'écran.
func _create_toast():
	var toast_layer = CanvasLayer.new()
	toast_layer.layer = 50
	add_child(toast_layer)
	_toast_label = Label.new()
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 28)
	_toast_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast_label.add_theme_constant_override("outline_size", 8)
	# Un fond sombre : le message reste lisible par-dessus le titre d'un menu.
	var style = StyleBoxFlat.new()
	style.bg_color = TOAST_BACKGROUND
	style.set_corner_radius_all(10)
	style.set_content_margin_all(8.0)
	style.content_margin_left = 20.0
	style.content_margin_right = 20.0
	_toast_label.add_theme_stylebox_override("normal", style)
	_toast_label.modulate.a = 0.0
	toast_layer.add_child(_toast_label)
	_toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	# Une deuxième ligne pousse la première vers le haut, sans recouvrir les menus du dessous.
	_toast_label.grow_vertical = Control.GROW_DIRECTION_BEGIN

# 🔹 Affiche un message court qui disparaît tout seul, plus tard s'il est long à lire. Deux messages de la même image s'affichent l'un sous l'autre.
func _show_toast(text: String):
	var frame = Engine.get_process_frames()
	_toast_label.text = "%s\n%s" % [_toast_label.text, text] if frame == _toast_frame else text
	_toast_frame = frame
	# Au-delà de deux lignes, le message descend au lieu de sortir par le haut de l'écran.
	var bottom = maxf(TOAST_BOTTOM, _toast_label.get_minimum_size().y)
	_toast_label.offset_top = bottom
	_toast_label.offset_bottom = bottom
	_toast_label.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(maxf(TOAST_VISIBLE_DURATION, TOAST_SECONDS_PER_LETTER * _toast_label.text.length()))
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, TOAST_FADE_DURATION)
