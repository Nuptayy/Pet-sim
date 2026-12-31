# HatchingLogic.gd
extends Node

# --- Signaux ---
signal animation_started
# Une ouverture commence à l'écran. is_lucky : elle a une luck multipliée (Lucky Eggs).
signal opening_shown(is_lucky)
signal animation_finished
signal auto_hatch_ended(recap)

# --- Constantes ---
const PetVisuals = preload("res://Scripts/PetVisuals.gd")
const Dust = preload("res://Scripts/Dust.gd")
const TreeTexts = preload("res://Scripts/TreeTexts.gd")
const SecretCopy = preload("res://Scripts/SecretCopy.gd")
const RED_CROSS_TEXTURE = preload("res://Assets/UI/red_cross.png")
# Un pet occupe la moitié de sa case : au-delà de 1.90, il passerait sur ses voisins.
const POP_SCALE_BY_ORDER = [1.20, 1.30, 1.50, 1.70, 1.90]
const SHAKE_SHARE = 0.5
const REVEAL_SHARE = 0.25
const END_PAUSE_SHARE = 0.25
const POP_GROW_DURATION = 0.18
const POP_SHRINK_DURATION = 0.22
# Largeur que garde le carré de l'effet Glitch au plus fort du « pop » : au-delà de 0.74, il passerait sur les voisins.
const POP_EFFECT_WIDTH = 0.7
const LABEL_FONT_SIZE = 48
const LABEL_OUTLINE_SIZE = 14
const LABEL_PIXELS_PER_EGG = 300.0
const LABEL_DISTANCE_RATIO = 0.72
const CRITICAL_COLOR = Color.GOLD
# Un œuf critique donne deux pets ; au-delà, il est méga critique (Mega Critical). Son « pop » est celui d'un pet très rare.
const MEGA_CRITICAL_COLOR = Color("ff5d5d")
const MEGA_CRITICAL_POP = 3
# Les œufs d'une ouverture chanceuse brillent comme un pet de ce type.
const LUCKY_EGG_TYPE = "Golden"
const COIN_CHECK_SECONDS = 1.0

# --- Paramètres de Jeu ---
@export var global_egg_scale_multiplier: float = 0.5

# --- État Interne ---
var NumberOfEggMax: int = 0
var is_hatching: bool = false
var auto_hatch_enabled: bool = false
var active_hatch_instances: Array[Dictionary] = []
var _egg_local_size: float = 1.0
var _auto_session: Dictionary = {}
# Ouverture à la main envoyée au serveur, tant qu'il n'a pas répondu : {egg, count}.
var _requested_hatch: Dictionary = {}
# Une ouverture est demandée au serveur, qui n'a pas encore répondu.
var is_waiting_for_eggs: bool = false
# Le prestige automatique est demandé au serveur, et la partie qu'il change n'est pas encore rechargée.
var is_prestiging: bool = false

# --- Références Externes (fournies par main.gd) ---
var camera: Camera3D
var egg_grid_container: Node3D
var viewport_container: Viewport


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Attend une session d'auto-hatch pour mesurer sa durée.
func _ready():
	set_process(false)

# 🔹 Mesure la durée de l'auto-hatch. Actif seulement pendant une session.
func _process(delta: float):
	_auto_session.seconds += delta


# --- Orchestration de l'Éclosion ---

# 🔹 Reçoit une demande d'éclosion (count = -1 pour basculer l'auto-hatch).
func on_hatch_requested(egg_name: String, count: int):
	if count == -1:
		_toggle_auto_hatch(egg_name)
	else:
		_start_hatch_sequence(egg_name, count, false)

# 🔹 Active ou désactive l'auto-hatch pour un œuf.
func _toggle_auto_hatch(egg_name: String):
	auto_hatch_enabled = not auto_hatch_enabled
	if auto_hatch_enabled:
		_auto_session = {"egg": egg_name, "seconds": 0.0, "eggs": 0, "groups": {}, "stop_reason": "", "dust": {}, "prestiges": 0, "points": 0}
		_auto_hatch_loop(egg_name)

