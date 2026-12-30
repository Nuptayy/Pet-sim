# TradeCell.gd
# Un pet proposé dans un trade : sa case et son nom. Dans la proposition du joueur, un clic l'enlève, et une ligne de plus permet
# d'en donner plusieurs pareils.
extends VBoxContainer

# --- Signaux ---
signal quantity_requested(quantity)
signal quantity_cleared

# --- Constantes ---
const TradePets = preload("res://Scripts/TradePets.gd")
const SLOT_SIZE = 108.0

# --- État ---
var _quantity: int = 0


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons de la quantité.
func _ready():
	%LessButton.pressed.connect(func(): quantity_requested.emit(_quantity - 1))
	%MoreButton.pressed.connect(func(): quantity_requested.emit(_quantity + 1))
	%QuantityEdit.text_submitted.connect(func(_text): %QuantityEdit.release_focus())
	%QuantityEdit.text_changed.connect(_on_quantity_typing)
	%QuantityEdit.focus_exited.connect(_on_quantity_typed)


# --- Méthodes Publiques ---

# 🔹 Montre un groupe de pets donné par l'autre joueur (voir TradePets.gd), et retourne sa case.
func setup(group: Dictionary) -> Button:
	var slot = TradePets.add_slot(self, group, SLOT_SIZE)
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	move_child(slot, 0)
	%NameLabel.text = GameConfig.get_pet_label(group.data.base_name, group.data.type.name)
	return slot

# 🔹 Montre un groupe de pets donné par le joueur, qu'un clic enlève. Le nombre donné s'écrit en dessous.
func setup_own(group: Dictionary):
	var shown_group = group.duplicate()
	shown_group.count = 1
	setup(shown_group).pressed.connect(func(): quantity_requested.emit(0))
	%QuantityRow.visible = group.count > 1

# 🔹 Affiche combien de ces pets le joueur donne. Le nombre qu'il est en train d'écrire ne bouge pas s'il est déjà le bon.
func show_quantity(quantity: int):
	_quantity = quantity
	if %QuantityEdit.text != str(quantity):
		%QuantityEdit.text = str(quantity)
		%QuantityEdit.caret_column = %QuantityEdit.text.length()


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 Un nombre écrit compte tout de suite. Une case vidée ou un 0 attend que le joueur ait fini, il va peut-être écrire un autre
# nombre : mais ce qu'il avait validé n'est déjà plus ce qu'il veut donner.
func _on_quantity_typing(text: String):
	if text.to_int() > 0:
		quantity_requested.emit(text.to_int())
	else:
		quantity_cleared.emit()

# 🔹 Demande la quantité écrite au clavier. Une case qui disparaît perd aussi le clavier : elle ne demande plus rien.
func _on_quantity_typed():
	if not is_queued_for_deletion():
		quantity_requested.emit(%QuantityEdit.text.to_int())
