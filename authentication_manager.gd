
extends Node

# ==================================================
# VOID CLIENT - AUTHENTICATION MANAGER
# Godot 4.6.3
# ==================================================

signal authentication_started
signal authentication_completed(session: Dictionary)
signal authentication_failed(message: String)
signal authentication_status_changed(message: String)

enum AuthMode {
	OFFLINE,
	MICROSOFT
}

var current_mode: AuthMode = AuthMode.OFFLINE
var current_session: Dictionary = {}
var is_authenticated: bool = false


# ==================================================
# OFFLINE SESSION
# ==================================================

func create_offline_session(username: String) -> Dictionary:

	username = username.strip_edges()

	if username.is_empty():
		return _fail("Username cannot be empty.")

	if username.length() < 3 or username.length() > 16:
		return _fail("Username must contain 3-16 characters.")

	if not username.is_valid_ascii_identifier():
		return _fail("Username contains invalid characters.")

	authentication_started.emit()
	authentication_status_changed.emit(
        "Creating local offline profile..."
	)

	var session = {
		"username": username,
		"uuid": "",
		"access_token": "",
		"user_type": "offline",
		"client_id": "",
		"xuid": "",
		"mode": "offline"
	}

	current_session = session
	current_mode = AuthMode.OFFLINE
	is_authenticated = true

	authentication_status_changed.emit(
        "Offline profile created."
	)

	authentication_completed.emit(
		current_session.duplicate(true)
	)

	return {
		"success": true,
		"session": current_session.duplicate(true)
	}


# ==================================================
# MICROSOFT SESSION
# ==================================================

func set_microsoft_session(
	username: String,
	uuid: String,
	access_token: String,
	xuid: String
) -> Dictionary:

	if username.is_empty():
		return _fail("Microsoft username is missing.")

	if uuid.is_empty():
		return _fail("Minecraft UUID is missing.")

	if access_token.is_empty():
		return _fail("Authentication token is missing.")

	var session = {
		"username": username,
		"uuid": uuid,
		"access_token": access_token,
		"user_type": "msa",
		"client_id": "",
		"xuid": xuid,
		"mode": "microsoft"
	}

	current_session = session
	current_mode = AuthMode.MICROSOFT
	is_authenticated = true

	authentication_status_changed.emit(
        "Microsoft session configured."
	)

	authentication_completed.emit(
		current_session.duplicate(true)
	)

	return {
		"success": true,
		"session": current_session.duplicate(true)
	}


# ==================================================
# GET SESSION
# ==================================================

func get_session() -> Dictionary:

	return current_session.duplicate(true)


# ==================================================
# GET USERNAME
# ==================================================

func get_username() -> String:

	return str(
		current_session.get("username", "")
	)


# ==================================================
# AUTHENTICATION CHECK
# ==================================================

func has_session() -> bool:

	return is_authenticated and not current_session.is_empty()


func is_offline() -> bool:

	return current_mode == AuthMode.OFFLINE


# ==================================================
# LOGOUT
# ==================================================

func logout() -> void:

	current_session.clear()

	is_authenticated = false
	current_mode = AuthMode.OFFLINE

	authentication_status_changed.emit(
        "Session cleared."
	)


# ==================================================
# ERROR HANDLER
# ==================================================

func _fail(message: String) -> Dictionary:

	authentication_failed.emit(message)

	push_warning(
		"[AUTHENTICATION] " + message
	)

	return {
		"success": false,
		"error": message
	}
