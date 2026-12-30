# FoundPetCell.gd
# Des pets trouvés, tous pareils : leur case avec leur nombre, puis leur nom et leur chance. Sert au récap d'un auto-hatch et à l'écran
# de retour.
extends VBoxContainer

# --- Constantes ---
const NumberFormat = preload("res://Scripts/NumberFormat.gd")


# --- Méthodes Publiques ---

# 🔹 Montre un groupe de pets identiques {key, data, count}.
func setup(pet_group: Dictionary):
	%PetSlot.setup_grouped(pet_group)
	%PetSlot.mark_if_secret(pet_group.data.base_name)
	var pet_name = GameConfig.get_pet_label(pet_group.data.base_name, pet_group.data.type.name)
	%NameLabel.text = "%s\n%s" % [pet_name, NumberFormat.format_chance(GameConfig.get_combined_chance(pet_group.data))]