# 🔹 Enchaîne les éclosions tant que l'auto-hatch est actif, puis rend la main à l'interface, avec un récap si la session a duré.
func _auto_hatch_loop(egg_name: String):
	var is_game_over = false
	set_process(true)
	while auto_hatch_enabled and is_inside_tree():
		if not is_hatching:
			await prestige_if_ready()
			var egg_to_open = _choose_auto_egg(egg_name)
			var count = _get_payable_count(egg_to_open)
			# Le prestige automatique vide les Coins : l'auto-hatch attend au lieu de s'arrêter.
			if count == 0 and "auto_prestige" in DataManager.comforts:
				await _wait(COIN_CHECK_SECONDS)
				continue
			# Sans de quoi payer un seul œuf, il en demande un quand même : le refus du serveur l'arrête et dit pourquoi.
			var result = await _start_hatch_sequence(egg_to_open, maxi(1, count), true)
			if not result.ok:
				auto_hatch_enabled = false
				is_game_over = result.error == "not_playing"
				_auto_session.stop_reason = Backend.ERROR_MESSAGES.get(result.error, "")
		if auto_hatch_enabled and is_inside_tree():
			await get_tree().process_frame
	set_process(false)
	animation_finished.emit()
	# Pas de récap si la partie s'est arrêtée : le joueur l'a quittée, ou une nouvelle version sort et la session reprendra après.
	if is_inside_tree() and not is_game_over and _auto_session.seconds >= GameConfig.AUTO_HATCH_RECAP_MIN_SECONDS:
		auto_hatch_ended.emit(_create_auto_hatch_recap())

# 🔹 Demande une éclosion au backend, joue l'animation des pets obtenus, puis retourne la réponse du backend.
func _start_hatch_sequence(egg_name: String, requested_count: int, from_auto_hatch: bool) -> Dictionary:
	if is_hatching:
		return {"ok": false, "error": "already_hatching"}
	is_hatching = true
	_requested_hatch = {} if from_auto_hatch else {"egg": egg_name, "count": requested_count}
	is_waiting_for_eggs = true
	# L'ouverture entre dans la session avant l'animation : un changement de langue ou de réglages peut la couper.
	var result = await Backend.hatch(egg_name, requested_count, _add_to_auto_session if from_auto_hatch else Callable())
	is_waiting_for_eggs = false
	_requested_hatch = {}
	if not result.ok:
		is_hatching = false
		return result
	animation_started.emit()
	var is_lucky = result.get("lucky", false)
	opening_shown.emit(is_lucky)
	_cleanup_previous_instances()
	_place_eggs_on_grid(result.pets, GameConfig.get_egg_scene(egg_name))
	if is_lucky:
		for instance in active_hatch_instances:
			PetVisuals.apply_type_effect(instance.node, GameConfig.get_type_by_name(LUCKY_EGG_TYPE))
	await _play_hatch_animation()
	await _wait(END_PAUSE_SHARE * _get_cycle_duration())
	_cleanup_previous_instances()
	is_hatching = false
	if not from_auto_hatch:
		animation_finished.emit()
	return result


# --- Reprise après une Mise à Jour ---

# 🔹 Retourne la session d'auto-hatch en cours, ou celle du dernier récap, avec seulement le nombre de pets par sorte.
func get_auto_session() -> Dictionary:
	var session = _auto_session.duplicate()
	session.groups = {}
	for kind_key in _auto_session.groups:
		session.groups[kind_key] = _auto_session.groups[kind_key].count
	return session

# 🔹 Retourne l'ouverture à la main que le serveur n'a pas encore faite : {egg, count}, ou un dictionnaire vide.
func get_requested_hatch() -> Dictionary:
	return _requested_hatch

# 🔹 Reprend un auto-hatch interrompu, avec son récap là où il en était. S'il était déjà fini, ou si son œuf n'est plus ouvert,
# montre ce récap.
func resume_auto_session(session: Dictionary, is_running: bool):
	_auto_session = {
		"egg": session.egg, "seconds": float(session.seconds), "eggs": int(session.eggs), "groups": {},
		"stop_reason": session.stop_reason, "dust": session.dust, "prestiges": int(session.prestiges), "points": int(session.points)
	}
	for kind_key in session.groups:
		var kind = kind_key.split("_")
		if GameConfig.pet_definitions.has(kind[0]) and not GameConfig.get_type_by_name(kind[1]).is_empty():
			var pet = {"base_name": kind[0], "type": GameConfig.get_type_by_name(kind[1])}
			_auto_session.groups[kind_key] = {"key": kind_key, "data": pet, "count": int(session.groups[kind_key])}
	var egg_def = GameConfig.get_egg_definition(session.egg)
	if is_running and not egg_def.is_empty() and DataManager.is_egg_open(egg_def):
		auto_hatch_enabled = true
		_auto_hatch_loop(session.egg)
	else:
		auto_hatch_ended.emit(_create_auto_hatch_recap())


# --- Prestige Automatique ---

