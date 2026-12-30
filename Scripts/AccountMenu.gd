# AccountMenu.gd
extends PanelContainer

# --- Signaux ---
signal back_pressed

# --- Constantes ---
const AccountMessages = preload("res://Scripts/AccountMessages.gd")

# --- Références aux Nœuds ---
@onready var pseudo_label: Label = %PseudoLabel
@onready var old_password_edit: LineEdit = %OldPasswordEdit
@onready var new_password_edit: LineEdit = %NewPasswordEdit
@onready var confirmation_edit: LineEdit = %ConfirmationEdit
@onready var delete_password_edit: LineEdit = %DeletePasswordEdit
@onready var delete_dialog: ConfirmationDialog = %DeleteDialog
@onready var message_label: Label = %MessageLabel


# --- Fonctions du Cycle de Vie Godot ---

# 🔹 Connecte les boutons.
func _ready():
	%LogoutButton.pressed.connect(_on_logout_pressed)
	%ChangePasswordButton.pressed.connect(_on_change_password_pressed)
	%DeleteButton.pressed.connect(_on_delete_pressed)
	%BackButton.pressed.connect(back_pressed.emit)
	delete_dialog.confirmed.connect(_on_delete_confirmed)
	visibility_changed.connect(_on_visibility_changed)


# --- Fonctions de Rappel (Signal Callbacks) ---

# 🔹 À l'ouverture, demande le pseudo ; dans tous les cas, efface les mots de passe écrits.
func _on_visibility_changed():
	_clear_passwords()
	message_label.text = ""
	if not is_visible_in_tree():
		return
	pseudo_label.text = "..."
	var result = await Backend.get_account()
	if not result.ok:
		pseudo_label.text = ""
		message_label.text = AccountMessages.get_text(result)
		return
	pseudo_label.text = tr("Logged in as %s") % result.pseudo

# 🔹 Déconnecte ce PC : la partie reste sur le serveur.
func _on_logout_pressed():
	_set_waiting(true)
	await Backend.logout()

# 🔹 Change le mot de passe si les deux saisies sont identiques.
func _on_change_password_pressed():
	if old_password_edit.text.is_empty() or new_password_edit.text.is_empty():
		message_label.text = "Enter your current password and the new one."
		return
	if new_password_edit.text != confirmation_edit.text:
		message_label.text = "The two new passwords don't match."
		return
	_set_waiting(true)
	var result = await Backend.change_password(old_password_edit.text, new_password_edit.text)
	_set_waiting(false)
	if not result.ok:
		message_label.text = AccountMessages.get_text(result)
		if result.error == "unreachable":
			# La réponse a pu se perdre après le changement.
			message_label.text += "\n" + tr("If you have to log in again, try the new password first.")
		return
	_clear_passwords()
	message_label.text = "Password changed. Your other devices have been logged out."

# 🔹 Demande une confirmation avant de supprimer le compte.
func _on_delete_pressed():
	if delete_password_edit.text.is_empty():
		message_label.text = "Enter your password to delete your account."
		return
	delete_dialog.popup_centered()
	delete_dialog.get_cancel_button().grab_focus()

# 🔹 Supprime le compte ; Backend revient à l'écran de connexion si c'est accepté.
func _on_delete_confirmed():
	_set_waiting(true)
	var result = await Backend.delete_account(delete_password_edit.text)
	_set_waiting(false)
	if not result.ok:
		message_label.text = AccountMessages.get_text(result)


# --- Affichage ---

# 🔹 Bloque les boutons pendant l'attente de la réponse.
func _set_waiting(is_waiting: bool):
	for button in [%LogoutButton, %ChangePasswordButton, %DeleteButton, %BackButton]:
		button.disabled = is_waiting
	message_label.text = "One moment..." if is_waiting else ""

# 🔹 Vide les champs de mot de passe.
func _clear_passwords():
	for edit in [old_password_edit, new_password_edit, confirmation_edit, delete_password_edit]:
		edit.clear()
