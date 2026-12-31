# GameFiles.gd
# Les fichiers du jeu sur ce PC. L'exe téléchargé contient tout ; une fois installé, il est coupé en deux : le moteur (.exe)
# et le jeu (.pck) posé à côté, que Godot charge tout seul. Une mise à jour ne remplace alors que le petit .pck.
# Sert aussi à l'outil de release (tools/make_release.gd), qui n'a pas accès aux autoloads.
extends RefCounted

# --- Constantes ---
const GAME_NAME = "Egg Opening Simulator"
const VERSION_FILE = "version.txt"
const LOCK_PATH = "user://jeu-ouvert.lock"
const NEW_SUFFIX = ".new"
const READY_SUFFIX = ".ready.new"
const OLD_SUFFIX = ".old"
const COPY_BYTES = 4 * 1024 * 1024
# Un antivirus peut tenir quelques secondes un fichier qui vient d'être écrit : le temps d'insister avant de renoncer à le mettre en place.
const REPLACE_TIMEOUT_MS = 30000
const REPLACE_WAIT_SECONDS = 0.25
# Option donnée au jeu relancé après une mise à jour, avec la version installée.
const UPDATED_OPTION = "--updated="
# Godot colle le jeu à la fin de l'exe : le jeu, sa taille (8 octets), puis « GDPC ».
const PACK_MAGIC = 0x43504447
const PACK_FOOTER_BYTES = 12
const PACK_SECTION = "pck"
const POWERSHELL_PATH = "System32/WindowsPowerShell/v1.0/powershell.exe"
# Les chemins passent par des variables d'environnement : aucun caractère d'un nom de dossier ne peut casser la commande.
const SHORTCUT_COMMAND = "$s = (New-Object -ComObject WScript.Shell).CreateShortcut($env:EGG_SHORTCUT); $s.TargetPath = $env:EGG_EXE; $s.WorkingDirectory = Split-Path $env:EGG_EXE; $s.Save()"

# --- État Partagé ---
static var _lock: FileAccess


# --- Une Seule Fenêtre ---

# 🔹 Réserve le jeu pour cette fenêtre, et retourne false s'il est déjà ouvert. Depuis l'éditeur, plusieurs fenêtres restent permises.
# Windows refuse de supprimer un fichier encore ouvert : s'il résiste, une autre fenêtre le tient. Après un plantage, il se libère tout seul.
static func take_lock() -> bool:
	if not _is_exported():
		return true
	if FileAccess.file_exists(LOCK_PATH) and DirAccess.remove_absolute(LOCK_PATH) != OK:
		return false
	_lock = FileAccess.open(LOCK_PATH, FileAccess.WRITE)
	return true


# --- Où est le Jeu ---

# 🔹 Indique si ce programme est l'exe téléchargé : il contient tout le jeu, et peut l'installer.
static func is_downloaded_exe() -> bool:
	return _is_exported() and not get_install_path().is_empty() and not find_pack(OS.get_executable_path()).is_empty()

# 🔹 Indique si ce programme est le jeu installé : il peut remplacer ses propres fichiers.
static func is_installed_game() -> bool:
	var exe_path = OS.get_executable_path()
	return _is_exported() and find_pack(exe_path).is_empty() and FileAccess.file_exists(get_pack_path(exe_path))

# 🔹 Retourne le chemin de l'exe une fois installé, ou une chaîne vide si Windows ne donne pas de dossier.
static func get_install_path() -> String:
	var folder = OS.get_environment("LOCALAPPDATA").replace("\\", "/")
	return "" if folder.is_empty() else "%s/Programs/%s/%s.exe" % [folder, GAME_NAME, GAME_NAME]

# 🔹 Retourne le chemin du jeu (.pck) qui va avec un moteur.
static func get_pack_path(exe_path: String) -> String:
	return exe_path.get_basename() + ".pck"

# 🔹 Retourne la version installée sur ce PC, ou une chaîne vide si le jeu n'est pas installé.
static func get_installed_version() -> String:
	var exe_path = get_install_path()
	var is_complete = FileAccess.file_exists(exe_path) and FileAccess.file_exists(get_pack_path(exe_path))
	return read_version(exe_path) if is_complete else ""

# 🔹 Retourne la version notée à côté d'un exe installé.
static func read_version(exe_path: String) -> String:
	return FileAccess.get_file_as_string(exe_path.get_base_dir().path_join(VERSION_FILE)).strip_edges()

