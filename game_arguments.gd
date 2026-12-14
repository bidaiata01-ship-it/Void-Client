
extends RefCounted

# ==================================================
# VOID CLIENT - GAME ARGUMENTS MANAGER
# Godot 4.6.3
# Windows
# ==================================================

const DEFAULT_MIN_RAM = 1024
const DEFAULT_MAX_RAM = 4096

var min_ram: int = DEFAULT_MIN_RAM
var max_ram: int = DEFAULT_MAX_RAM


# ==================================================
# BUILD ARGUMENTS
# ==================================================

func build_arguments(
	metadata: Dictionary,
	session: Dictionary,
	config: Dictionary
) -> Dictionary:

	if metadata.is_empty():
		return _error("Minecraft metadata is missing.")

	if session.is_empty():
		return _error("Authenticated session is required.")

	if not _valid_session(session):
		return _error("Invalid authenticated session.")

	var version_id = str(metadata.get("id", ""))

	if version_id.is_empty():
		return _error("Invalid Minecraft version.")

	var game_directory = str(
		config.get("game_directory", "user://minecraft")
	)

	var assets_directory = str(
		config.get("assets_directory", "user://minecraft/assets")
	)

	var natives_directory = str(
		config.get("natives_directory", "")
	)

	var libraries_directory = str(
		config.get("libraries_directory", "user://minecraft/libraries")
	)

	var client_jar = str(
		config.get("client_jar", "")
	)

	var classpath = str(
		config.get("classpath", "")
	)

	if client_jar.is_empty():
		return _error("Client JAR path is missing.")

	if classpath.is_empty():
		return _error("Classpath is missing.")

	if natives_directory.is_empty():
		return _error("Native libraries path is missing.")

	min_ram = int(
		config.get("min_ram", DEFAULT_MIN_RAM)
	)

	max_ram = int(
		config.get("max_ram", DEFAULT_MAX_RAM)
	)

	if min_ram < 512 or max_ram < min_ram:
		return _error("Invalid RAM configuration.")

	var placeholders = _create_placeholders(
		metadata,
		session,
		config
	)

	var jvm_arguments: PackedStringArray = []
	var game_arguments: PackedStringArray = []

	jvm_arguments.append(
		"-Xms" + str(min_ram) + "M"
	)

	jvm_arguments.append(
		"-Xmx" + str(max_ram) + "M"
	)

	jvm_arguments.append(
		"-Djava.library.path=" + natives_directory
	)

	jvm_arguments.append(
        "-Dminecraft.launcher.brand=Void Client"
	)

	jvm_arguments.append(
        "-Dminecraft.launcher.version=1.0"
	)

	# Modern metadata arguments.

	var arguments_data = metadata.get("arguments", {})

	if typeof(arguments_data) == TYPE_DICTIONARY:

		var jvm_data = arguments_data.get("jvm", [])
		var game_data = arguments_data.get("game", [])

		if typeof(jvm_data) == TYPE_ARRAY:

			var resolved_jvm = _resolve_arguments(
				jvm_data,
				placeholders
			)

			if not resolved_jvm["success"]:
				return _error(resolved_jvm["error"])

			jvm_arguments.append_array(
				resolved_jvm["arguments"]
			)

		if typeof(game_data) == TYPE_ARRAY:

			var resolved_game = _resolve_arguments(
				game_data,
				placeholders
			)

			if not resolved_game["success"]:
				return _error(resolved_game["error"])

			game_arguments.append_array(
				resolved_game["arguments"]
			)

	elif metadata.has("minecraftArguments"):

		# Legacy argument support.

		var legacy_arguments = str(
			metadata["minecraftArguments"]
		)

		var parsed_legacy = _parse_legacy_arguments(
			legacy_arguments
		)

		if not parsed_legacy["success"]:
			return _error(parsed_legacy["error"])

		for argument in parsed_legacy["arguments"]:

			game_arguments.append(
				_replace_placeholders(
					argument,
					placeholders
				)
			)

	else:
		return _error("No supported game arguments found.")

	# Add client JAR to classpath.

	var final_classpath = (
		classpath +
		";" +
		client_jar
	)

	var result = {
		"success": true,
		"java_arguments": jvm_arguments,
		"game_arguments": game_arguments,
		"classpath": final_classpath,
		"game_directory": game_directory,
		"assets_directory": assets_directory,
		"natives_directory": natives_directory,
		"version": version_id
	}

	return result


# ==================================================
# SESSION VALIDATION
# ==================================================

func _valid_session(session: Dictionary) -> bool:

	var required_fields = [
		"username",
		"uuid",
		"access_token",
        "user_type"
	]

	for field in required_fields:

		var value = str(
			session.get(field, "")
		)

		if value.is_empty():
			return false

	return true


