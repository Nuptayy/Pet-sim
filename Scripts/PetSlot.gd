# PetSlot.gd
extends Button

# --- Constantes ---
const PetIconCache = preload("res://Scripts/PetIconCache.gd")
const SlotBadges = preload("res://Scripts/SlotBadges.gd")
const EQUIPPED_STYLE = preload("res://style/equipped_style.tres")
const MARK_NAME = "Mark"
const DELETE_COLOR = Color(1.0, 0.2, 0.2)
const GIVEN_COLOR = Color(0.3, 0.9, 0.4)

# --- Références aux Nœuds ---
@onready var icon_rect: TextureRect = %PetIcon


# --- Méthodes Publiques ---

# 🔹 Configure le slot avec la vignette et l'infobulle d'un pet.
func setup(pet_instance: Dictionary):
	tooltip_text = GameConfig.get_pet_label(pet_instance.base_name, pet_instance.type.name)
	icon_rect.texture = PetIconCache.get_icon(pet_instance.base_name, pet_instance.type)
	_update_equipped_style(pet_instance.get("unique_id", -1))

# 🔹 Configure le slot pour un groupe de pets identiques, avec son compteur, son cadenas s'il est verrouillé, et pour des secrets,
# leur plus petit numéro.
func setup_grouped(pet_group: Dictionary):
	setup(pet_group.data)
	%CountLabel.text = "x%d" % pet_group.count
	%CountLabel.visible = pet_group.count > 1
	if DataManager.is_kind_locked(pet_group.key):
		SlotBadges.add_padlock(self)
	if not pet_group.data.get("copy", {}).is_empty():
		SlotBadges.add_number(self, pet_group.data.copy.number)

# 🔹 Entoure la case de la couleur de la rareté du pet.
func show_rarity(pet_name: String):
	SlotBadges.set_frame(self, GameConfig.get_rarity_color(pet_name))

# 🔹 Marque un pet secret d'un cadre et d'un tampon, comme dans l'index. Un pet normal ne change pas.
func mark_if_secret(pet_name: String):
	if GameConfig.is_secret_pet(pet_name):
		SlotBadges.set_frame(self, GameConfig.get_secret_color())
		SlotBadges.add_secret_stamp(self, GameConfig.get_secret_color())


# --- Badge « NEW » ---

# 🔹 Affiche ou retire le badge d'une nouvelle case.
func set_new_badge(is_shown: bool):
	SlotBadges.set_new_badge(self, is_shown)


# --- Marque de Quantité ---

# 🔹 Affiche un voile rouge avec la quantité à supprimer, ou le retire si la quantité est nulle.
func show_delete_mark(quantity: int):
	_show_mark(quantity, "-%d" % quantity, DELETE_COLOR)

# 🔹 Affiche un voile vert avec la quantité donnée dans un trade, ou le retire si la quantité est nulle.
func show_given_mark(quantity: int):
	_show_mark(quantity, str(quantity), GIVEN_COLOR)

# 🔹 Affiche le voile de couleur de la case et son texte, ou le retire si la quantité est nulle.
func _show_mark(quantity: int, text: String, color: Color):
	var mark: Panel = get_node_or_null(MARK_NAME)
	if quantity <= 0:
		if mark != null:
			mark.visible = false
		return
	if mark == null:
		mark = _create_mark(color)
	mark.visible = true
	mark.get_node("QuantityLabel").text = text

# 🔹 Crée le voile de couleur et son étiquette de quantité.
func _create_mark(color: Color) -> Panel:
	var mark = Panel.new()
	mark.name = MARK_NAME
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(color.darkened(0.15), 0.45)
	style.border_color = color
	style.set_border_width_all(3)
	style.set_corner_radius_all(6)
	mark.add_theme_stylebox_override("panel", style)
	var label = Label.new()
	label.name = "QuantityLabel"
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_font_size_override("font_size", 28)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.add_child(label)
	add_child(mark)
	return mark


# --- Méthodes Internes ---

# 🔹 Applique le style "équipé" si le pet fait partie de l'équipe.
func _update_equipped_style(pet_id: int):
	if pet_id in DataManager.equipped_pets:
		add_theme_stylebox_override("normal", EQUIPPED_STYLE)
	elif has_theme_stylebox_override("normal"):
		remove_theme_stylebox_override("normal")