# 🔹 Fait le prestige automatique s'il est prêt, puis l'annonce. Jamais pendant une ouverture : le serveur le refuserait.
func prestige_if_ready():
	if is_hatching or is_prestiging or not DataManager.is_auto_prestige_ready():
		return
	is_prestiging = true
	# Comme une ouverture, il entre tout de suite dans la session : le joueur peut l'arrêter pendant la réponse.
	var result = await Backend.prestige(_add_prestige_to_auto_session if auto_hatch_enabled else Callable())
	is_prestiging = false
	if not result.ok:
		return
	DataManager.notify(Dust.add_line(tr("Auto prestige: + %s") % TreeTexts.format_points(int(result.points)), result.dust))
	if not result.get("nodes", []).is_empty():
		DataManager.notify(TreeTexts.get_auto_purchase_text(result.nodes.size()))

# 🔹 Choisit l'œuf suivant de l'auto-hatch : toujours celui du joueur, sauf avec le prestige automatique, qui vide les Coins. C'est
# alors le plus cher dont il peut payer une ouverture complète, sans dépasser le sien, ou à défaut le moins cher.
func _choose_auto_egg(egg_name: String) -> String:
	if not "auto_prestige" in DataManager.comforts:
		return egg_name
	var highest_cost = GameConfig.get_egg_definition(egg_name).cost
	var eggs = GameConfig.egg_definitions.filter(func(egg): return DataManager.is_egg_open(egg) and egg.cost <= highest_cost)
	eggs.sort_custom(func(a, b): return a.cost < b.cost)
	var best_egg = eggs[0]
	for egg_def in eggs:
		if egg_def.cost * NumberOfEggMax <= DataManager.coins:
			best_egg = egg_def
	return best_egg.name

# 🔹 Retourne combien d'œufs l'auto-hatch peut ouvrir : autant que les Coins le permettent, sans dépasser le maximum du joueur.
func _get_payable_count(egg_name: String) -> int:
	return floori(minf(NumberOfEggMax, DataManager.coins / GameConfig.get_egg_definition(egg_name).cost))


# --- Récap de l'Auto-Hatch ---

# 🔹 Compte les œufs et la poussière d'une ouverture, et range par sorte les pets que l'auto-delete n'a pas supprimés.
func _add_to_auto_session(result: Dictionary):
	_auto_session.eggs += result.pets.size()
	Dust.add(_auto_session.dust, result.get("dust", {}))
	for pet in result.pets:
		# Un type que le jeu ne connaît pas encore : de nouveaux réglages viennent d'arriver.
		if pet.to_be_deleted or pet.type.is_empty():
			continue
		var kind_key = DataManager.get_kind_key(pet.base_name, pet.type.name)
		var group = _auto_session.groups.get_or_add(kind_key, {"key": kind_key, "data": pet, "count": 0})
		group.count += pet.count

# 🔹 Compte un prestige automatique : ses points, et la poussière des pets qu'il a pris.
func _add_prestige_to_auto_session(result: Dictionary):
	_auto_session.prestiges += 1
	_auto_session.points += int(result.points)
	Dust.add(_auto_session.dust, result.dust)

# 🔹 Résume la session pour le joueur, avec les sortes de pets gardées de la meilleure à la moins bonne.
func _create_auto_hatch_recap() -> Dictionary:
	var best_groups = _auto_session.groups.values()
	best_groups.sort_custom(func(a, b): return GameConfig.is_better_pet(a.data, b.data))
	return {
		"seconds": int(_auto_session.seconds),
		"eggs": _auto_session.eggs,
		"stop_reason": _auto_session.stop_reason,
		"dust": _auto_session.dust,
		"prestiges": _auto_session.prestiges,
		"points": _auto_session.points,
		"best_groups": best_groups.slice(0, GameConfig.AUTO_HATCH_RECAP_MAX_KINDS)
	}


# --- Animation et Placement ---

# 🔹 Place un œuf 3D par pet tiré, en grille centrée devant la caméra.
func _place_eggs_on_grid(pets_data: Array, egg_model_scene: PackedScene):
	var count = pets_data.size()
	if count == 0:
		return
	var view_size = _get_view_size()
	var cols = int(ceil(sqrt(count)))
	var rows = int(ceil(count / float(cols)))
	var cell_size = min(view_size.x / cols, view_size.y / rows)
	var temp_egg = egg_model_scene.instantiate()
	var egg_original_max_dim = _get_total_aabb(temp_egg).get_longest_axis_size()
	temp_egg.free()
	var target_size = _get_3d_world_size_from_viewport(Vector2.ONE * cell_size).x
	var scale_factor = 1.0
	_egg_local_size = 1.0
	if egg_original_max_dim > 0.001:
		scale_factor = target_size / egg_original_max_dim
		_egg_local_size = egg_original_max_dim
	var plane = Plane(Vector3.FORWARD, 0)
	for i in range(count):
		var grid_pos = Vector2i(i % cols, floori(i / float(cols)))
		var screen_pos = _get_centered_screen_pos_for_grid(grid_pos, count, cols, cell_size)
		var world_pos = plane.intersects_ray(camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))
		if world_pos == null:
			continue
		var egg_instance = egg_model_scene.instantiate()
		egg_grid_container.add_child(egg_instance)
		egg_instance.scale = Vector3.ONE * scale_factor * global_egg_scale_multiplier
		egg_instance.position = world_pos
		PetVisuals.set_render_layer(egg_instance, PetVisuals.RENDER_LAYER_WORLD)
		active_hatch_instances.append({"node": egg_instance, "pet_data": pets_data[i]})