# 🔹 Indique si une version (« 0.10.0 ») est plus récente qu'une autre.
static func is_newer(version: String, other: String) -> bool:
	var numbers = version.split(".")
	var other_numbers = other.split(".")
	for i in range(maxi(numbers.size(), other_numbers.size())):
		var difference = (numbers[i].to_int() if i < numbers.size() else 0) - (other_numbers[i].to_int() if i < other_numbers.size() else 0)
		if difference != 0:
			return difference > 0
	return false


# --- Installation ---

# 🔹 Installe ce programme pour le joueur, avec un raccourci sur le bureau. Retourne false si un fichier ne peut pas être écrit.
static func install(version: String) -> bool:
	var exe_path = get_install_path()
	var pack_path = get_pack_path(exe_path)
	DirAccess.make_dir_recursive_absolute(exe_path.get_base_dir())
	if not split(OS.get_executable_path(), get_new_path(exe_path), get_new_path(pack_path)):
		return false
	if not await replace_files([exe_path, pack_path], version):
		return false
	_create_shortcut(exe_path)
	return true

# 🔹 Lance le jeu, avec les mêmes options que ce programme, et retourne false si Windows refuse.
# updated_version : la version que ce programme vient d'installer, ou une chaîne vide.
static func launch(exe_path: String, updated_version: String = "") -> bool:
	var options = Array(OS.get_cmdline_user_args()).filter(func(option): return not option.begins_with(UPDATED_OPTION))
	if not updated_version.is_empty():
		options.append(UPDATED_OPTION + updated_version)
	# Laisse la place : le jeu lancé s'ouvre avant que cette fenêtre soit fermée.
	_lock = null
	return OS.create_process(exe_path, Array(OS.get_cmdline_args()) + ["--"] + options) != -1

# 🔹 Retourne la version que la fenêtre précédente vient d'installer avant d'ouvrir celle-ci, ou une chaîne vide.
static func get_updated_version() -> String:
	for option in OS.get_cmdline_user_args():
		if option.begins_with(UPDATED_OPTION):
			return option.trim_prefix(UPDATED_OPTION)
	return ""

# 🔹 Retourne le chemin où préparer un nouveau fichier avant de le mettre en place.
static func get_new_path(path: String) -> String:
	return path + NEW_SUFFIX

# 🔹 Met les nouveaux fichiers en place, en insistant si l'un d'eux est tenu. Entre deux essais, l'ancien jeu est à sa place : le joueur
# peut quitter à tout moment.
static func replace_files(paths: Array[String], version: String) -> bool:
	var deadline = Time.get_ticks_msec() + REPLACE_TIMEOUT_MS
	while not put_in_place(paths, version):
		if Time.get_ticks_msec() > deadline:
			return false
		await Engine.get_main_loop().create_timer(REPLACE_WAIT_SECONDS).timeout
	return true

# 🔹 Met les nouveaux fichiers à la place des anciens et note leur version. Windows refuse d'écraser un exe en marche,
# mais accepte de le renommer. En cas d'échec, tout est remis comme avant et la fonction retourne false.
static func put_in_place(paths: Array[String], version: String) -> bool:
	# Les nouveaux fichiers bougent d'abord sur place : si un antivirus en tient un, l'ancien jeu n'est pas touché. S'il l'a pris
	# juste après, le fichier a gardé son deuxième nom : il reprend alors le premier.
	var moves = paths.map(func(path):
		var names = [get_new_path(path), path + READY_SUFFIX]
		return names if FileAccess.file_exists(names[0]) else [names[1], names[0]])
	for i in range(paths.size()):
		if FileAccess.file_exists(paths[i]):
			moves.append([paths[i], paths[i] + OLD_SUFFIX])
		moves.append([moves[i][1], paths[i]])
	for i in range(moves.size()):
		if DirAccess.rename_absolute(moves[i][0], moves[i][1]) != OK:
			for j in range(i - 1, -1, -1):
				DirAccess.rename_absolute(moves[j][1], moves[j][0])
			return false
	var file = FileAccess.open(paths[0].get_base_dir().path_join(VERSION_FILE), FileAccess.WRITE)
	if file != null:
		file.store_string(version)
	return true

