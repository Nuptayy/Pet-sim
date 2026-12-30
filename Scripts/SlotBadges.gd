# SlotBadges.gd
# Marques posées sur la case d'un pet : « NEW » ou « EQUIPPED » en haut à gauche, « SECRET » en diagonale en haut à droite, numéro d'un
# secret en bas à droite, et cadenas dans ce même coin, au-dessus du numéro s'il y en a un. Le coin en bas à gauche est pour le
# compteur (PetSlot.tscn). Et le cadre de couleur d'une case ou d'une ligne.
extends RefCounted

# --- Constantes ---
const SecretCopy = preload("res://Scripts/SecretCopy.gd")
const NEW_BADGE_NAME = "NewBadge"
const NEW_BADGE_COLOR = Color(0.95, 0.12, 0.12)
const EQUIPPED_BADGE_COLOR = Color(0.15, 0.4, 0.85)
const BADGE_POSITION = Vector2(3, 3)
const BADGE_FONT_SIZE = 11
const STAMP_SIZE = Vector2(96, 18)
const STAMP_CENTER_DISTANCE = 24.0
const STAMP_FONT_SIZE = 11
const PADLOCK_TEXTURE = preload("res://Assets/UI/padlock.svg")
const PADLOCK_NAME = "Padlock"
const PADLOCK_SIZE = Vector2(30, 30)
const PADLOCK_MARGIN = 4.0
const NUMBER_NAME = "Number"
const NUMBER_COLOR = Color(1.0, 0.83, 0.23)
const NUMBER_FONT_SIZE = 20
const NUMBER_OUTLINE_SIZE = 8
const NUMBER_MARGIN = Vector2(7, 3)
const FRAME_NAME = "Frame"
const FRAME_WIDTH = 3
const FRAME_RADIUS = 4


# --- Méthodes Publiques ---

# 🔹 Affiche ou retire le badge « NEW » d'une case.
static func set_new_badge(slot: Control, is_shown: bool):
	var badge = slot.get_node_or_null(NEW_BADGE_NAME)
	if is_shown == (badge != null):
		return
	if badge != null:
		slot.remove_child(badge)
		badge.queue_free()
		return
	_add_badge(slot, "NEW", NEW_BADGE_COLOR).name = NEW_BADGE_NAME

# 🔹 Pose le badge d'un pet équipé, en haut à gauche de sa case.
static func add_equipped_badge(slot: Control):
	_add_badge(slot, "EQUIPPED", EQUIPPED_BADGE_COLOR)

# 🔹 Pose un tampon « SECRET » en travers du coin de la case.
static func add_secret_stamp(slot: Control, color: Color):
	var panel = _create_label_panel("SECRET", STAMP_FONT_SIZE, Color.WHITE)
	var style = StyleBoxFlat.new()
	style.bg_color = color.darkened(0.45)
	style.border_color = color
	style.border_width_top = 1
	style.border_width_bottom = 1
	panel.add_theme_stylebox_override("panel", style)
	_add_layer(slot).add_child(panel)
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -STAMP_CENTER_DISTANCE - STAMP_SIZE.x / 2.0
	panel.offset_right = -STAMP_CENTER_DISTANCE + STAMP_SIZE.x / 2.0
	panel.offset_top = STAMP_CENTER_DISTANCE - STAMP_SIZE.y / 2.0
	panel.offset_bottom = STAMP_CENTER_DISTANCE + STAMP_SIZE.y / 2.0
	panel.pivot_offset = STAMP_SIZE / 2.0
	panel.rotation = PI / 4.0

# 🔹 Pose un cadenas dans le coin de la case d'un pet verrouillé.
static func add_padlock(slot: Control):
	var padlock = TextureRect.new()
	padlock.name = PADLOCK_NAME
	padlock.texture = PADLOCK_TEXTURE
	padlock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	padlock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(padlock)
	padlock.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	padlock.offset_left = -PADLOCK_MARGIN - PADLOCK_SIZE.x
	padlock.offset_top = -PADLOCK_MARGIN - PADLOCK_SIZE.y
	padlock.offset_right = -PADLOCK_MARGIN
	padlock.offset_bottom = -PADLOCK_MARGIN

# 🔹 Écrit le numéro d'un pet secret dans le coin de sa case. Un cadenas déjà posé dans ce coin remonte au-dessus.
static func add_number(slot: Control, number: int):
	var label = Label.new()
	label.name = NUMBER_NAME
	label.text = SecretCopy.get_number_text(number)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", NUMBER_FONT_SIZE)
	label.add_theme_color_override("font_color", NUMBER_COLOR)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", NUMBER_OUTLINE_SIZE)
	slot.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	label.position -= NUMBER_MARGIN
	var padlock = slot.get_node_or_null(PADLOCK_NAME)
	if padlock != null:
		padlock.position.y -= label.size.y

# 🔹 Entoure une case ou une ligne d'un cadre de couleur, sans changer sa taille. Un nouveau cadre remplace l'ancien.
static func set_frame(control: Control, color: Color):
	var frame = control.get_node_or_null(FRAME_NAME)
	if frame == null:
		frame = Panel.new()
		frame.name = FRAME_NAME
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		control.add_child(frame)
		frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style = StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = color
	style.set_border_width_all(FRAME_WIDTH)
	style.set_corner_radius_all(FRAME_RADIUS)
	frame.add_theme_stylebox_override("panel", style)


# --- Méthodes Internes ---

# 🔹 Pose un petit texte sur fond de couleur en haut à gauche de la case, et retourne son calque.
static func _add_badge(slot: Control, text: String, color: Color) -> Control:
	var layer = _add_layer(slot)
	var panel = _create_label_panel(text, BADGE_FONT_SIZE, Color.WHITE)
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(5)
	style.content_margin_left = 5
	style.content_margin_right = 5
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	panel.position = BADGE_POSITION
	return layer

# 🔹 Ajoute par-dessus la case un calque de la même taille, invisible pour la souris, qui coupe ce qui dépasse.
static func _add_layer(slot: Control) -> Control:
	var layer = Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.clip_contents = true
	slot.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return layer

# 🔹 Crée un petit panneau qui contient un texte centré.
static func _create_label_panel(text: String, font_size: int, font_color: Color) -> PanelContainer:
	var panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	panel.add_child(label)
	return panel
