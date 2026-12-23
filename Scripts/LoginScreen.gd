# LoginScreen.gd
extends Control

# --- Constantes ---
const AccountMessages = preload("res://Scripts/AccountMessages.gd")
const BOOT_SCENE_PATH = "res://Scenes/Boot.tscn"

# --- Références aux Nœuds ---
@onready var pseudo_edit: LineEdit = %PseudoEdit
@onready var email_edit: LineEdit = %EmailEdit
@onready var password_edit: LineEdit = %PasswordEdit
@onready var confirmation_edit: LineEdit = %ConfirmationEdit
@onready var submit_button: Button = %SubmitButton
@onready var mode_button: Button = %ModeButton
@onready var message_label: Label = %MessageLabel

# --- État Interne ---
var _is_signing_up: bool = false
var _is_waiting: bool = false


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons et explique une déconnexion décidée par le serveur.
func _ready():
	submit_button.pressed.connect(_submit)
	mode_button.pressed.connect(func(): _set_mode(not _is_signing_up))
	%QuitButton.pressed.connect(Backend.quit)
	for edit in [pseudo_edit, email_edit, password_edit, confirmation_edit]:
		edit.text_submitted.connect(func(_text): _submit())
	_set_mode(false)
	var lost_session_error = Backend.take_lost_session_error()
	if not lost_session_error.is_empty():
		message_label.text = AccountMessages.get_text({"error": lost_session_error})


# --- Formulaire ---

# 🔹 Passe de la connexion à l'inscription, ou l'inverse.
func _set_mode(is_signing_up: bool):
	_is_signing_up = is_signing_up
	%TitleLabel.text = "Créer un compte" if is_signing_up else "Connexion"
	submit_button.text = "Créer mon compte" if is_signing_up else "Se connecter"
	mode_button.text = "J'ai déjà un compte" if is_signing_up else "Créer un compte"
	%PublicPseudoLabel.visible = is_signing_up
	email_edit.visible = is_signing_up
	confirmation_edit.visible = is_signing_up
	message_label.text = ""
	pseudo_edit.grab_focus()

# 🔹 Envoie le formulaire, puis relance le démarrage du jeu une fois connecté.
func _submit():
	if _is_waiting:
		return
	message_label.text = _find_mistake()
	if not message_label.text.is_empty():
		return
	_set_waiting(true)
	var result: Dictionary
	if _is_signing_up:
		result = await Backend.register(pseudo_edit.text.strip_edges(), email_edit.text.strip_edges(), password_edit.text)
	else:
		result = await Backend.login(pseudo_edit.text.strip_edges(), password_edit.text)
	_set_waiting(false)
	# Jeu dépassé : l'écran de lancement demande la mise à jour.
	if result.ok or result.error == "client_outdated":
		get_tree().change_scene_to_file(BOOT_SCENE_PATH)
		return
	message_label.text = AccountMessages.get_text(result)
	if _is_signing_up and result.error == "unreachable":
		# La réponse a pu se perdre après la création du compte.
		message_label.text += "\nSi le pseudo est ensuite déjà utilisé, essaie de te connecter."

# 🔹 Retourne ce qui manque dans le formulaire, ou un texte vide. Le reste est vérifié par le serveur.
func _find_mistake() -> String:
	if pseudo_edit.text.strip_edges().is_empty():
		return "Écris ton pseudo."
	if _is_signing_up and email_edit.text.strip_edges().is_empty():
		return "Écris ton adresse e-mail."
	if password_edit.text.is_empty():
		return "Écris ton mot de passe."
	if _is_signing_up and password_edit.text != confirmation_edit.text:
		return "Les deux mots de passe sont différents."
	return ""

# 🔹 Bloque le formulaire pendant l'attente de la réponse.
func _set_waiting(is_waiting: bool):
	_is_waiting = is_waiting
	submit_button.disabled = is_waiting
	mode_button.disabled = is_waiting
	if is_waiting:
		message_label.text = "Un instant..."
