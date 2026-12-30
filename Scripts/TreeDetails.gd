# TreeDetails.gd
# Fiche du node choisi dans le Gem Tree ou dans l'arbre de prestige, avec son bouton d'achat.
extends PanelContainer

# --- Signaux ---
signal purchase_requested

# --- Constantes ---
const TreeTexts = preload("res://Scripts/TreeTexts.gd")
const HIDDEN_DESCRIPTION = "Buy the nodes before this one to find out what it is."


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte le bouton d'achat.
func _ready():
	%BuyButton.pressed.connect(func(): purchase_requested.emit())


# --- Méthodes Publiques ---

# 🔹 Remplit la fiche. status : le niveau et le bonus ; requirement : ce qui manque pour l'ouvrir, en rouge (vides : rien à dire).
func show_node(icon: Texture2D, title: String, description: String, status: String, requirement: String):
	%Icon.texture = icon
	%TitleLabel.text = title
	%DescriptionLabel.text = description
	%StatusLabel.text = status
	%StatusLabel.visible = not status.is_empty()
	%RequirementLabel.text = requirement
	%RequirementLabel.visible = not requirement.is_empty()

# 🔹 Remplit la fiche d'un node pas encore révélé.
func show_hidden():
	show_node(TreeTexts.UNKNOWN_ICON, TreeTexts.HIDDEN_NAME, HIDDEN_DESCRIPTION, "", "")
	show_purchase("", false)

# 🔹 Règle le bouton d'achat. Sans texte, il disparaît.
func show_purchase(text: String, is_enabled: bool):
	%BuyButton.visible = not text.is_empty()
	%BuyButton.text = text
	%BuyButton.disabled = not is_enabled
