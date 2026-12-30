# Language.gd
# La langue du jeu. Tous les textes sont écrits en anglais (scènes, scripts, réglages du serveur), et Translations/fr.po donne leur
# version française. Godot traduit tout seul un texte posé tel quel sur un nœud. Un texte rempli par un script passe par tr ou tr_n,
# ou par les fonctions d'ici dans une fonction statique.
extends RefCounted

# --- Constantes ---
const DEFAULT = "en"
# Chaque nom est écrit dans sa langue : le joueur retrouve la sienne même perdu dans une autre.
const NAMES = {"en": "English", "fr": "Français"}


# --- Méthodes Publiques ---

# 🔹 Met tout le jeu dans une langue, sans regarder celle de l'ordinateur. Une langue inconnue de cette version donne l'anglais.
static func apply(language: String):
	TranslationServer.set_locale(language if NAMES.has(language) else DEFAULT)

# 🔹 Traduit un texte, comme tr.
static func translate(text: String) -> String:
	return TranslationServer.translate(text)

# 🔹 Traduit un texte au singulier ou au pluriel selon un nombre, comme tr_n. Godot y compte sur 32 bits : d'un très grand nombre,
# il ne reçoit que les derniers chiffres, les seuls qui changent un pluriel.
static func translate_plural(singular: String, plural: String, count: int) -> String:
	return TranslationServer.translate_plural(singular, plural, count if count < 1000000 else 1000000 + count % 1000000)
