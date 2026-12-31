# PetVisuals.gd
extends RefCounted

# --- Constantes ---
const RENDER_LAYER_WORLD = 1
const RENDER_LAYER_EGG_PREVIEW = 2
const RENDER_LAYER_PET_PREVIEW = 3
# Plus grand côté d'un pet affiché, en unités : le même pour tous, quelle que soit la taille de leur fichier.
const PET_SIZE = 2.8
# Effets dessinés sur un carré posé devant le pet, pour pouvoir déborder de sa silhouette.
const SCREEN_EFFECTS = ["res://Shaders/glitch_effect.gdshader"]
const SCREEN_EFFECT_MARGIN = Vector2(1.6, 0.3)
const EFFECT_SQUARE_NAME = "EffectSquare"

# --- État Partagé ---
static var _effect_materials: Dictionary = {}
static var _silhouette_material: StandardMaterial3D


# --- Création de Modèles ---

# 🔹 Instancie le modèle 3D d'un pet avec l'effet de son type, sur la couche de rendu donnée.
# Il est rangé sous un nœud parent, que l'appelant peut agrandir ou tourner sans changer la taille commune des pets.
static func create_pet_model(pet_base_name: String, type_info: Dictionary, render_layer: int) -> Node3D:
	var model: Node3D = GameConfig.get_pet_model(pet_base_name).instantiate()
	_fit_model(model)
	set_render_layer(model, render_layer)
	apply_type_effect(model, type_info)
	var pet = Node3D.new()
	pet.add_child(model)
	return pet

# 🔹 Retire immédiatement de l'arbre tous les enfants d'un nœud, puis les libère.
static func clear_children(parent: Node):
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


# --- Effets Visuels ---

# 🔹 Applique le shader du type de pet : en surcouche sur ses meshes, ou sur un carré devant lui.
static func apply_type_effect(model: Node3D, type_info: Dictionary):
	var shader_path: String = type_info.get("shader", "")
	var material = _get_effect_material(shader_path)
	if material == null:
		return
	var meshes = {}
	_collect_meshes(model, Transform3D.IDENTITY, meshes)
	if meshes.is_empty():
		return
	var bounds = _get_bounds(meshes)
	var unit = maxf(bounds.size.x, bounds.size.y) / PET_SIZE
	if shader_path in SCREEN_EFFECTS:
		_add_screen_effect(model, material, bounds, unit, meshes.keys()[0].layers)
		return
	for mesh in meshes:
		var to_model: Transform3D = meshes[mesh]
		mesh.material_overlay = material
		mesh.set_instance_shader_parameter("pet_center", to_model.affine_inverse() * bounds.get_center())
		mesh.set_instance_shader_parameter("pet_unit", unit / to_model.basis.get_scale().x)

# 🔹 Rend le modèle entièrement noir pour figurer un pet non découvert.
static func apply_silhouette(model: Node):
	if _silhouette_material == null:
		_silhouette_material = StandardMaterial3D.new()
		_silhouette_material.albedo_color = Color.BLACK
		_silhouette_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_set_override_recursive(model, _silhouette_material)

# 🔹 Place tous les meshes d'un nœud sur une couche de rendu donnée.
static func set_render_layer(node: Node, layer_number: int):
	if node is MeshInstance3D:
		node.layers = 1 << (layer_number - 1)
	for child in node.get_children():
		set_render_layer(child, layer_number)


# --- Méthodes Internes ---

# 🔹 Retourne le matériau partagé d'un shader d'effet, créé au premier appel, ou null pour un type sans effet.
static func _get_effect_material(shader_path: String) -> ShaderMaterial:
	if shader_path.is_empty():
		return null
	if not _effect_materials.has(shader_path):
		var shader = load(shader_path) as Shader
		if shader == null:
			return null
		var material = ShaderMaterial.new()
		material.shader = shader
		material.render_priority = -1  # dessiné avant les textes 3D, pour ne jamais passer dessus
		_effect_materials[shader_path] = material
	return _effect_materials[shader_path]

# 🔹 Range dans meshes chaque mesh d'un modèle, avec sa transformation par rapport à ce modèle.
static func _collect_meshes(node: Node, to_model: Transform3D, meshes: Dictionary):
	if node is MeshInstance3D and node.mesh != null:
		meshes[node] = to_model
	for child in node.get_children():
		_collect_meshes(child, to_model * child.transform if child is Node3D else to_model, meshes)

# 🔹 Retourne la boîte qui contient tous les meshes d'un modèle.
static func _get_bounds(meshes: Dictionary) -> AABB:
	var bounds = AABB()
	for mesh in meshes:
		var box: AABB = meshes[mesh] * mesh.get_aabb()
		bounds = bounds.merge(box) if bounds.has_surface() else box
	return bounds

# 🔹 Met un modèle à la taille commune des pets et le centre en hauteur, sans déplacer l'axe autour duquel il tourne.
static func _fit_model(model: Node3D):
	var meshes = {}
	_collect_meshes(model, Transform3D.IDENTITY, meshes)
	if meshes.is_empty():
		return
	var bounds = _get_bounds(meshes)
	var width = 2.0 * maxf(absf(bounds.position.x), absf(bounds.end.x))
	var ratio = PET_SIZE / maxf(width, bounds.size.y)
	model.scale = Vector3.ONE * ratio
	model.position = Vector3.DOWN * bounds.get_center().y * ratio

# 🔹 Pose devant un modèle le carré qui porte un effet d'écran, centré sur l'axe autour duquel il tourne : ailleurs, il s'écarterait
# de sa place pendant une pirouette.
static func _add_screen_effect(model: Node3D, material: Material, bounds: AABB, unit: float, layers: int):
	var square = MeshInstance3D.new()
	square.name = EFFECT_SQUARE_NAME
	square.mesh = QuadMesh.new()
	square.mesh.size = Vector2(2.0 * maxf(absf(bounds.position.x), absf(bounds.end.x)), bounds.size.y) + SCREEN_EFFECT_MARGIN * unit
	square.position.y = bounds.get_center().y
	square.extra_cull_margin = bounds.size.length()
	square.material_override = material
	square.layers = layers
	square.set_instance_shader_parameter("pet_unit", unit)
	model.add_child(square)

# 🔹 Remplace récursivement le matériau de chaque mesh.
static func _set_override_recursive(node: Node, material: Material):
	if node is MeshInstance3D:
		node.material_override = material
	for child in node.get_children():
		_set_override_recursive(child, material)