# 🔹 Joue la secousse des œufs puis révèle les pets.
func _play_hatch_animation():
	if active_hatch_instances.is_empty():
		return
	var safe_speed = _get_safe_speed()
	var shake_duration = SHAKE_SHARE * _get_cycle_duration()
	var elapsed_time = 0.0
	# Le joueur peut quitter la partie pendant l'animation : hors de l'arbre, cette boucle ne finirait jamais.
	while elapsed_time < shake_duration and is_inside_tree():
		elapsed_time += get_process_delta_time()
		var angle = sin(elapsed_time * 8.0) * 0.3
		for instance in active_hatch_instances:
			if is_instance_valid(instance.node):
				instance.node.rotation.y = angle
		await get_tree().process_frame
	if not is_inside_tree():
		return
	for instance in active_hatch_instances:
		if is_instance_valid(instance.node):
			_reveal_pet(instance.node, instance.pet_data, safe_speed)
	await _wait(REVEAL_SHARE * _get_cycle_duration())

# 🔹 Remplace un œuf par le modèle du pet tiré, avec son nom, son effet, l'annonce d'un critique et sa croix d'auto-delete. Un secret
# montre aussi son numéro, et s'annonce en haut de l'écran : son nom passe trop vite pendant un auto-hatch.
func _reveal_pet(holder_node: Node3D, pet_data: Dictionary, safe_speed: float):
	if holder_node.get_child_count() > 0:
		holder_node.get_child(0).visible = false
	var pet_instance = PetVisuals.create_pet_model(pet_data.base_name, pet_data.type, PetVisuals.RENDER_LAYER_WORLD)
	holder_node.add_child(pet_instance)
	# Un pet prend la place de son œuf : il a la même taille que lui.
	pet_instance.scale = Vector3.ONE * _egg_local_size / PetVisuals.PET_SIZE
	pet_instance.global_rotation = camera.global_rotation
	var pet_label = GameConfig.get_pet_label(pet_data.base_name, pet_data.type.name)
	if not pet_data.numbers.is_empty():
		pet_label += " " + SecretCopy.get_numbers_text(pet_data.numbers)
		DataManager.notify(tr("%s found: %s!") % [GameConfig.get_pet_rarity(pet_data.base_name), pet_label])
	_add_label(holder_node, pet_label, -LABEL_DISTANCE_RATIO, Color.WHITE)
	var is_critical = pet_data.count > 1
	var is_mega_critical = pet_data.count > 2
	if is_mega_critical:
		_add_label(holder_node, tr("MEGA CRITICAL x%d") % pet_data.count, LABEL_DISTANCE_RATIO, MEGA_CRITICAL_COLOR)
	elif is_critical:
		_add_label(holder_node, tr("CRITICAL x%d") % pet_data.count, LABEL_DISTANCE_RATIO, CRITICAL_COLOR)
	if pet_data.type.order > 0 or is_critical:
		_play_pop_animation(pet_instance, maxi(pet_data.type.order, MEGA_CRITICAL_POP if is_mega_critical else 0), safe_speed)
	if pet_data.get("to_be_deleted", false):
		var cross_sprite = Sprite3D.new()
		cross_sprite.texture = RED_CROSS_TEXTURE
		cross_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		cross_sprite.no_depth_test = true
		cross_sprite.pixel_size = 0.01
		holder_node.add_child(cross_sprite)

# 🔹 Affiche un texte au-dessus ou au-dessous d'un pet révélé (height_ratio : distance du centre, en tailles d'œuf).
func _add_label(holder_node: Node3D, text: String, height_ratio: float, color: Color):
	var label = Label3D.new()
	label.text = text
	label.modulate = color
	label.font_size = LABEL_FONT_SIZE
	label.outline_size = LABEL_OUTLINE_SIZE
	label.pixel_size = _egg_local_size / LABEL_PIXELS_PER_EGG
	label.no_depth_test = true
	label.render_priority = 1
	label.outline_render_priority = 0
	holder_node.add_child(label)
	label.position = Vector3(0, _egg_local_size * height_ratio, 0)
	label.global_rotation = camera.global_rotation

