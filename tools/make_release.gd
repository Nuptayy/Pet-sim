# make_release.gd
# Prépare les 3 fichiers d'une release GitHub à partir de l'exe exporté par Godot (préréglage Windows, jeu inclus dans l'exe) :
#   Godot --headless --path . -s res://tools/make_release.gd -- "Export/egg openning simulator.exe"
# La toute première fois, AVANT l'export, crée la clé qui signe les mises à jour :
#   Godot --headless --path . -s res://tools/make_release.gd -- --new-key
# La clé privée reste sur ce PC, hors du projet. Perdue, les joueurs devront télécharger une fois le jeu à la main ;
# volée, quelqu'un d'autre pourrait signer une fausse mise à jour.
extends SceneTree

# --- Constantes ---
const GameFiles = preload("res://Scripts/GameFiles.gd")
const Updater = preload("res://Scripts/Updater.gd")
const PUBLIC_KEY_PATH = "res://Scripts/UpdateKey.gd"
const PRIVATE_KEY_FILE = "pet-sim-cle/cle-privee.pem"
const KEY_BITS = 4096
# D'anciens modèles, gardés dans le projet mais pas utilisés par le jeu : 5 Mo de trop dans chaque mise à jour.
const UNUSED_FOLDER = "Assets/Pets/OG"
# Le format des jeux (.pck) exportés par Godot 4.6, pour lire la liste de leurs fichiers.
const PACK_FORMAT = 3


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Lit la commande, fait le travail demandé, puis retourne 0, ou 1 si quelque chose ne va pas.
func _init():
	var arguments = OS.get_cmdline_user_args()
	var problem = "Donne le chemin de l'exe exporté, ou --new-key."
	if arguments.size() == 1:
		problem = _create_key() if arguments[0] == "--new-key" else _make_release(arguments[0].replace("\\", "/"))
	if not problem.is_empty():
		printerr("ERREUR : ", problem)
	quit(0 if problem.is_empty() else 1)


# --- Clé ---

# 🔹 Crée la clé privée sur ce PC et écrit la clé publique dans le jeu. Ne remplace jamais une clé existante.
func _create_key() -> String:
	var path = _get_private_key_path()
	if FileAccess.file_exists(path):
		return "une clé existe déjà dans %s. La remplacer bloquerait les mises à jour des joueurs." % path
	var key = Crypto.new().generate_rsa(KEY_BITS)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if key.save(path) != OK:
		return "impossible d'écrire %s." % path
	var text = FileAccess.get_file_as_string(PUBLIC_KEY_PATH)
	var start = text.find("const PUBLIC_KEY")
	var file = FileAccess.open(PUBLIC_KEY_PATH, FileAccess.WRITE)
	file.store_string('%sconst PUBLIC_KEY = """%s"""\n' % [text.left(start), key.save_to_string(true)])
	print("Clé privée créée : ", path)
	print("Fais-en une copie sur une clé USB, et ne l'envoie à personne.")
	print("Commit Scripts/UpdateKey.gd (clé publique), puis exporte le jeu.")
	return ""

# 🔹 Retourne le chemin de la clé privée, dans le dossier personnel : jamais dans un dépôt.
func _get_private_key_path() -> String:
	return OS.get_environment("USERPROFILE").replace("\\", "/").path_join(PRIVATE_KEY_FILE)


# --- Release ---

