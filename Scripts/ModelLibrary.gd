# ModelLibrary.gd
extends RefCounted

# --- Constantes ---
const CACHE_DIR = "user://models"
const MAX_MODEL_BYTES = 5 * 1024 * 1024
const MAX_TOTAL_BYTES = 200 * 1024 * 1024
const PLACEHOLDER_MODEL = preload("res://Assets/Egg.glb")
const EGG_SCENE = preload("res://Scenes/Egg.tscn")
const BUILT_IN_MODELS = {
	"cat": preload("res://Assets/Pets/cat/Cat.glb"),
	"rabbit": preload("res://Assets/Pets/Rabbit/Untitled.glb"),
	"bee": preload("res://Assets/Pets/bee/Bee.glb")
}

# --- État Partagé ---
static var _files: Dictionary = {}
static var _scenes: Dictionary = {}


# --- Accès aux Modèles ---

# 🔹 Retourne le modèle d'un pet : celui du serveur, sinon celui livré avec le jeu, sinon le modèle de remplacement.
static func get_pet_model(model_id: String) -> PackedScene:
	var downloaded = _get_downloaded(model_id, false)
	return downloaded if downloaded != null else BUILT_IN_MODELS.get(model_id, PLACEHOLDER_MODEL)

# 🔹 Retourne la scène d'un œuf : un nœud parent qui contient le modèle, comme Egg.tscn.
static func get_egg_scene(model_id: String) -> PackedScene:
	var downloaded = _get_downloaded(model_id, true)
	return downloaded if downloaded != null else EGG_SCENE


# --- Téléchargement ---

# 🔹 Retourne les modèles de la configuration qui manquent sur ce PC, et supprime les fichiers devenus inutiles.
static func prepare(models: Dictionary) -> Array[String]:
	_files.clear()
	_scenes.clear()
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	var missing: Array[String] = []
	var wanted_files = []
	var total_bytes = 0
	for model_id in models:
		var sha256 = str(models[model_id].sha256)
		var size = int(models[model_id].size)
		if not _is_sha256(sha256) or size <= 0 or size > MAX_MODEL_BYTES or total_bytes + size > MAX_TOTAL_BYTES:
			printerr("Modèle 3D ignoré : ", model_id)
			continue
		total_bytes += size
		wanted_files.append(sha256 + ".glb")
		if FileAccess.get_sha256(_get_path(sha256)) == sha256:
			_files[model_id] = sha256
		else:
			missing.append(model_id)
	for file_name in DirAccess.get_files_at(CACHE_DIR):
		if not file_name in wanted_files:
			DirAccess.remove_absolute(CACHE_DIR.path_join(file_name))
	return missing

# 🔹 Garde un modèle téléchargé si son contenu est bien celui annoncé (model : {size, sha256}), et retourne false sinon.
static func store(model_id: String, model: Dictionary, content: PackedByteArray) -> bool:
	var sha256 = str(model.sha256)
	if content.is_empty() or content.size() != int(model.size) or content.slice(0, 4).get_string_from_ascii() != "glTF":
		return false
	var hashing = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(content)
	if hashing.finish().hex_encode() != sha256:
		return false
	var file = FileAccess.open(_get_path(sha256), FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(content)
	file.close()
	_files[model_id] = sha256
	return true


# --- Méthodes Internes ---

# 🔹 Retourne la scène d'un modèle téléchargé, lue sur le disque au premier appel, ou null s'il n'y en a pas.
static func _get_downloaded(model_id: String, is_egg: bool) -> PackedScene:
	if not _files.has(model_id):
		return null
	var key = "%s|%s" % [model_id, is_egg]
	if not _scenes.has(key):
		_scenes[key] = _load_scene(_get_path(_files[model_id]))
	return _scenes[key]

# 🔹 Lit un fichier .glb et le range sous un nœud parent, ou retourne null s'il est illisible.
static func _load_scene(path: String) -> PackedScene:
	var document = GLTFDocument.new()
	var state = GLTFState.new()
	if document.append_from_buffer(FileAccess.get_file_as_bytes(path), "", state) != OK:
		return null
	var model = document.generate_scene(state)
	if model == null:
		return null
	var root = Node3D.new()
	root.add_child(model)
	_own_recursive(model, root)
	var scene = PackedScene.new()
	var error = scene.pack(root)
	root.free()
	return scene if error == OK else null

# 🔹 Rattache un nœud et ses enfants à la racine d'une scène : seuls les nœuds rattachés y sont enregistrés.
static func _own_recursive(node: Node, root: Node):
	node.owner = root
	for child in node.get_children():
		_own_recursive(child, root)

# 🔹 Retourne le chemin d'un modèle téléchargé.
static func _get_path(sha256: String) -> String:
	return CACHE_DIR.path_join(sha256 + ".glb")

# 🔹 Vérifie qu'une empreinte reçue ne contient que 64 chiffres hexadécimaux : elle devient un nom de fichier.
static func _is_sha256(text: String) -> bool:
	return text.length() == 64 and text.is_valid_hex_number() and not text.begins_with("-") and not text.begins_with("+")
