# TreeNode.gd
# Une case du Gem Tree ou de l'arbre de prestige : son icône, son nom et son prix.
extends Button

# --- Signaux ---
signal purchase_requested

# --- Constantes ---
const TreeTexts = preload("res://Scripts/TreeTexts.gd")
# HIDDEN : pas encore révélé. LOCKED : il manque un autre node. EXPENSIVE : trop cher pour l'instant. DONE : acheté, ou au maximum.
# Du plus éteint au plus vif : c'est l'ordre dans lequel les liens sont dessinés.
enum State {HIDDEN, LOCKED, EXPENSIVE, AFFORDABLE, DONE}
const BACKGROUNDS = {
	State.HIDDEN: Color("1d1d24"),
	State.LOCKED: Color("24242d"),
	State.EXPENSIVE: Color("2e2e3a"),
	State.AFFORDABLE: Color("24452c"),
	State.DONE: Color("453a1c")
}
const BORDERS = {
	State.HIDDEN: Color("2f2f3a"),
	State.LOCKED: Color("44444f"),
	State.EXPENSIVE: Color("7d7d92"),
	State.AFFORDABLE: Color("5dff6e"),
	State.DONE: Color("ffcc33")
}
const DIMMED = Color(1.0, 1.0, 1.0, 0.35)
const SELECTED_BORDER = Color.WHITE
const BORDER_WIDTH = 3
const RADIUS = 10
const LINK_WIDTH = 5.0

# --- État ---
var state: State = State.HIDDEN
var _is_selected: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Un double-clic achète le node, s'il est ouvert et pas encore au maximum. Le premier clic a déjà montré sa fiche.
func _gui_input(event: InputEvent):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.double_click and state in [State.EXPENSIVE, State.AFFORDABLE]:
		purchase_requested.emit()


# --- Méthodes Publiques ---

# 🔹 Retourne l'état d'un node visible, d'après ce qu'il en manque au joueur pour l'acheter.
static func find_state(is_done: bool, can_buy: bool, is_affordable: bool) -> State:
	if is_done:
		return State.DONE
	if not can_buy:
		return State.LOCKED
	return State.AFFORDABLE if is_affordable else State.EXPENSIVE

# 🔹 Dessine les liens d'un arbre, rangés {state, points}. Plusieurs partagent le début de leur chemin : les plus vifs passent
# en dernier, pour qu'un chemin ouvert soit coloré d'un bout à l'autre.
static func draw_links(canvas: Control, links: Array):
	links.sort_custom(func(a, b): return a.state < b.state)
	for link in links:
		canvas.draw_polyline(PackedVector2Array(link.points), BORDERS[link.state], LINK_WIDTH)

# 🔹 Remplit la case. Un node caché ne montre que « ??? ».
func show_content(new_state: State, icon_texture: Texture2D, title: String, details: String):
	state = new_state
	var is_hidden = state == State.HIDDEN
	%Icon.texture = TreeTexts.UNKNOWN_ICON if is_hidden else icon_texture
	%Icon.modulate = DIMMED if state <= State.LOCKED else Color.WHITE
	%TitleLabel.text = TreeTexts.HIDDEN_NAME if is_hidden else title
	%DetailsLabel.text = "" if is_hidden else details
	%TitleLabel.modulate = DIMMED if is_hidden else Color.WHITE
	%DetailsLabel.add_theme_color_override("font_color", BORDERS[State.EXPENSIVE] if state <= State.EXPENSIVE else BORDERS[state])
	_update_style()

# 🔹 Entoure la case de blanc si c'est celle que le joueur regarde.
func set_selected(is_selected: bool):
	_is_selected = is_selected
	_update_style()


# --- Méthodes Internes ---

# 🔹 Applique les couleurs de l'état.
func _update_style():
	var style = StyleBoxFlat.new()
	style.bg_color = BACKGROUNDS[state]
	style.border_color = SELECTED_BORDER if _is_selected else BORDERS[state]
	style.set_border_width_all(BORDER_WIDTH)
	style.set_corner_radius_all(RADIUS)
	var hover_style = style.duplicate()
	hover_style.bg_color = BACKGROUNDS[state].lightened(0.08)
	for style_name in ["normal", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(style_name, style)
	add_theme_stylebox_override("hover", hover_style)
	add_theme_stylebox_override("hover_pressed", hover_style)