# 🔹 Supprime les fichiers laissés à côté d'un exe par une mise à jour. Si l'ancien jeu n'est pas encore fermé, ils partiront au prochain lancement.
static func delete_leftovers(exe_path: String):
	var folder = exe_path.get_base_dir()
	var game_name = exe_path.get_file().get_basename()
	for file_name in DirAccess.get_files_at(folder):
		if file_name.begins_with(game_name) and (file_name.ends_with(NEW_SUFFIX) or file_name.ends_with(OLD_SUFFIX)):
			DirAccess.remove_absolute(folder.path_join(file_name))


# --- Moteur et Jeu ---

# 🔹 Retourne la place du jeu à la fin d'un exe {start, size}, ou un dictionnaire vide s'il n'y est pas.
static func find_pack(exe_path: String) -> Dictionary:
	var file = FileAccess.open(exe_path, FileAccess.READ)
	if file == null or file.get_length() < PACK_FOOTER_BYTES:
		return {}
	var footer = file.get_length() - PACK_FOOTER_BYTES
	file.seek(footer)
	var size = file.get_64()
	if file.get_32() != PACK_MAGIC or size <= 0 or size > footer:
		return {}
	return {"start": footer - size, "size": size}

# 🔹 Coupe un exe téléchargé en deux fichiers, le moteur et le jeu. Retourne false si l'un d'eux ne peut pas être écrit.
static func split(full_path: String, engine_path: String, pack_path: String) -> bool:
	var pack = find_pack(full_path)
	if pack.is_empty():
		return false
	var source = FileAccess.open(full_path, FileAccess.READ)
	# Le moteur reste ouvert jusqu'à la fin : refermé puis rouvert, un antivirus pourrait le prendre entre les deux.
	var engine = FileAccess.open(engine_path, FileAccess.WRITE_READ)
	var game = FileAccess.open(pack_path, FileAccess.WRITE)
	return _copy_part(source, 0, pack.start, engine) and _clear_pack_section(engine) and _copy_part(source, pack.start, pack.size, game)

# 🔹 Retourne la version de Godot dont un jeu (.pck) a besoin, écrite au début du fichier.
static func read_engine_version(pack_path: String) -> String:
	var file = FileAccess.open(pack_path, FileAccess.READ)
	if file == null:
		return ""
	file.seek(8)
	return "%d.%d.%d" % [file.get_32(), file.get_32(), file.get_32()]

# 🔹 Retourne la version de Godot de ce programme.
static func get_engine_version() -> String:
	var info = Engine.get_version_info()
	return "%d.%d.%d" % [info.major, info.minor, info.patch]


# --- Méthodes Internes ---

# 🔹 Indique si le jeu tourne depuis un vrai exe Windows, et pas depuis l'éditeur.
static func _is_exported() -> bool:
	return OS.has_feature("template") and OS.get_name() == "Windows"

# 🔹 Copie une partie d'un fichier dans un autre.
static func _copy_part(source: FileAccess, start: int, size: int, target: FileAccess) -> bool:
	if source == null or target == null:
		return false
	source.seek(start)
	var left = size
	while left > 0:
		var chunk = source.get_buffer(mini(left, COPY_BYTES))
		if chunk.is_empty() or not target.store_buffer(chunk):
			return false
		left -= chunk.size()
	return true

# 🔹 Vide la section « pck » de l'en-tête Windows d'un moteur : elle annonçait le jeu à la fin de l'exe, et il n'y est plus.
static func _clear_pack_section(file: FileAccess) -> bool:
	file.seek(0x3C)
	var header = file.get_32()
	file.seek(header + 6)
	var section_count = file.get_16()
	file.seek(header + 20)
	var first_section = header + 24 + file.get_16()
	for i in range(section_count):
		var section = first_section + i * 40
		file.seek(section)
		if file.get_buffer(8).get_string_from_ascii() == PACK_SECTION:
			file.seek(section + 16)
			return file.store_32(0) and file.store_32(0)
	return true

# 🔹 Pose sur le bureau un raccourci vers le jeu.
static func _create_shortcut(exe_path: String):
	OS.set_environment("EGG_SHORTCUT", OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP).path_join(GAME_NAME + ".lnk").replace("/", "\\"))
	OS.set_environment("EGG_EXE", exe_path.replace("/", "\\"))
	var powershell = OS.get_environment("SystemRoot").path_join(POWERSHELL_PATH)
	if OS.execute(powershell, ["-NoProfile", "-NonInteractive", "-Command", SHORTCUT_COMMAND]) != 0:
		printerr("Raccourci non créé sur le bureau.")
