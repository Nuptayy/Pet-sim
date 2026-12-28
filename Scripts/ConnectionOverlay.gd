# ConnectionOverlay.gd
extends CanvasLayer

# --- Constantes ---
const RETRY_TEXT = "Réessayer maintenant"
const UPDATE_TEXT = "Mettre à jour maintenant"


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons et cache l'écran tant que la connexion va bien.
func _ready():
	hide()
	%RetryButton.pressed.connect(Backend.retry_now)
	%QuitButton.pressed.connect(Backend.quit)

# 🔹 Recouvre le jeu pendant une coupure, ou quand une nouvelle version vient de sortir : aucune action ne peut aboutir.
func _process(_delta: float):
	var trouble = Backend.get_connection_trouble()
	visible = not trouble.is_empty()
	%MessageLabel.text = trouble
	%RetryButton.text = UPDATE_TEXT if Backend.is_update_pending() else RETRY_TEXT