# 🔹 Crée le dossier de la release à côté de l'exe : le zip pour les nouveaux joueurs, le jeu seul et l'annonce signée pour les autres.
func _make_release(exe_path: String) -> String:
	var key = CryptoKey.new()
	if not FileAccess.file_exists(_get_private_key_path()) or key.load(_get_private_key_path()) != OK:
		return "pas de clé dans %s. La première fois, lance l'outil avec --new-key, puis refais l'export." % _get_private_key_path()
	# Chemin complet : une fois le jeu exporté chargé, Godot chercherait un chemin court dedans, et pas sur le disque.
	if exe_path.is_relative_path():
		exe_path = ProjectSettings.globalize_path("res://").path_join(exe_path)
	var folder = exe_path.get_base_dir().path_join("release")
	DirAccess.make_dir_recursive_absolute(folder)
	for file_name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file_name))
	var engine_path = folder.path_join("engine.tmp")
	var pack_path = folder.path_join(Updater.PACK_FILE)
	var is_split = GameFiles.split(exe_path, engine_path, pack_path)
	DirAccess.remove_absolute(engine_path)
	if not is_split:
		return "%s ne contient pas le jeu. Coche « Embed PCK » dans l'export Windows." % exe_path
	var file_names = _list_files(pack_path)
	if file_names.is_empty():
		return "impossible de lire la liste des fichiers de %s : le format des jeux exportés par Godot a peut-être changé (PACK_FORMAT)." % exe_path
	if file_names.any(func(file_name): return file_name.begins_with(UNUSED_FOLDER + "/")):
		return "l'export contient encore %s, que le jeu n'utilise pas. Écris exclude_filter=\"%s/*\" dans export_presets.cfg (dans Godot : Exporter, onglet Ressources, filtre pour exclure des fichiers), puis refais l'export." % [UNUSED_FOLDER, UNUSED_FOLDER]
	# La version annoncée est celle que contient vraiment l'exe, pas celle du projet : l'export a pu être oublié.
	if not ProjectSettings.load_resource_pack(pack_path, true):
		return "le jeu contenu dans %s est illisible." % exe_path
	var version = _read_exported_version()
	if version.is_empty():
		return "%s est incomplet : il ne contient pas les réglages du jeu. Refais l'export." % exe_path
	var zip_path = folder.path_join(Updater.ZIP_FILE % version)
	if not _zip(exe_path, zip_path):
		return "impossible de créer %s." % zip_path
	var text = JSON.stringify({"version": version, "godot": GameFiles.read_engine_version(pack_path), "pack": _describe(pack_path), "zip": _describe(zip_path)})
	var signature = Crypto.new().sign(HashingContext.HASH_SHA256, text.sha256_buffer(), key)
	var file = FileAccess.open(folder.path_join(Updater.RELEASE_FILE), FileAccess.WRITE)
	file.store_string(JSON.stringify({"data": text, "signature": Marshalls.raw_to_base64(signature)}, "\t"))
	file.close()
	# Relue comme le fera cette version du jeu, avec la clé publique qu'elle contient.
	var exported_key = ResourceLoader.load(PUBLIC_KEY_PATH, "", ResourceLoader.CACHE_MODE_IGNORE).PUBLIC_KEY
	if Updater.read_release(FileAccess.get_file_as_bytes(folder.path_join(Updater.RELEASE_FILE)), exported_key).is_empty():
		DirAccess.remove_absolute(folder.path_join(Updater.RELEASE_FILE))
		return "l'exe ne contient pas la bonne clé publique. Refais l'export après avoir créé la clé."
	print("Release v%s prête dans %s" % [version, folder])
	for file_name in DirAccess.get_files_at(folder):
		print("  %s (%.1f Mo)" % [file_name, _describe(folder.path_join(file_name)).size / 1048576.0])
	print("Sur GitHub : tag v%s, avec ces 3 fichiers et leurs noms exacts. Déploie le serveur seulement après." % version)
	return ""

# 🔹 Retourne les noms des fichiers d'un jeu exporté, ou une liste vide si son format n'est pas celui prévu. Ils se lisent dans le
# .pck même : une fois le jeu chargé, Godot montre dans res:// ses fichiers mélangés à ceux du projet.
func _list_files(pack_path: String) -> Array:
	var file_names = []
	var file = FileAccess.open(pack_path, FileAccess.READ)
	file.seek(4)
	if file.get_32() != PACK_FORMAT:
		return file_names
	file.seek(32)
	file.seek(file.get_64())
	for i in range(file.get_32()):
		file_names.append(file.get_buffer(file.get_32()).get_string_from_utf8())
		# Après chaque nom : place (8 octets), taille (8), empreinte (16) et options (4).
		file.seek(file.get_position() + 36)
	return file_names

# 🔹 Retourne la version écrite dans les réglages du jeu exporté, déjà chargé à la place de ceux du projet.
func _read_exported_version() -> String:
	var file = FileAccess.open("res://project.binary", FileAccess.READ)
	if file == null:
		return ""
	file.seek(4)
	for i in range(file.get_32()):
		var key = file.get_pascal_string()
		var value = file.get_var()
		if key == "application/config/version":
			return str(value)
	return ""

# 🔹 Range l'exe complet dans un zip, sous le nom du jeu.
func _zip(exe_path: String, zip_path: String) -> bool:
	var packer = ZIPPacker.new()
	if packer.open(zip_path) != OK:
		return false
	packer.start_file(GameFiles.GAME_NAME + ".exe")
	var error = packer.write_file(FileAccess.get_file_as_bytes(exe_path))
	packer.close_file()
	packer.close()
	return error == OK

# 🔹 Retourne la taille et l'empreinte d'un fichier.
func _describe(path: String) -> Dictionary:
	return {"size": FileAccess.open(path, FileAccess.READ).get_length(), "sha256": FileAccess.get_sha256(path)}