# ==================================================
# CREATE PLACEHOLDERS
# ==================================================

func _create_placeholders(
	metadata: Dictionary,
	session: Dictionary,
	config: Dictionary
) -> Dictionary:

	var version_id = str(
		metadata.get("id", "")
	)

	var asset_index = str(
		metadata.get("assets", version_id)
	)

	var assets_root = str(
		config.get(
			"assets_directory",
            "user://minecraft/assets"
		)
	)

	return {

		"auth_player_name": str(session["username"]),

		"auth_uuid": str(session["uuid"]),

		"auth_access_token": str(session["access_token"]),

		"user_type": str(session["user_type"]),

		"version_name": version_id,

		"version_type": str(
			metadata.get("type", "release")
		),

		"game_directory": str(
			config.get("game_directory", "")
		),

		"assets_root": assets_root,

		"assets_index_name": asset_index,

		"natives_directory": str(
			config.get("natives_directory", "")
		),

		"launcher_name": "Void Client",

		"launcher_version": "1.0",

		"classpath": str(
			config.get("classpath", "")
		),

		"library_directory": str(
			config.get("libraries_directory", "")
		),

		"clientid": str(
			session.get("client_id", "")
		),

		"auth_xuid": str(
			session.get("xuid", "")
		),

		"resolution_width": str(
			config.get("width", 1100)
		),

		"resolution_height": str(
			config.get("height", 650)
		)
	}


# ==================================================
# RESOLVE MODERN ARGUMENTS
# ==================================================

func _resolve_arguments(
	source: Array,
	placeholders: Dictionary
) -> Dictionary:

	var result: PackedStringArray = []

	for item in source:

		if typeof(item) == TYPE_STRING:

			result.append(
				_replace_placeholders(
					item,
					placeholders
				)
			)

		elif typeof(item) == TYPE_DICTIONARY:

			var rules = item.get("rules", [])
			var value = item.get("value", [])

			if typeof(rules) != TYPE_ARRAY:
				continue

			if not _rules_match(rules):
				continue

			if typeof(value) == TYPE_STRING:

				result.append(
					_replace_placeholders(
						value,
						placeholders
					)
				)

			elif typeof(value) == TYPE_ARRAY:

				for argument in value:

					if typeof(argument) == TYPE_STRING:

						result.append(
							_replace_placeholders(
								argument,
								placeholders
							)
						)

	return {
		"success": true,
		"arguments": result
	}


# ==================================================
# RULES
# ==================================================

func _rules_match(rules: Array) -> bool:

	var allowed = false

	for rule in rules:

		if typeof(rule) != TYPE_DICTIONARY:
			continue

		var action = str(
			rule.get("action", "allow")
		)

		var matches = true

		if rule.has("os"):

			var os_data = rule["os"]

			if typeof(os_data) == TYPE_DICTIONARY:

				var os_name = str(
					os_data.get("name", "")
				)

				if os_name != "" and os_name != "windows":
					matches = false

				var arch = str(
					os_data.get("arch", "")
				)

				if arch == "x86":
					matches = false

		if rule.has("features"):

			var features = rule["features"]

			if typeof(features) == TYPE_DICTIONARY:

				for feature in features:

					if bool(features[feature]):
						matches = false

		if matches:
			allowed = action == "allow"

	return allowed


# ==================================================
# REPLACE PLACEHOLDERS
# ==================================================

func _replace_placeholders(
	argument: String,
	placeholders: Dictionary
) -> String:

	var result = argument

	for key in placeholders:

		result = result.replace(
			"${" + str(key) + "}",
			str(placeholders[key])
		)

	return result


# ==================================================
# LEGACY ARGUMENT PARSER
# ==================================================

func _parse_legacy_arguments(value: String) -> Dictionary:

	var output: PackedStringArray = []

	var current = ""
	var quoted = false
	var escaped = false

	for character in value:

		if escaped:
			current += character
			escaped = false
			continue

		if character == "\\" and quoted:
			escaped = true
			continue

		if character == "\"":
			quoted = not quoted
			continue

		if character == " " and not quoted:

			if not current.is_empty():
				output.append(current)
				current = ""

			continue

		current += character

	if quoted:
		return {
			"success": false,
			"error": "Invalid quoted legacy argument."
		}

	if not current.is_empty():
		output.append(current)

	return {
		"success": true,
		"arguments": output
	}


# ==================================================
# ERROR
# ==================================================

func _error(message: String) -> Dictionary:

	push_warning(
		"Void Client Game Arguments: " + message
	)

	return {
		"success": false,
		"error": message
	}
