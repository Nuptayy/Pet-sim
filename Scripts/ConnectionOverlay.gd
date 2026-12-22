# ConnectionOverlay.gd
extends CanvasLayer

# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons et cache l'écran tant que la connexion va bien.
func _ready():
	hide()
	%RetryButton.pressed.connect(Backend.retry_now)
	%QuitButton.pressed.connect(Backend.quit)

# 🔹 Recouvre le jeu pendant une coupure : sans le serveur, aucune action ne peut aboutir.
func _process(_delta: float):
	var trouble = Backend.get_connection_trouble()
	visible = not trouble.is_empty()
	%MessageLabel.text = trouble
