
extends Node

# ==================================================
# VOID CLIENT - JAVA MANAGER
# Godot 4.6.3
# Windows x64
# ==================================================

signal java_detected(java_path: String, java_version: int)
signal java_status_changed(message: String)
signal java_failed(message: String)

# ==================================================
# VARIABLES
# ==================================================

var java_path: String = ""
var java_version: int = 0
var required_java_version: int = 0

var is_java_ready: bool = false


# ==================================================
# DETECT JAVA
# ==================================================

func detect_java() -> void:

	java_status_changed.emit(
        "Searching for Java..."
	)

	var output: Array = []

	var exit_code = OS.execute(
		"cmd.exe",
		["/c", "where java"],
		output,
		true
	)

	if exit_code != 0 or output.is_empty():
		is_java_ready = false
		java_failed.emit(
            "Java was not found. Install a compatible Java runtime."
		)
		return

	var paths = str(output[0]).split("\n")

	for candidate in paths:

		var path = candidate.strip_edges()

		if path.is_empty():
			continue

		if not FileAccess.file_exists(path):
			continue

		if check_java(path):
			return

	is_java_ready = false

	java_failed.emit(
        "No working Java installation was found."
	)


# ==================================================
# CHECK JAVA
# ==================================================

func check_java(path: String) -> bool:

	if path.is_empty():
		return false

	if not FileAccess.file_exists(path):
		return false

	var output: Array = []

	var exit_code = OS.execute(
		path,
		["-version"],
		output,
		true
	)

	if exit_code != 0:
		return false

	var version_text = "\n".join(
		PackedStringArray(output)
	)

	var detected_version = parse_java_version(
		version_text
	)

	if detected_version <= 0:
		return false

	java_path = path
	java_version = detected_version
	is_java_ready = true

	java_status_changed.emit(
		"Java " + str(java_version) + " detected."
	)

	java_detected.emit(
		java_path,
		java_version
	)

	return true


# ==================================================
# PARSE JAVA VERSION
# ==================================================

func parse_java_version(version_text: String) -> int:

	var regex = RegEx.new()

	var error = regex.compile(
        "version \"([^\"]+)\""
	)

	if error != OK:
		return 0

	var result = regex.search(version_text)

	if result == null:
		return 0

	var version_string = result.get_string(1)

	# Java 8 format: 1.8.0
	if version_string.begins_with("1."):

		var parts = version_string.split(".")

		if parts.size() >= 2:
			return int(parts[1])

		return 0

	# Java 17, 21, etc.
	var major_string = version_string.split(".")[0]

	return int(major_string)


# ==================================================
# GET REQUIRED JAVA VERSION
# ==================================================

func get_required_version(metadata: Dictionary) -> int:

	if metadata.has("javaVersion"):

		var java_data = metadata["javaVersion"]

		if typeof(java_data) == TYPE_DICTIONARY:

			var major = int(
				java_data.get("majorVersion", 0)
			)

			if major > 0:
				return major

	return 0


# ==================================================
# CHECK COMPATIBILITY
# ==================================================

func check_compatibility(metadata: Dictionary) -> bool:

	required_java_version = get_required_version(
		metadata
	)

	if required_java_version <= 0:
		java_failed.emit(
            "Could not determine required Java version."
		)
		return false

	if not is_java_ready:
		java_failed.emit(
            "Java is not installed or detected."
		)
		return false

	if java_version < required_java_version:

		java_failed.emit(
			"Java " + str(required_java_version) +
			" is required. Installed version: " +
			str(java_version)
		)

		return false

	java_status_changed.emit(
        "Java compatibility check passed."
	)

	return true


# ==================================================
# SET CUSTOM JAVA PATH
# ==================================================

func set_java_path(path: String) -> bool:

	var cleaned_path = path.strip_edges()

	if cleaned_path.is_empty():
		java_failed.emit("Java path is empty.")
		return false

	if not check_java(cleaned_path):
		java_failed.emit(
            "Selected Java executable is invalid."
		)
		return false

	return true


# ==================================================
# GET JAVA PATH
# ==================================================

func get_java_path() -> String:

	return java_path


# ==================================================
# GET JAVA VERSION
# ==================================================

func get_java_version() -> int:

	return java_version


# ==================================================
# GET JAVA STATUS
# ==================================================

func get_status() -> String:

	if not is_java_ready:
		return "Java not detected"

	return "Java " + str(java_version) + " Ready"


# ==================================================
# RESET
# ==================================================

func reset() -> void:

	java_path = ""
	java_version = 0
	required_java_version = 0
	is_java_ready = false
