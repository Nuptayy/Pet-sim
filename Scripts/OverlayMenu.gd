# OverlayMenu.gd
# Un menu par-dessus le jeu : un fond sombre sur tout l'écran, et un cadre au milieu. Un clic sur le fond le ferme, et Échap
# aussi (voir main.gd). Tous les menus de ce genre partent de ce script.
extends ColorRect

# --- Constantes ---
const GROUP = "overlay_menus"


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Range le menu parmi ceux qu'Échap peut fermer.
func _init():
	add_to_group(GROUP)

# 🔹 Un clic à côté du cadre ferme le menu.
func _gui_input(event: InputEvent):
	if is_closing_click(event):
		close()


# --- Méthodes Publiques ---

# 🔹 Ferme le menu.
func close():
	hide()

# 🔹 Indique si un clic sur un fond sombre ferme ce qui est devant. Le deuxième clic d'un double-clic ne compte pas : c'est celui
# du bouton qui vient de l'ouvrir.
static func is_closing_click(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not event.double_click
