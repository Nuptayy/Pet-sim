# PlayerRow.gd
extends Button

# --- Constantes ---
const OtherPets = preload("res://Scripts/OtherPets.gd")
const SlotBadges = preload("res://Scripts/SlotBadges.gd")
const PODIUM_COLORS = [Color(1.0, 0.82, 0.25), Color(0.82, 0.86, 0.92), Color(0.87, 0.58, 0.34)]
const MY_ROW_COLOR = Color(0.55, 0.85, 1.0)


# --- Méthodes Publiques ---

# 🔹 Montre un joueur et son titre. La ligne du joueur lui-même est encadrée. Un joueur en mode privé a un cadenas :
# sa ligne n'ouvre rien, sauf pour lui-même.
func setup(player: Dictionary, is_me: bool = false):
	var is_private = player.get("private", false)
	%PseudoLabel.text = player.pseudo
	%TitleLabel.text = GameConfig.get_title_text(player.title)
	%Padlock.visible = is_private
	disabled = is_private and not is_me
	if is_me:
		%PseudoLabel.add_theme_color_override("font_color", MY_ROW_COLOR)
		SlotBadges.set_frame(self, MY_ROW_COLOR)

# 🔹 Ajoute sa place dans un classement et son résultat. Trop loin pour être dans la liste, la place est arrondie : « Top ≤ 5000 »
# entre le 1001e et le 5000e joueur.
func show_score(rank: int, value_text: String, is_listed: bool = true):
	%RankLabel.show()
	%RankLabel.text = "#%d" % rank if is_listed else "Top ≤ %d" % _get_top(rank)
	if rank <= PODIUM_COLORS.size():
		%RankLabel.add_theme_color_override("font_color", PODIUM_COLORS[rank - 1])
	%ValueLabel.text = value_text

# 🔹 Ajoute la vignette d'un pet devant son pseudo.
func show_pet(pet_name: String, type_name: String):
	%PetIcon.show()
	%PetIcon.texture = OtherPets.get_icon(pet_name, type_name)


# --- Méthodes Internes ---

# 🔹 Retourne la plus petite tranche qui contient une place : 500, 1000, 5000, 10000, 50000...
func _get_top(rank: int) -> int:
	var top = 500
	while top < rank:
		top *= 2 if str(top).begins_with("5") else 5
	return top
