# NumberFormat.gd
extends RefCounted

# --- Constantes ---
const Language = preload("res://Scripts/Language.gd")
# Ce qui sépare les milliers dans chaque langue.
const THOUSANDS_SEPARATORS = {"en": ",", "fr": " "}
# Du plus grand au plus petit. Les Coins de la fin de partie dépassent 1e30.
const SUFFIXES = [
	[1e45, "Qad"], [1e42, "Td"], [1e39, "Dd"], [1e36, "Ud"], [1e33, "Dc"], [1e30, "No"], [1e27, "Oc"], [1e24, "Sp"],
	[1e21, "Sx"], [1e18, "Qt"], [1e15, "Qd"], [1e12, "T"], [1e9, "B"], [1e6, "M"], [1e3, "K"]
]


# --- Formatage ---

# 🔹 Formate un nombre exact, ou avec un suffixe à partir d'un million (12,345 ; 3.40M).
static func format_compact(value: float) -> String:
	return format_exact(value) if value < 1e6 else _with_suffix(value, 2)

# 🔹 Formate un nombre en court, sans zéro inutile (950, 1.25K, 10M), arrondi vers le bas : un objectif pas encore atteint ne le paraît
# jamais. Le tout petit ajout rend ce que la division perd : sans lui, 1e28 s'écrit 9.99Oc.
static func format_short(value: float) -> String:
	for suffix in SUFFIXES:
		if value >= suffix[0]:
			return _trim_zeros(floorf(value / (suffix[0] / 100.0) + 1e-11) / 100.0) + suffix[1]
	return str(int(value))

# 🔹 Formate un compte exact, par groupes de trois chiffres (1,234,567 ; en français, 1 234 567), ou en court à partir d'un milliard.
static func format_exact(value: float) -> String:
	if value >= 1e9:
		return format_short(value)
	var separator = THOUSANDS_SEPARATORS.get(TranslationServer.get_locale(), ",")
	var text = str(int(value))
	for i in range(text.length() - 3, 0, -3):
		text = text.insert(i, separator)
	return text

# 🔹 Formate un petit gain avec assez de décimales pour le lire (0.0005, 2.4), ou en court à partir de 1000 (1.25K).
static func format_gain(value: float) -> String:
	if value >= 1000.0:
		return format_short(value)
	return String.num(value, 2 if value >= 1.0 else 4).trim_suffix(".0")

# 🔹 Formate un multiplicateur : « x1.05 », « x1.25K ».
static func format_multiplier(value: float) -> String:
	return "x%s" % (format_short(value) if value >= 1000.0 else "%.2f" % value)

# 🔹 Formate une durée en heures, arrondie vers le bas au dixième (0.4 h, 10 h).
static func format_hours(seconds: float) -> String:
	return "%s h" % _trim_zeros(floorf(seconds / 360.0) / 10.0)

# 🔹 Formate une récompense : « 500 Gems », « 1M Gems, +10% Permanent Luck ».
static func format_reward(gems: int, permanent_luck: float) -> String:
	var text = "%s Gems" % (format_exact(gems) if gems < 1000000 else format_short(gems))
	if permanent_luck > 0.0:
		text += ", " + Language.translate("%s Permanent Luck") % format_bonus(permanent_luck)
	return text

# 🔹 Formate un bonus en pourcentage : 0.05 devient « +5% ».
static func format_bonus(bonus: float) -> String:
	return "+%s%%" % _trim_zeros(100.0 * bonus)

# 🔹 Formate une chance en pourcentage, ou en « 1 in X » pour les très petites valeurs.
static func format_chance(chance_percent: float) -> String:
	if chance_percent >= 1.0:
		return "%.1f%%" % chance_percent
	if chance_percent <= 0.0:
		return Language.translate("1 in %s") % "∞"
	return Language.translate("1 in %s") % _with_suffix(100.0 / chance_percent, 1)

# 🔹 Formate un compte à rebours : « 4d 13h 05m 12s », sans les jours quand il en reste moins d'un.
static func format_countdown(seconds: int) -> String:
	var text = Language.translate("%dh %02dm %02ds") % [(seconds % 86400) / 3600, (seconds % 3600) / 60, seconds % 60]
	return text if seconds < 86400 else Language.translate("%dd %s") % [seconds / 86400, text]

# 🔹 Formate une durée en secondes sous la forme HH:MM:SS.
static func format_duration(seconds: int) -> String:
	return "%02d:%02d:%02d" % [seconds / 3600, (seconds % 3600) / 60, seconds % 60]


# --- Méthodes Internes ---

# 🔹 Écrit un nombre avec deux décimales au plus, sans zéro inutile : 1.25, 1.5, 10.
static func _trim_zeros(value: float) -> String:
	return String.num(value, 2).trim_suffix(".0")

# 🔹 Écrit un nombre positif avec le bon suffixe, sans jamais afficher "1000" d'une unité.
static func _with_suffix(value: float, decimals: int) -> String:
	var rounding_step = pow(10.0, -decimals)
	for suffix in SUFFIXES:
		var scaled = snappedf(value / suffix[0], rounding_step)
		if scaled >= 1.0:
			return ("%." + str(decimals) + "f%s") % [scaled, suffix[1]]
	return str(int(round(value)))
