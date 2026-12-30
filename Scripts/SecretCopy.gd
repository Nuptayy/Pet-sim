# SecretCopy.gd
# Textes d'un exemplaire de pet secret, rangé {number, finder, found_at} : son numéro parmi ceux de la même sorte, tous joueurs
# confondus, celui qui l'a trouvé (null : son compte n'existe plus) et quand.
extends RefCounted

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")
const Language = preload("res://Scripts/Language.gd")
const GONE_PLAYER = "a player who left"
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


# --- Méthodes Publiques ---

# 🔹 Retourne le texte d'un numéro : « #3 » (en français, « n° 3 »).
static func get_number_text(number: int) -> String:
	return Language.translate("#%s") % NumberFormat.format_exact(number)

# 🔹 Retourne le texte de plusieurs numéros, dans l'ordre : « #3, 5 to 9 and 12 ». Aucun : une chaîne vide.
static func get_numbers_text(numbers: Array) -> String:
	if numbers.is_empty():
		return ""
	var sorted_numbers = numbers.duplicate()
	sorted_numbers.sort()
	var texts = []
	var i = 0
	while i < sorted_numbers.size():
		# Trois numéros qui se suivent, ou plus, s'écrivent d'un coup.
		var last_index = i
		while last_index + 1 < sorted_numbers.size() and sorted_numbers[last_index + 1] == sorted_numbers[last_index] + 1:
			last_index += 1
		if last_index < i + 2:
			last_index = i
			texts.append(NumberFormat.format_exact(sorted_numbers[i]))
		else:
			texts.append(Language.translate("%s to %s") % [NumberFormat.format_exact(sorted_numbers[i]), NumberFormat.format_exact(sorted_numbers[last_index])])
		i = last_index + 1
	var last_text = texts.pop_back()
	return Language.translate("#%s") % (last_text if texts.is_empty() else Language.translate("%s and %s") % [", ".join(texts), last_text])

# 🔹 Dit qui a trouvé un exemplaire : « Discovered by Alice ».
static func get_finder_text(finder) -> String:
	return Language.translate("Discovered by %s") % get_player_text(finder)

# 🔹 Retourne le pseudo d'un joueur. null : son compte n'existe plus.
static func get_player_text(pseudo) -> String:
	return Language.translate(GONE_PLAYER) if pseudo == null else pseudo

# 🔹 Écrit une date, à l'heure de ce PC : « Dec 28, 2026 » (en français, « le 28 déc. 2026 »).
static func get_date_text(unix_time: int) -> String:
	var date = Time.get_datetime_dict_from_unix_time(unix_time + 60 * Time.get_time_zone_from_system().bias)
	return Language.translate("{month} {day}, {year}").format({"day": date.day, "month": Language.translate(MONTHS[date.month - 1]), "year": date.year})
