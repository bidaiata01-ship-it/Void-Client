
extends RefCounted

# ==================================================
# VOID CLIENT - OFFLINE SESSION MANAGER
# Godot 4.6.3
# ==================================================

func create_session(player_name: String) -> Dictionary:

	var username := player_name.strip_edges()

	if username.is_empty():
		return {
			"success": false,
			"error": "Player name cannot be empty."
		}

	if username.length() > 16:
		return {
			"success": false,
			"error": "Minecraft usernames cannot exceed 16 characters."
		}

	if not username.is_valid_identifier():
		return {
			"success": false,
			"error": "Username contains invalid characters."
		}

	var uuid := _generate_offline_uuid(username)

	var session := {
		"username": username,
		"uuid": uuid,
		"access_token": "0",
		"user_type": "legacy",
		"client_id": "",
		"xuid": "",
		"account_type": "offline"
	}

	return {
		"success": true,
		"session": session
	}


func _generate_offline_uuid(username: String) -> String:

	var hashing := HashingContext.new()

	hashing.start(HashingContext.HASH_MD5)
	hashing.update(("Offline:" + username).to_utf8_buffer())

	var hash_bytes := hashing.finish()

	# Match Java's UUID.nameUUIDFromBytes() version/variant bits.
	hash_bytes[6] = (hash_bytes[6] & 0x0f) | 0x30
	hash_bytes[8] = (hash_bytes[8] & 0x3f) | 0x80

	var hex := hash_bytes.hex_encode()

	return (
		hex.substr(0, 8) + "-" +
		hex.substr(8, 4) + "-" +
		hex.substr(12, 4) + "-" +
		hex.substr(16, 4) + "-" +
		hex.substr(20, 12)
	)