# 🔹 Joue un "pop" dont l'intensité dépend de la rareté du type et la durée de la vitesse d'éclosion. Le carré de l'effet Glitch,
# plus large que son pet, se resserre pendant que le pet grandit.
func _play_pop_animation(pet_node: Node3D, type_order: int, safe_speed: float):
	var peak_scale = pet_node.scale * POP_SCALE_BY_ORDER[clampi(type_order, 0, POP_SCALE_BY_ORDER.size() - 1)]
	var grow_time = POP_GROW_DURATION / safe_speed
	var shrink_time = POP_SHRINK_DURATION / safe_speed
	var changes = [[pet_node, "scale", pet_node.scale, peak_scale]]
	var square = pet_node.find_child(PetVisuals.EFFECT_SQUARE_NAME, true, false)
	if square != null:
		changes.append([square.mesh, "size:x", square.mesh.size.x, square.mesh.size.x * POP_EFFECT_WIDTH])
	for change in changes:
		var tween = create_tween()
		tween.tween_property(change[0], change[1], change[3], grow_time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tween.tween_property(change[0], change[1], change[2], shrink_time).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_ELASTIC)
	if type_order >= 2:
		var spin_tween = create_tween()
		spin_tween.tween_property(pet_node, "rotation:y", pet_node.rotation.y + TAU, grow_time + shrink_time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)


# --- Utilitaires ---

# 🔹 Retourne la vitesse d'éclosion, jamais inférieure à 1.
func _get_safe_speed() -> float:
	return max(DataManager.get_total_speed_boost(), 1.0)

# 🔹 Retourne la durée d'une ouverture complète, en secondes (le serveur refuse les ouvertures plus rapides).
func _get_cycle_duration() -> float:
	return GameConfig.hatch_cycle_seconds / _get_safe_speed()

# 🔹 Attend une durée en secondes.
func _wait(duration: float):
	if is_inside_tree():
		await get_tree().create_timer(duration).timeout

# 🔹 Retourne la taille du viewport dans les coordonnées utilisées par la caméra.
func _get_view_size() -> Vector2:
	return viewport_container.get_visible_rect().size

# 🔹 Supprime les œufs et pets 3D de l'éclosion précédente.
func _cleanup_previous_instances():
	for instance in active_hatch_instances:
		if is_instance_valid(instance.node):
			instance.node.queue_free()
	active_hatch_instances.clear()

# 🔹 Calcule la position écran du centre d'une cellule, avec la dernière ligne centrée.
func _get_centered_screen_pos_for_grid(grid_pos: Vector2i, total_items: int, cols: int, cell_size: float) -> Vector2:
	var view_size = _get_view_size()
	var rows = int(ceil(total_items / float(cols)))
	var items_in_row = cols
	if grid_pos.y == rows - 1:
		items_in_row = total_items - (rows - 1) * cols
	var x_offset = (view_size.x - items_in_row * cell_size) / 2.0
	var y_offset = (view_size.y - rows * cell_size) / 2.0
	return Vector2(x_offset + grid_pos.x * cell_size, y_offset + grid_pos.y * cell_size) + Vector2.ONE * cell_size / 2.0

# 🔹 Convertit une taille en pixels écran en taille dans le monde 3D.
func _get_3d_world_size_from_viewport(size_in_pixels: Vector2) -> Vector2:
	var plane = Plane(Vector3.FORWARD, 0)
	var pos0 = plane.intersects_ray(camera.project_ray_origin(Vector2.ZERO), camera.project_ray_normal(Vector2.ZERO))
	var pos1 = plane.intersects_ray(camera.project_ray_origin(size_in_pixels), camera.project_ray_normal(size_in_pixels))
	if pos0 != null and pos1 != null:
		return Vector2(abs(pos1.x - pos0.x), abs(pos1.y - pos0.y))
	return Vector2.ONE

# 🔹 Calcule la boîte englobante d'un nœud 3D et de tous ses enfants.
func _get_total_aabb(node: Node3D) -> AABB:
	var total_aabb = AABB()
	if node is VisualInstance3D:
		total_aabb = node.get_aabb()
	for child in node.get_children():
		if child is Node3D:
			total_aabb = total_aabb.merge(child.transform * _get_total_aabb(child))
	return total_aabb
